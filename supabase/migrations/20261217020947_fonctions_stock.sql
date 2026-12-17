-- Ajout d'une fiche au catalogue partagé (RG59) : pharmacien seulement
create or replace function public.ajouter_medicament(
  p_nom_commercial text, p_dci text, p_dosage text, p_forme text,
  p_conditionnement text, p_laboratoire text, p_code_barres text,
  p_sur_ordonnance boolean,                    -- obligatoire, sans valeur par défaut
  p_classe_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if public.mon_role() is distinct from 'pharmacien' then raise exception 'non_pharmacien'; end if;
  if p_sur_ordonnance is null then raise exception 'sur_ordonnance_obligatoire'; end if;
  if coalesce(trim(p_nom_commercial), '') = '' or coalesce(trim(p_dci), '') = ''
     or coalesce(trim(p_code_barres), '') = '' then
    raise exception 'donnees_invalides';
  end if;

  select id into v_id from public.medicament where code_barres = trim(p_code_barres);
  if found then                                  -- doublon : on renvoie la fiche existante
    return jsonb_build_object('code', 'deja_existant', 'id', v_id);
  end if;

  insert into public.medicament (nom_commercial, dci, dosage, forme, conditionnement,
                                 laboratoire, code_barres, sur_ordonnance, classe_id, cree_par)
  values (trim(p_nom_commercial), trim(p_dci), p_dosage, p_forme, p_conditionnement,
          p_laboratoire, trim(p_code_barres), p_sur_ordonnance, p_classe_id, auth.uid())
  returning id into v_id;
  return jsonb_build_object('code', 'ok', 'id', v_id);
end $$;

-- Réception d'un lot par scan (RG1 à RG5, RG31, RG66)
create or replace function public.receptionner_lot(
  p_code_barres text, p_numero_lot text, p_date_expiration date, p_quantite int,
  p_prix numeric default null,                 -- obligatoire à la première réception du produit
  p_forcer_lot_distinct boolean default false  -- RG31 : créer un lot distinct malgré une date différente
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_aujourdhui date := (now() at time zone 'Africa/Tunis')::date;
  v_med uuid; v_stock uuid; v_lot uuid; v_autre_date date; v_delai int; v_bloque boolean;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  if p_quantite is null or p_quantite <= 0 then raise exception 'quantite_invalide'; end if;      -- RG4
  if coalesce(trim(p_numero_lot), '') = '' then raise exception 'numero_lot_obligatoire'; end if;
  if p_date_expiration is null or p_date_expiration < v_aujourdhui then
    raise exception 'date_expiration_passee';                                                    -- RG3
  end if;

  select id into v_med from public.medicament where code_barres = trim(p_code_barres);
  if not found then return jsonb_build_object('code', 'code_barres_inconnu'); end if;

  -- ligne de stock : le prix est obligatoire à la première réception (RG66)
  select id into v_stock from public.stock_pharmacie
   where pharmacie_id = v_ph and medicament_id = v_med for update;
  if v_stock is null then
    if p_prix is null or p_prix <= 0 then return jsonb_build_object('code', 'prix_requis'); end if;
    insert into public.stock_pharmacie (pharmacie_id, medicament_id, prix)
    values (v_ph, v_med, p_prix)
    on conflict (pharmacie_id, medicament_id) do nothing
    returning id into v_stock;
    if v_stock is null then                      -- créée entre-temps par un autre appel
      select id into v_stock from public.stock_pharmacie
       where pharmacie_id = v_ph and medicament_id = v_med for update;
    end if;
  elsif p_prix is not null then
    if p_prix <= 0 then raise exception 'prix_invalide'; end if;
    update public.stock_pharmacie set prix = p_prix where id = v_stock;
  end if;

  -- RG31 : même numéro de lot avec une autre date d'expiration -> avertissement
  if not p_forcer_lot_distinct and not exists (
       select 1 from public.lot where stock_id = v_stock
          and numero_lot = trim(p_numero_lot) and date_expiration = p_date_expiration) then
    select date_expiration into v_autre_date from public.lot
     where stock_id = v_stock and numero_lot = trim(p_numero_lot)
       and date_expiration <> p_date_expiration limit 1;
    if found then
      return jsonb_build_object('code', 'date_differente', 'date_existante', v_autre_date);
    end if;
  end if;

  -- un lot reçu dans les jours qui précèdent son expiration est bloqué dès la réception
  select delai_blocage_auto_j into v_delai from public.parametre_pharmacie where pharmacie_id = v_ph;
  v_bloque := p_date_expiration <= v_aujourdhui + coalesce(v_delai, 15);

  -- RG1 / RG2 : lot identique -> quantités additionnées, sinon nouveau lot
  insert into public.lot (stock_id, numero_lot, date_expiration, quantite, bloque_auto, motif_blocage)
  values (v_stock, trim(p_numero_lot), p_date_expiration, p_quantite, v_bloque,
          case when v_bloque then 'expiration_proche' end)
  on conflict (stock_id, numero_lot, date_expiration)
  do update set quantite = public.lot.quantite + excluded.quantite
  returning id into v_lot;

  insert into public.mouvement_stock (stock_id, lot_id, type, quantite, source, auteur_id)   -- RG5
  values (v_stock, v_lot, 'entree', p_quantite, 'scan', auth.uid());

  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok', 'stock_id', v_stock, 'lot_id', v_lot, 'lot_bloque', v_bloque);
end $$;

-- Ajustement avec motif (casse, perte, erreur, inventaire, retour fournisseur)
create or replace function public.ajuster_stock(
  p_lot_id uuid, p_delta int, p_motif text,
  p_type public.type_mouvement_stock default 'correction'
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_lot record;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  if p_delta is null or p_delta = 0 then raise exception 'quantite_invalide'; end if;
  if coalesce(trim(p_motif), '') = '' then raise exception 'motif_obligatoire'; end if;
  if p_type not in ('correction','perte','retour_fournisseur') then raise exception 'type_invalide'; end if;

  select l.id, l.stock_id, l.quantite into v_lot
    from public.lot l join public.stock_pharmacie s on s.id = l.stock_id
   where l.id = p_lot_id and s.pharmacie_id = v_ph for update of l;
  if not found then raise exception 'lot_introuvable'; end if;
  if v_lot.quantite + p_delta < 0 then raise exception 'quantite_negative'; end if;

  update public.lot set quantite = quantite + p_delta where id = p_lot_id;
  insert into public.mouvement_stock (stock_id, lot_id, type, quantite, source, motif, auteur_id)
  values (v_lot.stock_id, p_lot_id, p_type, p_delta, 'manuel', trim(p_motif), auth.uid());
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok');
end $$;

-- Blocage manuel d'un lot (rappel fabricant) ; le blocage automatique n'est pas levable
create or replace function public.bloquer_lot(p_lot_id uuid, p_bloquer boolean, p_motif text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_auto boolean;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select l.bloque_auto into v_auto
    from public.lot l join public.stock_pharmacie s on s.id = l.stock_id
   where l.id = p_lot_id and s.pharmacie_id = v_ph for update of l;
  if not found then raise exception 'lot_introuvable'; end if;
  if not p_bloquer and v_auto then raise exception 'blocage_auto_non_levable'; end if;
  update public.lot
     set bloque_manuel = p_bloquer,
         motif_blocage = case when p_bloquer then coalesce(nullif(trim(p_motif), ''), 'rappel_fabricant')
                              else motif_blocage end
   where id = p_lot_id;
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok');
end $$;

revoke all on function public.ajouter_medicament, public.receptionner_lot,
  public.ajuster_stock, public.bloquer_lot from public, anon, authenticated;
grant execute on function public.ajouter_medicament, public.receptionner_lot,
  public.ajuster_stock, public.bloquer_lot to authenticated;