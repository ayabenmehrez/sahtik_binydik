-- Espace Client
create table public.client (
  id uuid primary key references public.profiles(id),
  date_naissance date,
  sexe sexe_client,
  contact_urgence_nom text,
  contact_urgence_telephone text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.dossier_medical (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null unique references public.client(id),
  groupe_sanguin text,
  taille_cm numeric,
  poids_kg numeric,
  notes text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.adresse_client (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id) on delete cascade,
  libelle text,
  adresse text not null,
  latitude double precision not null,
  longitude double precision not null,
  instructions_acces text,
  est_principale boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create unique index uq_adresse_principale on public.adresse_client (client_id) where est_principale;

create table public.antecedent_medical (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  type type_antecedent not null,
  libelle text not null,
  date_debut date,
  date_fin date,
  notes text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.usage_ia (
  client_id uuid not null references public.client(id) on delete cascade,
  jour date not null,
  nb_requetes int not null default 0 check (nb_requetes between 0 and 30),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  primary key (client_id, jour)
);

-- Tables partagées : diplôme et appareils push
create table public.diplome_professionnel (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null unique references public.profiles(id),
  langue text not null check (langue in ('ar','fr')),
  intitule text not null,
  etablissement text,
  nom_extrait text not null,
  prenom_extrait text not null,
  date_obtention date,
  verifie_le timestamptz not null default now(),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.appareil_notification (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id),
  jeton text not null unique,
  plateforme plateforme_appareil not null,
  actif boolean not null default true,
  derniere_utilisation_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- maj_le automatique (y compris les tables de la migration 2)
do $$
declare t text;
begin
  foreach t in array array['classe_therapeutique','specialite','type_soin','client',
    'dossier_medical','adresse_client','antecedent_medical','usage_ia',
    'diplome_professionnel','appareil_notification'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- Inscription : tout nouveau compte devient un client (le rôle n'est jamais lu des métadonnées)
create or replace function public.creer_profil_inscription() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, role, nom, prenom, email, telephone, langue, consentement_sante_le)
  values (
    new.id, 'client',
    new.raw_user_meta_data->>'nom',
    new.raw_user_meta_data->>'prenom',
    new.email,
    new.raw_user_meta_data->>'telephone',
    case when new.raw_user_meta_data->>'langue' = 'ar'
         then 'ar'::public.langue_profil else 'fr'::public.langue_profil end,
    case when new.raw_user_meta_data->>'consentement_sante' = 'true' then now() end
  );
  insert into public.client (id) values (new.id);
  insert into public.dossier_medical (client_id) values (new.id);
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.creer_profil_inscription();

-- Sécurité (RLS)
alter table public.client enable row level security;
alter table public.dossier_medical enable row level security;
alter table public.adresse_client enable row level security;
alter table public.antecedent_medical enable row level security;
alter table public.usage_ia enable row level security;
alter table public.diplome_professionnel enable row level security;
alter table public.appareil_notification enable row level security;

revoke all on public.client, public.dossier_medical, public.adresse_client,
  public.antecedent_medical, public.usage_ia, public.diplome_professionnel,
  public.appareil_notification from anon, authenticated;

grant select, update on public.client, public.dossier_medical to authenticated;
grant select, insert, update, delete on public.adresse_client, public.antecedent_medical to authenticated;
grant select on public.diplome_professionnel, public.appareil_notification to authenticated;
-- usage_ia : aucun accès direct (fonction serveur seulement)

create policy client_lecture on public.client for select to authenticated using (id = auth.uid());
create policy client_modif on public.client for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy dossier_lecture on public.dossier_medical for select to authenticated using (client_id = auth.uid());
create policy dossier_modif on public.dossier_medical for update to authenticated
  using (client_id = auth.uid()) with check (client_id = auth.uid());

create policy adresse_tout on public.adresse_client for all to authenticated
  using (client_id = auth.uid()) with check (client_id = auth.uid());
create policy antecedent_tout on public.antecedent_medical for all to authenticated
  using (client_id = auth.uid()) with check (client_id = auth.uid());

create policy diplome_lecture on public.diplome_professionnel for select to authenticated using (profile_id = auth.uid());
create policy appareil_lecture on public.appareil_notification for select to authenticated using (profile_id = auth.uid());