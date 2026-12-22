-- Mode Broadcast (cahier §8.4 A) : prévenir seulement les infirmiers qui peuvent faire la visite.
-- Zone couverte, soins proposés, dans les horaires, sans indisponibilité ni autre visite.
-- « Dès que possible » : libre maintenant ou dans les 2 heures.
-- Un infirmier qui n'a saisi ni horaires ni soins reste prévenu : on ne sait pas s'il est disponible.

create or replace function public.infirmiers_a_prevenir(
  p_latitude double precision, p_longitude double precision,
  p_date timestamptz, p_duree_min int, p_types uuid[]
) returns table (id uuid, d double precision)
language sql stable security definer set search_path = '' as $$
  select x.id, x.d
    from (select i.id, i.zone_rayon_km as r,
                 public.distance_km(i.zone_latitude, i.zone_longitude, p_latitude, p_longitude) as d
            from public.infirmier i join public.profiles p on p.id = i.id
           where p.identite_verifiee and p.supprime_le is null
             and i.zone_latitude is not null and i.zone_longitude is not null
             and i.zone_rayon_km is not null) x
   where x.d <= x.r
     -- tous les soins demandés, sauf « Autre » que personne ne déclare
     and (not exists (select 1 from public.infirmier_type_soin s where s.infirmier_id = x.id)
          or not exists (select 1 from public.type_soin t
                          where t.id = any (p_types) and not t.est_autre
                            and not exists (select 1 from public.infirmier_type_soin s
                                             where s.infirmier_id = x.id and s.type_soin_id = t.id)))
     -- un début possible : la date demandée, ou un quart d'heure des 2 prochaines heures
     and exists (
       select 1
         from generate_series(coalesce(p_date, now()), coalesce(p_date, now() + interval '2 hours'),
                              interval '15 minutes') as c(deb)
        where (not exists (select 1 from public.horaire_travail h where h.professionnel_id = x.id)
               or exists (select 1 from public.horaire_travail h
                           where h.professionnel_id = x.id
                             and h.jour = extract(isodow from (c.deb at time zone 'Africa/Tunis'))::int
                             and (c.deb at time zone 'Africa/Tunis')::time >= h.heure_debut
                             and (c.deb at time zone 'Africa/Tunis')::time < h.heure_fin))
          and not exists (select 1 from public.indisponibilite i
                           where i.professionnel_id = x.id
                             and tstzrange(i.debut, i.fin)
                                 && tstzrange(c.deb, c.deb + make_interval(mins => p_duree_min)))
          and not exists (select 1 from public.visite v
                           where v.infirmier_id = x.id and v.statut in ('planifiee', 'en_route', 'en_cours')
                             and tstzrange(v.debut_prevu, v.fin_prevue)
                                 && tstzrange(c.deb, c.deb + make_interval(mins => p_duree_min))))
$$;
-- Fonction interne : jamais appelée par l'application
revoke all on function public.infirmiers_a_prevenir from public, anon, authenticated;

-- Reprise telle quelle, sauf le choix des destinataires en mode diffusion.
create or replace function public.creer_demande_soin(
  p_items jsonb,
  p_mode public.mode_demande_soin,
  p_infirmier_id uuid default null,
  p_adresse_id uuid default null,
  p_adresse_texte text default null,
  p_latitude double precision default null,
  p_longitude double precision default null,
  p_instructions_acces text default null,
  p_mode_horaire public.mode_horaire_demande default 'des_que_possible',
  p_date_souhaitee timestamptz default null,
  p_recurrence public.recurrence_demande default 'aucune',
  p_nb_occurrences int default 1,
  p_notes text default null,
  p_ordonnance_info_vue boolean default false,
  p_demande_origine_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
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
end $$;
