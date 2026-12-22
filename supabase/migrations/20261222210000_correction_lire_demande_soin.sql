-- lire_demande_soin échouait pour tous les clients (« record "v_dest" is not assigned yet »).
-- Seule la lecture de v_dest change ; le résultat est le même pour l'infirmier.
create or replace function public.lire_demande_soin(p_demande_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_d record; v_dest record;
  v_client boolean; v_complet boolean; v_items jsonb; v_visites jsonb;
begin
  select * into v_d from public.demande_soin where id = p_demande_id;
  if not found then raise exception 'demande_introuvable'; end if;
  v_client := (v_uid = v_d.client_id);
  -- toujours exécuté : sinon v_dest reste sans structure et la lecture échoue pour le client
  select * into v_dest from public.demande_soin_destinataire
   where demande_id = v_d.id and infirmier_id = v_uid;
  if not found and not v_client then raise exception 'demande_introuvable'; end if;
  v_complet := v_client or (v_d.infirmier_id = v_uid and v_d.statut in ('acceptee', 'terminee'));

  select coalesce(jsonb_agg(jsonb_build_object(
           'type_soin_id', t.id, 'nom', t.nom, 'quantite', i.quantite,
           'description_libre', i.description_libre,
           'instructions', case when v_complet then i.instructions end) order by t.nom), '[]'::jsonb)
    into v_items
    from public.demande_soin_item i join public.type_soin t on t.id = i.type_soin_id
   where i.demande_id = v_d.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', v.id, 'occurrence', v.occurrence, 'statut', v.statut, 'debut_prevu', v.debut_prevu,
           'fin_prevue', v.fin_prevue, 'debut_reel', v.debut_reel, 'fin_reelle', v.fin_reelle,
           'nb_reports', v.nb_reports) order by v.occurrence), '[]'::jsonb)
    into v_visites
    from public.visite v
   where v.demande_id = v_d.id and (v_client or v.infirmier_id = v_uid);

  return jsonb_build_object(
    'id', v_d.id, 'statut', v_d.statut, 'mode', v_d.mode, 'mode_horaire', v_d.mode_horaire,
    'date_souhaitee', v_d.date_souhaitee, 'duree_estimee_min', v_d.duree_estimee_min,
    'recurrence', v_d.recurrence, 'nb_occurrences', v_d.nb_occurrences, 'expire_le', v_d.expire_le,
    'soins', v_items, 'visites', v_visites,
    'adresse', case when v_complet then jsonb_build_object(
         'texte', v_d.adresse_texte, 'latitude', v_d.latitude, 'longitude', v_d.longitude,
         'instructions_acces', v_d.instructions_acces) end,
    'notes', case when v_complet then v_d.notes end,
    'fiche', case when v_complet then
         (select jsonb_build_object('instructions', f.instructions, 'materiel', f.materiel,
                                    'precautions', f.precautions, 'ordonnance_info_vue', f.ordonnance_info_vue)
            from public.fiche_soin f where f.demande_id = v_d.id) end,
    'patient', case when v_complet and not v_client then
         (select jsonb_build_object('id', p.id, 'nom', p.nom, 'prenom', p.prenom)
            from public.profiles p where p.id = v_d.client_id) end,
    'ma_reponse', case when not v_client then jsonb_build_object(
         'reponse', v_dest.reponse, 'date_proposee', v_dest.date_proposee,
         'distance_km', v_dest.distance_km, 'hors_zone', v_dest.hors_zone) end,
    'destinataires', case when v_client then
         (select coalesce(jsonb_agg(jsonb_build_object(
                  'infirmier_id', x.infirmier_id, 'nom', p.nom, 'prenom', p.prenom,
                  'reponse', x.reponse, 'date_proposee', x.date_proposee,
                  'distance_km', x.distance_km, 'hors_zone', x.hors_zone) order by x.distance_km), '[]'::jsonb)
            from public.demande_soin_destinataire x join public.profiles p on p.id = x.infirmier_id
           where x.demande_id = v_d.id) end
  );
end $$;
