-- ========== CRÉATION D'UNE DEMANDE DE SOIN (client) ==========
-- p_items : [{"type_soin_id": "...", "quantite": 1, "instructions": "...", "description_libre": "..."}]
-- Durée = somme des durées standard des soins. Adresse : enregistrée (p_adresse_id) ou saisie.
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
    if p_date_souhaitee is null or p_date_souhaitee <= now() then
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

  v_expire := case when v_date is null then now() + interval '2 hours'
                   else least(now() + interval '24 hours', v_date) end;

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

-- ========== INTERNE : confirmation d'une demande (création des visites) ==========
create or replace function public.confirmer_demande_soin(p_demande uuid, p_infirmier uuid, p_debut timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_d record; v_i int; v_deb timestamptz; v_fin timestamptz; v_tour uuid; v_pas interval;
begin
  select id, client_id, duree_estimee_min, recurrence, nb_occurrences into v_d
    from public.demande_soin where id = p_demande;
  v_pas := case v_d.recurrence when 'quotidienne' then interval '1 day'
                               when 'hebdomadaire' then interval '7 days' else interval '0' end;
  begin
    for v_i in 1..v_d.nb_occurrences loop
      v_deb := p_debut + (v_i - 1) * v_pas;
      v_fin := v_deb + make_interval(mins => v_d.duree_estimee_min);
      if exists (select 1 from public.indisponibilite
                  where professionnel_id = p_infirmier and tstzrange(debut, fin) && tstzrange(v_deb, v_fin)) then
        raise exception 'infirmier_indisponible';
      end if;
      insert into public.tournee (infirmier_id, date)
      values (p_infirmier, (v_deb at time zone 'Africa/Tunis')::date)
      on conflict (infirmier_id, date) do nothing;
      select id into v_tour from public.tournee
       where infirmier_id = p_infirmier and date = (v_deb at time zone 'Africa/Tunis')::date;
      insert into public.visite (demande_id, infirmier_id, client_id, tournee_id, occurrence,
                                 debut_prevu, debut_initial, fin_prevue)
      values (v_d.id, p_infirmier, v_d.client_id, v_tour, v_i, v_deb, v_deb, v_fin);
    end loop;
  exception
    when exclusion_violation then
      return jsonb_build_object('code', 'creneau_occupe');
    when raise_exception then
      if sqlerrm = 'infirmier_indisponible' then
        return jsonb_build_object('code', 'infirmier_indisponible');
      end if;
      raise;
  end;

  update public.demande_soin set statut = 'acceptee', infirmier_id = p_infirmier where id = v_d.id;
  update public.demande_soin_destinataire set reponse = 'accepte'
   where demande_id = v_d.id and infirmier_id = p_infirmier;
  update public.demande_soin_destinataire set reponse = 'clos'
   where demande_id = v_d.id and infirmier_id <> p_infirmier and reponse in ('en_attente', 'contre_propose');
  perform public.notifier(v_d.client_id, 'soin_acceptee', 'demande_soin', v_d.id,
                          jsonb_build_object('infirmier_id', p_infirmier, 'debut', p_debut));
  return jsonb_build_object('code', 'ok', 'nb_visites', v_d.nb_occurrences);
end $$;

-- ========== RÉPONSE DE L'INFIRMIER : accepter, refuser, contre-proposer ==========
-- « des_que_possible » : p_date_proposee = heure d'arrivée annoncée (obligatoire pour accepter)
create or replace function public.repondre_demande_soin(
  p_demande_id uuid, p_reponse text, p_date_proposee timestamptz default null, p_motif text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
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
      if p_date_proposee < now() - interval '1 minute' or p_date_proposee > now() + interval '48 hours' then
        return jsonb_build_object('code', 'date_invalide');
      end if;
      v_debut := greatest(p_date_proposee, now());
    end if;
    return public.confirmer_demande_soin(v_d.id, v_uid, v_debut);

  elsif p_reponse = 'contre_proposer' then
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
end $$;

-- ========== RÉPONSE DU CLIENT À UNE CONTRE-PROPOSITION ==========
create or replace function public.repondre_contre_proposition_soin(
  p_demande_id uuid, p_infirmier_id uuid, p_accepter boolean
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_d record; v_dest record; v_res jsonb;
begin
  select * into v_d from public.demande_soin
   where id = p_demande_id and client_id = auth.uid() for update;
  if not found then raise exception 'demande_introuvable'; end if;
  select * into v_dest from public.demande_soin_destinataire
   where demande_id = p_demande_id and infirmier_id = p_infirmier_id for update;
  if not found or v_dest.reponse <> 'contre_propose' then
    return jsonb_build_object('code', 'non_repondable');
  end if;
  if v_d.statut <> 'en_attente' then return jsonb_build_object('code', 'non_repondable'); end if;
  if now() > v_d.expire_le then return jsonb_build_object('code', 'reponse_tardive'); end if;

  if p_accepter then
    if v_dest.date_proposee <= now() then return jsonb_build_object('code', 'date_passee'); end if;
    v_res := public.confirmer_demande_soin(v_d.id, p_infirmier_id, v_dest.date_proposee);
    if v_res->>'code' = 'ok' then
      perform public.notifier(p_infirmier_id, 'soin_contre_proposition_reponse', 'demande_soin', v_d.id,
                              jsonb_build_object('acceptee', true));
    end if;
    return v_res;
  end if;

  update public.demande_soin_destinataire
     set reponse = 'refuse', motif_refus = 'contre_proposition_refusee' where id = v_dest.id;
  perform public.notifier(p_infirmier_id, 'soin_contre_proposition_reponse', 'demande_soin', v_d.id,
                          jsonb_build_object('acceptee', false));
  if not exists (select 1 from public.demande_soin_destinataire
                  where demande_id = v_d.id and reponse in ('en_attente', 'contre_propose')) then
    update public.demande_soin set statut = 'refusee' where id = v_d.id;
  end if;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== ANNULATION PAR LE CLIENT ==========
create or replace function public.annuler_demande_soin(p_demande_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_d record;
begin
  select id, statut, infirmier_id into v_d from public.demande_soin
   where id = p_demande_id and client_id = auth.uid() for update;
  if not found then raise exception 'demande_introuvable'; end if;

  if v_d.statut = 'en_attente' then
    perform public.notifier(x.infirmier_id, 'soin_annulee', 'demande_soin', v_d.id)
       from public.demande_soin_destinataire x
      where x.demande_id = v_d.id and x.reponse in ('en_attente', 'contre_propose');
    update public.demande_soin_destinataire set reponse = 'clos'
     where demande_id = v_d.id and reponse in ('en_attente', 'contre_propose');
  elsif v_d.statut = 'acceptee'
        and not exists (select 1 from public.visite
                         where demande_id = v_d.id and statut in ('en_route', 'en_cours', 'realisee')) then
    update public.visite set statut = 'annulee' where demande_id = v_d.id and statut = 'planifiee';
    perform public.notifier(v_d.infirmier_id, 'soin_annulee', 'demande_soin', v_d.id);
  else
    return jsonb_build_object('code', 'non_annulable');
  end if;
  update public.demande_soin set statut = 'annulee' where id = v_d.id;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== DÉSISTEMENT DE L'INFIRMIER (avant tout début de visite) ==========
create or replace function public.se_desister(p_demande_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_d record;
begin
  select id, client_id, statut into v_d from public.demande_soin
   where id = p_demande_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'demande_introuvable'; end if;
  if v_d.statut <> 'acceptee'
     or exists (select 1 from public.visite
                 where demande_id = v_d.id and statut in ('en_route', 'en_cours', 'realisee')) then
    return jsonb_build_object('code', 'non_desistable');
  end if;
  update public.visite set statut = 'annulee' where demande_id = v_d.id and statut = 'planifiee';
  update public.demande_soin set statut = 'desistement_infirmier' where id = v_d.id;
  perform public.notifier(v_d.client_id, 'soin_desistement', 'demande_soin', v_d.id);
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== VISITES : trajet, début, clôture, report ==========
create or replace function public.demarrer_trajet(p_visite_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_v record;
begin
  select id, client_id, demande_id, statut, debut_prevu into v_v
    from public.visite where id = p_visite_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'visite_introuvable'; end if;
  if v_v.statut <> 'planifiee' then return jsonb_build_object('code', 'non_modifiable'); end if;
  if v_v.debut_prevu > now() + interval '2 hours' then return jsonb_build_object('code', 'trop_tot'); end if;
  update public.visite set statut = 'en_route' where id = v_v.id;
  perform public.notifier(v_v.client_id, 'soin_visite_en_route', 'visite', v_v.id,
                          jsonb_build_object('demande_id', v_v.demande_id));
  return jsonb_build_object('code', 'ok');
end $$;

create or replace function public.demarrer_visite(p_visite_id uuid, p_ordonnance_verifiee boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_v record; v_ord boolean;
begin
  select id, demande_id, statut, debut_prevu into v_v
    from public.visite where id = p_visite_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'visite_introuvable'; end if;
  if v_v.statut not in ('planifiee', 'en_route') then return jsonb_build_object('code', 'non_modifiable'); end if;
  if v_v.debut_prevu > now() + interval '2 hours' then return jsonb_build_object('code', 'trop_tot'); end if;
  select coalesce(bool_or(t.sur_ordonnance), false) into v_ord
    from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
   where i.demande_id = v_v.demande_id;
  if v_ord and not coalesce(p_ordonnance_verifiee, false) then
    raise exception 'ordonnance_non_verifiee';
  end if;
  update public.visite
     set statut = 'en_cours', debut_reel = now(),
         ordonnance_verifiee = ordonnance_verifiee or coalesce(p_ordonnance_verifiee, false)
   where id = v_v.id;
  return jsonb_build_object('code', 'ok');
end $$;

create or replace function public.cloturer_visite(p_visite_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_v record;
begin
  select id, demande_id, statut into v_v
    from public.visite where id = p_visite_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'visite_introuvable'; end if;
  if v_v.statut <> 'en_cours' then return jsonb_build_object('code', 'non_modifiable'); end if;
  update public.visite set statut = 'realisee', fin_reelle = now() where id = v_v.id;
  if not exists (select 1 from public.visite
                  where demande_id = v_v.demande_id and statut in ('planifiee', 'en_route', 'en_cours')) then
    update public.demande_soin set statut = 'terminee' where id = v_v.demande_id and statut = 'acceptee';
  end if;
  return jsonb_build_object('code', 'ok');
end $$;

-- Report : deux fois au plus, durée conservée
create or replace function public.reporter_visite(p_visite_id uuid, p_nouveau_debut timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_v record; v_fin timestamptz; v_tour uuid; v_date date;
begin
  select id, client_id, demande_id, statut, debut_prevu, fin_prevue, nb_reports into v_v
    from public.visite where id = p_visite_id and infirmier_id = auth.uid() for update;
  if not found then raise exception 'visite_introuvable'; end if;
  if v_v.statut <> 'planifiee' then return jsonb_build_object('code', 'non_modifiable'); end if;
  if v_v.nb_reports >= 2 then return jsonb_build_object('code', 'limite_reports_atteinte'); end if;
  if p_nouveau_debut is null or p_nouveau_debut <= now() then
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
end $$;

-- ========== LECTURES ==========
-- Détail d'une demande. Un infirmier qui n'est pas retenu ne voit NI l'adresse exacte NI le patient.
create or replace function public.lire_demande_soin(p_demande_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_d record; v_dest record;
  v_client boolean; v_complet boolean; v_items jsonb; v_visites jsonb;
begin
  select * into v_d from public.demande_soin where id = p_demande_id;
  if not found then raise exception 'demande_introuvable'; end if;
  v_client := (v_uid = v_d.client_id);
  if not v_client then
    select * into v_dest from public.demande_soin_destinataire
     where demande_id = v_d.id and infirmier_id = v_uid;
    if not found then raise exception 'demande_introuvable'; end if;
  end if;
  v_complet := v_client or (v_d.infirmier_id = v_uid and v_d.statut in ('acceptee', 'terminee'));

  select coalesce(jsonb_agg(jsonb_build_object(
           'type_soin_id', t.id, 'nom', t.nom, 'quantite', i.quantite,
           'description_libre', i.description_libre,
           'instructions', case when v_complet then i.instructions end) order by t.nom), '[]'::jsonb)
    into v_items
    from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
   where i.demande_id = v_d.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', v.id, 'occurrence', v.occurrence, 'statut', v.statut, 'debut_prevu', v.debut_prevu,
           'fin_prevue', v.fin_prevue, 'debut_reel', v.debut_reel, 'fin_reelle', v.fin_reelle,
           'nb_reports', v.nb_reports) order by v.occurrence), '[]'::jsonb)
    into v_visites
    from public.visite v
   where v.demande_id = v_d.id and (v_client or v.infirmier_id = v_uid);

  return jsonb_build_object(
    'id', v_d.id, 'statut', v_d.statut, 'mode', v_d.mode, 'mode_horaire', v_d.mode_horaire,
    'date_souhaitee', v_d.date_souhaitee, 'duree_estimee_min', v_d.duree_estimee_min,
    'recurrence', v_d.recurrence, 'nb_occurrences', v_d.nb_occurrences, 'expire_le', v_d.expire_le,
    'soins', v_items, 'visites', v_visites,
    'adresse', case when v_complet then jsonb_build_object(
         'texte', v_d.adresse_texte, 'latitude', v_d.latitude, 'longitude', v_d.longitude,
         'instructions_acces', v_d.instructions_acces) end,
    'notes', case when v_complet then v_d.notes end,
    'fiche', case when v_complet then
         (select jsonb_build_object('instructions', f.instructions, 'materiel', f.materiel,
                                    'precautions', f.precautions, 'ordonnance_info_vue', f.ordonnance_info_vue)
            from public.fiche_soin f where f.demande_id = v_d.id) end,
    'patient', case when v_complet and not v_client then
         (select jsonb_build_object('id', p.id, 'nom', p.nom, 'prenom', p.prenom)
            from public.profiles p where p.id = v_d.client_id) end,
    'ma_reponse', case when not v_client then jsonb_build_object(
         'reponse', v_dest.reponse, 'date_proposee', v_dest.date_proposee,
         'distance_km', v_dest.distance_km, 'hors_zone', v_dest.hors_zone) end,
    'destinataires', case when v_client then
         (select coalesce(jsonb_agg(jsonb_build_object(
                  'infirmier_id', x.infirmier_id, 'nom', p.nom, 'prenom', p.prenom,
                  'reponse', x.reponse, 'date_proposee', x.date_proposee,
                  'distance_km', x.distance_km, 'hors_zone', x.hors_zone) order by x.distance_km), '[]'::jsonb)
            from public.demande_soin_destinataire x join public.profiles p on p.id = x.infirmier_id
           where x.demande_id = v_d.id) end
  );
end $$;

-- Mes demandes (client)
create or replace function public.lire_mes_demandes_soin() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.cree_le desc), '[]'::jsonb)
  from (
    select d.id, d.statut, d.mode, d.mode_horaire, d.date_souhaitee, d.duree_estimee_min,
           d.recurrence, d.nb_occurrences, d.expire_le, d.cree_le,
           (select jsonb_build_object('id', p.id, 'nom', p.nom, 'prenom', p.prenom)
              from public.profiles p where p.id = d.infirmier_id) as infirmier,
           (select coalesce(jsonb_agg(t.nom order by t.nom), '[]'::jsonb)
              from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
             where i.demande_id = d.id) as soins,
           (select count(*) from public.demande_soin_destinataire z
             where z.demande_id = d.id and z.reponse = 'contre_propose') as nb_contre_propositions
      from public.demande_soin d
     where d.client_id = auth.uid()
     order by d.cree_le desc limit 100
  ) x
$$;

-- Demandes reçues (infirmier) : aucune donnée personnelle ni adresse exacte
create or replace function public.lire_demandes_recues() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.cree_le desc), '[]'::jsonb)
  from (
    select d.id, d.statut, d.mode_horaire, d.date_souhaitee, d.duree_estimee_min,
           d.recurrence, d.nb_occurrences, d.expire_le, d.cree_le,
           z.reponse as ma_reponse, z.date_proposee, z.distance_km, z.hors_zone,
           (d.infirmier_id = auth.uid()) as retenu,
           (select coalesce(jsonb_agg(t.nom order by t.nom), '[]'::jsonb)
              from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
             where i.demande_id = d.id) as soins
      from public.demande_soin_destinataire z
      join public.demande_soin d on d.id = z.demande_id
     where z.infirmier_id = auth.uid() and d.cree_le > now() - interval '60 days'
     order by d.cree_le desc limit 100
  ) x
$$;

-- Mes visites (infirmier : agenda complet ; client : suivi)
create or replace function public.lire_mes_visites() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_role public.role_profil := public.mon_role();
begin
  if v_role = 'infirmier' then
    return coalesce((select jsonb_agg(to_jsonb(x) order by x.debut_prevu desc) from (
      select v.id, v.demande_id, v.occurrence, v.statut, v.debut_prevu, v.fin_prevue,
             v.debut_reel, v.fin_reelle, v.nb_reports, v.ordre,
             jsonb_build_object('id', p.id, 'nom', p.nom, 'prenom', p.prenom) as patient,
             d.adresse_texte, d.latitude, d.longitude, d.instructions_acces,
             (select coalesce(jsonb_agg(t.nom order by t.nom), '[]'::jsonb)
                from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
               where i.demande_id = d.id) as soins
        from public.visite v
        join public.demande_soin d on d.id = v.demande_id
        join public.profiles p on p.id = v.client_id
       where v.infirmier_id = v_uid
       order by v.debut_prevu desc limit 200) x), '[]'::jsonb);
  elsif v_role = 'client' then
    return coalesce((select jsonb_agg(to_jsonb(x) order by x.debut_prevu desc) from (
      select v.id, v.demande_id, v.occurrence, v.statut, v.debut_prevu, v.fin_prevue,
             v.debut_reel, v.fin_reelle, v.nb_reports,
             jsonb_build_object('id', p.id, 'nom', p.nom, 'prenom', p.prenom,
                                'telephone', p.telephone) as infirmier
        from public.visite v join public.profiles p on p.id = v.infirmier_id
       where v.client_id = v_uid
       order by v.debut_prevu desc limit 200) x), '[]'::jsonb);
  else
    raise exception 'role_invalide';
  end if;
end $$;

-- Droits
revoke all on function public.creer_demande_soin, public.confirmer_demande_soin,
  public.repondre_demande_soin, public.repondre_contre_proposition_soin,
  public.annuler_demande_soin, public.se_desister, public.demarrer_trajet,
  public.demarrer_visite, public.cloturer_visite, public.reporter_visite,
  public.lire_demande_soin, public.lire_mes_demandes_soin, public.lire_demandes_recues,
  public.lire_mes_visites from public, anon, authenticated;
grant execute on function public.creer_demande_soin, public.repondre_demande_soin,
  public.repondre_contre_proposition_soin, public.annuler_demande_soin, public.se_desister,
  public.demarrer_trajet, public.demarrer_visite, public.cloturer_visite, public.reporter_visite,
  public.lire_demande_soin, public.lire_mes_demandes_soin, public.lire_demandes_recues,
  public.lire_mes_visites to authenticated;