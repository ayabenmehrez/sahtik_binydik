-- Tous les réglages reviennent aux valeurs par défaut (cahier V16, annexe B).
update public.parametre_pharmacie
set delai_rappel_min                 = default,
    delai_reponse_max_min            = default,
    delai_retrait_min                = default,
    rappel_retrait_avant_min         = default,
    fenetre_avant_fermeture_min      = default,
    delai_annulation_vente_s         = default,
    seuil_expiration_info_j          = default,
    seuil_expiration_urgent_j        = default,
    delai_blocage_auto_j             = default,
    fenetre_ventes_j                 = default,
    jours_couverture_souhaites       = default,
    seuil_dormant_j                  = default,
    rayon_demande_km                 = default,
    fenetre_demande_j                = default,
    seuil_quantite_limitee           = default,
    delai_stock_a_confirmer_h        = default,
    max_quantite_reservee_client     = default,
    max_quantite_reservee_ordonnance = default,
    fenetre_limite_reservation_j     = default
where delai_reponse_max_min = 2
  and delai_retrait_min = 3;