-- Ouvre une alerte du pharmacien, une seule non résolue par (type, produit, lot) ;
-- chaque nouvelle alerte crée une notification
create or replace function public.ouvrir_alerte(
  p_pharmacie uuid, p_type public.type_alerte, p_stock uuid, p_lot uuid,
  p_notif public.type_notification
) returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  insert into public.alerte (pharmacie_id, type, stock_id, lot_id)
  values (p_pharmacie, p_type, p_stock, p_lot)
  on conflict do nothing
  returning id into v_id;
  if v_id is not null then
    perform public.notifier(ph.id, p_notif, 'alerte', v_id)
       from public.pharmacien ph where ph.pharmacie_id = p_pharmacie;
  end if;
end $$;

-- ========== CHAQUE MINUTE : réservations ==========
create or replace function public.traiter_reservations_echues() returns void
language plpgsql security definer set search_path = '' as $$
declare v_r record;
begin
  -- 1. expiration sans réponse du pharmacien (RG35) : stock libéré, lignes annulées (RG76)
  for v_r in
    select id, client_id, pharmacie_id from public.reservation
     where statut = 'en_attente' and expire_le <= now()
       for update skip locked
  loop
    update public.reservation set statut = 'expiree', motif = 'sans_reponse' where id = v_r.id;
    update public.reservation_ligne set statut = 'annulee'
     where reservation_id = v_r.id and statut in ('en_attente', 'confirmee');
    perform public.notifier(v_r.client_id, 'reservation_expiree', 'reservation', v_r.id);
    perform public.notifier(ph.id, 'reservation_expiree', 'reservation', v_r.id)
       from public.pharmacien ph where ph.pharmacie_id = v_r.pharmacie_id;
  end loop;

  -- 2. rappel unique au pharmacien (RG34, RG57) : la date d'envoi est écrite dans la même transaction
  for v_r in
    select id, pharmacie_id from public.reservation
     where statut = 'en_attente' and rappel_envoye_le is null and rappel_prevu_le <= now()
       for update skip locked
  loop
    update public.reservation set rappel_envoye_le = now() where id = v_r.id;
    perform public.notifier(ph.id, 'reservation_rappel', 'reservation', v_r.id)
       from public.pharmacien ph where ph.pharmacie_id = v_r.pharmacie_id;
  end loop;

  -- 3. retrait non effectué (RG39) : sauf si une vente de caisse attend d'être corrigée (RG78)
  for v_r in
    select r.id, r.client_id, r.pharmacie_id from public.reservation r
     where r.statut = 'confirmee' and r.retrait_limite_le <= now()
       and not exists (select 1 from public.evenement_integration e
                        where e.reservation_id = r.id
                          and e.type = 'retrait_a_confirmer'
                          and e.statut = 'a_corriger')
       for update of r skip locked
  loop
    update public.reservation set statut = 'annulee', motif = 'retrait_non_effectue' where id = v_r.id;
    update public.reservation_ligne set statut = 'annulee'
     where reservation_id = v_r.id and statut in ('en_attente', 'confirmee');
    perform public.notifier(v_r.client_id, 'reservation_retrait_non_effectue', 'reservation', v_r.id);
    perform public.notifier(ph.id, 'reservation_retrait_non_effectue', 'reservation', v_r.id)
       from public.pharmacien ph where ph.pharmacie_id = v_r.pharmacie_id;
  end loop;

  -- 4. rappel de retrait au client, une seule fois (RG40)
  for v_r in
    select r.id, r.client_id, r.retrait_limite_le from public.reservation r
     where r.statut = 'confirmee' and r.rappel_retrait_envoye_le is null
       and r.rappel_retrait_prevu_le <= now() and r.retrait_limite_le > now()
       for update of r skip locked
  loop
    update public.reservation set rappel_retrait_envoye_le = now() where id = v_r.id;
    perform public.notifier(v_r.client_id, 'reservation_rappel_retrait', 'reservation', v_r.id,
      jsonb_build_object(
        'retrait_limite_le', v_r.retrait_limite_le,
        'ordonnance', exists (select 1 from public.reservation_ligne rl
                                join public.medicament m on m.id = rl.medicament_id
                               where rl.reservation_id = v_r.id and m.sur_ordonnance
                                 and rl.statut = 'confirmee')));
  end loop;
end $$;

-- ========== CHAQUE JOUR : lots, alertes d'expiration, alertes de retour en stock ==========
create or replace function public.traiter_taches_quotidiennes() returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_today date := (now() at time zone 'Africa/Tunis')::date;
  v_l record;
begin
  -- alertes « Prévenez-moi » de plus de 30 jours
  update public.alerte_retour_stock set statut = 'expiree'
   where statut = 'active' and expire_le <= now();

  -- lots : blocage automatique (non levable) et alertes d'expiration
  for v_l in
    select l.id as lot_id, l.bloque_auto, l.date_expiration - v_today as jours,
           s.id as stock_id, s.pharmacie_id,
           pa.delai_blocage_auto_j, pa.seuil_expiration_info_j, pa.seuil_expiration_urgent_j
      from public.lot l
      join public.stock_pharmacie s on s.id = l.stock_id
      join public.parametre_pharmacie pa on pa.pharmacie_id = s.pharmacie_id
     where l.quantite > 0
       for update of l
  loop
    if v_l.jours < 0 then
      perform public.ouvrir_alerte(v_l.pharmacie_id, 'lot_expire', v_l.stock_id, v_l.lot_id, 'alerte_lot_expire');
    else
      if v_l.jours <= v_l.delai_blocage_auto_j and not v_l.bloque_auto then
        update public.lot set bloque_auto = true,
               motif_blocage = coalesce(motif_blocage, 'expiration_proche')
         where id = v_l.lot_id;
        perform public.ouvrir_alerte(v_l.pharmacie_id, 'lot_bloque_expiration',
                                     v_l.stock_id, v_l.lot_id, 'alerte_lot_bloque');
      end if;
      if v_l.jours <= v_l.seuil_expiration_urgent_j then
        perform public.ouvrir_alerte(v_l.pharmacie_id, 'expiration_30', v_l.stock_id, v_l.lot_id, 'alerte_expiration_30');
      end if;
      if v_l.jours <= v_l.seuil_expiration_info_j then
        perform public.ouvrir_alerte(v_l.pharmacie_id, 'expiration_90', v_l.stock_id, v_l.lot_id, 'alerte_expiration_90');
      end if;
    end if;
  end loop;
end $$;

revoke all on function public.ouvrir_alerte, public.traiter_reservations_echues,
  public.traiter_taches_quotidiennes from public, anon, authenticated;

-- Planification (heure UTC : 03:00 = 04:00 à Tunis)
select cron.schedule('traiter-reservations-echues', '* * * * *',
                     $$select public.traiter_reservations_echues()$$);
select cron.schedule('taches-quotidiennes', '0 3 * * *',
                     $$select public.traiter_taches_quotidiennes()$$);