set search_path = public, extensions;   -- pour les contraintes d'exclusion (btree_gist)

-- ========== RENDEZ-VOUS ==========
create table public.rendez_vous (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  medecin_id uuid not null references public.medecin(id),
  debut timestamptz not null,
  fin timestamptz not null,
  statut statut_rendez_vous not null default 'en_attente',
  motif motif_rendez_vous,
  expire_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (fin > debut),
  -- pas deux rendez-vous confirmés qui se chevauchent chez le même médecin
  exclude using gist (medecin_id with =, tstzrange(debut, fin) with &&)
    where (statut = 'confirme')
);

create table public.proposition_creneau (
  id uuid primary key default gen_random_uuid(),
  rendez_vous_id uuid not null references public.rendez_vous(id),
  debut timestamptz not null,
  fin timestamptz not null,
  statut statut_proposition_creneau not null default 'en_attente',
  expire_le timestamptz not null,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check (fin > debut)
);

create table public.consultation (
  id uuid primary key default gen_random_uuid(),
  medecin_id uuid not null references public.medecin(id),
  client_id uuid not null references public.client(id),
  rendez_vous_id uuid not null unique references public.rendez_vous(id),
  motif text, symptomes text, diagnostic text, traitement text, recommandations text,
  historique jsonb not null default '[]'::jsonb,
  statut statut_consultation not null default 'brouillon',
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- Un compte rendu n'existe que pour un RDV terminé, avec les mêmes médecin et patient
create or replace function public.verifier_consultation() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  select medecin_id, client_id, statut into r from public.rendez_vous where id = new.rendez_vous_id;
  if not found or r.statut <> 'termine'
     or r.medecin_id <> new.medecin_id or r.client_id <> new.client_id then
    raise exception 'rendez_vous_invalide';
  end if;
  return new;
end $$;
create trigger trg_consultation_verif before insert on public.consultation
  for each row execute function public.verifier_consultation();

-- ========== SOINS À DOMICILE ==========
create table public.demande_soin (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  adresse_id uuid references public.adresse_client(id) on delete set null,
  adresse_texte text,
  instructions_acces text,
  latitude double precision,
  longitude double precision,
  mode mode_demande_soin not null,
  mode_horaire mode_horaire_demande not null,
  date_souhaitee timestamptz,
  duree_estimee_min int not null check (duree_estimee_min > 0),
  recurrence recurrence_demande not null default 'aucune',
  nb_occurrences int not null default 1 check (nb_occurrences between 1 and 30),
  notes text,
  infirmier_id uuid references public.infirmier(id),
  demande_origine_id uuid references public.demande_soin(id),
  statut statut_demande_soin not null default 'en_attente',
  expire_le timestamptz not null,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check ((mode_horaire = 'des_que_possible' and date_souhaitee is null)
      or (mode_horaire = 'date_precise' and date_souhaitee is not null)),
  check (recurrence = 'aucune' or mode_horaire = 'date_precise')
);
-- une seule demande en attente par client
create unique index uq_demande_en_attente on public.demande_soin (client_id) where statut = 'en_attente';

create table public.demande_soin_destinataire (
  id uuid primary key default gen_random_uuid(),
  demande_id uuid not null references public.demande_soin(id),
  infirmier_id uuid not null references public.infirmier(id),
  reponse reponse_destinataire not null default 'en_attente',
  motif_refus text,
  hors_zone boolean not null default false,
  distance_km numeric,
  date_proposee timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (demande_id, infirmier_id)
);

create table public.demande_soin_item (
  id uuid primary key default gen_random_uuid(),
  demande_id uuid not null references public.demande_soin(id),
  type_soin_id uuid not null references public.type_soin(id),
  quantite int not null default 1 check (quantite >= 1),
  instructions text,
  description_libre text check (char_length(description_libre) <= 500),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create or replace function public.verifier_item_soin() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_autre boolean;
begin
  select est_autre into v_autre from public.type_soin where id = new.type_soin_id;
  if v_autre and coalesce(trim(new.description_libre), '') = '' then
    raise exception 'description_libre_obligatoire';
  end if;
  return new;
end $$;
create trigger trg_item_soin_verif before insert or update on public.demande_soin_item
  for each row execute function public.verifier_item_soin();

create table public.fiche_soin (
  id uuid primary key default gen_random_uuid(),
  demande_id uuid not null unique references public.demande_soin(id),
  instructions text, materiel text, precautions text,
  ordonnance_info_vue boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.tournee (
  id uuid primary key default gen_random_uuid(),
  infirmier_id uuid not null references public.infirmier(id),
  date date not null,
  statut statut_tournee not null default 'planifiee',
  distance_km numeric,
  duree_min int,
  calculee_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (infirmier_id, date)
);

create table public.visite (
  id uuid primary key default gen_random_uuid(),
  demande_id uuid not null references public.demande_soin(id),
  infirmier_id uuid not null references public.infirmier(id),
  client_id uuid not null references public.client(id),
  tournee_id uuid references public.tournee(id),
  occurrence int not null default 1,
  debut_prevu timestamptz not null,
  debut_initial timestamptz not null,
  fin_prevue timestamptz not null,
  debut_reel timestamptz,
  fin_reelle timestamptz,
  ordre int,
  trajet_min int,
  distance_km numeric,
  statut statut_visite not null default 'planifiee',
  ordonnance_verifiee boolean not null default false,
  nb_reports int not null default 0 check (nb_reports between 0 and 2),
  ancien_debut_prevu timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (demande_id, occurrence),
  check (fin_prevue > debut_prevu),
  -- pas de chevauchement pour un même infirmier (hors visites annulées)
  exclude using gist (infirmier_id with =, tstzrange(debut_prevu, fin_prevue) with &&)
    where (statut <> 'annulee')
);

-- Hors MVP (tables conservées, aucun écran)
create table public.soin_realise (
  id uuid primary key default gen_random_uuid(),
  visite_id uuid not null references public.visite(id),
  type_soin_id uuid not null references public.type_soin(id),
  realise boolean not null,
  motif_non_realise text,
  observations text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.compte_rendu_visite (
  id uuid primary key default gen_random_uuid(),
  visite_id uuid not null unique references public.visite(id),
  contenu text not null,
  signe_le timestamptz not null,
  signe_par uuid not null references public.profiles(id),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- Index
create index on public.rendez_vous (client_id);
create index on public.rendez_vous (medecin_id, debut);
create index on public.proposition_creneau (rendez_vous_id);
create index on public.demande_soin (client_id, statut);
create index on public.demande_soin_destinataire (infirmier_id);
create index on public.demande_soin_item (demande_id);
create index on public.visite (infirmier_id, debut_prevu);
create index on public.visite (demande_id);

-- maj_le automatique
do $$
declare t text;
begin
  foreach t in array array['rendez_vous','proposition_creneau','consultation','demande_soin',
    'demande_soin_destinataire','demande_soin_item','fiche_soin','tournee','visite',
    'soin_realise','compte_rendu_visite'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- ========== SÉCURITÉ (RLS) ==========
-- Pour qu'une politique lise demande_soin (interdit en direct à l'infirmier), on passe par une fonction
create or replace function public.est_infirmier_retenu(p_demande uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.demande_soin
                  where id = p_demande and infirmier_id = auth.uid()
                    and statut in ('acceptee','terminee'))
$$;

alter table public.rendez_vous enable row level security;
alter table public.proposition_creneau enable row level security;
alter table public.consultation enable row level security;
alter table public.demande_soin enable row level security;
alter table public.demande_soin_destinataire enable row level security;
alter table public.demande_soin_item enable row level security;
alter table public.fiche_soin enable row level security;
alter table public.tournee enable row level security;
alter table public.visite enable row level security;
alter table public.soin_realise enable row level security;
alter table public.compte_rendu_visite enable row level security;

revoke all on public.rendez_vous, public.proposition_creneau, public.consultation,
  public.demande_soin, public.demande_soin_destinataire, public.demande_soin_item,
  public.fiche_soin, public.tournee, public.visite, public.soin_realise,
  public.compte_rendu_visite from anon, authenticated;

-- Rendez-vous : lecture des deux parties, écriture par fonctions
grant select on public.rendez_vous, public.proposition_creneau to authenticated;
create policy rdv_lecture on public.rendez_vous for select to authenticated
  using (client_id = auth.uid() or medecin_id = auth.uid());
create policy proposition_lecture on public.proposition_creneau for select to authenticated
  using (rendez_vous_id in (select id from public.rendez_vous));

-- Consultation : le médecin seul ; en écriture directe, brouillon uniquement
grant select on public.consultation to authenticated;
grant insert (medecin_id, client_id, rendez_vous_id, motif, symptomes, diagnostic,
              traitement, recommandations, statut) on public.consultation to authenticated;
grant update (motif, symptomes, diagnostic, traitement, recommandations) on public.consultation to authenticated;
create policy consultation_lecture on public.consultation for select to authenticated
  using (medecin_id = auth.uid());
create policy consultation_creation on public.consultation for insert to authenticated
  with check (medecin_id = auth.uid() and statut = 'brouillon');
create policy consultation_brouillon on public.consultation for update to authenticated
  using (medecin_id = auth.uid() and statut = 'brouillon')
  with check (medecin_id = auth.uid() and statut = 'brouillon');

-- Demande de soin : le client seul lit en direct (l'infirmier passe par lire_demande_soin)
grant select on public.demande_soin, public.demande_soin_destinataire,
  public.demande_soin_item, public.fiche_soin, public.tournee, public.visite to authenticated;
create policy demande_lecture on public.demande_soin for select to authenticated
  using (client_id = auth.uid());
create policy destinataire_lecture on public.demande_soin_destinataire for select to authenticated
  using (infirmier_id = auth.uid() or demande_id in (select id from public.demande_soin));
create policy item_lecture on public.demande_soin_item for select to authenticated
  using (demande_id in (select id from public.demande_soin)
      or demande_id in (select demande_id from public.demande_soin_destinataire));
create policy fiche_lecture on public.fiche_soin for select to authenticated
  using (demande_id in (select id from public.demande_soin)
      or public.est_infirmier_retenu(demande_id));
grant update (materiel, precautions) on public.fiche_soin to authenticated;
create policy fiche_completer on public.fiche_soin for update to authenticated
  using (public.est_infirmier_retenu(demande_id))
  with check (public.est_infirmier_retenu(demande_id));

create policy tournee_lecture on public.tournee for select to authenticated
  using (infirmier_id = auth.uid());
create policy visite_lecture on public.visite for select to authenticated
  using (infirmier_id = auth.uid() or client_id = auth.uid());
-- soin_realise et compte_rendu_visite : hors MVP, aucun accès