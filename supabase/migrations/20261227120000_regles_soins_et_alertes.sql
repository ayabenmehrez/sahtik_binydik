-- Règles du cahier Client v11 encore absentes du serveur (§6, §8.2, §8.4, §8.6, §8.8).
-- Aucune table ni donnée modifiée : seulement le corps de fonctions existantes.

-- 1. Report d'une visite : au moins 2 heures à l'avance, au plus 7 jours après la date initiale (§8.6)
CREATE OR REPLACE FUNCTION public.reporter_visite(p_visite_id uuid, p_nouveau_debut timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_v record; v_fin timestamptz; v_tour uuid; v_date date;
begin
  select id, client_id, demande_id, statut, debut_prevu, debut_initial, fin_prevue, nb_reports into v_v
    from public.visite where id = p_visite_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'visite_introuvable'; end if;
  if v_v.statut <> 'planifiee' then return jsonb_build_object('code', 'non_modifiable'); end if;
  if v_v.nb_reports >= 2 then return jsonb_build_object('code', 'limite_reports_atteinte'); end if;
  if p_nouveau_debut is null or p_nouveau_debut < now() + interval '2 hours'
     or p_nouveau_debut > v_v.debut_initial + interval '7 days' then
    return jsonb_build_object('code', 'date_invalide');
  end if;

  v_fin := p_nouveau_debut + (v_v.fin_prevue - v_v.debut_prevu);
  if exists (select 1 from public.indisponibilite
              where professionnel_id = auth.uid() and tstzrange(debut, fin) && tstzrange(p_nouveau_debut, v_fin)) then
    return jsonb_build_object('code', 'infirmier_indisponible');
  end if;

  v_date := (p_nouveau_debut at time zone 'Africa/Tunis')::date;
  insert into public.tournee (infirmier_id, date) values (auth.uid(), v_date)
  on conflict (infirmier_id, date) do nothing;
  select id into v_tour from public.tournee where infirmier_id = auth.uid() and date = v_date;

  begin
    update public.visite
       set ancien_debut_prevu = debut_prevu, debut_prevu = p_nouveau_debut, fin_prevue = v_fin,
           nb_reports = nb_reports + 1, tournee_id = v_tour
     where id = v_v.id;
  exception when exclusion_violation then
    return jsonb_build_object('code', 'creneau_occupe');
  end;
  perform public.notifier(v_v.client_id, 'soin_visite_reportee', 'visite', v_v.id,
            jsonb_build_object('ancien_debut', v_v.debut_prevu, 'nouveau_debut', p_nouveau_debut),
            v_v.nb_reports + 1);
  return jsonb_build_object('code', 'ok', 'nb_reports', v_v.nb_reports + 1);
end $function$;

-- 2. Visite jamais démarrée : annulée 24 h après sa fin prévue (§8.6)
CREATE OR REPLACE FUNCTION public.traiter_rdv_et_soins_echus()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_r record; v_v record;
begin
  -- 1. Rendez-vous sans réponse (médecin ou patient) : expiré, créneau libéré
  for v_r in
    select id, client_id, medecin_id from public.rendez_vous
     where statut in ('en_attente', 'contre_propose') and expire_le <= now()
       for update skip locked
  loop
    update public.proposition_creneau set statut = 'expiree'
     where rendez_vous_id = v_r.id and statut = 'en_attente';
    update public.rendez_vous set statut = 'expire', motif = 'sans_reponse' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'rdv_expire', 'rendez_vous', v_r.id);
    perform public.notifier(v_r.medecin_id, 'rdv_expire', 'rendez_vous', v_r.id);
  end loop;

  -- 2. Rappel de rendez-vous : une seule fois, dans les 24 h qui précèdent,
  --    pour les rendez-vous pris au moins 24 h à l'avance
  for v_r in
    select r.id, r.client_id, r.medecin_id, r.debut from public.rendez_vous r
     where r.statut = 'confirme' and r.debut > now() and r.debut <= now() + interval '24 hours'
       and r.cree_le <= r.debut - interval '24 hours'
       and not exists (select 1 from public.notification n
                        where n.type = 'rdv_rappel' and n.reference_id = r.id)
       for update of r skip locked
  loop
    perform public.notifier(v_r.client_id, 'rdv_rappel', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
    perform public.notifier(v_r.medecin_id, 'rdv_rappel', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
  end loop;

  -- 3. Demandes de soin sans réponse : expirées, destinataires clos
  for v_r in
    select id, client_id from public.demande_soin
     where statut = 'en_attente' and expire_le <= now()
       for update skip locked
  loop
    update public.demande_soin_destinataire set reponse = 'clos'
     where demande_id = v_r.id and reponse in ('en_attente', 'contre_propose');
    update public.demande_soin set statut = 'expiree' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'soin_expiree', 'demande_soin', v_r.id);
  end loop;

  -- 4. Visites jamais démarrées, 24 h après l'heure de fin prévue : annulées
  for v_v in
    select v.id, v.client_id, v.infirmier_id, v.demande_id from public.visite v
     where v.statut in ('planifiee', 'en_route')
       and v.fin_prevue + interval '24 hours' <= now()
       for update of v skip locked
  loop
    update public.visite set statut = 'annulee' where id = v_v.id;
    perform public.notifier(v_v.client_id, 'soin_annulee', 'visite', v_v.id,
                            jsonb_build_object('motif', 'visite_non_effectuee'));
    perform public.notifier(v_v.infirmier_id, 'soin_annulee', 'visite', v_v.id,
                            jsonb_build_object('motif', 'visite_non_effectuee'));
    -- plus aucune visite à venir : la demande est terminée si au moins une a eu lieu, sinon annulée
    if not exists (select 1 from public.visite
                    where demande_id = v_v.demande_id
                      and statut in ('planifiee', 'en_route', 'en_cours')) then
      update public.demande_soin
         set statut = case when exists (select 1 from public.visite
                                         where demande_id = v_v.demande_id and statut = 'realisee')
                           then 'terminee'::public.statut_demande_soin
                           else 'annulee'::public.statut_demande_soin end
       where id = v_v.demande_id and statut = 'acceptee';
    end if;
  end loop;
end $function$;

-- 3. Réponse d'un infirmier : pas de contre-proposition en diffusion (§8.4), et « dès que possible »
--    commence au plus tard 24 h après l'envoi (§8.2)
CREATE OR REPLACE FUNCTION public.repondre_demande_soin(p_demande_id uuid, p_reponse text, p_date_proposee timestamp with time zone DEFAULT NULL::timestamp with time zone, p_motif text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_d record; v_dest record; v_debut timestamptz; v_res jsonb;
begin
  if public.mon_role() is distinct from 'infirmier' then raise exception 'non_infirmier'; end if;
  if p_reponse not in ('accepter', 'refuser', 'contre_proposer') then raise exception 'reponse_invalide'; end if;

  select * into v_d from public.demande_soin where id = p_demande_id for update;
  if not found then raise exception 'demande_introuvable'; end if;
  select * into v_dest from public.demande_soin_destinataire
   where demande_id = p_demande_id and infirmier_id = v_uid for update;
  if not found then raise exception 'demande_introuvable'; end if;

  if v_d.statut <> 'en_attente' then return jsonb_build_object('code', 'deja_prise'); end if;
  if v_dest.reponse <> 'en_attente' then return jsonb_build_object('code', 'deja_repondu'); end if;
  if now() > v_d.expire_le then return jsonb_build_object('code', 'reponse_tardive'); end if;

  if p_reponse = 'accepter' then
    if v_d.mode_horaire = 'date_precise' then
      v_debut := v_d.date_souhaitee;
      if v_debut <= now() then return jsonb_build_object('code', 'reponse_tardive'); end if;
    else
      if p_date_proposee is null then return jsonb_build_object('code', 'date_requise'); end if;
      if p_date_proposee < now() - interval '1 minute' or p_date_proposee > v_d.cree_le + interval '24 hours' then
        return jsonb_build_object('code', 'date_invalide');
      end if;
      v_debut := greatest(p_date_proposee, now());
    end if;
    return public.confirmer_demande_soin(v_d.id, v_uid, v_debut);

  elsif p_reponse = 'contre_proposer' then
    -- en diffusion, un infirmier peut seulement accepter ou refuser (§8.4 A)
    if v_d.mode <> 'direct' then return jsonb_build_object('code', 'contre_proposition_impossible'); end if;
    if p_date_proposee is null or p_date_proposee <= now() then
      return jsonb_build_object('code', 'date_invalide');
    end if;
    update public.demande_soin_destinataire
       set reponse = 'contre_propose', date_proposee = p_date_proposee where id = v_dest.id;
    -- le client dispose de 24 h (jamais au-delà de la date proposée) pour répondre
    update public.demande_soin
       set expire_le = greatest(expire_le, least(now() + interval '24 hours', p_date_proposee))
     where id = v_d.id;
    perform public.notifier(v_d.client_id, 'soin_contre_proposition', 'demande_soin', v_d.id,
              jsonb_build_object('infirmier_id', v_uid, 'date_proposee', p_date_proposee),
              hashtext(v_uid::text));
    return jsonb_build_object('code', 'ok');

  else                                            -- refuser
    update public.demande_soin_destinataire
       set reponse = 'refuse', motif_refus = left(nullif(trim(p_motif), ''), 200) where id = v_dest.id;
    if not exists (select 1 from public.demande_soin_destinataire
                    where demande_id = v_d.id and reponse in ('en_attente', 'contre_propose')) then
      update public.demande_soin set statut = 'refusee' where id = v_d.id;
      perform public.notifier(v_d.client_id, 'soin_refusee', 'demande_soin', v_d.id);
    end if;
    return jsonb_build_object('code', 'ok');
  end if;
end $function$;

-- 4. Envoi direct : seulement un infirmier qui pratique les soins demandés (§8.4 B)
CREATE OR REPLACE FUNCTION public.creer_demande_soin(p_items jsonb, p_mode mode_demande_soin, p_infirmier_id uuid DEFAULT NULL::uuid, p_adresse_id uuid DEFAULT NULL::uuid, p_adresse_texte text DEFAULT NULL::text, p_latitude double precision DEFAULT NULL::double precision, p_longitude double precision DEFAULT NULL::double precision, p_instructions_acces text DEFAULT NULL::text, p_mode_horaire mode_horaire_demande DEFAULT 'des_que_possible'::mode_horaire_demande, p_date_souhaitee timestamp with time zone DEFAULT NULL::timestamp with time zone, p_recurrence recurrence_demande DEFAULT 'aucune'::recurrence_demande, p_nb_occurrences integer DEFAULT 1, p_notes text DEFAULT NULL::text, p_ordonnance_info_vue boolean DEFAULT false, p_demande_origine_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_client uuid := auth.uid();
  v_n int; v_nd int; v_bad int; v_trouves int; v_duree int; v_ord boolean;
  v_adr record; v_texte text; v_lat double precision; v_lon double precision; v_instr text;
  v_date timestamptz; v_nb_occ int; v_expire timestamptz; v_id uuid; v_nb_dest int; v_types uuid[];
begin
  if v_client is null or public.mon_role() is distinct from 'client' then raise exception 'non_client'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_client::text, 3));

  -- soins demandés : 1 à 10 lignes, types distincts et existants
  begin
    select count(*), count(distinct i.type_soin_id),
           count(*) filter (where i.type_soin_id is null or coalesce(i.quantite, 1) < 1),
           count(t.id),
           coalesce(sum(t.duree_standard_min * coalesce(i.quantite, 1)), 0)::int,
           coalesce(bool_or(t.sur_ordonnance), false)
      into v_n, v_nd, v_bad, v_trouves, v_duree, v_ord
      from jsonb_to_recordset(p_items)
             as i(type_soin_id uuid, quantite int, instructions text, description_libre text)
      left join public.type_soin t on t.id = i.type_soin_id;
  exception when others then
    return jsonb_build_object('code', 'soins_invalides');
  end;
  if v_n not between 1 and 10 or v_n <> v_nd or v_bad > 0 or v_trouves <> v_n then
    return jsonb_build_object('code', 'soins_invalides');
  end if;
  if v_ord and not coalesce(p_ordonnance_info_vue, false) then
    return jsonb_build_object('code', 'ordonnance_info_requise');
  end if;

  -- horaire et récurrence
  if p_mode_horaire = 'date_precise' then
    if p_date_souhaitee is null or p_date_souhaitee < now() + interval '2 hours' then
      return jsonb_build_object('code', 'date_invalide');
    end if;
    v_date := p_date_souhaitee;
  else
    v_date := null;
  end if;
  if p_recurrence = 'aucune' then v_nb_occ := 1;
  else
    if p_mode_horaire <> 'date_precise' or p_nb_occurrences not between 2 and 30 then
      return jsonb_build_object('code', 'recurrence_invalide');
    end if;
    v_nb_occ := p_nb_occurrences;
  end if;

  -- adresse
  if p_adresse_id is not null then
    select adresse, latitude, longitude, instructions_acces into v_adr
      from public.adresse_client where id = p_adresse_id and client_id = v_client;
    if not found then return jsonb_build_object('code', 'adresse_introuvable'); end if;
    v_texte := v_adr.adresse; v_lat := v_adr.latitude; v_lon := v_adr.longitude;
    v_instr := coalesce(nullif(trim(p_instructions_acces), ''), v_adr.instructions_acces);
  else
    if coalesce(trim(p_adresse_texte), '') = '' or p_latitude not between -90 and 90
       or p_longitude not between -180 and 180 or p_latitude is null or p_longitude is null then
      return jsonb_build_object('code', 'adresse_invalide');
    end if;
    v_texte := trim(p_adresse_texte); v_lat := p_latitude; v_lon := p_longitude;
    v_instr := nullif(trim(p_instructions_acces), '');
  end if;

  -- relance d'une ancienne demande
  if p_demande_origine_id is not null and not exists (
       select 1 from public.demande_soin
        where id = p_demande_origine_id and client_id = v_client
          and statut in ('desistement_infirmier', 'refusee', 'expiree')) then
    return jsonb_build_object('code', 'demande_origine_invalide');
  end if;

  -- destinataires
  if p_mode = 'direct' then
    if p_infirmier_id is null then return jsonb_build_object('code', 'infirmier_requis'); end if;
    if not exists (select 1 from public.infirmier i join public.profiles p on p.id = i.id
                    where i.id = p_infirmier_id and p.identite_verifiee and p.supprime_le is null) then
      return jsonb_build_object('code', 'infirmier_introuvable');
    end if;
    -- il doit pratiquer tous les soins demandés, sauf « Autre » ; sans liste, il les accepte tous
    if exists (select 1 from public.infirmier_type_soin s where s.infirmier_id = p_infirmier_id)
       and exists (select 1 from jsonb_to_recordset(p_items) as i(type_soin_id uuid)
                     join public.type_soin t on t.id = i.type_soin_id and not t.est_autre
                    where not exists (select 1 from public.infirmier_type_soin s
                                       where s.infirmier_id = p_infirmier_id and s.type_soin_id = t.id)) then
      return jsonb_build_object('code', 'soin_non_propose');
    end if;
  else
    v_types := array(select i.type_soin_id from jsonb_to_recordset(p_items) as i(type_soin_id uuid));
    select count(*) into v_nb_dest
      from public.infirmiers_a_prevenir(v_lat, v_lon, v_date, v_duree, v_types);
    if v_nb_dest = 0 then return jsonb_build_object('code', 'aucun_infirmier'); end if;
  end if;

  v_expire := case when v_date is null then now() + interval '60 minutes'
                   else least(now() + interval '24 hours', v_date - interval '1 hour') end;

  begin
    insert into public.demande_soin
      (client_id, adresse_id, adresse_texte, instructions_acces, latitude, longitude, mode,
       mode_horaire, date_souhaitee, duree_estimee_min, recurrence, nb_occurrences, notes,
       demande_origine_id, expire_le)
    values (v_client, p_adresse_id, v_texte, v_instr, v_lat, v_lon, p_mode, p_mode_horaire,
            v_date, v_duree, p_recurrence, v_nb_occ, nullif(trim(p_notes), ''),
            p_demande_origine_id, v_expire)
    returning id into v_id;
  exception when unique_violation then          -- une seule demande en attente par client
    return jsonb_build_object('code', 'demande_deja_en_attente');
  end;

  insert into public.demande_soin_item (demande_id, type_soin_id, quantite, instructions, description_libre)
  select v_id, i.type_soin_id, coalesce(i.quantite, 1), nullif(trim(i.instructions), ''),
         nullif(trim(i.description_libre), '')
    from jsonb_to_recordset(p_items)
           as i(type_soin_id uuid, quantite int, instructions text, description_libre text);

  insert into public.fiche_soin (demande_id, instructions, ordonnance_info_vue)
  values (v_id, nullif(trim(p_notes), ''), coalesce(p_ordonnance_info_vue, false));

  if p_mode = 'direct' then
    insert into public.demande_soin_destinataire (demande_id, infirmier_id, distance_km, hors_zone)
    select v_id, i.id,
           round(public.distance_km(i.zone_latitude, i.zone_longitude, v_lat, v_lon)::numeric, 1),
           coalesce(public.distance_km(i.zone_latitude, i.zone_longitude, v_lat, v_lon) > i.zone_rayon_km, false)
      from public.infirmier i where i.id = p_infirmier_id;
  else
    insert into public.demande_soin_destinataire (demande_id, infirmier_id, distance_km, hors_zone)
    select v_id, x.id, round(x.d::numeric, 1), false
      from public.infirmiers_a_prevenir(v_lat, v_lon, v_date, v_duree, v_types) x
     order by x.d limit 20;          -- les 20 plus proches
  end if;

  perform public.notifier(d.infirmier_id, 'soin_demande_recue', 'demande_soin', v_id,
                          jsonb_build_object('mode', p_mode))
     from public.demande_soin_destinataire d where d.demande_id = v_id;

  return jsonb_build_object('code', 'ok', 'demande_id', v_id, 'expire_le', v_expire,
                            'duree_estimee_min', v_duree);
end $function$;

-- 5. Alerte de zone : centre arrondi à environ 500 m (§6)
CREATE OR REPLACE FUNCTION public.creer_alerte_retour_stock(p_medicament_id uuid, p_pharmacie_id uuid DEFAULT NULL::uuid, p_latitude double precision DEFAULT NULL::double precision, p_longitude double precision DEFAULT NULL::double precision, p_rayon_km integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_client uuid := auth.uid();
  v_lat double precision; v_lon double precision; v_rayon int := 5;
  v_dispo boolean; v_id uuid;
begin
  if v_client is null or public.mon_role() is distinct from 'client' then raise exception 'non_client'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_client::text, 4));

  if not exists (select 1 from public.medicament where id = p_medicament_id) then
    return jsonb_build_object('code', 'medicament_introuvable');
  end if;

  if p_pharmacie_id is not null then
    select latitude, longitude into v_lat, v_lon
      from public.pharmacie where id = p_pharmacie_id and public.pharmacie_est_reservable(id);
    if not found then return jsonb_build_object('code', 'pharmacie_introuvable'); end if;
    v_dispo := exists (select 1 from public.stock_pharmacie s
                         join public.v_stock_pharmacie v on v.stock_id = s.id
                        where s.pharmacie_id = p_pharmacie_id and s.medicament_id = p_medicament_id
                          and v.disponible > 0);
  else
    if p_latitude is null or p_longitude is null
       or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
      return jsonb_build_object('code', 'position_invalide');
    end if;
    v_rayon := coalesce(p_rayon_km, 5);
    if v_rayon not between 1 and 20 then return jsonb_build_object('code', 'rayon_invalide'); end if;
    -- centre arrondi à environ 500 m : la position exacte du client n'est pas gardée (§6)
    v_lat := round(p_latitude * 200) / 200; v_lon := round(p_longitude * 200) / 200;
    v_dispo := exists (select 1 from public.pharmacie ph
                         join public.stock_pharmacie s
                           on s.pharmacie_id = ph.id and s.medicament_id = p_medicament_id
                         join public.v_stock_pharmacie v on v.stock_id = s.id
                        where v.disponible > 0 and public.pharmacie_est_reservable(ph.id)
                          and public.distance_km(ph.latitude, ph.longitude, v_lat, v_lon) <= v_rayon);
  end if;

  if v_dispo then return jsonb_build_object('code', 'deja_disponible'); end if;
  if (select count(*) from public.alerte_retour_stock
       where client_id = v_client and statut = 'active') >= 10 then
    return jsonb_build_object('code', 'limite_alertes_atteinte');
  end if;

  begin
    insert into public.alerte_retour_stock
      (client_id, medicament_id, pharmacie_id, latitude, longitude, rayon_km, expire_le)
    values (v_client, p_medicament_id, p_pharmacie_id, v_lat, v_lon, v_rayon, now() + interval '30 days')
    returning id into v_id;
  exception when unique_violation then
    return jsonb_build_object('code', 'alerte_deja_active');
  end;
  return jsonb_build_object('code', 'ok', 'alerte_id', v_id);
