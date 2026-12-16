-- ========== PHARMACIE ==========
create table public.pharmacie (
  id uuid primary key default gen_random_uuid(),
  nom text not null,
  adresse text not null,
  latitude double precision not null,
  longitude double precision not null,
  telephone text not null,
  active boolean not null default true,          -- interrupteur de suspension (équipe)
  est_demo boolean not null default false,
  api_key_hash text,
  api_key_prefixe text,
  api_key_generee_le timestamptz,
  derniere_synchro_caisse timestamptz,
  derniere_maj_stock timestamptz,
  conventionnee_cnam boolean not null default false,
  accepte_tpe boolean not null default false,
  acces_pmr boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.pharmacien (                  -- aucune unicité sur pharmacie_id (voulu)
  id uuid primary key references public.profiles(id),
  pharmacie_id uuid references public.pharmacie(id),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.horaire_pharmacie (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  jour smallint not null check (jour between 1 and 7),
  heure_debut time,
  heure_fin time,
  ferme boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (ferme or (heure_debut is not null and heure_fin is not null and heure_fin > heure_debut))
);

create table public.garde_pharmacie (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  debut timestamptz not null,
  fin timestamptz not null,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (fin > debut)
);

create table public.parametre_pharmacie (
  pharmacie_id uuid primary key references public.pharmacie(id),
  delai_rappel_min int not null default 30,
  delai_reponse_max_min int not null default 60 check (delai_reponse_max_min between 1 and 180),
  delai_retrait_min int not null default 60 check (delai_retrait_min > 0),
  rappel_retrait_avant_min int not null default 15,
  fenetre_avant_fermeture_min int not null default 30 check (fenetre_avant_fermeture_min > 0),
  delai_annulation_vente_s int not null default 10 check (delai_annulation_vente_s > 0),
  seuil_expiration_info_j int not null default 90,
  seuil_expiration_urgent_j int not null default 30,
  delai_blocage_auto_j int not null default 15,
  fenetre_ventes_j int not null default 30 check (fenetre_ventes_j > 0),
  jours_couverture_souhaites int not null default 14 check (jours_couverture_souhaites > 0),
  seuil_dormant_j int not null default 60 check (seuil_dormant_j > 0),
  rayon_demande_km int not null default 5 check (rayon_demande_km > 0),
  fenetre_demande_j int not null default 30 check (fenetre_demande_j > 0),
  seuil_quantite_limitee int not null default 2 check (seuil_quantite_limitee > 0),
  delai_stock_a_confirmer_h int not null default 24 check (delai_stock_a_confirmer_h > 0),
  max_quantite_reservee_client int not null default 5 check (max_quantite_reservee_client between 1 and 20),
  max_quantite_reservee_ordonnance int not null default 9 check (max_quantite_reservee_ordonnance between 1 and 20),
  fenetre_limite_reservation_j int not null default 90 check (fenetre_limite_reservation_j > 0),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (delai_rappel_min > 0 and delai_rappel_min < delai_reponse_max_min),
  check (rappel_retrait_avant_min > 0 and rappel_retrait_avant_min < delai_retrait_min),
  check (seuil_expiration_urgent_j < seuil_expiration_info_j),
  check (delai_blocage_auto_j > 0 and delai_blocage_auto_j < seuil_expiration_urgent_j)
);

-- ========== MÉDECIN ==========
create table public.medecin (
  id uuid primary key references public.profiles(id),
  specialite_id uuid references public.specialite(id),
  adresse text,
  latitude double precision,
  longitude double precision,
  presentation text,
  duree_consultation_min int not null default 30 check (duree_consultation_min > 0),
  conventionne_cnam boolean not null default false,
  accepte_tpe boolean not null default false,
  acces_pmr boolean not null default false,
  accepte_sans_rendez_vous boolean not null default false,   -- calculé par déclencheur
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.qualification_medecin (
  id uuid primary key default gen_random_uuid(),
  medecin_id uuid not null references public.medecin(id),
  intitule text not null,
  etablissement text,
  annee int,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- ========== INFIRMIER ==========
create table public.infirmier (
  id uuid primary key references public.profiles(id),
  zone_latitude double precision,
  zone_longitude double precision,
  zone_rayon_km int check (zone_rayon_km between 1 and 50),
  depart_latitude double precision,
  depart_longitude double precision,
  mode_deplacement text,
  presentation text,
  conventionne_cnam boolean not null default false,
  accepte_tpe boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.infirmier_type_soin (
  id uuid primary key default gen_random_uuid(),
  infirmier_id uuid not null references public.infirmier(id),
  type_soin_id uuid not null references public.type_soin(id),
  duree_min int check (duree_min > 0),
  tarif numeric(10,3),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (infirmier_id, type_soin_id)
);

-- ========== HORAIRES ET INDISPONIBILITÉS (médecin et infirmier) ==========
create table public.horaire_travail (
  id uuid primary key default gen_random_uuid(),
  professionnel_id uuid not null references public.profiles(id),
  jour smallint not null check (jour between 1 and 7),
  heure_debut time not null,
  heure_fin time not null,
  mode mode_horaire_travail not null default 'sur_rendez_vous',
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (heure_fin > heure_debut)
);

create table public.indisponibilite (
  id uuid primary key default gen_random_uuid(),
  professionnel_id uuid not null references public.profiles(id),
  debut timestamptz not null,
  fin timestamptz not null,
  motif text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (fin > debut)
);

-- medecin.accepte_sans_rendez_vous = il existe une plage sans_rendez_vous
create or replace function public.recalculer_sans_rdv() returns trigger
language plpgsql security definer set search_path = '' as $$
declare pid uuid := coalesce(new.professionnel_id, old.professionnel_id);
begin
  update public.medecin m
     set accepte_sans_rendez_vous = exists (
       select 1 from public.horaire_travail h
        where h.professionnel_id = pid and h.mode = 'sans_rendez_vous')
   where m.id = pid;
  return null;
end $$;
create trigger trg_horaire_sans_rdv
  after insert or update or delete on public.horaire_travail
  for each row execute function public.recalculer_sans_rdv();

-- maj_le automatique
do $$
declare t text;
begin
  foreach t in array array['pharmacie','pharmacien','horaire_pharmacie','garde_pharmacie',
    'parametre_pharmacie','medecin','qualification_medecin','infirmier',
    'infirmier_type_soin','horaire_travail','indisponibilite'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- ========== SÉCURITÉ (RLS) ==========
create or replace function public.ma_pharmacie_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select pharmacie_id from public.pharmacien where id = auth.uid()
$$;

alter table public.pharmacie enable row level security;
alter table public.pharmacien enable row level security;
alter table public.horaire_pharmacie enable row level security;
alter table public.garde_pharmacie enable row level security;
alter table public.parametre_pharmacie enable row level security;
alter table public.medecin enable row level security;
alter table public.qualification_medecin enable row level security;
alter table public.infirmier enable row level security;
alter table public.infirmier_type_soin enable row level security;
alter table public.horaire_travail enable row level security;
alter table public.indisponibilite enable row level security;

revoke all on public.pharmacie, public.pharmacien, public.horaire_pharmacie,
  public.garde_pharmacie, public.parametre_pharmacie, public.medecin,
  public.qualification_medecin, public.infirmier, public.infirmier_type_soin,
  public.horaire_travail, public.indisponibilite from anon, authenticated;

-- pharmacie : jamais api_key_hash ; modification limitée à quelques colonnes
grant select (id, nom, adresse, latitude, longitude, telephone, active, est_demo,
  api_key_prefixe, api_key_generee_le, derniere_synchro_caisse, derniere_maj_stock,
  conventionnee_cnam, accepte_tpe, acces_pmr, cree_le, maj_le)
  on public.pharmacie to authenticated;
grant update (adresse, telephone, conventionnee_cnam, accepte_tpe, acces_pmr)
  on public.pharmacie to authenticated;
create policy pharmacie_lecture on public.pharmacie for select to authenticated
  using (id = public.ma_pharmacie_id());
create policy pharmacie_modif on public.pharmacie for update to authenticated
  using (id = public.ma_pharmacie_id()) with check (id = public.ma_pharmacie_id());

grant select on public.pharmacien to authenticated;
create policy pharmacien_lecture on public.pharmacien for select to authenticated using (id = auth.uid());

-- horaires et gardes : lisibles par tous les connectés, écrits par la pharmacie
grant select, insert, update, delete on public.horaire_pharmacie, public.garde_pharmacie to authenticated;
create policy horaire_ph_lecture on public.horaire_pharmacie for select to authenticated using (true);
create policy horaire_ph_ecriture on public.horaire_pharmacie for all to authenticated
  using (pharmacie_id = public.ma_pharmacie_id()) with check (pharmacie_id = public.ma_pharmacie_id());
create policy garde_lecture on public.garde_pharmacie for select to authenticated using (true);
create policy garde_ecriture on public.garde_pharmacie for all to authenticated
  using (pharmacie_id = public.ma_pharmacie_id()) with check (pharmacie_id = public.ma_pharmacie_id());

grant select, update on public.parametre_pharmacie to authenticated;
create policy param_tout on public.parametre_pharmacie for all to authenticated
  using (pharmacie_id = public.ma_pharmacie_id()) with check (pharmacie_id = public.ma_pharmacie_id());

-- médecin : tout sauf accepte_sans_rendez_vous
grant select on public.medecin to authenticated;
grant update (specialite_id, adresse, latitude, longitude, presentation, duree_consultation_min,
  conventionne_cnam, accepte_tpe, acces_pmr) on public.medecin to authenticated;
create policy medecin_lecture on public.medecin for select to authenticated using (id = auth.uid());
create policy medecin_modif on public.medecin for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

grant select, insert, update, delete on public.qualification_medecin to authenticated;
create policy qualif_lecture on public.qualification_medecin for select to authenticated using (true);
create policy qualif_ecriture on public.qualification_medecin for all to authenticated
  using (medecin_id = auth.uid()) with check (medecin_id = auth.uid());

-- infirmier
grant select, update on public.infirmier to authenticated;
create policy infirmier_lecture on public.infirmier for select to authenticated using (id = auth.uid());
create policy infirmier_modif on public.infirmier for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

grant select, insert, update, delete on public.infirmier_type_soin to authenticated;
create policy its_lecture on public.infirmier_type_soin for select to authenticated using (true);
create policy its_ecriture on public.infirmier_type_soin for all to authenticated
  using (infirmier_id = auth.uid()) with check (infirmier_id = auth.uid());

-- horaires et indisponibilités du professionnel
grant select, insert, update, delete on public.horaire_travail, public.indisponibilite to authenticated;
create policy ht_tout on public.horaire_travail for all to authenticated
  using (professionnel_id = auth.uid()) with check (professionnel_id = auth.uid());
create policy indispo_tout on public.indisponibilite for all to authenticated
  using (professionnel_id = auth.uid()) with check (professionnel_id = auth.uid());