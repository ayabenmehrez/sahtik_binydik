-- ========== RÉSERVATIONS ==========
create table public.reservation (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  pharmacie_id uuid not null references public.pharmacie(id),
  statut statut_reservation not null default 'en_attente',
  motif motif_reservation,
  motif_annulation motif_annulation_reservation,
  cle_idempotence uuid not null,
  debut_decompte_le timestamptz,
  rappel_prevu_le timestamptz,
  expire_le timestamptz,
  rappel_envoye_le timestamptz,
  confirmee_le timestamptz,
  retrait_limite_le timestamptz,
  rappel_retrait_prevu_le timestamptz,
  rappel_retrait_envoye_le timestamptz,
  retiree_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (client_id, cle_idempotence)
);

create table public.reservation_ligne (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references public.reservation(id),
  stock_id uuid not null references public.stock_pharmacie(id),
  medicament_id uuid not null references public.medicament(id),
  quantite int not null check (quantite >= 1),
  quantite_retiree int,
  prix_unitaire numeric(10,3) not null,
  statut statut_reservation_ligne not null default 'en_attente',
  motif_refus motif_refus_ligne,
  motif_autre text check (char_length(motif_autre) <= 100),
  ordonnance_info_vue boolean not null default false,
  ordonnance_verifiee boolean not null default false,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (reservation_id, stock_id),
  check (quantite_retiree is null or (quantite_retiree >= 1 and quantite_retiree <= quantite)),
  check ((motif_refus = 'autre' and motif_autre is not null)
      or (motif_refus is distinct from 'autre' and motif_autre is null))
);

-- ========== CAISSE ET IMPORT ==========
create table public.evenement_integration (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  event_id text not null,
  type type_evenement_integration,                 -- vide si traité sans anomalie
  statut statut_evenement_integration not null,
  stock_id uuid references public.stock_pharmacie(id),
  reservation_id uuid references public.reservation(id),
  code_barres text,
  quantite int,
  contenu jsonb not null,
  traite_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (pharmacie_id, event_id)
);

