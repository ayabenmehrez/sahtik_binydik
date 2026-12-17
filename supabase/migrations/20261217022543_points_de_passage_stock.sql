-- Ouvre ou résout une alerte de produit (sans lot) selon une condition.
-- Renvoie TRUE quand une alerte vient d'être résolue.
create or replace function public.maj_alerte_stock(
  p_pharmacie uuid, p_type public.type_alerte, p_stock uuid,
  p_notif public.type_notification, p_condition boolean, p_silencieux boolean default false
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if p_condition then
    insert into public.alerte (pharmacie_id, type, stock_id)
    values (p_pharmacie, p_type, p_stock)
    on conflict do nothing                       -- une seule alerte non résolue (index unique)
    returning id into v_id;
    if v_id is not null and not p_silencieux then
      perform public.notifier(ph.id, p_notif, 'alerte', v_id)
         from public.pharmacien ph where ph.pharmacie_id = p_pharmacie;
    end if;
    return false;
  end if;
  update public.alerte set etat = 'resolue', resolue_le = now()
   where pharmacie_id = p_pharmacie and type = p_type and stock_id = p_stock
     and lot_id is null and etat <> 'resolue';
  return found;
end $$;

-- RG61 : notifie les clients qui attendent ce médicament (zone ou pharmacie précise)
create or replace function public.notifier_retour_stock(p_pharmacie uuid, p_medicament uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_ph record; v_a record;
begin
  if not public.pharmacie_est_reservable(p_pharmacie) then return; end if;
  select latitude, longitude into v_ph from public.pharmacie where id = p_pharmacie;
  for v_a in
    select id, client_id from public.alerte_retour_stock
     where medicament_id = p_medicament and statut = 'active' and expire_le > now()
       and (pharmacie_id = p_pharmacie
            or (pharmacie_id is null
                and public.distance_km(latitude, longitude, v_ph.latitude, v_ph.longitude) <= rayon_km))
       for update skip locked
  loop
    update public.alerte_retour_stock set statut = 'notifiee', notifiee_le = now() where id = v_a.id;
    perform public.notifier(v_a.client_id, 'retour_stock', 'alerte_retour_stock', v_a.id,
                            jsonb_build_object('pharmacie_id', p_pharmacie));
  end loop;
end $$;

-- POINT DE PASSAGE UNIQUE : recalcule l'état d'un produit après tout changement (RG25, RG54, RG61)
create or replace function public.evaluer_stock(p_stock_id uuid, p_silencieux boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare v_s record; v_revenu boolean;
begin
  select s.id, s.pharmacie_id, s.medicament_id, s.seuil_alerte,
         v.disponible, v.deficit_reservation
    into v_s
    from public.stock_pharmacie s
    join public.v_stock_pharmacie v on v.stock_id = s.id
   where s.id = p_stock_id;
  if not found then return; end if;

  -- rupture : disponible à 0 ; sa résolution = retour en stock (0 -> > 0)
  v_revenu := public.maj_alerte_stock(v_s.pharmacie_id, 'rupture', v_s.id,
                'alerte_rupture', v_s.disponible = 0, p_silencieux);
  -- stock bas : calculé sur le disponible
  perform public.maj_alerte_stock(v_s.pharmacie_id, 'stock_bas', v_s.id, 'alerte_stock_bas',
            v_s.disponible > 0 and v_s.disponible <= v_s.seuil_alerte, p_silencieux);
  -- réservation non honorable : le physique vendable passe sous le réservé
  perform public.maj_alerte_stock(v_s.pharmacie_id, 'reservation_a_risque', v_s.id,
            'reservation_a_risque', v_s.deficit_reservation > 0, p_silencieux);

  if v_revenu then
    perform public.notifier_retour_stock(v_s.pharmacie_id, v_s.medicament_id);
  end if;
end $$;

-- Déclencheurs : lots, lignes de réservation, création d'une ligne de stock
create or replace function public.trg_evaluer_stock() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'stock_pharmacie' then
    perform public.evaluer_stock(new.id, true);       -- ligne neuve : rupture ouverte sans notification
  else
    perform public.evaluer_stock(new.stock_id);
  end if;
  return null;
end $$;

create trigger trg_stock_evaluer after insert on public.stock_pharmacie
  for each row execute function public.trg_evaluer_stock();
create trigger trg_lot_evaluer
  after insert or update of quantite, bloque_manuel, bloque_auto on public.lot
  for each row execute function public.trg_evaluer_stock();
create trigger trg_ligne_evaluer
  after insert or update of statut, quantite on public.reservation_ligne
  for each row execute function public.trg_evaluer_stock();

-- Lots expirés par le simple passage du temps (aucune ligne ne change) : tâche quotidienne
create or replace function public.evaluer_stocks_expires() returns void
language plpgsql security definer set search_path = '' as $$
declare v_s record;
begin
  for v_s in
    select distinct l.stock_id from public.lot l
     where l.date_expiration < (now() at time zone 'Africa/Tunis')::date and l.quantite > 0
  loop
    perform public.evaluer_stock(v_s.stock_id);
  end loop;
end $$;

-- Nombre de clients qui attendent un produit : seule information donnée au pharmacien
create or replace function public.compter_attentes_retour(p_stock_id uuid)
returns int language plpgsql stable security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_s record; v_pos record; v_n int;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select medicament_id into v_s from public.stock_pharmacie where id = p_stock_id and pharmacie_id = v_ph;
  if not found then raise exception 'stock_introuvable'; end if;
  select latitude, longitude into v_pos from public.pharmacie where id = v_ph;
  select count(*) into v_n from public.alerte_retour_stock
   where medicament_id = v_s.medicament_id and statut = 'active' and expire_le > now()
     and (pharmacie_id = v_ph
          or (pharmacie_id is null
              and public.distance_km(latitude, longitude, v_pos.latitude, v_pos.longitude) <= rayon_km));
  return v_n;
end $$;

revoke all on function public.maj_alerte_stock, public.notifier_retour_stock,
  public.evaluer_stock, public.trg_evaluer_stock, public.evaluer_stocks_expires,
  public.compter_attentes_retour from public, anon, authenticated;
grant execute on function public.compter_attentes_retour to authenticated;

select cron.schedule('evaluer-stocks-expires', '10 3 * * *',
                     $$select public.evaluer_stocks_expires()$$);