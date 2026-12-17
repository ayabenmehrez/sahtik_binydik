-- ========== CRÉNEAUX DISPONIBLES D'UN MÉDECIN POUR UN JOUR ==========
-- Plages « sur_rendez_vous » découpées selon la durée de consultation ;
-- on retire le passé, les indisponibilités et les rendez-vous déjà confirmés.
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
     and c.d > now()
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

-- Interne : quand un créneau est confirmé, les autres demandes en attente qui le chevauchent sont refusées
create or replace function public.refuser_demandes_en_conflit(
  p_medecin uuid, p_debut timestamptz, p_fin timestamptz, p_sauf uuid
) returns void language plpgsql security definer set search_path = '' as $$
declare v_r record;
begin
  for v_r in
    select id, client_id from public.rendez_vous
     where medecin_id = p_medecin and id <> p_sauf and statut = 'en_attente'
       and tstzrange(debut, fin) && tstzrange(p_debut, p_fin)
       for update
  loop
    update public.rendez_vous set statut = 'refuse', motif = 'creneau_pris' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'rdv_refuse', 'rendez_vous', v_r.id,
                            jsonb_build_object('motif', 'creneau_pris'));
  end loop;
end $$;

-- ========== DEMANDE DE RENDEZ-VOUS (client) ==========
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

  v_expire := least(now() + interval '24 hours', p_debut);        -- délai de réponse du médecin
  insert into public.rendez_vous (client_id, medecin_id, debut, fin, expire_le)
  values (v_client, p_medecin_id, p_debut, v_fin, v_expire)
  returning id into v_id;

  perform public.notifier(p_medecin_id, 'rdv_demande', 'rendez_vous', v_id,
                          jsonb_build_object('debut', p_debut));
  return jsonb_build_object('code', 'ok', 'rendez_vous_id', v_id, 'expire_le', v_expire);
end $$;

