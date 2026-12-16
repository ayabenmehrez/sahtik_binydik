-- Extensions
create extension if not exists btree_gist with schema extensions;
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

-- Comptes
create type role_profil as enum ('client','pharmacien','medecin','infirmier');
create type langue_profil as enum ('fr','ar');
create type plateforme_appareil as enum ('android','web');
create type sexe_client as enum ('homme','femme');

-- Réservations
create type statut_reservation as enum ('en_attente','confirmee','refusee','expiree','annulee','retiree');
create type motif_reservation as enum ('sans_reponse','retrait_non_effectue','annulee_client','stock_indisponible','refus_pharmacien','vendu_comptoir','stock_manquant','annulation_pharmacie');
create type motif_annulation_reservation as enum ('fermeture_imprevue','incident','produit_non_conforme');
create type statut_reservation_ligne as enum ('en_attente','confirmee','refusee','retiree','annulee');
create type motif_refus_ligne as enum ('stock_indisponible','refus_global','vendu_comptoir','stock_manquant','non_retiree','autre');

-- Stock, caisse, alertes
create type type_mouvement_stock as enum ('entree','vente','annulation_vente','reservation_retiree','correction','perte','retour_fournisseur');
create type source_mouvement_stock as enum ('scan','import','caisse','manuel');
create type type_alerte as enum ('stock_bas','rupture','expiration_90','expiration_30','lot_bloque_expiration','lot_expire','rappel_faible_stock','reservation_a_risque');
create type etat_alerte as enum ('ouverte','lue','resolue');
create type statut_alerte_retour_stock as enum ('active','notifiee','annulee','expiree');
create type type_evenement_integration as enum ('ecart','code_barres_inconnu','stock_insuffisant','retrait_a_confirmer');
create type statut_evenement_integration as enum ('a_corriger','valide','ignore');
create type statut_import_stock as enum ('apercu','importe','echec');

-- Notifications (39 types)
create type type_notification as enum (
  'reservation_nouvelle','reservation_rappel','reservation_expiree','reservation_retrait_non_effectue',
  'reservation_annulee_client','reservation_a_risque','reservation_confirmee','reservation_refusee',
  'reservation_modifiee','reservation_rappel_retrait','reservation_annulee_pharmacie',
  'retour_stock','alerte_stock_bas','alerte_rupture','alerte_expiration_90','alerte_expiration_30',
  'alerte_lot_bloque','alerte_lot_expire','alerte_rappel_faible_stock','caisse_a_corriger',
  'rdv_demande','rdv_confirme','rdv_refuse','rdv_contre_proposition','rdv_contre_proposition_reponse',
  'rdv_annule_patient','rdv_annule_medecin','rdv_expire','rdv_rappel',
  'soin_demande_recue','soin_acceptee','soin_refusee','soin_contre_proposition',
  'soin_contre_proposition_reponse','soin_annulee','soin_desistement','soin_visite_en_route',
  'soin_visite_reportee','soin_expiree'
);

-- Rendez-vous
create type statut_rendez_vous as enum ('en_attente','confirme','refuse','contre_propose','annule_patient','annule_medecin','expire','termine','absent');
create type motif_rendez_vous as enum ('creneau_pris','sans_reponse','autre');
create type statut_proposition_creneau as enum ('en_attente','acceptee','refusee','expiree');
create type mode_horaire_travail as enum ('sur_rendez_vous','sans_rendez_vous');

-- Soins
create type statut_demande_soin as enum ('en_attente','acceptee','refusee','desistement_infirmier','terminee','annulee','expiree');
create type mode_demande_soin as enum ('diffusion','direct');
create type mode_horaire_demande as enum ('des_que_possible','date_precise');
create type recurrence_demande as enum ('aucune','quotidienne','hebdomadaire');
create type reponse_destinataire as enum ('en_attente','accepte','refuse','contre_propose','clos');
create type statut_tournee as enum ('planifiee','en_cours','terminee');
create type statut_visite as enum ('planifiee','en_route','en_cours','realisee','annulee');

-- Dossier médical
create type statut_consultation as enum ('brouillon','finalisee');
create type type_constante as enum ('tension','temperature','glycemie','poids','pouls','saturation');
create type niveau_acces as enum ('dossier_complet','instructions_soin');
create type type_antecedent as enum ('maladie_chronique','allergie','chirurgie','traitement_en_cours','familial');
create type categorie_document as enum ('analyse','imagerie','compte_rendu','autre');
create type action_journal_document as enum ('depot','consultation','suppression');