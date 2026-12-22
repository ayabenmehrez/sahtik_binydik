-- Délais du cahier §7.1 et §8.8. Fonctions reprises telles quelles, sauf les délais :
--   créneau ou soin daté : au moins 2 h après la demande ;
--   expiration : au plus tôt entre 24 h et 1 h avant le créneau ; soin « dès que possible » : 60 minutes.

create or replace function public.creneaux_disponibles(p_medecin_id uuid, p_date date)
returns table (debut timestamptz, fin timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.d, c.d + make_interval(mins => m.duree_consultation_min)
    from public.medecin m
    join public.profiles p on p.id = m.id and p.identite_verifiee and p.supprime_le is null
    join public.horaire_travail h
      on h.professionnel_id = m.id and h.mode = 'sur_rendez_vous'
     and h.jour = extract(isodow from p_date)::int
    cross join lateral generate_series(
        ((p_date + h.heure_debut) at time zone 'Africa/Tunis'),
        (((p_date + h.heure_fin) at time zone 'Africa/Tunis')
           - make_interval(mins => m.duree_consultation_min)),
        make_interval(mins => m.duree_consultation_min)) as c(d)
   where m.id = p_medecin_id
     and auth.uid() is not null
     and p_date between (now() at time zone 'Africa/Tunis')::date
                    and (now() at time zone 'Africa/Tunis')::date + 60
     and c.d >= now() + interval '2 hours'
     and not exists (select 1 from public.indisponibilite i
                      where i.professionnel_id = m.id
                        and tstzrange(i.debut, i.fin)
                            && tstzrange(c.d, c.d + make_interval(mins => m.duree_consultation_min)))
     and not exists (select 1 from public.rendez_vous r
                      where r.medecin_id = m.id and r.statut = 'confirme'
                        and tstzrange(r.debut, r.fin)
                            && tstzrange(c.d, c.d + make_interval(mins => m.duree_consultation_min)))
   order by c.d
$$;

create or replace function public.creer_rendez_vous(p_medecin_id uuid, p_debut timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_client uuid := auth.uid();
  v_duree int; v_fin timestamptz; v_expire timestamptz; v_id uuid;
begin
  if v_client is null or public.mon_role() is distinct from 'client' then
    raise exception 'non_client';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_client::text, 1));

  select m.duree_consultation_min into v_duree
    from public.medecin m join public.profiles p on p.id = m.id
   where m.id = p_medecin_id and p.identite_verifiee and p.supprime_le is null;
  if not found then return jsonb_build_object('code', 'medecin_introuvable'); end if;

  -- le créneau doit faire partie de ceux réellement proposés
  if p_debut is null or not exists (
       select 1 from public.creneaux_disponibles(p_medecin_id, (p_debut at time zone 'Africa/Tunis')::date) c
        where c.debut = p_debut) then
    return jsonb_build_object('code', 'creneau_indisponible');
  end if;
  v_fin := p_debut + make_interval(mins => v_duree);

  -- une seule demande en attente de réponse par médecin
  if exists (select 1 from public.rendez_vous
              where client_id = v_client and medecin_id = p_medecin_id
                and statut in ('en_attente', 'contre_propose')) then
    return jsonb_build_object('code', 'demande_deja_en_cours');
  end if;
  -- le patient ne peut pas être déjà pris ailleurs au même moment
  if exists (select 1 from public.rendez_vous
              where client_id = v_client and statut = 'confirme'
                and tstzrange(debut, fin) && tstzrange(p_debut, v_fin)) then
    return jsonb_build_object('code', 'client_deja_occupe');
  end if;

  v_expire := least(now() + interval '24 hours', p_debut - interval '1 hour');        -- délai de réponse du médecin
  insert into public.rendez_vous (client_id, medecin_id, debut, fin, expire_le)
  values (v_client, p_medecin_id, p_debut, v_fin, v_expire)
  returning id into v_id;

  perform public.notifier(p_medecin_id, 'rdv_demande', 'rendez_vous', v_id,
                          jsonb_build_object('debut', p_debut));
  return jsonb_build_object('code', 'ok', 'rendez_vous_id', v_id, 'expire_le', v_expire);
end $$;

create or replace function public.proposer_creneau(p_rdv_id uuid, p_debut timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_r record; v_duree int; v_expire timestamptz; v_prop uuid;
begin
  if public.mon_role() is distinct from 'medecin' then raise exception 'non_medecin'; end if;
  select r.id, r.client_id, r.statut, r.expire_le, m.duree_consultation_min as duree into v_r
    from public.rendez_vous r join public.medecin m on m.id = r.medecin_id
   where r.id = p_rdv_id and r.medecin_id = auth.uid() for update of r;
  if not found then raise exception 'rendez_vous_introuvable'; end if;
  if v_r.statut <> 'en_attente' then return jsonb_build_object('code', 'non_repondable'); end if;
  if v_r.expire_le is not null and now() > v_r.expire_le then
    return jsonb_build_object('code', 'reponse_tardive');
  end if;
  if p_debut is null or not exists (
       select 1 from public.creneaux_disponibles(auth.uid(), (p_debut at time zone 'Africa/Tunis')::date) c
        where c.debut = p_debut) then
    return jsonb_build_object('code', 'creneau_indisponible');
  end if;

  v_expire := least(now() + interval '24 hours', p_debut - interval '1 hour');        -- délai de réponse du patient
  insert into public.proposition_creneau (rendez_vous_id, debut, fin, expire_le)
  values (v_r.id, p_debut, p_debut + make_interval(mins => v_r.duree), v_expire)
  returning id into v_prop;
  update public.rendez_vous set statut = 'contre_propose', expire_le = v_expire where id = v_r.id;

  perform public.notifier(v_r.client_id, 'rdv_contre_proposition', 'rendez_vous', v_r.id,
                          jsonb_build_object('debut', p_debut, 'proposition_id', v_prop));
  return jsonb_build_object('code', 'ok', 'proposition_id', v_prop, 'expire_le', v_expire);
end $$;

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
  v_date timestamptz; v_nb_occ int; v_expire timestamptz; v_id uuid; v_nb_dest int;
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
    select count(*) into v_nb_dest
      from (select public.distance_km(i.zone_latitude, i.zone_longitude, v_lat, v_lon) as d,
                   i.zone_rayon_km as r
              from public.infirmier i join public.profiles p on p.id = i.id
             where p.identite_verifiee and p.supprime_le is null
               and i.zone_latitude is not null and i.zone_longitude is not null
               and i.zone_rayon_km is not null) x
     where x.d <= x.r;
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
      from (select i.id, i.zone_rayon_km as r,
                   public.distance_km(i.zone_latitude, i.zone_longitude, v_lat, v_lon) as d
              from public.infirmier i join public.profiles p on p.id = i.id
             where p.identite_verifiee and p.supprime_le is null
               and i.zone_latitude is not null and i.zone_longitude is not null
               and i.zone_rayon_km is not null) x
     where x.d <= x.r order by x.d limit 20;          -- les 20 plus proches
  end if;

  perform public.notifier(d.infirmier_id, 'soin_demande_recue', 'demande_soin', v_id,
                          jsonb_build_object('mode', p_mode))
     from public.demande_soin_destinataire d where d.demande_id = v_id;

  return jsonb_build_object('code', 'ok', 'demande_id', v_id, 'expire_le', v_expire,
                            'duree_estimee_min', v_duree);
end $$;
