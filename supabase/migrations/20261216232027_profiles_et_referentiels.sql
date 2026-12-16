-- Fonction utilitaire : met à jour maj_le
create or replace function public.set_maj_le() returns trigger
language plpgsql set search_path = '' as $$
begin new.maj_le := now(); return new; end $$;

-- Comptes
create table public.profiles (
  id uuid primary key,                       -- = auth.users.id, sans clé étrangère
  role role_profil not null default 'client',
  nom text, prenom text, email text, telephone text,
  langue langue_profil not null default 'fr',
  avatar_url text,
  cin_hash text unique,
  nom_cin text, prenom_cin text,
  identite_verifiee boolean not null default false,
  whatsapp text,
  consentement_sante_le timestamptz,
  supprime_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create trigger trg_profiles_maj before update on public.profiles
  for each row execute function public.set_maj_le();

-- Nom et prénom d'un professionnel : non modifiables par l'application
create or replace function public.verrouiller_identite() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('anon','authenticated') and old.role <> 'client'
     and (new.nom is distinct from old.nom or new.prenom is distinct from old.prenom) then
    raise exception 'nom_prenom_verrouilles';
  end if;
  return new;
end $$;
create trigger trg_profiles_verrou before update on public.profiles
  for each row execute function public.verrouiller_identite();

-- Référentiels
create table public.classe_therapeutique (
  id uuid primary key default gen_random_uuid(),
  nom text not null unique,
  parent_id uuid references public.classe_therapeutique(id),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.specialite (
  id uuid primary key default gen_random_uuid(),
  nom text not null unique,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.type_soin (
  id uuid primary key default gen_random_uuid(),
  nom text not null unique,
  duree_standard_min int not null check (duree_standard_min > 0),
  sur_ordonnance boolean not null,
  est_autre boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

insert into public.type_soin (nom, duree_standard_min, sur_ordonnance, est_autre) values
  ('injection', 15, true, false),
  ('prise de sang', 15, true, false),
  ('pansement simple', 20, false, false),
  ('pansement complexe', 30, true, false),
  ('perfusion', 60, true, false),
  ('aide à la toilette', 45, false, false),
  ('surveillance des constantes', 15, false, false),
  ('glycémie et insuline', 15, true, false),
  ('ablation de fils ou d''agrafes', 20, true, false),
  ('nébulisation', 30, true, false),
  ('pose ou retrait de sonde', 30, true, false),
  ('soins post-opératoires', 30, true, false),
  ('autre', 30, false, true);

-- Sécurité (RLS)
alter table public.profiles enable row level security;
alter table public.classe_therapeutique enable row level security;
alter table public.specialite enable row level security;
alter table public.type_soin enable row level security;

revoke all on public.profiles from anon, authenticated;
revoke all on public.classe_therapeutique, public.specialite, public.type_soin from anon, authenticated;

-- profiles : lecture de sa propre ligne, sans cin_hash ; écriture limitée
grant select (id, role, nom, prenom, email, telephone, langue, avatar_url, nom_cin,
              prenom_cin, identite_verifiee, whatsapp, consentement_sante_le,
              supprime_le, cree_le, maj_le) on public.profiles to authenticated;
grant update (telephone, whatsapp, avatar_url, langue, nom, prenom) on public.profiles to authenticated;

create policy profiles_lecture on public.profiles
  for select to authenticated using (id = auth.uid());
create policy profiles_modification on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Référentiels : lecture pour les utilisateurs connectés
grant select on public.classe_therapeutique, public.specialite, public.type_soin to authenticated;
create policy ref_lecture on public.classe_therapeutique for select to authenticated using (true);
create policy ref_lecture on public.specialite for select to authenticated using (true);
create policy ref_lecture on public.type_soin for select to authenticated using (true);