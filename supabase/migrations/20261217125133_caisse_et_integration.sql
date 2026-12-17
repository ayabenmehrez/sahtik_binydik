-- ========== OUTILS INTERNES ==========

-- Sortie de stock par lots, le plus proche de l'expiration d'abord (FEFO), un mouvement par lot
create or replace function public.sortir_stock(
  p_stock_id uuid, p_quantite int, p_source public.source_mouvement_stock,
  p_operation uuid, p_evenement uuid, p_auteur uuid
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_lot record; v_reste int := p_quantite; v_prise int;
  v_aujourdhui date := (now() at time zone 'Africa/Tunis')::date;
begin
  for v_lot in
    select id, quantite from public.lot
     where stock_id = p_stock_id and quantite > 0
       and not bloque_manuel and not bloque_auto and date_expiration >= v_aujourdhui
     order by date_expiration, id for update
  loop
    exit when v_reste <= 0;
    v_prise := least(v_lot.quantite, v_reste);
    update public.lot set quantite = quantite - v_prise where id = v_lot.id;
    insert into public.mouvement_stock
      (stock_id, lot_id, type, quantite, source, auteur_id, operation_id, evenement_id)
    values (p_stock_id, v_lot.id, 'vente', -v_prise, p_source, p_auteur, p_operation, p_evenement);
    v_reste := v_reste - v_prise;
  end loop;
  if v_reste > 0 then raise exception 'stock_insuffisant'; end if;
end $$;

-- RG54 : une vente au comptoir ou en caisse l'emporte sur les réservations NON confirmées.
-- Les lignes en attente (les plus récentes d'abord) sont refusées « vendu_comptoir » tant que le stock
-- ne peut plus les couvrir. Les réservations confirmées ne sont jamais touchées ici.
create or replace function public.liberer_stock_pour_vente(p_stock_id uuid, p_quantite int)
returns void language plpgsql security definer set search_path = '' as $$
declare v_phys int; v_res int; v_l record;
begin
  loop
    select physique, reserve into v_phys, v_res
      from public.v_stock_pharmacie where stock_id = p_stock_id;
    exit when v_res <= v_phys - p_quantite;

    select rl.id as ligne_id, rl.reservation_id, r.client_id into v_l
      from public.reservation_ligne rl join public.reservation r on r.id = rl.reservation_id
     where rl.stock_id = p_stock_id and rl.statut = 'en_attente' and r.statut = 'en_attente'
     order by r.cree_le desc limit 1
       for update of rl, r;
    exit when not found;

    update public.reservation_ligne set statut = 'refusee', motif_refus = 'vendu_comptoir'
     where id = v_l.ligne_id;

    if exists (select 1 from public.reservation_ligne
                where reservation_id = v_l.reservation_id and statut in ('en_attente', 'confirmee')) then
      perform public.notifier(v_l.client_id, 'reservation_modifiee', 'reservation', v_l.reservation_id,
         '{}'::jsonb,
         (select count(*) from public.reservation_ligne
           where reservation_id = v_l.reservation_id and statut = 'refusee')::int);
    else
      update public.reservation set statut = 'refusee', motif = 'vendu_comptoir'
       where id = v_l.reservation_id;
      perform public.notifier(v_l.client_id, 'reservation_refusee', 'reservation', v_l.reservation_id);
    end if;
  end loop;
end $$;

-- ========== VENTE AU COMPTOIR (pharmacien, par scan) ==========
-- p_lignes : [{"code_barres": "...", "quantite": 2}, ...]
-- Limite : stock physique moins ce qui est promis par des réservations CONFIRMÉES.
create or replace function public.vente_comptoir(p_lignes jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_ph uuid := public.ma_pharmacie_id();
  v_n int; v_nd int; v_bad int;
  v_l record; v_x record; v_ko jsonb := '[]'::jsonb; v_items jsonb := '[]'::jsonb;
  v_op uuid; v_total numeric := 0;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;

  begin
    select count(*), count(distinct trim(l.code_barres)),
           count(*) filter (where coalesce(trim(l.code_barres), '') = '' or l.quantite is null or l.quantite < 1)
      into v_n, v_nd, v_bad
      from jsonb_to_recordset(p_lignes) as l(code_barres text, quantite int);
  exception when others then
    return jsonb_build_object('code', 'panier_invalide');
  end;
  if v_n not between 1 and 50 or v_n <> v_nd or v_bad > 0 then
    return jsonb_build_object('code', 'panier_invalide');
  end if;

  -- verrou des lignes de stock dans un ordre fixe
  perform 1 from public.stock_pharmacie s join public.medicament m on m.id = s.medicament_id
   where s.pharmacie_id = v_ph
     and m.code_barres in (select trim(l.code_barres)
                             from jsonb_to_recordset(p_lignes) as l(code_barres text, quantite int))
   order by s.id for update of s;

  for v_l in
    select trim(l.code_barres) as cb, l.quantite as qte, m.id as med_id, s.id as stock_id, s.prix,
           coalesce(v.disponible_comptoir, 0) as dispo
      from jsonb_to_recordset(p_lignes) as l(code_barres text, quantite int)
      left join public.medicament m on m.code_barres = trim(l.code_barres)
      left join public.stock_pharmacie s on s.pharmacie_id = v_ph and s.medicament_id = m.id
      left join public.v_stock_pharmacie v on v.stock_id = s.id
  loop
    if v_l.med_id is null then
      v_ko := v_ko || jsonb_build_object('code_barres', v_l.cb, 'statut', 'code_barres_inconnu');
    elsif v_l.stock_id is null or v_l.qte > v_l.dispo then
      v_ko := v_ko || jsonb_build_object('code_barres', v_l.cb, 'statut', 'stock_insuffisant',
                                         'disponible', v_l.dispo);
    else
      v_items := v_items || jsonb_build_object('stock_id', v_l.stock_id, 'qte', v_l.qte, 'prix', v_l.prix);
    end if;
  end loop;
  if jsonb_array_length(v_ko) > 0 then
    return jsonb_build_object('code', 'refuse', 'lignes', v_ko);       -- tout ou rien
  end if;

  insert into public.operation_vente (pharmacie_id, auteur_id, source)
  values (v_ph, auth.uid(), 'scan') returning id into v_op;

  for v_x in
    select * from jsonb_to_recordset(v_items) as x(stock_id uuid, qte int, prix numeric)
     order by x.stock_id
  loop
    perform public.liberer_stock_pour_vente(v_x.stock_id, v_x.qte);
    perform public.sortir_stock(v_x.stock_id, v_x.qte, 'scan', v_op, null, auth.uid());
    v_total := v_total + v_x.prix * v_x.qte;
  end loop;

  update public.operation_vente set total = v_total where id = v_op;
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok', 'operation_id', v_op, 'total', v_total);
end $$;

-- ========== ANNULATION D'UNE VENTE (dans le délai réglé, ventes du comptoir seulement) ==========
create or replace function public.annuler_vente(p_operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_op record; v_delai int; v_m record;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select id, source, cree_le, annulee_le into v_op
    from public.operation_vente where id = p_operation_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'vente_introuvable'; end if;
  if v_op.annulee_le is not null or v_op.source not in ('scan', 'manuel') then
    return jsonb_build_object('code', 'non_annulable');
  end if;
  select delai_annulation_vente_s into v_delai from public.parametre_pharmacie where pharmacie_id = v_ph;
  if now() > v_op.cree_le + make_interval(secs => v_delai) then
    return jsonb_build_object('code', 'delai_depasse');
  end if;

  for v_m in
    select id, stock_id, lot_id, quantite from public.mouvement_stock
     where operation_id = v_op.id and type = 'vente' order by stock_id, id
  loop
    update public.lot set quantite = quantite - v_m.quantite where id = v_m.lot_id;   -- quantite < 0 : on remet
    insert into public.mouvement_stock
      (stock_id, lot_id, type, quantite, source, auteur_id, operation_id, mouvement_origine_id)
    values (v_m.stock_id, v_m.lot_id, 'annulation_vente', -v_m.quantite, v_op.source,
            auth.uid(), v_op.id, v_m.id);
  end loop;
  update public.operation_vente set annulee_le = now() where id = v_op.id;
  update public.pharmacie set derniere_maj_stock = now() where id = v_ph;
  return jsonb_build_object('code', 'ok');
end $$;

-- ========== CLÉ D'API DE LA CAISSE ==========
-- La clé n'est affichée qu'UNE fois (à la génération) ; seul son hachage SHA-256 est conservé.
create or replace function public.regenerer_cle_api() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_cle text;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  v_cle := 'hc_' || replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  update public.pharmacie
     set api_key_hash = encode(sha256(convert_to(v_cle, 'UTF8')), 'hex'),
         api_key_prefixe = left(v_cle, 11),
         api_key_generee_le = now()
   where id = v_ph;
  return jsonb_build_object('code', 'ok', 'cle', v_cle, 'prefixe', left(v_cle, 11));
end $$;

-- Rôle de service seulement (Edge Function d'intégration) : clé -> identifiant de pharmacie
create or replace function public.verifier_cle_api(p_cle text) returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.pharmacie
   where active and api_key_hash is not null
     and api_key_hash = encode(sha256(convert_to(trim(p_cle), 'UTF8')), 'hex')
$$;

-- ========== ÉVÉNEMENTS DE CAISSE ==========
-- Un événement = une ligne vendue en caisse (code-barres + quantité), identifié par event_id.
-- La marchandise est déjà partie : on décrémente quand c'est possible, sinon on signale à corriger.
create or replace function public.traiter_ligne_caisse(p_evenement_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_e record; v_med uuid; v_stock record; v_phys int; v_comptoir int; v_op uuid; v_res uuid;
  v_type public.type_evenement_integration; v_statut public.statut_evenement_integration := 'valide';
  v_stock_id uuid;
begin
  select * into v_e from public.evenement_integration where id = p_evenement_id for update;
  select id into v_med from public.medicament where code_barres = v_e.code_barres;

  if v_med is null then
    v_type := 'code_barres_inconnu'; v_statut := 'a_corriger';
  else
    select s.id, s.prix into v_stock from public.stock_pharmacie s
     where s.pharmacie_id = v_e.pharmacie_id and s.medicament_id = v_med for update;
    if not found then
      v_type := 'stock_insuffisant'; v_statut := 'a_corriger';
    else
      v_stock_id := v_stock.id;
      select physique, disponible_comptoir into v_phys, v_comptoir
        from public.v_stock_pharmacie where stock_id = v_stock.id;
      if v_phys < v_e.quantite then
        v_type := 'stock_insuffisant'; v_statut := 'a_corriger';
      else
        perform public.liberer_stock_pour_vente(v_stock.id, v_e.quantite);          -- RG54
        insert into public.operation_vente (pharmacie_id, source, total)
        values (v_e.pharmacie_id, 'caisse', v_stock.prix * v_e.quantite) returning id into v_op;
        perform public.sortir_stock(v_stock.id, v_e.quantite, 'caisse', v_op, v_e.id, null);

        -- la vente a entamé du stock promis à une réservation confirmée : le pharmacien tranche (RG78)
        if v_e.quantite > v_comptoir then
          select r.id into v_res
            from public.reservation r join public.reservation_ligne rl on rl.reservation_id = r.id
           where r.pharmacie_id = v_e.pharmacie_id and r.statut = 'confirmee'
             and rl.stock_id = v_stock.id and rl.statut = 'confirmee'
           order by r.retrait_limite_le limit 1;
          if v_res is not null then v_type := 'retrait_a_confirmer'; v_statut := 'a_corriger'; end if;
        end if;
      end if;
    end if;
  end if;

  update public.evenement_integration
     set type = v_type, statut = v_statut, stock_id = v_stock_id, reservation_id = v_res,
         traite_le = case when v_statut = 'valide' then now() end
   where id = v_e.id;

  if v_statut = 'a_corriger' then
    perform public.notifier(ph.id, 'caisse_a_corriger', 'evenement_integration', v_e.id)
       from public.pharmacien ph where ph.pharmacie_id = v_e.pharmacie_id;
  end if;
  return v_statut::text;
end $$;

-- Appelée par l'Edge Function après vérification de la clé : idempotente sur (pharmacie, event_id)
create or replace function public.integrer_vente_caisse(
  p_pharmacie_id uuid, p_event_id text, p_code_barres text, p_quantite int,
  p_contenu jsonb default '{}'::jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_ex record; v_res text;
begin
  if not exists (select 1 from public.pharmacie where id = p_pharmacie_id and active) then
    return jsonb_build_object('code', 'pharmacie_introuvable');
  end if;
  if coalesce(trim(p_event_id), '') = '' or char_length(p_event_id) > 200
     or coalesce(trim(p_code_barres), '') = '' or p_quantite is null
     or p_quantite < 1 or p_quantite > 10000 then
    return jsonb_build_object('code', 'evenement_invalide');
  end if;

  insert into public.evenement_integration (pharmacie_id, event_id, statut, code_barres, quantite, contenu)
  values (p_pharmacie_id, trim(p_event_id), 'valide', trim(p_code_barres), p_quantite,
          coalesce(p_contenu, '{}'::jsonb))
  on conflict (pharmacie_id, event_id) do nothing
  returning id into v_id;

  if v_id is null then                          -- déjà reçu : on répond sans rien refaire
    select statut, type into v_ex from public.evenement_integration
     where pharmacie_id = p_pharmacie_id and event_id = trim(p_event_id);
    return jsonb_build_object('code', 'deja_traite', 'statut', v_ex.statut, 'type', v_ex.type);
  end if;

  v_res := public.traiter_ligne_caisse(v_id);
  update public.pharmacie set derniere_synchro_caisse = now(), derniere_maj_stock = now()
   where id = p_pharmacie_id;
  return jsonb_build_object('code', case when v_res = 'valide' then 'ok' else 'a_corriger' end,
                            'evenement_id', v_id);
end $$;

-- ========== CORRECTION D'UN ÉVÉNEMENT PAR LE PHARMACIEN ==========
--   ignorer          : classer sans suite (tous types)
--   reappliquer      : code_barres_inconnu / stock_insuffisant, après avoir ajouté le produit ou le stock
--   valider_retrait  : retrait_a_confirmer, la vente en caisse vaut retrait de la réservation
create or replace function public.corriger_evenement(p_evenement_id uuid, p_action text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_ph uuid := public.ma_pharmacie_id(); v_e record; v_out text; v_rstatut public.statut_reservation;
begin
  if v_ph is null then raise exception 'non_pharmacien'; end if;
  select * into v_e from public.evenement_integration
   where id = p_evenement_id and pharmacie_id = v_ph for update;
  if not found then raise exception 'evenement_introuvable'; end if;
  if v_e.statut <> 'a_corriger' then return jsonb_build_object('code', 'deja_traite'); end if;

  if p_action = 'ignorer' then
    update public.evenement_integration set statut = 'ignore', traite_le = now() where id = v_e.id;
    return jsonb_build_object('code', 'ok');

  elsif p_action = 'reappliquer' then
    if v_e.type not in ('code_barres_inconnu', 'stock_insuffisant') then
      return jsonb_build_object('code', 'action_invalide');
    end if;
    v_out := public.traiter_ligne_caisse(v_e.id);
    return jsonb_build_object('code', case when v_out = 'valide' then 'ok' else 'toujours_a_corriger' end);

  elsif p_action = 'valider_retrait' then
    if v_e.type is distinct from 'retrait_a_confirmer' or v_e.reservation_id is null then
      return jsonb_build_object('code', 'action_invalide');
    end if;
    select statut into v_rstatut from public.reservation where id = v_e.reservation_id for update;
    if v_rstatut <> 'confirmee' then return jsonb_build_object('code', 'reservation_non_confirmee'); end if;
    update public.reservation_ligne set statut = 'retiree', quantite_retiree = quantite
     where reservation_id = v_e.reservation_id and stock_id = v_e.stock_id and statut = 'confirmee';
    if not exists (select 1 from public.reservation_ligne
                    where reservation_id = v_e.reservation_id and statut = 'confirmee') then
      update public.reservation set statut = 'retiree', retiree_le = now() where id = v_e.reservation_id;
    end if;
    update public.evenement_integration set statut = 'valide', traite_le = now() where id = v_e.id;
    return jsonb_build_object('code', 'ok');
  end if;
  raise exception 'action_invalide';
end $$;

-- Droits
revoke all on function public.sortir_stock, public.liberer_stock_pour_vente,
  public.vente_comptoir, public.annuler_vente, public.regenerer_cle_api,
  public.verifier_cle_api, public.traiter_ligne_caisse, public.integrer_vente_caisse,
  public.corriger_evenement from public, anon, authenticated;
grant execute on function public.vente_comptoir, public.annuler_vente, public.regenerer_cle_api,
  public.corriger_evenement to authenticated;
grant execute on function public.verifier_cle_api, public.integrer_vente_caisse to service_role;