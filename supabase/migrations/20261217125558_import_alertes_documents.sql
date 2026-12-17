-- ========== IMPORT DE STOCK (fichier lu par l'application, envoyé en lignes) ==========
-- Ligne : {"code_barres": "...", "numero_lot": "...", "date_expiration": "2027-05-31", "quantite": 12, "prix": 4.5}
-- Interne : applique UNE ligne ou lève une erreur (code lisible). Source des mouvements : « import ».
create or replace function public.import_ligne_stock(
  p_pharmacie uuid, p_auteur uuid, p_cb text, p_lot text, p_date date,
  p_qte int, p_prix numeric, p_delai int
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_aujourdhui date := (now() at time zone 'Africa/Tunis')::date;
  v_med uuid; v_stock uuid; v_lot uuid; v_bloque boolean;
begin
  if p_qte is null or p_qte <= 0 then raise exception 'quantite_invalide'; end if;
  if coalesce(trim(p_lot), '') = '' then raise exception 'numero_lot_obligatoire'; end if;
  if p_date is null or p_date < v_aujourdhui then raise exception 'date_expiration_passee'; end if;
  if p_prix is not null and p_prix <= 0 then raise exception 'prix_invalide'; end if;

  select id into v_med from public.medicament where code_barres = trim(p_cb);
  if not found then raise exception 'code_barres_inconnu'; end if;

  select id into v_stock from public.stock_pharmacie
   where pharmacie_id = p_pharmacie and medicament_id = v_med for update;
  if v_stock is null then
    if p_prix is null then raise exception 'prix_requis'; end if;      -- RG66
    insert into public.stock_pharmacie (pharmacie_id, medicament_id, prix)
    values (p_pharmacie, v_med, p_prix)
    on conflict (pharmacie_id, medicament_id) do nothing
    returning id into v_stock;
    if v_stock is null then
      select id into v_stock from public.stock_pharmacie
       where pharmacie_id = p_pharmacie and medicament_id = v_med for update;
    end if;
  elsif p_prix is not null then
    update public.stock_pharmacie set prix = p_prix where id = v_stock;
  end if;

  -- même numéro de lot avec une autre date : on ne devine pas, le pharmacien tranche (RG31)
  if not exists (select 1 from public.lot where stock_id = v_stock
                    and numero_lot = trim(p_lot) and date_expiration = p_date)
     and exists (select 1 from public.lot where stock_id = v_stock
                    and numero_lot = trim(p_lot) and date_expiration <> p_date) then
    raise exception 'date_differente';
  end if;

  v_bloque := p_date <= v_aujourdhui + coalesce(p_delai, 15);
  insert into public.lot (stock_id, numero_lot, date_expiration, quantite, bloque_auto, motif_blocage)
  values (v_stock, trim(p_lot), p_date, p_qte, v_bloque, case when v_bloque then 'expiration_proche' end)
  on conflict (stock_id, numero_lot, date_expiration)
  do update set quantite = public.lot.quantite + excluded.quantite
  returning id into v_lot;

  insert into public.mouvement_stock (stock_id, lot_id, type, quantite, source, auteur_id)
  values (v_stock, v_lot, 'entree', p_qte, 'import', p_auteur);
end $$;

-- p_apercu = true : exécute tout puis ANNULE (l'aperçu est donc identique au résultat réel).
-- p_apercu = false : applique les lignes valides, signale les autres. Lignes en erreur = ignorées.
create or replace function public.importer_stock(p_nom_fichier text, p_lignes jsonb, p_apercu boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_delai int; v_n int; v_l record; v_ok int := 0; v_nb_err int := 0;
  v_err jsonb := '[]'::jsonb; v_import uuid; v_statut public.statut_import_stock;
  v_date date; v_qte int; v_prix numeric; v_msg text;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  if p_lignes is null or jsonb_typeof(p_lignes) <> 'array' then
    return jsonb_build_object('code', 'fichier_invalide');
  end if;
  v_n := jsonb_array_length(p_lignes);
  if v_n not between 1 and 2000 then
    return jsonb_build_object('code', 'fichier_invalide', 'max_lignes', 2000);
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_ph::text, 5));        -- un import à la fois
  select delai_blocage_auto_j into v_delai from public.parametre_pharmacie where pharmacie_id = v_ph;

  begin
    for v_l in
      select e.ord, e.val ->> 'code_barres' as cb, e.val ->> 'numero_lot' as lot,
             e.val ->> 'date_expiration' as d, e.val ->> 'quantite' as q, e.val ->> 'prix' as p
        from jsonb_array_elements(p_lignes) with ordinality as e(val, ord)
       order by e.ord
    loop
      begin
        v_date := nullif(trim(v_l.d), '')::date;
        v_qte := nullif(trim(v_l.q), '')::int;
        v_prix := nullif(trim(v_l.p), '')::numeric;
        perform public.import_ligne_stock(v_ph, auth.uid(), v_l.cb, v_l.lot, v_date, v_qte, v_prix, v_delai);
        v_ok := v_ok + 1;
      exception when others then
        v_nb_err := v_nb_err + 1;
        v_msg := case when sqlerrm in ('code_barres_inconnu', 'prix_requis', 'date_differente',
                                       'date_expiration_passee', 'quantite_invalide',
                                       'numero_lot_obligatoire', 'prix_invalide')
                      then sqlerrm else 'ligne_invalide' end;
        if jsonb_array_length(v_err) < 500 then
          v_err := v_err || jsonb_build_object('ligne', v_l.ord, 'code_barres', v_l.cb, 'message', v_msg);
        end if;
      end;
    end loop;
    if p_apercu then raise exception 'rollback_apercu'; end if;
  exception when others then
    if sqlerrm <> 'rollback_apercu' then raise; end if;
  end;

  if not p_apercu and v_ok > 0 then
    update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  end if;
  v_statut := case when p_apercu then 'apercu'::public.statut_import_stock
                   when v_ok > 0 then 'importe'::public.statut_import_stock
                   else 'echec'::public.statut_import_stock end;
  insert into public.import_stock (pharmacie_id, auteur_id, nom_fichier, statut, nb_lignes, nb_reussites, nb_erreurs)
  values (v_ph, auth.uid(), coalesce(nullif(left(trim(p_nom_fichier), 200), ''), 'import'),
          v_statut, v_n, v_ok, v_nb_err)
  returning id into v_import;
  insert into public.import_stock_erreur (import_id, numero_ligne, code_barres, message)
  select v_import, (x ->> 'ligne')::int, x ->> 'code_barres', x ->> 'message'
    from jsonb_array_elements(v_err) as x;

  return jsonb_build_object('code', 'ok', 'import_id', v_import, 'statut', v_statut,
    'nb_lignes', v_n, 'nb_reussites', v_ok, 'nb_erreurs', v_nb_err,
    'erreurs', (select coalesce(jsonb_agg(x), '[]'::jsonb)
                  from (select x from jsonb_array_elements(v_err) as x limit 50) t));
end $$;

-- ========== ALERTES : marquer comme lues ==========
create or replace function public.marquer_alertes_lues(p_ids uuid[] default null)
returns int language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_n int;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  update public.alerte set etat = 'lue'
   where pharmacie_id = v_ph and etat = 'ouverte' and (p_ids is null or id = any (p_ids));
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Une alerte liée à un lot se résout d'elle-même quand le lot est vide (tâche quotidienne)
create or replace function public.resoudre_alertes_lots() returns void
language sql security definer set search_path = '' as $$
  update public.alerte a set etat = 'resolue', resolue_le = now()
    from public.lot l
   where a.lot_id = l.id and a.etat <> 'resolue' and l.quantite = 0
$$;
select cron.schedule('resoudre-alertes-lots', '20 3 * * *', $$select public.resoudre_alertes_lots()$$);

-- ========== DEMANDES NON SATISFAITES (agrégat anonyme autour de ma pharmacie) ==========
create or replace function public.demandes_non_satisfaites()
returns table (medicament_id uuid, nom_commercial text, dci text, dosage text, nb_recherches int)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_ph uuid := public.ma_pharmacie_id(); v_pos record; v_param record;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select latitude, longitude into v_pos from public.pharmacie where id = v_ph;
  select fenetre_demande_j, rayon_demande_km into v_param
    from public.parametre_pharmacie where pharmacie_id = v_ph;
  return query
  select m.id, m.nom_commercial, m.dci, m.dosage, count(*)::int
    from public.recherche_sans_resultat r
    join public.medicament m on m.id = r.medicament_id
   where r.date >= (now() at time zone 'Africa/Tunis')::date - v_param.fenetre_demande_j
     and public.distance_km(r.latitude, r.longitude, v_pos.latitude, v_pos.longitude) <= v_param.rayon_demande_km
     and not exists (select 1 from public.stock_pharmacie s
                       join public.v_stock_pharmacie v on v.stock_id = s.id
                      where s.pharmacie_id = v_ph and s.medicament_id = m.id and v.disponible > 0)
   group by m.id, m.nom_commercial, m.dci, m.dosage
   order by count(*) desc, m.nom_commercial
   limit 50;
end $$;

-- ========== DOCUMENTS : bucket privé + enregistrement + lecture tracée ==========
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents-patients', 'documents-patients', false, 10485760,
        array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do nothing;

-- Dépôt et suppression : seulement dans son propre dossier « <mon id>/... ». Aucune lecture directe :
-- les fichiers se lisent par lien signé de courte durée, après contrôle par lire_document.
create policy documents_depot on storage.objects for insert to authenticated
  with check (bucket_id = 'documents-patients' and (storage.foldername(name))[1] = auth.uid()::text);
create policy documents_suppression on storage.objects for delete to authenticated
  using (bucket_id = 'documents-patients' and (storage.foldername(name))[1] = auth.uid()::text);

-- Après l'envoi du fichier : le client (document du dossier) ou le médecin (pièce jointe d'une consultation)
-- l'enregistre. Taille et type viennent du stockage, pas de l'application.
create or replace function public.enregistrer_document(
  p_chemin text, p_categorie public.categorie_document default null, p_consultation_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_role public.role_profil := public.mon_role();
  v_client uuid; v_obj record; v_id uuid;
begin
  if v_uid is null then raise exception 'non_authentifie'; end if;
  if coalesce(p_chemin, '') = '' or char_length(p_chemin) > 300
     or split_part(p_chemin, '/', 1) <> v_uid::text then
    return jsonb_build_object('code', 'chemin_invalide');
  end if;

  if v_role = 'client' then
    if p_consultation_id is not null then return jsonb_build_object('code', 'consultation_interdite'); end if;
    v_client := v_uid;
  elsif v_role = 'medecin' then
    select client_id into v_client from public.consultation
     where id = p_consultation_id and medecin_id = v_uid;
    if not found then return jsonb_build_object('code', 'consultation_introuvable'); end if;
  else
    raise exception 'role_invalide';
  end if;

  select (metadata ->> 'size')::bigint as taille, metadata ->> 'mimetype' as mime into v_obj
    from storage.objects where bucket_id = 'documents-patients' and name = p_chemin;
  if not found then return jsonb_build_object('code', 'fichier_introuvable'); end if;
  if v_obj.mime not in ('application/pdf', 'image/jpeg', 'image/png') then
    return jsonb_build_object('code', 'type_invalide');
  end if;
  if v_obj.taille is null or v_obj.taille <= 0 or v_obj.taille > 10485760 then
    return jsonb_build_object('code', 'taille_invalide');
  end if;

  begin
    insert into public.document_patient
      (client_id, depose_par, consultation_id, categorie, chemin_storage, type_mime, taille_octets)
    values (v_client, v_uid, p_consultation_id,
            case when p_consultation_id is null then coalesce(p_categorie, 'autre') end,
            p_chemin, v_obj.mime, v_obj.taille)
    returning id into v_id;
  exception when unique_violation then
    return jsonb_build_object('code', 'deja_enregistre');
  end;
  insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
  values (v_id, v_client, v_uid, 'depot');
  return jsonb_build_object('code', 'ok', 'document_id', v_id);
end $$;

-- Autorise la lecture et renvoie le chemin ; l'Edge Function crée ensuite un lien signé de courte durée.
-- Dossier : le patient, ou un professionnel « dossier_complet ». Pièce jointe : le médecin auteur.
create or replace function public.lire_document(p_document_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_d record; v_ok boolean;
begin
  if v_uid is null then raise exception 'non_authentifie'; end if;
  select id, client_id, consultation_id, chemin_storage, type_mime into v_d
    from public.document_patient where id = p_document_id;
  if not found then raise exception 'document_introuvable'; end if;

  if v_d.consultation_id is null then
    v_ok := v_uid = v_d.client_id or public.a_acces_dossier(v_d.client_id, 'dossier_complet');
  else
    v_ok := exists (select 1 from public.consultation c
                     where c.id = v_d.consultation_id and c.medecin_id = v_uid);
  end if;
  if not v_ok then raise exception 'acces_refuse'; end if;

  if v_uid <> v_d.client_id then                     -- l'accès d'un tiers est tracé, pas celui du patient
    insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
    values (v_d.id, v_d.client_id, v_uid, 'consultation');
  end if;
  return jsonb_build_object('code', 'ok', 'chemin', v_d.chemin_storage, 'type_mime', v_d.type_mime);
end $$;

-- Suppression d'un document que j'ai moi-même déposé ; l'application supprime ensuite le fichier
create or replace function public.supprimer_document(p_document_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_d record;
begin
  select id, client_id, chemin_storage into v_d
    from public.document_patient where id = p_document_id and depose_par = auth.uid() for update;
  if not found then return jsonb_build_object('code', 'document_introuvable'); end if;
  insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
  values (v_d.id, v_d.client_id, auth.uid(), 'suppression');
  delete from public.document_patient where id = v_d.id;
  return jsonb_build_object('code', 'ok', 'chemin', v_d.chemin_storage);
end $$;

-- Droits
revoke all on function public.import_ligne_stock, public.importer_stock, public.marquer_alertes_lues,
  public.resoudre_alertes_lots, public.demandes_non_satisfaites, public.enregistrer_document,
  public.lire_document, public.supprimer_document from public, anon, authenticated;
grant execute on function public.importer_stock, public.marquer_alertes_lues,
  public.demandes_non_satisfaites, public.enregistrer_document, public.lire_document,
  public.supprimer_document to authenticated;