create table public.import_stock (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  auteur_id uuid not null references public.profiles(id),
  nom_fichier text not null,
  statut statut_import_stock not null,
  nb_lignes int,
  nb_reussites int,
  nb_erreurs int,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

create table public.import_stock_erreur (
  id uuid primary key default gen_random_uuid(),
  import_id uuid not null references public.import_stock(id),
  numero_ligne int not null,
  code_barres text,
  message text not null,
  cree_le timestamptz not null default now()
);

-- mouvement_stock : on peut maintenant ajouter les clés étrangères en attente
alter table public.mouvement_stock
  add constraint mouvement_reservation_ligne_fk
  foreign key (reservation_ligne_id) references public.reservation_ligne(id);
alter table public.mouvement_stock
  add constraint mouvement_evenement_fk
  foreign key (evenement_id) references public.evenement_integration(id);

-- ========== ALERTES ==========
create table public.alerte (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  type type_alerte not null,
  etat etat_alerte not null default 'ouverte',
  stock_id uuid references public.stock_pharmacie(id),
  lot_id uuid references public.lot(id),
  resolue_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create unique index uq_alerte_non_resolue
  on public.alerte (pharmacie_id, type, stock_id, lot_id) nulls not distinct
  where etat <> 'resolue';

create table public.alerte_retour_stock (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  medicament_id uuid not null references public.medicament(id),
  pharmacie_id uuid references public.pharmacie(id),
  latitude double precision not null,
  longitude double precision not null,
  rayon_km int not null default 5 check (rayon_km between 1 and 20),
  statut statut_alerte_retour_stock not null default 'active',
  expire_le timestamptz not null,
  notifiee_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create unique index uq_alerte_retour_cible
  on public.alerte_retour_stock (client_id, medicament_id, pharmacie_id)
  where statut = 'active' and pharmacie_id is not null;
create unique index uq_alerte_retour_zone
  on public.alerte_retour_stock (client_id, medicament_id)
  where statut = 'active' and pharmacie_id is null;

create table public.recherche_sans_resultat (       -- anonyme : aucun identifiant client
  id uuid primary key default gen_random_uuid(),
  medicament_id uuid references public.medicament(id),
  latitude double precision not null,               -- arrondies
  longitude double precision not null,
  date date not null default ((now() at time zone 'Africa/Tunis')::date)
);

-- Index
create index on public.reservation (pharmacie_id, statut);
create index on public.reservation (client_id);
create index on public.reservation_ligne (reservation_id);
create index on public.reservation_ligne (stock_id);
create index on public.evenement_integration (reservation_id);
create index on public.alerte (pharmacie_id);
create index on public.alerte_retour_stock (medicament_id) where statut = 'active';

-- maj_le automatique
do $$
declare t text;
begin
  foreach t in array array['reservation','reservation_ligne','evenement_integration',
    'import_stock','alerte','alerte_retour_stock'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- ========== VUE DE STOCK (physique, réservé, disponible) ==========
create view public.v_stock_pharmacie with (security_invoker = true) as
select
  s.id as stock_id, s.pharmacie_id, s.medicament_id,
  coalesce(p.physique, 0)::int as physique,
  coalesce(r.reserve, 0)::int as reserve,
  coalesce(r.confirme, 0)::int as confirme,
  greatest(0, coalesce(p.physique, 0) - coalesce(r.reserve, 0))::int as disponible,
  greatest(0, coalesce(r.reserve, 0) - coalesce(p.physique, 0))::int as deficit_reservation,
  greatest(0, coalesce(p.physique, 0) - coalesce(r.confirme, 0))::int as disponible_comptoir
from public.stock_pharmacie s
left join lateral (
  select sum(l.quantite) as physique
    from public.lot l
   where l.stock_id = s.id
     and not l.bloque_manuel and not l.bloque_auto
     and l.date_expiration >= (now() at time zone 'Africa/Tunis')::date
) p on true
left join lateral (
  select
    sum(rl.quantite) filter (where rl.statut in ('en_attente','confirmee')
                               and rs.statut in ('en_attente','confirmee')) as reserve,
    sum(rl.quantite) filter (where rl.statut = 'confirmee'
                               and rs.statut = 'confirmee') as confirme
    from public.reservation_ligne rl
    join public.reservation rs on rs.id = rl.reservation_id
   where rl.stock_id = s.id
) r on true;

-- ========== SÉCURITÉ (RLS) ==========
alter table public.reservation enable row level security;
alter table public.reservation_ligne enable row level security;
alter table public.evenement_integration enable row level security;
alter table public.import_stock enable row level security;
alter table public.import_stock_erreur enable row level security;
alter table public.alerte enable row level security;
alter table public.alerte_retour_stock enable row level security;
alter table public.recherche_sans_resultat enable row level security;

revoke all on public.reservation, public.reservation_ligne, public.evenement_integration,
  public.import_stock, public.import_stock_erreur, public.alerte,
  public.alerte_retour_stock, public.recherche_sans_resultat,
  public.v_stock_pharmacie from anon, authenticated;

-- Lecture seule : toutes les écritures passent par des fonctions
grant select on public.reservation, public.reservation_ligne, public.evenement_integration,
  public.import_stock, public.import_stock_erreur, public.alerte,
  public.alerte_retour_stock, public.v_stock_pharmacie to authenticated;

create policy reservation_lecture on public.reservation for select to authenticated
  using (client_id = auth.uid() or pharmacie_id = public.ma_pharmacie_id());
create policy ligne_lecture on public.reservation_ligne for select to authenticated
  using (reservation_id in (select id from public.reservation));
create policy evenement_lecture on public.evenement_integration for select to authenticated
  using (pharmacie_id = public.ma_pharmacie_id());
create policy import_lecture on public.import_stock for select to authenticated
  using (pharmacie_id = public.ma_pharmacie_id());
create policy import_erreur_lecture on public.import_stock_erreur for select to authenticated
  using (import_id in (select id from public.import_stock));
create policy alerte_lecture on public.alerte for select to authenticated
  using (pharmacie_id = public.ma_pharmacie_id());
create policy alerte_retour_lecture on public.alerte_retour_stock for select to authenticated
  using (client_id = auth.uid());
-- recherche_sans_resultat : aucun accès direct (agrégat via fonction pour le pharmacien)