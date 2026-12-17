-- ========== CATALOGUE PARTAGÉ ==========
create table public.medicament (
  id uuid primary key default gen_random_uuid(),
  nom_commercial text not null,
  dci text not null,
  dosage text,
  forme text,
  conditionnement text,
  laboratoire text,
  code_barres text not null unique,
  sur_ordonnance boolean not null,                 -- volontairement sans valeur par défaut (RG59)
  classe_id uuid references public.classe_therapeutique(id),
  cree_par uuid references public.profiles(id),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- ========== STOCK PAR PHARMACIE ==========
create table public.stock_pharmacie (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  medicament_id uuid not null references public.medicament(id),
  prix numeric(10,3) not null check (prix > 0),
  seuil_alerte int not null default 5 check (seuil_alerte >= 0),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (pharmacie_id, medicament_id)
);

create table public.lot (
  id uuid primary key default gen_random_uuid(),
  stock_id uuid not null references public.stock_pharmacie(id),
  numero_lot text not null,
  date_expiration date not null,
  quantite int not null check (quantite >= 0),
  bloque_manuel boolean not null default false,
  bloque_auto boolean not null default false,
  motif_blocage text,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (stock_id, numero_lot, date_expiration)
);

create table public.operation_vente (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references public.pharmacie(id),
  auteur_id uuid references public.profiles(id),
  source source_mouvement_stock not null,
  total numeric(10,3),
  annulee_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);

-- Historique immuable de toute variation de stock.
-- reservation_ligne_id et evenement_id : les clés étrangères seront ajoutées
-- quand leurs tables existeront (migration suivante).
create table public.mouvement_stock (
  id uuid primary key default gen_random_uuid(),
  stock_id uuid not null references public.stock_pharmacie(id),
  lot_id uuid references public.lot(id),
  type type_mouvement_stock not null,
  quantite int not null check (quantite <> 0),     -- signée : + entrée, - sortie
  source source_mouvement_stock not null,
  motif text,
  auteur_id uuid references public.profiles(id),
  operation_id uuid references public.operation_vente(id),
  reservation_ligne_id uuid,
  evenement_id uuid,
  mouvement_origine_id uuid references public.mouvement_stock(id),
  cree_le timestamptz not null default now()
);

create or replace function public.interdire_modification() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'table_immuable';
end $$;
create trigger trg_mouvement_immuable before update or delete on public.mouvement_stock
  for each row execute function public.interdire_modification();

-- Index
create index on public.stock_pharmacie (medicament_id);
create index on public.lot (stock_id);
create index on public.mouvement_stock (stock_id);
create index on public.mouvement_stock (lot_id);
create index on public.mouvement_stock (operation_id);
create index on public.operation_vente (pharmacie_id);

-- maj_le automatique
do $$
declare t text;
begin
  foreach t in array array['medicament','stock_pharmacie','lot','operation_vente'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- ========== SÉCURITÉ (RLS) ==========
create or replace function public.mon_role() returns role_profil
language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = auth.uid()
$$;

alter table public.medicament enable row level security;
alter table public.stock_pharmacie enable row level security;
alter table public.lot enable row level security;
alter table public.operation_vente enable row level security;
alter table public.mouvement_stock enable row level security;

revoke all on public.medicament, public.stock_pharmacie, public.lot,
  public.operation_vente, public.mouvement_stock from anon, authenticated;

-- catalogue : lecture réservée aux pharmaciens (le client passera par les fonctions de recherche)
grant select on public.medicament to authenticated;
create policy medicament_lecture on public.medicament for select to authenticated
  using (public.mon_role() = 'pharmacien');

-- stock : le pharmacien lit sa pharmacie et ne modifie que prix et seuil
grant select on public.stock_pharmacie to authenticated;
grant update (prix, seuil_alerte) on public.stock_pharmacie to authenticated;
create policy stock_lecture on public.stock_pharmacie for select to authenticated
  using (pharmacie_id = public.ma_pharmacie_id());
create policy stock_modif on public.stock_pharmacie for update to authenticated
  using (pharmacie_id = public.ma_pharmacie_id()) with check (pharmacie_id = public.ma_pharmacie_id());

-- lots, ventes, mouvements : lecture seule (écriture par fonctions uniquement)
grant select on public.lot, public.operation_vente, public.mouvement_stock to authenticated;
create policy lot_lecture on public.lot for select to authenticated
  using (stock_id in (select id from public.stock_pharmacie where pharmacie_id = public.ma_pharmacie_id()));
create policy vente_lecture on public.operation_vente for select to authenticated
  using (pharmacie_id = public.ma_pharmacie_id());
create policy mouvement_lecture on public.mouvement_stock for select to authenticated
  using (stock_id in (select id from public.stock_pharmacie where pharmacie_id = public.ma_pharmacie_id()));