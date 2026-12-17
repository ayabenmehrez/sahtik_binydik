-- ========== NOTIFICATIONS ==========
create table public.notification (
  id uuid primary key default gen_random_uuid(),
  destinataire_id uuid not null references public.profiles(id),
  type type_notification not null,
  parametres jsonb not null default '{}'::jsonb,
  reference_type text not null,
  reference_id uuid not null,
  jour date not null default ((now() at time zone 'Africa/Tunis')::date),
  variante int not null default 0,
  lue boolean not null default false,
  push_envoye_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  unique (type, reference_type, reference_id, destinataire_id, jour, variante)
);
create index on public.notification (destinataire_id, lue, cree_le desc);

-- ========== ACCÈS AU DOSSIER ==========
create table public.autorisation_acces_dossier (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  professionnel_id uuid not null references public.profiles(id),
  niveau niveau_acces not null,
  expire_le timestamptz,
  revoque_le timestamptz,
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create index on public.autorisation_acces_dossier (client_id, professionnel_id);
create index on public.autorisation_acces_dossier (professionnel_id);

-- ========== DOCUMENTS ==========
create table public.document_patient (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  depose_par uuid not null references public.profiles(id),
  consultation_id uuid references public.consultation(id),   -- vide = document du dossier
  categorie categorie_document,
  chemin_storage text not null unique,
  type_mime text not null check (type_mime in ('application/pdf','image/jpeg','image/png')),
  taille_octets bigint not null check (taille_octets > 0 and taille_octets <= 10485760),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now()
);
create index on public.document_patient (client_id);

create table public.journal_acces_document (          -- trace immuable
  id uuid primary key default gen_random_uuid(),
  document_id uuid,                                    -- sans clé étrangère ; vide = consultation du dossier
  client_id uuid not null references public.client(id),
  acteur_id uuid not null references public.profiles(id),
  action action_journal_document not null,
  cree_le timestamptz not null default now()
);
create index on public.journal_acces_document (client_id);
create trigger trg_journal_immuable before update or delete on public.journal_acces_document
  for each row execute function public.interdire_modification();

-- ========== CONSTANTES VITALES (hors MVP, table conservée) ==========
create table public.constante_vitale (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.client(id),
  type type_constante not null,
  valeur numeric not null,
  valeur2 numeric,                                      -- tension
  unite text not null,
  mesure_le timestamptz not null,
  saisi_par uuid not null references public.profiles(id),
  consultation_id uuid references public.consultation(id),
  visite_id uuid references public.visite(id),
  cree_le timestamptz not null default now(),
  maj_le timestamptz not null default now(),
  check ((consultation_id is null) <> (visite_id is null))   -- exactement une des deux
);
create index on public.constante_vitale (client_id);

-- maj_le automatique
do $$
declare t text;
begin
  foreach t in array array['notification','autorisation_acces_dossier','document_patient','constante_vitale'] loop
    execute format('create trigger trg_%1$s_maj before update on public.%1$I
                    for each row execute function public.set_maj_le()', t);
  end loop;
end $$;

-- ========== SÉCURITÉ (RLS) ==========
-- Le professionnel a-t-il un accès valide (non expiré, non révoqué) au dossier de ce patient ?
create or replace function public.a_acces_dossier(p_client uuid, p_niveau niveau_acces)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.autorisation_acces_dossier a
     where a.client_id = p_client
       and a.professionnel_id = auth.uid()
       and a.revoque_le is null
       and (a.expire_le is null or a.expire_le > now())
       and (a.niveau = p_niveau
            or (p_niveau = 'instructions_soin' and a.niveau = 'dossier_complet'))
  )
$$;

alter table public.notification enable row level security;
alter table public.autorisation_acces_dossier enable row level security;
alter table public.document_patient enable row level security;
alter table public.journal_acces_document enable row level security;
alter table public.constante_vitale enable row level security;

revoke all on public.notification, public.autorisation_acces_dossier, public.document_patient,
  public.journal_acces_document, public.constante_vitale from anon, authenticated;
grant select on public.notification, public.autorisation_acces_dossier, public.document_patient,
  public.journal_acces_document, public.constante_vitale to authenticated;

create policy notification_lecture on public.notification for select to authenticated
  using (destinataire_id = auth.uid());

create policy autorisation_lecture on public.autorisation_acces_dossier for select to authenticated
  using (client_id = auth.uid() or professionnel_id = auth.uid());

-- Documents : dossier = patient + professionnels « dossier_complet » ; pièce jointe = médecin auteur seulement
create policy document_lecture on public.document_patient for select to authenticated
  using (
    (consultation_id is null
       and (client_id = auth.uid() or public.a_acces_dossier(client_id, 'dossier_complet')))
    or (consultation_id is not null
       and consultation_id in (select id from public.consultation))
  );

create policy journal_lecture on public.journal_acces_document for select to authenticated
  using (client_id = auth.uid());

create policy constante_lecture on public.constante_vitale for select to authenticated
  using (client_id = auth.uid()
      or public.a_acces_dossier(client_id, 'dossier_complet')
      or visite_id in (select id from public.visite where infirmier_id = auth.uid()));

-- Accès des professionnels au dossier médical (tables de la migration 3)
create policy dossier_professionnel on public.dossier_medical for select to authenticated
  using (public.a_acces_dossier(client_id, 'dossier_complet'));        -- jamais l'infirmier

create policy antecedent_professionnel on public.antecedent_medical for select to authenticated
  using (
    public.a_acces_dossier(client_id, 'dossier_complet')
    or (type in ('allergie','traitement_en_cours','maladie_chronique')
        and public.a_acces_dossier(client_id, 'instructions_soin'))
  );

-- Mises à jour en temps réel (notifications, nouvelles réservations)
alter publication supabase_realtime add table public.notification, public.reservation;