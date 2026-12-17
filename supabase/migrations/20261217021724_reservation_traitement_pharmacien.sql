-- Outil interne : met à zéro le stock VENDABLE d'un produit (RG48), par mouvements « correction »
create or replace function public.mettre_stock_a_zero(p_stock_id uuid, p_auteur uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_lot record;
begin
  for v_lot in
    select id, quantite from public.lot
     where stock_id = p_stock_id and quantite > 0
       and not bloque_manuel and not bloque_auto
       and date_expiration >= (now() at time zone 'Africa/Tunis')::date
       for update
  loop
    insert into public.mouvement_stock (stock_id, lot_id, type, quantite, source, motif, auteur_id)
    values (p_stock_id, v_lot.id, 'correction', -v_lot.quantite, 'manuel', 'stock_indisponible', p_auteur);
    update public.lot set quantite = 0 where id = v_lot.id;
  end loop;
end $$;

-- ========== CONFIRMATION GLOBALE (RG38) ==========
create or replace function public.confirmer_reservation(p_reservation_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_r record; v_param record;
  v_limite timestamptz; v_rappel timestamptz; v_ord boolean;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select id, client_id, statut, expire_le into v_r
    from public.reservation where id = p_reservation_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'reservation_introuvable'; end if;
  if v_r.statut <> 'en_attente' then return jsonb_build_object('code', 'non_confirmable'); end if;
  if v_r.expire_le is not null and now() > v_r.expire_le then      -- RG41 : réponse tardive refusée
    return jsonb_build_object('code', 'reponse_tardive');
  end if;

  select * into v_param from public.parametre_pharmacie where pharmacie_id = v_ph;
  v_limite := public.ajouter_minutes_ouvrees(v_ph, now(), v_param.delai_retrait_min);
  v_rappel := public.ajouter_minutes_ouvrees(v_ph, now(),
                 v_param.delai_retrait_min - v_param.rappel_retrait_avant_min);
  if v_limite is null then return jsonb_build_object('code', 'pharmacie_inactive'); end if;

  update public.reservation
     set statut = 'confirmee', confirmee_le = now(),
         retrait_limite_le = v_limite, rappel_retrait_prevu_le = v_rappel
   where id = v_r.id;
  update public.reservation_ligne set statut = 'confirmee'
   where reservation_id = v_r.id and statut = 'en_attente';

  select bool_or(m.sur_ordonnance) into v_ord
    from public.reservation_ligne rl join public.medicament m on m.id = rl.medicament_id
   where rl.reservation_id = v_r.id;

  perform public.notifier(v_r.client_id, 'reservation_confirmee', 'reservation', v_r.id,
            jsonb_build_object('retrait_limite_le', v_limite, 'ordonnance', coalesce(v_ord, false)));
  return jsonb_build_object('code', 'ok', 'retrait_limite_le', v_limite);
end $$;

-- ========== REFUS GLOBAL AVEC MOTIF PAR LIGNE (RG46 à RG48, RG67) ==========
-- p_motifs : [{"ligne_id": "...", "motif": "stock_indisponible"|"refus_global"|"autre", "motif_autre": "..."}]
-- Les lignes non citées reçoivent « refus_global ».
create or replace function public.refuser_reservation(p_reservation_id uuid, p_motifs jsonb default '[]'::jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_r record; v_m record; v_stock record; v_motif_entete public.motif_reservation;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select id, client_id, statut, expire_le into v_r
    from public.reservation where id = p_reservation_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'reservation_introuvable'; end if;
  if v_r.statut <> 'en_attente' then return jsonb_build_object('code', 'non_refusable'); end if;
  if v_r.expire_le is not null and now() > v_r.expire_le then
    return jsonb_build_object('code', 'reponse_tardive');
  end if;

  p_motifs := coalesce(p_motifs, '[]'::jsonb);
  for v_m in select * from jsonb_to_recordset(p_motifs)
               as x(ligne_id uuid, motif text, motif_autre text) loop
    if coalesce(v_m.motif, '') not in ('stock_indisponible', 'refus_global', 'autre') then
      raise exception 'motif_invalide';
    end if;
    if v_m.motif = 'autre' and coalesce(trim(v_m.motif_autre), '') = '' then
      raise exception 'motif_autre_obligatoire';
    end if;
    if not exists (select 1 from public.reservation_ligne
                    where id = v_m.ligne_id and reservation_id = v_r.id) then
      raise exception 'ligne_introuvable';
    end if;
  end loop;

  -- verrou des stocks concernés avant toute remise à zéro
  perform 1 from public.stock_pharmacie s
   where s.id in (select x.stock_id from public.reservation_ligne x
                   where x.reservation_id = v_r.id)
   order by s.id for update;

  update public.reservation_ligne
     set statut = 'refusee', motif_refus = 'refus_global'
   where reservation_id = v_r.id and statut = 'en_attente';

  update public.reservation_ligne rl
     set motif_refus = x.motif::public.motif_refus_ligne,
         motif_autre = case when x.motif = 'autre' then left(trim(x.motif_autre), 100) end
    from jsonb_to_recordset(p_motifs) as x(ligne_id uuid, motif text, motif_autre text)
   where rl.id = x.ligne_id and rl.reservation_id = v_r.id;

  -- seul « stock_indisponible » met le stock vendable à zéro (l'écran a demandé confirmation)
  for v_stock in
    select distinct stock_id from public.reservation_ligne
     where reservation_id = v_r.id and motif_refus = 'stock_indisponible'
  loop
    perform public.mettre_stock_a_zero(v_stock.stock_id, auth.uid());
  end loop;

  v_motif_entete := case
    when exists (select 1 from public.reservation_ligne
                  where reservation_id = v_r.id and motif_refus = 'stock_indisponible')
    then 'stock_indisponible' else 'refus_pharmacien' end;
  update public.reservation set statut = 'refusee', motif = v_motif_entete where id = v_r.id;
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;

  perform public.notifier(v_r.client_id, 'reservation_refusee', 'reservation', v_r.id);
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== ANNULATION PAR LA PHARMACIE, MOTIF OBLIGATOIRE (RG71) ==========
create or replace function public.annuler_reservation_pharmacien(
  p_reservation_id uuid, p_motif public.motif_annulation_reservation
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_r record;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  if p_motif is null then raise exception 'motif_obligatoire'; end if;
  select id, client_id, statut into v_r
    from public.reservation where id = p_reservation_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'reservation_introuvable'; end if;
  if v_r.statut <> 'confirmee' then return jsonb_build_object('code', 'non_annulable'); end if;

  update public.reservation
     set statut = 'annulee', motif = 'annulation_pharmacie', motif_annulation = p_motif
   where id = v_r.id;
  update public.reservation_ligne set statut = 'annulee'                       -- RG76
   where reservation_id = v_r.id and statut in ('en_attente', 'confirmee');

  perform public.notifier(v_r.client_id, 'reservation_annulee_pharmacie', 'reservation', v_r.id);
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== RETRAIT LIGNE PAR LIGNE, SORTIE FEFO (RG49, RG60, RG67, RG77) ==========
-- p_lignes : toutes les lignes confirmées, chacune une fois :
--   [{"ligne_id": "...", "action": "retirer"|"non_retiree"|"perte",
--     "quantite": 2 (facultatif), "ordonnance_verifiee": true}]
create or replace function public.retirer_reservation(p_reservation_id uuid, p_lignes jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_aujourdhui date := (now() at time zone 'Africa/Tunis')::date;
  v_r record; v_a record; v_lot record;
  v_n int; v_nd int; v_bad int; v_inconnues int; v_tentees int; v_total int;
  v_qte int; v_reste int; v_prise int; v_phys int; v_nb_retirees int := 0;
  v_statut text;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select id, client_id, statut into v_r
    from public.reservation where id = p_reservation_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'reservation_introuvable'; end if;
  if v_r.statut <> 'confirmee' then return jsonb_build_object('code', 'non_retirable'); end if;
  if p_lignes is null or jsonb_typeof(p_lignes) <> 'array' then raise exception 'lignes_invalides'; end if;

  select count(*), count(distinct a.ligne_id),
         count(*) filter (where a.action is null or a.action not in ('retirer', 'non_retiree', 'perte')),
         count(*) filter (where rl.id is null),
         count(*) filter (where a.action in ('retirer', 'perte'))
    into v_n, v_nd, v_bad, v_inconnues, v_tentees
    from jsonb_to_recordset(p_lignes)
           as a(ligne_id uuid, action text, quantite int, ordonnance_verifiee boolean)
    left join public.reservation_ligne rl
           on rl.id = a.ligne_id and rl.reservation_id = v_r.id and rl.statut = 'confirmee';
  select count(*) into v_total from public.reservation_ligne
   where reservation_id = v_r.id and statut = 'confirmee';
  if v_n <> v_total or v_nd <> v_n or v_bad > 0 or v_inconnues > 0 then
    raise exception 'lignes_incompletes';
  end if;
  if v_tentees = 0 then raise exception 'aucune_ligne_cochee'; end if;   -- pas de retrait (RG77)

  perform 1 from public.stock_pharmacie s
   where s.id in (select x.stock_id from public.reservation_ligne x
                   where x.reservation_id = v_r.id and x.statut = 'confirmee')
   order by s.id for update;

  for v_a in
    select a.ligne_id, a.action, a.quantite, coalesce(a.ordonnance_verifiee, false) as ord_ok,
           rl.stock_id, rl.quantite as qte_reservee, rl.ordonnance_verifiee as deja_ok,
           m.sur_ordonnance
      from jsonb_to_recordset(p_lignes)
             as a(ligne_id uuid, action text, quantite int, ordonnance_verifiee boolean)
      join public.reservation_ligne rl on rl.id = a.ligne_id
      join public.medicament m on m.id = rl.medicament_id
     order by rl.stock_id
  loop
    if v_a.action = 'non_retiree' then                           -- RG77 : produit non pris
      update public.reservation_ligne
         set statut = 'annulee', motif_refus = 'non_retiree' where id = v_a.ligne_id;

    elsif v_a.action = 'perte' then                              -- perte réelle, sans mouvement
      update public.reservation_ligne
         set statut = 'refusee', motif_refus = 'stock_manquant' where id = v_a.ligne_id;

    else                                                         -- retrait
      v_qte := coalesce(v_a.quantite, v_a.qte_reservee);
      if v_qte < 1 or v_qte > v_a.qte_reservee then raise exception 'quantite_invalide'; end if;
      if v_a.sur_ordonnance and not (v_a.ord_ok or v_a.deja_ok) then   -- RG60
        raise exception 'ordonnance_non_verifiee';
      end if;

      select physique into v_phys from public.v_stock_pharmacie where stock_id = v_a.stock_id;
      if v_phys < v_qte then                                     -- RG49 : le physique ne couvre pas
        update public.reservation_ligne
           set statut = 'refusee', motif_refus = 'stock_manquant' where id = v_a.ligne_id;
      else
        v_reste := v_qte;
        for v_lot in
          select id, quantite from public.lot
           where stock_id = v_a.stock_id and quantite > 0
             and not bloque_manuel and not bloque_auto and date_expiration >= v_aujourdhui
           order by date_expiration, id for update                -- FEFO
        loop
          exit when v_reste <= 0;
          v_prise := least(v_lot.quantite, v_reste);
          update public.lot set quantite = quantite - v_prise where id = v_lot.id;
          insert into public.mouvement_stock
            (stock_id, lot_id, type, quantite, source, auteur_id, reservation_ligne_id)
          values (v_a.stock_id, v_lot.id, 'reservation_retiree', -v_prise, 'manuel',
                  auth.uid(), v_a.ligne_id);
          v_reste := v_reste - v_prise;
        end loop;
        update public.reservation_ligne
           set statut = 'retiree', quantite_retiree = v_qte,
               ordonnance_verifiee = ordonnance_verifiee or v_a.ord_ok
         where id = v_a.ligne_id;
        v_nb_retirees := v_nb_retirees + 1;
      end if;
    end if;
  end loop;

  if v_nb_retirees > 0 then
    update public.reservation set statut = 'retiree', retiree_le = now() where id = v_r.id;
    v_statut := 'retiree';
  else                                                           -- aucune ligne retirable
    update public.reservation set statut = 'refusee', motif = 'stock_manquant' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'reservation_refusee', 'reservation', v_r.id);
    v_statut := 'refusee';
  end if;
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok', 'statut', v_statut);
end $$;

revoke all on function public.mettre_stock_a_zero, public.confirmer_reservation,
  public.refuser_reservation, public.annuler_reservation_pharmacien,
  public.retirer_reservation from public, anon, authenticated;
grant execute on function public.confirmer_reservation, public.refuser_reservation,
  public.annuler_reservation_pharmacien, public.retirer_reservation to authenticated;