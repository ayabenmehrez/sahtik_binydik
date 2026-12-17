-- ========== RECHERCHE DE MÉDICAMENTS (20 résultats au plus) ==========
create or replace function public.rechercher_medicaments(
  p_texte text default null, p_code_barres text default null
) returns table (
  id uuid, nom_commercial text, dci text, dosage text, forme text,
  conditionnement text, laboratoire text, code_barres text, sur_ordonnance boolean
) language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_motif text;
begin
  if auth.uid() is null then raise exception 'non_authentifie'; end if;

  if coalesce(trim(p_code_barres), '') <> '' then              -- par code-barres
    return query
      select m.id, m.nom_commercial, m.dci, m.dosage, m.forme, m.conditionnement,
             m.laboratoire, m.code_barres, m.sur_ordonnance
        from public.medicament m where m.code_barres = trim(p_code_barres) limit 1;
    return;
  end if;

  if char_length(coalesce(trim(p_texte), '')) < 2 then return; end if;   -- pas de liste complète
  v_motif := '%' || replace(replace(replace(lower(trim(p_texte)), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
    select m.id, m.nom_commercial, m.dci, m.dosage, m.forme, m.conditionnement,
           m.laboratoire, m.code_barres, m.sur_ordonnance
      from public.medicament m
     where lower(m.nom_commercial) like v_motif or lower(m.dci) like v_motif
     order by m.nom_commercial
     limit 20;
end $$;

-- ========== RECHERCHE MULTI-PHARMACIES (RG22, RG23) ==========
-- Ne renvoie jamais une quantité : seulement une indication de disponibilité.
-- Les recherches sans stock sont enregistrées de façon anonyme (position arrondie).
create or replace function public.rechercher_pharmacies(
  p_medicament_ids uuid[], p_latitude double precision, p_longitude double precision,
  p_rayon_km double precision default 10
) returns table (
  pharmacie_id uuid, nom text, adresse text, latitude double precision, longitude double precision,
  telephone text, conventionnee_cnam boolean, accepte_tpe boolean, acces_pmr boolean,
  distance_km double precision, ouverte_maintenant boolean,
  medicament_id uuid, disponibilite text, prix numeric
) language plpgsql volatile security definer set search_path = '' as $$
#variable_conflict use_column
declare v_r double precision := least(greatest(coalesce(p_rayon_km, 10), 0.1), 20);
begin
  if auth.uid() is null then raise exception 'non_authentifie'; end if;
  if p_medicament_ids is null or cardinality(p_medicament_ids) not between 1 and 10 then
    raise exception 'medicaments_invalides';
  end if;

  return query
  with ph as (
    select p.id, p.nom, p.adresse, p.latitude, p.longitude, p.telephone,
           p.conventionnee_cnam, p.accepte_tpe, p.acces_pmr, p.derniere_maj_stock,
           public.distance_km(p.latitude, p.longitude, p_latitude, p_longitude) as d
      from public.pharmacie p
     where public.pharmacie_est_reservable(p.id)
       and public.distance_km(p.latitude, p.longitude, p_latitude, p_longitude) <= v_r
     order by d limit 50
  ),
  etat as (
    select ph.id, ph.nom, ph.adresse, ph.latitude, ph.longitude, ph.telephone,
           ph.conventionnee_cnam, ph.accepte_tpe, ph.acces_pmr, ph.d,
           exists (select 1 from public.plages_ouverture(ph.id, now(), 2) x
                    where x.debut <= now() and x.fin > now()) as ouverte,
           pa.seuil_quantite_limitee as seuil,
           -- RG23 : dernière mise à jour trop ancienne, en heures OUVRÉES
           case when ph.derniere_maj_stock is null then true
                else coalesce(public.ajouter_minutes_ouvrees(
                        ph.id, ph.derniere_maj_stock, pa.delai_stock_a_confirmer_h * 60) < now(), false)
           end as perime
      from ph join public.parametre_pharmacie pa on pa.pharmacie_id = ph.id
  ),
  base as (
    select e.*, u.id as med_id, s.prix, coalesce(v.disponible, 0) as dispo
      from etat e
      cross join unnest(p_medicament_ids) as u(id)
      left join public.stock_pharmacie s on s.pharmacie_id = e.id and s.medicament_id = u.id
      left join public.v_stock_pharmacie v on v.stock_id = s.id
  ),
  manquants as (
    insert into public.recherche_sans_resultat (medicament_id, latitude, longitude)
    select distinct u.id,
           round(p_latitude::numeric, 2)::double precision,
           round(p_longitude::numeric, 2)::double precision
      from unnest(p_medicament_ids) as u(id)
     where not exists (select 1 from base b where b.med_id = u.id and b.dispo > 0)
    returning 1
  )
  select b.id, b.nom, b.adresse, b.latitude, b.longitude, b.telephone,
         b.conventionnee_cnam, b.accepte_tpe, b.acces_pmr,
         round(b.d::numeric, 1)::double precision, b.ouverte, b.med_id,
         case when b.dispo = 0 then 'indisponible'              -- ordre de priorité de RG22
              when b.perime then 'a_confirmer'
              when b.dispo <= b.seuil then 'quantite_limitee'
              else 'disponible' end,
         b.prix::numeric
    from base b
   order by b.d, b.nom, b.med_id;
end $$;

-- ========== MES RÉSERVATIONS (le client n'a aucun accès direct à pharmacie ni medicament) ==========
create or replace function public.lire_mes_reservations() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.cree_le desc), '[]'::jsonb)
  from (
    select r.id, r.statut, r.motif, r.motif_annulation, r.cree_le, r.expire_le,
           r.confirmee_le, r.retrait_limite_le, r.retiree_le,
           jsonb_build_object('id', ph.id, 'nom', ph.nom, 'adresse', ph.adresse,
                              'telephone', ph.telephone, 'latitude', ph.latitude,
                              'longitude', ph.longitude) as pharmacie,
           (select coalesce(jsonb_agg(jsonb_build_object(
                     'id', rl.id, 'medicament_id', m.id, 'nom', m.nom_commercial, 'dci', m.dci,
                     'dosage', m.dosage, 'sur_ordonnance', m.sur_ordonnance,
                     'quantite', rl.quantite, 'quantite_retiree', rl.quantite_retiree,
                     'prix_unitaire', rl.prix_unitaire, 'statut', rl.statut,
                     'motif_refus', rl.motif_refus) order by m.nom_commercial), '[]'::jsonb)
              from public.reservation_ligne rl
              join public.medicament m on m.id = rl.medicament_id
             where rl.reservation_id = r.id) as lignes
      from public.reservation r
      join public.pharmacie ph on ph.id = r.pharmacie_id
     where r.client_id = auth.uid()
     order by r.cree_le desc
     limit 100
  ) x
$$;

revoke all on function public.rechercher_medicaments, public.rechercher_pharmacies,
  public.lire_mes_reservations from public, anon, authenticated;
grant execute on function public.rechercher_medicaments, public.rechercher_pharmacies,
  public.lire_mes_reservations to authenticated;

-- ========== DONNÉES DE RÉFÉRENCE ==========
insert into public.specialite (nom) values
  ('Médecine générale'), ('Cardiologie'), ('Dermatologie'), ('Pédiatrie'),
  ('Gynécologie-obstétrique'), ('Ophtalmologie'), ('ORL'), ('Pneumologie'),
  ('Gastro-entérologie'), ('Endocrinologie'), ('Neurologie'), ('Rhumatologie'),
  ('Urologie'), ('Psychiatrie'), ('Orthopédie')
on conflict (nom) do nothing;

insert into public.classe_therapeutique (nom) values
  ('Antalgiques et antipyrétiques'), ('Anti-inflammatoires'), ('Antibiotiques'),
  ('Antidiabétiques'), ('Antihypertenseurs'), ('Antiasthmatiques'),
  ('Antihistaminiques'), ('Gastro-protecteurs'), ('Vitamines et minéraux'),
  ('Antifongiques')
on conflict (nom) do nothing;

-- Catalogue de démonstration. ATTENTION : codes-barres FICTIFS et colonne
-- « sur ordonnance » à vérifier une fois avant la mise en production (EF3.4).
insert into public.medicament
  (nom_commercial, dci, dosage, forme, conditionnement, laboratoire, code_barres, sur_ordonnance, classe_id)
select v.nom, v.dci, v.dosage, v.forme, v.cond, v.labo, v.cb, v.ord, c.id
from (values
  ('Paracétamol 500 mg',       'Paracétamol',          '500 mg',  'Comprimé',  'Boîte de 16',  'Démo', '6190000000011', false, 'Antalgiques et antipyrétiques'),
  ('Paracétamol 1 g',          'Paracétamol',          '1 g',     'Comprimé',  'Boîte de 8',   'Démo', '6190000000028', false, 'Antalgiques et antipyrétiques'),
  ('Aspirine 500 mg',          'Acide acétylsalicylique','500 mg','Comprimé',  'Boîte de 20',  'Démo', '6190000000035', false, 'Antalgiques et antipyrétiques'),
  ('Ibuprofène 400 mg',        'Ibuprofène',           '400 mg',  'Comprimé',  'Boîte de 20',  'Démo', '6190000000042', false, 'Anti-inflammatoires'),
  ('Diclofénac 50 mg',         'Diclofénac',           '50 mg',   'Comprimé',  'Boîte de 30',  'Démo', '6190000000059', true,  'Anti-inflammatoires'),
  ('Amoxicilline 1 g',         'Amoxicilline',         '1 g',     'Comprimé',  'Boîte de 12',  'Démo', '6190000000066', true,  'Antibiotiques'),
  ('Amoxicilline/Acide clavulanique 1 g','Amoxicilline + acide clavulanique','1 g/125 mg','Comprimé','Boîte de 12','Démo','6190000000073', true, 'Antibiotiques'),
  ('Azithromycine 500 mg',     'Azithromycine',        '500 mg',  'Comprimé',  'Boîte de 3',   'Démo', '6190000000080', true,  'Antibiotiques'),
  ('Metformine 850 mg',        'Metformine',           '850 mg',  'Comprimé',  'Boîte de 60',  'Démo', '6190000000097', true,  'Antidiabétiques'),
  ('Amlodipine 5 mg',          'Amlodipine',           '5 mg',    'Comprimé',  'Boîte de 30',  'Démo', '6190000000103', true,  'Antihypertenseurs'),
  ('Salbutamol 100 µg',        'Salbutamol',           '100 µg',  'Spray',     'Flacon de 200 doses','Démo','6190000000110', true, 'Antiasthmatiques'),
  ('Cétirizine 10 mg',         'Cétirizine',           '10 mg',   'Comprimé',  'Boîte de 20',  'Démo', '6190000000127', false, 'Antihistaminiques'),
  ('Loratadine 10 mg',         'Loratadine',           '10 mg',   'Comprimé',  'Boîte de 20',  'Démo', '6190000000134', false, 'Antihistaminiques'),
  ('Oméprazole 20 mg',         'Oméprazole',           '20 mg',   'Gélule',    'Boîte de 14',  'Démo', '6190000000141', false, 'Gastro-protecteurs'),
  ('Vitamine C 500 mg',        'Acide ascorbique',     '500 mg',  'Comprimé',  'Boîte de 30',  'Démo', '6190000000158', false, 'Vitamines et minéraux'),
  ('Vitamine D3 200 000 UI',   'Cholécalciférol',      '200 000 UI','Ampoule', 'Boîte de 1',   'Démo', '6190000000165', false, 'Vitamines et minéraux'),
  ('Fer 80 mg',                'Sulfate ferreux',      '80 mg',   'Comprimé',  'Boîte de 30',  'Démo', '6190000000172', false, 'Vitamines et minéraux'),
  ('Fluconazole 150 mg',       'Fluconazole',          '150 mg',  'Gélule',    'Boîte de 1',   'Démo', '6190000000189', true,  'Antifongiques')
) as v(nom, dci, dosage, forme, cond, labo, cb, ord, classe)
left join public.classe_therapeutique c on c.nom = v.classe
on conflict (code_barres) do nothing;