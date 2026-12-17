-- ========== NOTIFICATIONS (lecture directe sous RLS ; ces fonctions font les écritures) ==========
create or replace function public.marquer_notifications_lues(p_ids uuid[] default null)
returns int language plpgsql security definer set search_path = '' as $$
declare v_n int;
begin
  if auth.uid() is null then raise exception 'non_authentifie'; end if;
  update public.notification set lue = true
   where destinataire_id = auth.uid() and not lue and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- p_ids vide (null) : supprime toutes mes notifications
create or replace function public.supprimer_notifications(p_ids uuid[] default null)
returns int language plpgsql security definer set search_path = '' as $$
declare v_n int;
begin
  if auth.uid() is null then raise exception 'non_authentifie'; end if;
  delete from public.notification
   where destinataire_id = auth.uid() and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.compter_notifications_non_lues()
returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.notification where destinataire_id = auth.uid() and not lue
$$;

-- ========== APPAREILS POUR LES NOTIFICATIONS PUSH ==========
-- Un jeton appartient à un seul compte : s'il change de compte sur le même téléphone, il est réattribué.
create or replace function public.enregistrer_appareil(p_jeton text, p_plateforme public.plateforme_appareil)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'non_authentifie'; end if;
  if coalesce(trim(p_jeton), '') = '' or char_length(p_jeton) > 4096 or p_plateforme is null then
    return jsonb_build_object('code', 'jeton_invalide');
  end if;
  if not exists (select 1 from public.profiles where id = v_uid and supprime_le is null) then
    raise exception 'profil_introuvable';
  end if;
  insert into public.appareil_notification (profile_id, jeton, plateforme, actif, derniere_utilisation_le)
  values (v_uid, trim(p_jeton), p_plateforme, true, now())
  on conflict (jeton) do update
    set profile_id = excluded.profile_id, plateforme = excluded.plateforme,
        actif = true, derniere_utilisation_le = now();
  return jsonb_build_object('code', 'ok');
end $$;

-- À appeler à la déconnexion
create or replace function public.supprimer_appareil(p_jeton text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  delete from public.appareil_notification where jeton = trim(p_jeton) and profile_id = auth.uid();
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== « PRÉVENEZ-MOI » : alertes de retour en stock (client) ==========
-- Soit une pharmacie précise, soit une zone (position + rayon 1 à 20 km). Valable 30 jours.
create or replace function public.creer_alerte_retour_stock(
  p_medicament_id uuid, p_pharmacie_id uuid default null,
  p_latitude double precision default null, p_longitude double precision default null,
  p_rayon_km int default 5
) returns jsonb language plpgsql security definer set search_path = '' as $$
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
    v_lat := p_latitude; v_lon := p_longitude;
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
end $$;

create or replace function public.annuler_alerte_retour_stock(p_alerte_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  update public.alerte_retour_stock set statut = 'annulee'
   where id = p_alerte_id and client_id = auth.uid() and statut = 'active';
  if not found then return jsonb_build_object('code', 'alerte_introuvable'); end if;
  return jsonb_build_object('code', 'ok');
end $$;

create or replace function public.lire_mes_alertes_retour_stock() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.cree_le desc), '[]'::jsonb)
  from (
    select a.id, a.statut, a.rayon_km, a.expire_le, a.notifiee_le, a.cree_le,
           jsonb_build_object('id', m.id, 'nom', m.nom_commercial, 'dci', m.dci, 'dosage', m.dosage) as medicament,
           (select jsonb_build_object('id', ph.id, 'nom', ph.nom)
              from public.pharmacie ph where ph.id = a.pharmacie_id) as pharmacie
      from public.alerte_retour_stock a
      join public.medicament m on m.id = a.medicament_id
     where a.client_id = auth.uid()
     order by a.cree_le desc limit 100
  ) x
$$;

-- ========== USAGE DE L'ASSISTANT IA : 30 requêtes par jour et par client ==========
-- Appelée uniquement par l'Edge Function (rôle de service), avec l'identifiant tiré du JWT.
create or replace function public.incrementer_usage_ia(p_client_id uuid, p_limite int default 30)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_n int; v_lim int := least(coalesce(p_limite, 30), 30);
begin
  begin
    insert into public.usage_ia (client_id, jour, nb_requetes)
    values (p_client_id, (now() at time zone 'Africa/Tunis')::date, 1)
    on conflict (client_id, jour) do update set nb_requetes = public.usage_ia.nb_requetes + 1
      where public.usage_ia.nb_requetes < v_lim
    returning nb_requetes into v_n;
  exception when foreign_key_violation then
    return jsonb_build_object('code', 'non_client');
  end;
  if v_n is null then return jsonb_build_object('code', 'limite_atteinte', 'limite', v_lim); end if;
  return jsonb_build_object('code', 'ok', 'utilise', v_n, 'restant', v_lim - v_n);
end $$;

create or replace function public.lire_mon_usage_ia() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'utilise', coalesce((select nb_requetes from public.usage_ia
                          where client_id = auth.uid()
                            and jour = (now() at time zone 'Africa/Tunis')::date), 0),
    'limite', 30,
    'restant', 30 - coalesce((select nb_requetes from public.usage_ia
                               where client_id = auth.uid()
                                 and jour = (now() at time zone 'Africa/Tunis')::date), 0))
$$;