-- ========== RÉPONSE DU MÉDECIN : confirmer ou refuser ==========
create or replace function public.repondre_rendez_vous(p_rdv_id uuid, p_accepter boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_r record;
begin
  if public.mon_role() is distinct from 'medecin' then raise exception 'non_medecin'; end if;
  select id, client_id, medecin_id, debut, fin, statut, expire_le into v_r
    from public.rendez_vous where id = p_rdv_id and medecin_id = auth.uid() for update;
  if not found then raise exception 'rendez_vous_introuvable'; end if;
  if v_r.statut <> 'en_attente' then return jsonb_build_object('code', 'non_repondable'); end if;
  if v_r.expire_le is not null and now() > v_r.expire_le then
    return jsonb_build_object('code', 'reponse_tardive');
  end if;

  if p_accepter then
    begin
      update public.rendez_vous set statut = 'confirme', expire_le = null where id = v_r.id;
    exception when exclusion_violation then      -- un autre rendez-vous confirmé occupe déjà ce créneau
      update public.rendez_vous set statut = 'refuse', motif = 'creneau_pris' where id = v_r.id;
      perform public.notifier(v_r.client_id, 'rdv_refuse', 'rendez_vous', v_r.id,
                              jsonb_build_object('motif', 'creneau_pris'));
      return jsonb_build_object('code', 'creneau_pris');
    end;
    perform public.refuser_demandes_en_conflit(v_r.medecin_id, v_r.debut, v_r.fin, v_r.id);
    perform public.notifier(v_r.client_id, 'rdv_confirme', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
  else
    update public.rendez_vous set statut = 'refuse', motif = 'autre' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'rdv_refuse', 'rendez_vous', v_r.id,
                            jsonb_build_object('motif', 'autre'));
  end if;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== CONTRE-PROPOSITION DU MÉDECIN ==========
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

  v_expire := least(now() + interval '24 hours', p_debut);        -- délai de réponse du patient
  insert into public.proposition_creneau (rendez_vous_id, debut, fin, expire_le)
  values (v_r.id, p_debut, p_debut + make_interval(mins => v_r.duree), v_expire)
  returning id into v_prop;
  update public.rendez_vous set statut = 'contre_propose', expire_le = v_expire where id = v_r.id;

  perform public.notifier(v_r.client_id, 'rdv_contre_proposition', 'rendez_vous', v_r.id,
                          jsonb_build_object('debut', p_debut, 'proposition_id', v_prop));
  return jsonb_build_object('code', 'ok', 'proposition_id', v_prop, 'expire_le', v_expire);
end $$;

-- ========== RÉPONSE DU PATIENT À LA CONTRE-PROPOSITION ==========
create or replace function public.repondre_proposition_creneau(p_proposition_id uuid, p_accepter boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_p record;
begin
  select pr.id, pr.debut, pr.fin, pr.statut, pr.expire_le,
         r.id as rdv_id, r.client_id, r.medecin_id, r.statut as rdv_statut into v_p
    from public.proposition_creneau pr join public.rendez_vous r on r.id = pr.rendez_vous_id
   where pr.id = p_proposition_id and r.client_id = auth.uid()
     for update of pr, r;
  if not found then raise exception 'proposition_introuvable'; end if;
  if v_p.statut <> 'en_attente' or v_p.rdv_statut <> 'contre_propose' then
    return jsonb_build_object('code', 'non_repondable');
  end if;
  if now() > v_p.expire_le then return jsonb_build_object('code', 'reponse_tardive'); end if;

  if p_accepter then
    begin
      update public.rendez_vous
         set debut = v_p.debut, fin = v_p.fin, statut = 'confirme', expire_le = null
       where id = v_p.rdv_id;
    exception when exclusion_violation then
      update public.proposition_creneau set statut = 'refusee' where id = v_p.id;
      update public.rendez_vous set statut = 'refuse', motif = 'creneau_pris' where id = v_p.rdv_id;
      perform public.notifier(v_p.client_id, 'rdv_refuse', 'rendez_vous', v_p.rdv_id,
                              jsonb_build_object('motif', 'creneau_pris'));
      return jsonb_build_object('code', 'creneau_pris');
    end;
    update public.proposition_creneau set statut = 'acceptee' where id = v_p.id;
    perform public.refuser_demandes_en_conflit(v_p.medecin_id, v_p.debut, v_p.fin, v_p.rdv_id);
  else
    update public.proposition_creneau set statut = 'refusee' where id = v_p.id;
    update public.rendez_vous set statut = 'refuse', motif = 'autre' where id = v_p.rdv_id;
  end if;
  perform public.notifier(v_p.medecin_id, 'rdv_contre_proposition_reponse', 'rendez_vous', v_p.rdv_id,
                          jsonb_build_object('acceptee', p_accepter));
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== ANNULATION (patient ou médecin, avant l'heure du rendez-vous) ==========
create or replace function public.annuler_rendez_vous(p_rdv_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_r record; v_uid uuid := auth.uid();
begin
  select id, client_id, medecin_id, debut, statut into v_r
    from public.rendez_vous
   where id = p_rdv_id and (client_id = v_uid or medecin_id = v_uid) for update;
  if not found then raise exception 'rendez_vous_introuvable'; end if;
  if v_r.statut not in ('en_attente', 'contre_propose', 'confirme') or v_r.debut <= now() then
    return jsonb_build_object('code', 'non_annulable');
  end if;

  update public.proposition_creneau set statut = 'refusee'
   where rendez_vous_id = v_r.id and statut = 'en_attente';

  if v_uid = v_r.client_id then
    update public.rendez_vous set statut = 'annule_patient' where id = v_r.id;
    perform public.notifier(v_r.medecin_id, 'rdv_annule_patient', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
  else
    update public.rendez_vous set statut = 'annule_medecin' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'rdv_annule_medecin', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
  end if;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== CLÔTURE PAR LE MÉDECIN : terminé ou patient absent ==========
create or replace function public.marquer_rendez_vous(p_rdv_id uuid, p_statut public.statut_rendez_vous)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_r record;
begin
  if public.mon_role() is distinct from 'medecin' then raise exception 'non_medecin'; end if;
  if p_statut not in ('termine', 'absent') then raise exception 'statut_invalide'; end if;
  select id, debut, statut into v_r
    from public.rendez_vous where id = p_rdv_id and medecin_id = auth.uid() for update;
  if not found then raise exception 'rendez_vous_introuvable'; end if;
  if v_r.statut <> 'confirme' then return jsonb_build_object('code', 'non_modifiable'); end if;
  if v_r.debut > now() then return jsonb_build_object('code', 'pas_commence'); end if;
  update public.rendez_vous set statut = p_statut where id = v_r.id;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== COMPTE RENDU : finalisation et correction ==========
create or replace function public.finaliser_consultation(p_consultation_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_c record;
begin
  select id, statut, motif, diagnostic, traitement into v_c
    from public.consultation where id = p_consultation_id and medecin_id = auth.uid() for update;
  if not found then raise exception 'consultation_introuvable'; end if;
  if v_c.statut <> 'brouillon' then return jsonb_build_object('code', 'deja_finalisee'); end if;
  if coalesce(trim(v_c.motif), '') = '' and coalesce(trim(v_c.diagnostic), '') = ''
     and coalesce(trim(v_c.traitement), '') = '' then
    return jsonb_build_object('code', 'contenu_vide');
  end if;
  update public.consultation set statut = 'finalisee' where id = v_c.id;
  return jsonb_build_object('code', 'ok');
end $$;

-- Après finalisation : correction possible, l'ancienne version est conservée dans l'historique
create or replace function public.modifier_consultation(
  p_consultation_id uuid, p_motif text, p_symptomes text, p_diagnostic text,
  p_traitement text, p_recommandations text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_c record;
begin
  select * into v_c from public.consultation
   where id = p_consultation_id and medecin_id = auth.uid() for update;
  if not found then raise exception 'consultation_introuvable'; end if;
  if v_c.statut <> 'finalisee' then return jsonb_build_object('code', 'brouillon_modifiable_en_direct'); end if;
  update public.consultation
     set historique = historique || jsonb_build_array(jsonb_build_object(
           'modifie_le', now(), 'motif', v_c.motif, 'symptomes', v_c.symptomes,
           'diagnostic', v_c.diagnostic, 'traitement', v_c.traitement,
           'recommandations', v_c.recommandations)),
         motif = p_motif, symptomes = p_symptomes, diagnostic = p_diagnostic,
         traitement = p_traitement, recommandations = p_recommandations
   where id = v_c.id;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== ACCÈS AU DOSSIER : le patient accorde et révoque ==========
-- médecin -> dossier_complet ; infirmier -> instructions_soin ; jamais le pharmacien
create or replace function public.accorder_acces(
  p_professionnel_id uuid, p_niveau public.niveau_acces, p_duree_jours int default 30
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_client uuid := auth.uid(); v_role public.role_profil; v_id uuid; v_expire timestamptz;
begin
  if v_client is null or public.mon_role() is distinct from 'client' then raise exception 'non_client'; end if;
  if p_duree_jours is null or p_duree_jours not between 1 and 365 then
    return jsonb_build_object('code', 'duree_invalide');
  end if;
  select role into v_role from public.profiles
   where id = p_professionnel_id and identite_verifiee and supprime_le is null;
  if not found or v_role not in ('medecin', 'infirmier') then
    return jsonb_build_object('code', 'professionnel_introuvable');
  end if;
  if (v_role = 'medecin' and p_niveau <> 'dossier_complet')
     or (v_role = 'infirmier' and p_niveau <> 'instructions_soin') then
    return jsonb_build_object('code', 'niveau_invalide');
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_client::text, 2));
  v_expire := now() + make_interval(days => p_duree_jours);

  select id into v_id from public.autorisation_acces_dossier
   where client_id = v_client and professionnel_id = p_professionnel_id
     and revoque_le is null and (expire_le is null or expire_le > now())
   limit 1;
  if v_id is not null then                         -- accès déjà actif : on le renouvelle
    update public.autorisation_acces_dossier set niveau = p_niveau, expire_le = v_expire where id = v_id;
  else
    insert into public.autorisation_acces_dossier (client_id, professionnel_id, niveau, expire_le)
    values (v_client, p_professionnel_id, p_niveau, v_expire) returning id into v_id;
  end if;
  return jsonb_build_object('code', 'ok', 'autorisation_id', v_id, 'expire_le', v_expire);
end $$;

create or replace function public.revoquer_acces(p_autorisation_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  update public.autorisation_acces_dossier set revoque_le = now()
   where id = p_autorisation_id and client_id = auth.uid() and revoque_le is null;
  if not found then return jsonb_build_object('code', 'autorisation_introuvable'); end if;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== LECTURE DU DOSSIER PAR UN PROFESSIONNEL (journalisée) ==========
create or replace function public.lire_dossier_patient(p_client_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_niveau public.niveau_acces; v_res jsonb;
begin
  if v_uid is null then raise exception 'non_authentifie'; end if;
  if public.a_acces_dossier(p_client_id, 'dossier_complet') then v_niveau := 'dossier_complet';
  elsif public.a_acces_dossier(p_client_id, 'instructions_soin') then v_niveau := 'instructions_soin';
  else raise exception 'acces_refuse';
  end if;

  select jsonb_build_object(
    'niveau', v_niveau,
    'patient', jsonb_build_object('nom', p.nom, 'prenom', p.prenom,
                                  'date_naissance', c.date_naissance, 'sexe', c.sexe),
    'dossier', case when v_niveau = 'dossier_complet' then
        (select jsonb_build_object('groupe_sanguin', d.groupe_sanguin, 'taille_cm', d.taille_cm,
                                   'poids_kg', d.poids_kg, 'notes', d.notes)
           from public.dossier_medical d where d.client_id = p_client_id) end,
    'antecedents', coalesce((select jsonb_agg(jsonb_build_object(
          'id', a.id, 'type', a.type, 'libelle', a.libelle, 'date_debut', a.date_debut,
          'date_fin', a.date_fin, 'notes', a.notes) order by a.cree_le)
        from public.antecedent_medical a
       where a.client_id = p_client_id
         and (v_niveau = 'dossier_complet'
              or a.type in ('allergie', 'traitement_en_cours', 'maladie_chronique'))), '[]'::jsonb),
    'documents', case when v_niveau = 'dossier_complet' then
        coalesce((select jsonb_agg(jsonb_build_object(
            'id', dp.id, 'categorie', dp.categorie, 'type_mime', dp.type_mime,
            'taille_octets', dp.taille_octets, 'cree_le', dp.cree_le) order by dp.cree_le desc)
          from public.document_patient dp
         where dp.client_id = p_client_id and dp.consultation_id is null), '[]'::jsonb)
      else '[]'::jsonb end
  ) into v_res
  from public.client c join public.profiles p on p.id = c.id
 where c.id = p_client_id;

  insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
  values (null, p_client_id, v_uid, 'consultation');          -- trace immuable
  return v_res;
end $$;

-- Coordonnées d'un patient : médecin avec un rendez-vous confirmé ou passé,
-- infirmier avec une visite non annulée
create or replace function public.lire_contact_patient(p_client_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_ok boolean;
begin
  v_ok := exists (select 1 from public.rendez_vous
                   where medecin_id = v_uid and client_id = p_client_id
                     and statut in ('confirme', 'termine', 'absent'))
       or exists (select 1 from public.visite
                   where infirmier_id = v_uid and client_id = p_client_id and statut <> 'annulee');
  if not v_ok then raise exception 'acces_refuse'; end if;
  return (select jsonb_build_object('nom', p.nom, 'prenom', p.prenom,
                                    'telephone', p.telephone, 'whatsapp', p.whatsapp)
            from public.profiles p where p.id = p_client_id);
end $$;

-- ========== MES RENDEZ-VOUS (patient ou médecin) ==========
create or replace function public.lire_mes_rendez_vous() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_role public.role_profil := public.mon_role();
begin
  if v_role = 'client' then
    return coalesce((select jsonb_agg(to_jsonb(x) order by x.debut desc) from (
      select r.id, r.statut, r.motif, r.debut, r.fin, r.expire_le, r.cree_le,
             jsonb_build_object('id', m.id, 'nom', p.nom, 'prenom', p.prenom,
                                'telephone', p.telephone, 'specialite', s.nom,
                                'adresse', m.adresse, 'latitude', m.latitude,
                                'longitude', m.longitude) as medecin,
             (select jsonb_build_object('id', pr.id, 'debut', pr.debut, 'fin', pr.fin,
                                        'expire_le', pr.expire_le)
                from public.proposition_creneau pr
               where pr.rendez_vous_id = r.id and pr.statut = 'en_attente' limit 1) as proposition
        from public.rendez_vous r
        join public.medecin m on m.id = r.medecin_id
        join public.profiles p on p.id = m.id
        left join public.specialite s on s.id = m.specialite_id
       where r.client_id = v_uid
       order by r.debut desc limit 200) x), '[]'::jsonb);
  elsif v_role = 'medecin' then
    return coalesce((select jsonb_agg(to_jsonb(x) order by x.debut desc) from (
      select r.id, r.statut, r.motif, r.debut, r.fin, r.expire_le, r.cree_le,
             jsonb_build_object('id', c.id, 'nom', p.nom, 'prenom', p.prenom,
               'telephone', case when r.statut in ('confirme', 'termine', 'absent') then p.telephone end)
               as patient,
             (select co.id from public.consultation co where co.rendez_vous_id = r.id) as consultation_id
        from public.rendez_vous r
        join public.client c on c.id = r.client_id
        join public.profiles p on p.id = c.id
       where r.medecin_id = v_uid
       order by r.debut desc limit 200) x), '[]'::jsonb);
  else
    raise exception 'role_invalide';
  end if;
end $$;

-- Droits
revoke all on function public.creneaux_disponibles, public.refuser_demandes_en_conflit,
  public.creer_rendez_vous, public.repondre_rendez_vous, public.proposer_creneau,
  public.repondre_proposition_creneau, public.annuler_rendez_vous, public.marquer_rendez_vous,
  public.finaliser_consultation, public.modifier_consultation, public.accorder_acces,
  public.revoquer_acces, public.lire_dossier_patient, public.lire_contact_patient,
  public.lire_mes_rendez_vous from public, anon, authenticated;
grant execute on function public.creneaux_disponibles, public.creer_rendez_vous,
  public.repondre_rendez_vous, public.proposer_creneau, public.repondre_proposition_creneau,
  public.annuler_rendez_vous, public.marquer_rendez_vous, public.finaliser_consultation,
  public.modifier_consultation, public.accorder_acces, public.revoquer_acces,
  public.lire_dossier_patient, public.lire_contact_patient, public.lire_mes_rendez_vous
  to authenticated;