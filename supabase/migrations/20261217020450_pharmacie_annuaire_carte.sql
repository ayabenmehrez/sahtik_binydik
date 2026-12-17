-- Distance à vol d'oiseau (km), sans PostGIS
create or replace function public.distance_km(
  lat1 double precision, lon1 double precision, lat2 double precision, lon2 double precision
) returns double precision language sql immutable parallel safe as $$
  select 2 * 6371 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)))
$$;

-- Réservable = active + au moins un horaire ou une garde + pharmacien à identité vérifiée (RG74)
create or replace function public.pharmacie_est_reservable(p_pharmacie uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.pharmacie p
     where p.id = p_pharmacie
       and p.active
       and (exists (select 1 from public.horaire_pharmacie h where h.pharmacie_id = p.id and not h.ferme)
            or exists (select 1 from public.garde_pharmacie g where g.pharmacie_id = p.id))
       and exists (select 1 from public.pharmacien ph
                     join public.profiles pr on pr.id = ph.id
                    where ph.pharmacie_id = p.id and pr.identite_verifiee)
  )
$$;

-- Création de la pharmacie par le pharmacien (un seul pharmacien par pharmacie au MVP)
create or replace function public.creer_pharmacie(
  p_nom text, p_adresse text, p_latitude double precision, p_longitude double precision, p_telephone text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_ph record;
  v_id uuid;
begin
  if v_uid is null then raise exception 'non_authentifie'; end if;

  select ph.pharmacie_id, pr.identite_verifiee into v_ph
    from public.pharmacien ph join public.profiles pr on pr.id = ph.id
   where ph.id = v_uid for update of ph;
  if not found or not v_ph.identite_verifiee then raise exception 'non_pharmacien'; end if;
  if v_ph.pharmacie_id is not null then raise exception 'pharmacie_deja_rattachee'; end if;

  if coalesce(trim(p_nom), '') = '' or coalesce(trim(p_adresse), '') = ''
     or coalesce(trim(p_telephone), '') = ''
     or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'donnees_invalides';
  end if;

  -- doublon : même nom à moins de 50 m
  if exists (select 1 from public.pharmacie
              where lower(trim(nom)) = lower(trim(p_nom))
                and public.distance_km(latitude, longitude, p_latitude, p_longitude) < 0.05) then
    raise exception 'pharmacie_en_double';
  end if;

  insert into public.pharmacie (nom, adresse, latitude, longitude, telephone)
  values (trim(p_nom), trim(p_adresse), p_latitude, p_longitude, trim(p_telephone))
  returning id into v_id;

  insert into public.parametre_pharmacie (pharmacie_id) values (v_id);   -- valeurs par défaut
  update public.pharmacien set pharmacie_id = v_id where id = v_uid;
  return v_id;
end $$;

-- Modification du nom ou de la position (le reste se modifie en direct sous RLS)
create or replace function public.modifier_pharmacie(
  p_nom text, p_latitude double precision, p_longitude double precision
) returns void language plpgsql security definer set search_path = '' as $$
declare v_pharmacie uuid := public.ma_pharmacie_id();
begin
  if v_pharmacie is null then raise exception 'non_pharmacien'; end if;
  if coalesce(trim(p_nom), '') = ''
     or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'donnees_invalides';
  end if;
  if exists (select 1 from public.pharmacie
              where id <> v_pharmacie
                and lower(trim(nom)) = lower(trim(p_nom))
                and public.distance_km(latitude, longitude, p_latitude, p_longitude) < 0.05) then
    raise exception 'pharmacie_en_double';
  end if;
  update public.pharmacie
     set nom = trim(p_nom), latitude = p_latitude, longitude = p_longitude
   where id = v_pharmacie;
end $$;

-- Liste publique des pharmacies : colonnes autorisées seulement, pharmacies réservables seulement
create or replace view public.pharmacies_publiques as
select id, nom, adresse, latitude, longitude, telephone,
       conventionnee_cnam, accepte_tpe, acces_pmr
  from public.pharmacie
 where public.pharmacie_est_reservable(id);

-- Annuaire des médecins : identité vérifiée ; jamais cin_hash ni e-mail
create or replace view public.annuaire_medecins as
select m.id, p.nom, p.prenom, p.telephone, p.whatsapp, p.avatar_url,
       s.nom as specialite, m.adresse, m.latitude, m.longitude, m.presentation,
       m.duree_consultation_min, m.conventionne_cnam, m.accepte_tpe, m.acces_pmr,
       m.accepte_sans_rendez_vous
  from public.medecin m
  join public.profiles p on p.id = m.id
  left join public.specialite s on s.id = m.specialite_id
 where p.identite_verifiee and p.supprime_le is null;

-- Annuaire des infirmiers : fonction (distance et mention « hors de votre zone »)
create or replace function public.annuaire_infirmiers(
  p_latitude double precision default null, p_longitude double precision default null
) returns table (
  id uuid, nom text, prenom text, telephone text, whatsapp text, avatar_url text,
  presentation text, conventionne_cnam boolean, accepte_tpe boolean,
  zone_rayon_km int, distance_km double precision, hors_zone boolean
) language sql stable security definer set search_path = '' as $$
  select i.id, p.nom, p.prenom, p.telephone, p.whatsapp, p.avatar_url,
         i.presentation, i.conventionne_cnam, i.accepte_tpe, i.zone_rayon_km,
         round(x.d::numeric, 1)::double precision,
         (x.d > i.zone_rayon_km)
    from public.infirmier i
    join public.profiles p on p.id = i.id
    cross join lateral (
      select case when p_latitude is null or p_longitude is null
                    or i.zone_latitude is null or i.zone_longitude is null then null
                  else public.distance_km(i.zone_latitude, i.zone_longitude, p_latitude, p_longitude)
             end as d
    ) x
   where p.identite_verifiee and p.supprime_le is null
$$;

-- Carte visiteur : type et position seulement ; 20 km et 200 marqueurs au plus ;
-- centre de zone des infirmiers arrondi (~1 km)
create or replace function public.carte_publique(
  p_latitude double precision, p_longitude double precision, p_rayon_km double precision default 10
) returns table (type text, latitude double precision, longitude double precision)
language sql stable security definer set search_path = '' as $$
  with params as (
    select least(greatest(coalesce(p_rayon_km, 10), 0.1), 20) as r
  )
  select * from (
    select 'pharmacie'::text as type, ph.latitude as latitude, ph.longitude as longitude
      from public.pharmacie ph, params
     where public.pharmacie_est_reservable(ph.id)
       and public.distance_km(ph.latitude, ph.longitude, p_latitude, p_longitude) <= params.r
    union all
    select 'medecin', m.latitude, m.longitude
      from public.medecin m join public.profiles p on p.id = m.id, params
     where p.identite_verifiee and p.supprime_le is null
       and m.latitude is not null and m.longitude is not null
       and public.distance_km(m.latitude, m.longitude, p_latitude, p_longitude) <= params.r
    union all
    select 'infirmier',
           round(i.zone_latitude::numeric, 2)::double precision,
           round(i.zone_longitude::numeric, 2)::double precision
      from public.infirmier i join public.profiles p on p.id = i.id, params
     where p.identite_verifiee and p.supprime_le is null
       and i.zone_latitude is not null and i.zone_longitude is not null
       and public.distance_km(i.zone_latitude, i.zone_longitude, p_latitude, p_longitude) <= params.r
  ) t
  limit 200
$$;

-- Droits d'exécution
revoke all on function public.creer_pharmacie, public.modifier_pharmacie,
  public.pharmacie_est_reservable, public.annuaire_infirmiers, public.carte_publique
  from public, anon, authenticated;
grant execute on function public.creer_pharmacie, public.modifier_pharmacie,
  public.pharmacie_est_reservable, public.annuaire_infirmiers to authenticated;
grant execute on function public.carte_publique to anon, authenticated;   -- visiteur : seule porte ouverte

revoke all on public.pharmacies_publiques, public.annuaire_medecins from anon, authenticated;
grant select on public.pharmacies_publiques, public.annuaire_medecins to authenticated;