-- ========== SUPPRESSION DE COMPTE ==========
-- Rôle de service uniquement : l'Edge Function « supprimer-compte » vérifie le JWT, appelle cette
-- fonction, supprime les fichiers listés dans « chemins_storage », puis l'utilisateur d'authentification.
-- Le compte est ANONYMISÉ (pas effacé) : l'historique des réservations, rendez-vous, consultations et
-- visites des autres personnes reste cohérent.
create or replace function public.supprimer_compte(p_user_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_p record; v_nb int; v_chemins jsonb;
begin
  select id, role, supprime_le into v_p from public.profiles where id = p_user_id for update;
  if not found then return jsonb_build_object('code', 'compte_introuvable'); end if;
  if v_p.supprime_le is not null then
    return jsonb_build_object('code', 'ok', 'chemins_storage', '[]'::jsonb);   -- déjà fait
  end if;

  -- on ne supprime pas un compte qui a des engagements en cours
  select (select count(*) from public.reservation
           where client_id = p_user_id and statut in ('en_attente', 'confirmee'))
       + (select count(*) from public.rendez_vous
           where (client_id = p_user_id or medecin_id = p_user_id)
             and statut in ('en_attente', 'contre_propose', 'confirme') and fin > now())
       + (select count(*) from public.demande_soin
           where (client_id = p_user_id or infirmier_id = p_user_id)
             and statut in ('en_attente', 'acceptee'))
       + (select count(*) from public.reservation r
            join public.pharmacien ph on ph.pharmacie_id = r.pharmacie_id
           where ph.id = p_user_id and r.statut in ('en_attente', 'confirmee'))
    into v_nb;
  if v_nb > 0 then
    return jsonb_build_object('code', 'obligations_en_cours', 'nb', v_nb);
  end if;

  -- documents du dossier : la ligne et le fichier disparaissent, la suppression est tracée
  select coalesce(jsonb_agg(chemin_storage), '[]'::jsonb) into v_chemins
    from public.document_patient where client_id = p_user_id and consultation_id is null;
  insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
  select id, client_id, p_user_id, 'suppression'
    from public.document_patient where client_id = p_user_id and consultation_id is null;
  delete from public.document_patient where client_id = p_user_id and consultation_id is null;

  -- données personnelles du client
  delete from public.constante_vitale where client_id = p_user_id;
  delete from public.antecedent_medical where client_id = p_user_id;
  delete from public.adresse_client where client_id = p_user_id;
  delete from public.alerte_retour_stock where client_id = p_user_id;
  delete from public.usage_ia where client_id = p_user_id;
  update public.dossier_medical set groupe_sanguin = null, taille_cm = null, poids_kg = null, notes = null
   where client_id = p_user_id;
  update public.client set date_naissance = null, sexe = null,
         contact_urgence_nom = null, contact_urgence_telephone = null
   where id = p_user_id;
  update public.fiche_soin set instructions = null
   where demande_id in (select id from public.demande_soin where client_id = p_user_id);
  update public.demande_soin set adresse_id = null, adresse_texte = null, instructions_acces = null,
         latitude = null, longitude = null, notes = null
   where client_id = p_user_id;

  -- données personnelles du professionnel
  update public.autorisation_acces_dossier set revoque_le = now()
   where (client_id = p_user_id or professionnel_id = p_user_id) and revoque_le is null;
  update public.demande_soin_destinataire set reponse = 'clos'
   where infirmier_id = p_user_id and reponse in ('en_attente', 'contre_propose');
  delete from public.horaire_travail where professionnel_id = p_user_id;
  delete from public.indisponibilite where professionnel_id = p_user_id;
  delete from public.infirmier_type_soin where infirmier_id = p_user_id;
  delete from public.qualification_medecin where medecin_id = p_user_id;
  delete from public.diplome_professionnel where profile_id = p_user_id;
  update public.medecin set adresse = null, latitude = null, longitude = null, presentation = null
   where id = p_user_id;
  update public.infirmier set zone_latitude = null, zone_longitude = null, zone_rayon_km = null,
         depart_latitude = null, depart_longitude = null, presentation = null
   where id = p_user_id;

  -- appareils, notifications, puis anonymisation du profil (la CIN est libérée)
  delete from public.appareil_notification where profile_id = p_user_id;
  delete from public.notification where destinataire_id = p_user_id;
  update public.profiles
     set nom = null, prenom = null, email = null, telephone = null, whatsapp = null,
         avatar_url = null, nom_cin = null, prenom_cin = null, cin_hash = null,
         identite_verifiee = false, supprime_le = now()
   where id = p_user_id;

  return jsonb_build_object('code', 'ok', 'chemins_storage', v_chemins);
end $$;

-- Droits
revoke all on function public.marquer_notifications_lues, public.supprimer_notifications,
  public.compter_notifications_non_lues, public.enregistrer_appareil, public.supprimer_appareil,
  public.creer_alerte_retour_stock, public.annuler_alerte_retour_stock,
  public.lire_mes_alertes_retour_stock, public.incrementer_usage_ia, public.lire_mon_usage_ia,
  public.supprimer_compte from public, anon, authenticated;
grant execute on function public.marquer_notifications_lues, public.supprimer_notifications,
  public.compter_notifications_non_lues, public.enregistrer_appareil, public.supprimer_appareil,
  public.creer_alerte_retour_stock, public.annuler_alerte_retour_stock,
  public.lire_mes_alertes_retour_stock, public.lire_mon_usage_ia to authenticated;
grant execute on function public.incrementer_usage_ia, public.supprimer_compte to service_role;