end $function$;

-- 6. Demandes reçues : le mode (diffusion ou direct) et une position arrondie à environ 1 km (§8.8)
CREATE OR REPLACE FUNCTION public.lire_demandes_recues()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.cree_le desc), '[]'::jsonb)
  from (
    select d.id, d.statut, d.mode, d.mode_horaire, d.date_souhaitee, d.duree_estimee_min,
           d.recurrence, d.nb_occurrences, d.expire_le, d.cree_le,
           z.reponse as ma_reponse, z.date_proposee, z.distance_km, z.hors_zone,
           (d.infirmier_id = auth.uid()) as retenu,
           round(d.latitude::numeric, 2) as zone_latitude, round(d.longitude::numeric, 2) as zone_longitude,
           (select coalesce(jsonb_agg(t.nom order by t.nom), '[]'::jsonb)
              from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
             where i.demande_id = d.id) as soins
      from public.demande_soin_destinataire z
      join public.demande_soin d on d.id = z.demande_id
     where z.infirmier_id = auth.uid() and d.cree_le > now() - interval '60 days'
     order by d.cree_le desc limit 100
  ) x
$function$;

-- 7. Une visite terminée en avance ne bloque plus le créneau de l'infirmier : comme pour la diffusion,
--    seules les visites à faire ou en cours l'occupent
alter table public.visite drop constraint visite_infirmier_id_tstzrange_excl;
alter table public.visite add constraint visite_infirmier_id_tstzrange_excl
  exclude using gist (infirmier_id with =, tstzrange(debut_prevu, fin_prevue) with &&)
  where (statut in ('planifiee', 'en_route', 'en_cours'));
