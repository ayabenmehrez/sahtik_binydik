-- Patient qui refuse un autre créneau : le rendez-vous passe à « annulé par le patient » (cahier §7.1).
create or replace function public.repondre_proposition_creneau(p_proposition_id uuid, p_accepter boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_p record;
begin
  select pr.id, pr.debut, pr.fin, pr.statut, pr.expire_le,
         r.id as rdv_id, r.client_id, r.medecin_id, r.statut as rdv_statut into v_p
    from public.proposition_creneau pr join public.rendez_vous r on r.id = pr.rendez_vous_id
   where pr.id = p_proposition_id and r.client_id = auth.uid()
     for update of pr, r;
  if not found then raise exception 'proposition_introuvable'; end if;
  if v_p.statut <> 'en_attente' or v_p.rdv_statut <> 'contre_propose' then
    return jsonb_build_object('code', 'non_repondable');
  end if;
  if now() > v_p.expire_le then return jsonb_build_object('code', 'reponse_tardive'); end if;

  if p_accepter then
    begin
      update public.rendez_vous
         set debut = v_p.debut, fin = v_p.fin, statut = 'confirme', expire_le = null
       where id = v_p.rdv_id;
    exception when exclusion_violation then
      update public.proposition_creneau set statut = 'refusee' where id = v_p.id;
      update public.rendez_vous set statut = 'refuse', motif = 'creneau_pris' where id = v_p.rdv_id;
      perform public.notifier(v_p.client_id, 'rdv_refuse', 'rendez_vous', v_p.rdv_id,
                              jsonb_build_object('motif', 'creneau_pris'));
      return jsonb_build_object('code', 'creneau_pris');
    end;
    update public.proposition_creneau set statut = 'acceptee' where id = v_p.id;
    perform public.refuser_demandes_en_conflit(v_p.medecin_id, v_p.debut, v_p.fin, v_p.rdv_id);
  else
    update public.proposition_creneau set statut = 'refusee' where id = v_p.id;
    update public.rendez_vous set statut = 'annule_patient' where id = v_p.rdv_id;
  end if;
  perform public.notifier(v_p.medecin_id, 'rdv_contre_proposition_reponse', 'rendez_vous', v_p.rdv_id,
                          jsonb_build_object('acceptee', p_accepter));
  return jsonb_build_object('code', 'ok');
end $$;

-- Suppression du compte d'un client : ses demandes en cours sont annulées (cahier §2.3).
-- Avant, la suppression était refusée tant qu'il en restait une.
create or replace function public.supprimer_compte(p_user_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_p record; v_x record; v_nb int; v_chemins jsonb;
begin
  select id, role, supprime_le into v_p from public.profiles where id = p_user_id for update;
  if not found then return jsonb_build_object('code', 'compte_introuvable'); end if;
  if v_p.supprime_le is not null then
    return jsonb_build_object('code', 'ok', 'chemins_storage', '[]'::jsonb);   -- déjà fait
  end if;

  -- professionnel (hors MVP) : pas de suppression avec des engagements en cours
  -- client : seulement si un infirmier est en route ou chez lui
  select (select count(*) from public.rendez_vous
           where medecin_id = p_user_id
             and statut in ('en_attente', 'contre_propose', 'confirme') and fin > now())
       + (select count(*) from public.demande_soin
           where infirmier_id = p_user_id and statut in ('en_attente', 'acceptee'))
       + (select count(*) from public.reservation r
            join public.pharmacien ph on ph.pharmacie_id = r.pharmacie_id
           where ph.id = p_user_id and r.statut in ('en_attente', 'confirmee'))
       + (select count(*) from public.visite
           where client_id = p_user_id and statut in ('en_route', 'en_cours'))
    into v_nb;
  if v_nb > 0 then
    return jsonb_build_object('code', 'obligations_en_cours', 'nb', v_nb);
  end if;

  -- engagements du client : annulés, et les professionnels prévenus
  for v_x in select id, pharmacie_id from public.reservation
              where client_id = p_user_id and statut in ('en_attente', 'confirmee') for update loop
    update public.reservation set statut = 'annulee', motif = 'annulee_client' where id = v_x.id;
    update public.reservation_ligne set statut = 'annulee'
     where reservation_id = v_x.id and statut in ('en_attente', 'confirmee');
    perform public.notifier(ph.id, 'reservation_annulee_client', 'reservation', v_x.id)
       from public.pharmacien ph where ph.pharmacie_id = v_x.pharmacie_id;
  end loop;
  for v_x in select id, medecin_id, debut from public.rendez_vous
              where client_id = p_user_id and debut > now()
                and statut in ('en_attente', 'contre_propose', 'confirme') for update loop
    update public.proposition_creneau set statut = 'refusee'
     where rendez_vous_id = v_x.id and statut = 'en_attente';
    update public.rendez_vous set statut = 'annule_patient' where id = v_x.id;
    perform public.notifier(v_x.medecin_id, 'rdv_annule_patient', 'rendez_vous', v_x.id,
                            jsonb_build_object('debut', v_x.debut));
  end loop;
  for v_x in select id, statut, infirmier_id from public.demande_soin
              where client_id = p_user_id and statut in ('en_attente', 'acceptee') for update loop
    if v_x.statut = 'acceptee' then
      perform public.notifier(v_x.infirmier_id, 'soin_annulee', 'demande_soin', v_x.id);
    else
      perform public.notifier(d.infirmier_id, 'soin_annulee', 'demande_soin', v_x.id)
         from public.demande_soin_destinataire d
        where d.demande_id = v_x.id and d.reponse in ('en_attente', 'contre_propose');
    end if;
    update public.demande_soin_destinataire set reponse = 'clos'
     where demande_id = v_x.id and reponse in ('en_attente', 'contre_propose');
    update public.visite set statut = 'annulee' where demande_id = v_x.id and statut = 'planifiee';
    update public.demande_soin set statut = 'annulee' where id = v_x.id;
  end loop;

  -- documents du dossier : la ligne et le fichier disparaissent, la suppression est tracée
  select coalesce(jsonb_agg(chemin_storage), '[]'::jsonb) into v_chemins
    from public.document_patient where client_id = p_user_id and consultation_id is null;
  insert into public.journal_acces_document (document_id, client_id, acteur_id, action)
  select id, client_id, p_user_id, 'suppression'
    from public.document_patient where client_id = p_user_id and consultation_id is null;
  delete from public.document_patient where client_id = p_user_id and consultation_id is null;

  -- données personnelles du client
  delete from public.constante_vitale where client_id = p_user_id;
  delete from public.antecedent_medical where client_id = p_user_id;
  delete from public.adresse_client where client_id = p_user_id;
  delete from public.alerte_retour_stock where client_id = p_user_id;
  delete from public.usage_ia where client_id = p_user_id;
  update public.dossier_medical set groupe_sanguin = null, taille_cm = null, poids_kg = null, notes = null
   where client_id = p_user_id;
  update public.client set date_naissance = null, sexe = null,
         contact_urgence_nom = null, contact_urgence_telephone = null
   where id = p_user_id;
  update public.fiche_soin set instructions = null
   where demande_id in (select id from public.demande_soin where client_id = p_user_id);
  update public.demande_soin set adresse_id = null, adresse_texte = null, instructions_acces = null,
         latitude = null, longitude = null, notes = null
   where client_id = p_user_id;

  -- données personnelles du professionnel
  update public.autorisation_acces_dossier set revoque_le = now()
   where (client_id = p_user_id or professionnel_id = p_user_id) and revoque_le is null;
  update public.demande_soin_destinataire set reponse = 'clos'
   where infirmier_id = p_user_id and reponse in ('en_attente', 'contre_propose');
  delete from public.horaire_travail where professionnel_id = p_user_id;
  delete from public.indisponibilite where professionnel_id = p_user_id;
  delete from public.infirmier_type_soin where infirmier_id = p_user_id;
  delete from public.qualification_medecin where medecin_id = p_user_id;
  delete from public.diplome_professionnel where profile_id = p_user_id;
  update public.medecin set adresse = null, latitude = null, longitude = null, presentation = null
   where id = p_user_id;
  update public.infirmier set zone_latitude = null, zone_longitude = null, zone_rayon_km = null,
         depart_latitude = null, depart_longitude = null, presentation = null
   where id = p_user_id;

  -- appareils, notifications, puis anonymisation du profil (la CIN est libérée)
  delete from public.appareil_notification where profile_id = p_user_id;
  delete from public.notification where destinataire_id = p_user_id;
  update public.profiles
     set nom = null, prenom = null, email = null, telephone = null, whatsapp = null,
         avatar_url = null, nom_cin = null, prenom_cin = null, cin_hash = null,
         identite_verifiee = false, supprime_le = now()
   where id = p_user_id;

  return jsonb_build_object('code', 'ok', 'chemins_storage', v_chemins);
end $$;
