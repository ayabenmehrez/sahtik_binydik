-- ========== OUTILS INTERNES ==========

-- Crée une notification (jamais en double grâce à la contrainte d'unicité)
create or replace function public.notifier(
  p_destinataire uuid, p_type public.type_notification, p_reference_type text,
  p_reference_id uuid, p_parametres jsonb default '{}'::jsonb, p_variante int default 0
) returns void language sql security definer set search_path = '' as $$
  insert into public.notification (destinataire_id, type, parametres, reference_type, reference_id, variante)
  values (p_destinataire, p_type, p_parametres, p_reference_type, p_reference_id, p_variante)
  on conflict do nothing
$$;

-- Plages d'ouverture (horaires + gardes), fuseau Africa/Tunis, plages contiguës fusionnées
create or replace function public.plages_ouverture(
  p_pharmacie uuid, p_depuis timestamptz, p_jours int default 14
) returns table (debut timestamptz, fin timestamptz)
language sql stable security definer set search_path = '' as $$
  with jours as (
    select d::date as jour
      from generate_series(((p_depuis at time zone 'Africa/Tunis')::date - 1)::timestamp,
                           ((p_depuis at time zone 'Africa/Tunis')::date + p_jours)::timestamp,
                           interval '1 day') d
  ),
  brutes as (
    select ((j.jour + h.heure_debut) at time zone 'Africa/Tunis') as debut,
           ((j.jour + h.heure_fin) at time zone 'Africa/Tunis') as fin
      from jours j
      join public.horaire_pharmacie h
        on h.pharmacie_id = p_pharmacie and not h.ferme
       and h.jour = extract(isodow from j.jour)::int
    union all
    select g.debut, g.fin from public.garde_pharmacie g
     where g.pharmacie_id = p_pharmacie and g.fin > p_depuis - interval '1 day'
  ),
  marquees as (
    select debut, fin,
           case when debut <= max(fin) over (order by debut, fin
                                             rows between unbounded preceding and 1 preceding)
                then 0 else 1 end as nouveau
      from brutes
  ),
  groupes as (
    select debut, fin, sum(nouveau) over (order by debut, fin) as grp from marquees
  )
  select min(debut), max(fin) from groupes group by grp order by 1
$$;

-- Ajoute des minutes OUVRÉES à une date ; NULL si la pharmacie n'a aucun horaire
create or replace function public.ajouter_minutes_ouvrees(
  p_pharmacie uuid, p_depart timestamptz, p_minutes int
) returns timestamptz language plpgsql stable security definer set search_path = '' as $$
declare
  v_p record; v_reste double precision := p_minutes;
  v_debut timestamptz; v_dispo double precision;
begin
  for v_p in select * from public.plages_ouverture(p_pharmacie, p_depart, 30) loop
    if v_p.fin <= p_depart then continue; end if;
    v_debut := greatest(v_p.debut, p_depart);
    v_dispo := extract(epoch from (v_p.fin - v_debut)) / 60;
    if v_dispo >= v_reste then
      return v_debut + (v_reste * interval '1 minute');
    end if;
    v_reste := v_reste - v_dispo;
  end loop;
  return null;
end $$;

-- RG56 : début du décompte = maintenant si ouverte et hors fenêtre de fermeture, sinon prochaine ouverture
create or replace function public.debut_decompte(
  p_pharmacie uuid, p_maintenant timestamptz, p_fenetre_min int
) returns timestamptz language plpgsql stable security definer set search_path = '' as $$
declare v_p record;
begin
  for v_p in select * from public.plages_ouverture(p_pharmacie, p_maintenant, 30) loop
    if v_p.fin <= p_maintenant then continue; end if;
    if v_p.debut <= p_maintenant then
      if p_maintenant < v_p.fin - make_interval(mins => p_fenetre_min) then
        return p_maintenant;
      end if;
      continue;                                  -- trop près de la fermeture : plage suivante
    end if;
    return v_p.debut;
  end loop;
  return null;
end $$;

-- ========== CRÉATION DE RÉSERVATION (RG45, RG53, RG56, RG57, RG72) ==========
-- p_lignes : [{"medicament_id": "...", "quantite": 2, "ordonnance_info_vue": true}, ...]
create or replace function public.creer_reservation(
  p_pharmacie_id uuid, p_lignes jsonb, p_cle_idempotence uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_client uuid := auth.uid();
  v_existante uuid;
  v_n int; v_nd int; v_bad int; v_trouves int;
  v_nb_jour int;
  v_param record;
  v_l record;
  v_dispo int; v_deja int; v_plafond int; v_reste int; v_statut text;
  v_details jsonb := '[]'::jsonb;
  v_stock_ko boolean := false; v_limite_ko boolean := false; v_ord_ko boolean := false;
  v_debut timestamptz; v_rappel timestamptz; v_expire timestamptz;
  v_res uuid;
begin
  if v_client is null or public.mon_role() is distinct from 'client' then
    raise exception 'non_client';
  end if;

  -- un seul appel à la fois par client (limite journalière et idempotence fiables)
  perform pg_advisory_xact_lock(hashtextextended(v_client::text, 0));

  -- RG72(b) : même clé -> on renvoie la réservation déjà créée
  select id into v_existante from public.reservation
   where client_id = v_client and cle_idempotence = p_cle_idempotence;
  if found then
    return jsonb_build_object('code', 'ok', 'reservation_id', v_existante, 'deja_cree', true);
  end if;

  -- panier valide : 1 à 10 lignes, produits distincts, quantités >= 1
  if p_lignes is null or jsonb_typeof(p_lignes) <> 'array' then
    return jsonb_build_object('code', 'panier_invalide');
  end if;
  begin
    select count(*), count(distinct l.medicament_id),
           count(*) filter (where l.medicament_id is null or l.quantite is null or l.quantite < 1),
           count(m.id)
      into v_n, v_nd, v_bad, v_trouves
      from jsonb_to_recordset(p_lignes) as l(medicament_id uuid, quantite int, ordonnance_info_vue boolean)
      left join public.medicament m on m.id = l.medicament_id;
  exception when others then
    return jsonb_build_object('code', 'panier_invalide');
  end;
  if v_n not between 1 and 10 or v_n <> v_nd or v_bad > 0 or v_trouves <> v_n then
    return jsonb_build_object('code', 'panier_invalide');
  end if;

  -- pharmacie réservable (RG74)
  if not public.pharmacie_est_reservable(p_pharmacie_id) then
    return jsonb_build_object('code', 'pharmacie_inactive');
  end if;

  -- RG72(a) : 3 réservations par jour, annulées comprises
  select count(*) into v_nb_jour from public.reservation
   where client_id = v_client
     and (cree_le at time zone 'Africa/Tunis')::date = (now() at time zone 'Africa/Tunis')::date;
  if v_nb_jour >= 3 then
    return jsonb_build_object('code', 'limite_journaliere_atteinte');
  end if;

  select * into v_param from public.parametre_pharmacie where pharmacie_id = p_pharmacie_id;

  -- verrou des lignes de stock dans un ordre fixe (pas d'interblocage)
  perform 1 from public.stock_pharmacie s
   where s.pharmacie_id = p_pharmacie_id
     and s.medicament_id in (select l.medicament_id from jsonb_to_recordset(p_lignes)
                              as l(medicament_id uuid, quantite int, ordonnance_info_vue boolean))
   order by s.id for update;

  -- examen ligne par ligne : refus total si une seule ligne pose problème
  for v_l in
    select l.medicament_id, l.quantite, coalesce(l.ordonnance_info_vue, false) as info_vue,
           m.sur_ordonnance, s.id as stock_id
      from jsonb_to_recordset(p_lignes) as l(medicament_id uuid, quantite int, ordonnance_info_vue boolean)
      join public.medicament m on m.id = l.medicament_id
      left join public.stock_pharmacie s
             on s.pharmacie_id = p_pharmacie_id and s.medicament_id = m.id
     order by l.medicament_id
  loop
    v_dispo := 0;
    if v_l.stock_id is not null then
      select disponible into v_dispo from public.v_stock_pharmacie where stock_id = v_l.stock_id;
    end if;

    -- RG53 : boîtes déjà réservées/retirées par ce client dans cette pharmacie (90 jours glissants)
    select coalesce(sum(case when rl.statut = 'retiree' then coalesce(rl.quantite_retiree, 0)
                             else rl.quantite end), 0)::int
      into v_deja
      from public.reservation_ligne rl
      join public.reservation r on r.id = rl.reservation_id
     where r.client_id = v_client and r.pharmacie_id = p_pharmacie_id
       and rl.medicament_id = v_l.medicament_id
       and r.statut in ('en_attente', 'confirmee', 'retiree')
       and rl.statut not in ('refusee', 'annulee')
       and r.cree_le >= now() - make_interval(days => v_param.fenetre_limite_reservation_j);

    v_plafond := case when v_l.sur_ordonnance then v_param.max_quantite_reservee_ordonnance
                      else v_param.max_quantite_reservee_client end;
    v_reste := greatest(0, v_plafond - v_deja);

    if v_l.stock_id is null or v_l.quantite > v_dispo then
      v_statut := 'stock_indisponible'; v_stock_ko := true;
    elsif v_l.quantite > v_reste then
      v_statut := 'limite_depassee'; v_limite_ko := true;
    elsif v_l.sur_ordonnance and not v_l.info_vue then
      v_statut := 'ordonnance_info_requise'; v_ord_ko := true;
    else
      v_statut := 'possible';
    end if;

    v_details := v_details || jsonb_build_object(
      'medicament_id', v_l.medicament_id,
      'statut', v_statut,
      'quantite_demandee', v_l.quantite,
      'quantite_possible', greatest(0, least(v_l.quantite, v_dispo, v_reste)),
      'reste_autorise', v_reste);
  end loop;

  if v_ord_ko then
    return jsonb_build_object('code', 'panier_invalide', 'lignes', v_details);
  elsif v_stock_ko then
    return jsonb_build_object('code', 'stock_indisponible', 'lignes', v_details);
  elsif v_limite_ko then
    return jsonb_build_object('code', 'limite_depassee', 'lignes', v_details);
  end if;

  -- RG56 / RG57 : dates calculées une seule fois, en minutes ouvrées
  v_debut := public.debut_decompte(p_pharmacie_id, now(), v_param.fenetre_avant_fermeture_min);
  if v_debut is null then
    return jsonb_build_object('code', 'pharmacie_inactive');
  end if;
  v_rappel := public.ajouter_minutes_ouvrees(p_pharmacie_id, v_debut, v_param.delai_rappel_min);
  v_expire := public.ajouter_minutes_ouvrees(p_pharmacie_id, v_debut, v_param.delai_reponse_max_min);

  insert into public.reservation (client_id, pharmacie_id, cle_idempotence,
                                  debut_decompte_le, rappel_prevu_le, expire_le)
  values (v_client, p_pharmacie_id, p_cle_idempotence, v_debut, v_rappel, v_expire)
  returning id into v_res;

  -- prix figé au moment de la réservation ; le stock réservé se calcule par la vue
  insert into public.reservation_ligne
    (reservation_id, stock_id, medicament_id, quantite, prix_unitaire, ordonnance_info_vue)
  select v_res, s.id, l.medicament_id, l.quantite, s.prix, coalesce(l.ordonnance_info_vue, false)
    from jsonb_to_recordset(p_lignes) as l(medicament_id uuid, quantite int, ordonnance_info_vue boolean)
    join public.stock_pharmacie s
      on s.pharmacie_id = p_pharmacie_id and s.medicament_id = l.medicament_id;

  -- le pharmacien est notifié (le push part par la notification)
  perform public.notifier(ph.id, 'reservation_nouvelle', 'reservation', v_res)
     from public.pharmacien ph where ph.pharmacie_id = p_pharmacie_id;

  return jsonb_build_object('code', 'ok', 'reservation_id', v_res,
                            'debut_decompte_le', v_debut, 'expire_le', v_expire);
end $$;

-- ========== ANNULATION PAR LE CLIENT (avant le retrait) ==========
create or replace function public.annuler_reservation_client(p_reservation_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_r record;
begin
  select id, client_id, pharmacie_id, statut into v_r
    from public.reservation where id = p_reservation_id for update;
  if not found or v_r.client_id is distinct from auth.uid() then
    raise exception 'reservation_introuvable';
  end if;
  if v_r.statut not in ('en_attente', 'confirmee') then
    return jsonb_build_object('code', 'non_annulable');
  end if;

  update public.reservation set statut = 'annulee', motif = 'annulee_client' where id = v_r.id;
  update public.reservation_ligne set statut = 'annulee'                  -- RG76
   where reservation_id = v_r.id and statut in ('en_attente', 'confirmee');

  perform public.notifier(ph.id, 'reservation_annulee_client', 'reservation', v_r.id)
     from public.pharmacien ph where ph.pharmacie_id = v_r.pharmacie_id;
  return jsonb_build_object('code', 'ok');
end $$;

-- Droits : fonctions internes fermées, fonctions métier ouvertes aux connectés
revoke all on function public.notifier, public.plages_ouverture,
  public.ajouter_minutes_ouvrees, public.debut_decompte,
  public.creer_reservation, public.annuler_reservation_client
  from public, anon, authenticated;
grant execute on function public.creer_reservation, public.annuler_reservation_client to authenticated;