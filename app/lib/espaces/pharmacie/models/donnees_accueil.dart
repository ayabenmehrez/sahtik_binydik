/// Données du tableau de bord et des réservations. FACTICES pour l'instant.
/// Les noms et valeurs suivent le cahier Pharmacie V16 (§7) et le
/// récapitulatif des tables v13 (annexe A).
/// TODO(supabase): v_stock_pharmacie, reservation, reservation_ligne, alerte,
/// mouvement_stock, evenement_integration, alerte_retour_stock.

/// `reservation.statut`
enum StatutResa { enAttente, confirmee, retiree, refusee, expiree, annulee }

/// `reservation.motif`
enum MotifResa {
  sansReponse,
  retraitNonEffectue,
  annuleeClient,
  stockIndisponible,
  refusPharmacien,
  venduComptoir,
  stockManquant,
  annulationPharmacie,
}

/// `reservation_ligne.statut`
enum StatutLigne { enAttente, confirmee, refusee, retiree, annulee }

/// `reservation_ligne.motif_refus`
enum MotifLigne {
  stockIndisponible,
  refusGlobal,
  venduComptoir,
  stockManquant,
  nonRetiree,
  autre,
}

/// Une ligne de réservation (`reservation_ligne`).
class LigneResa {
  const LigneResa({
    required this.nom,
    required this.quantite,
    required this.prix,
    this.stockVendable = 0,
    this.statut = StatutLigne.enAttente,
    this.motif,
    this.motifAutre,
    this.surOrdonnance = false,
    this.ordonnanceVerifiee = false,
  });

  final String nom;
  final int quantite;

  /// `prix_unitaire` figé à la réservation.
  final double prix;

  /// Physique vendable du produit (sert au message « stock mis à zéro »).
  final int stockVendable;
  final StatutLigne statut;
  final MotifLigne? motif;

  /// `motif_autre` (100 caractères au plus), si `motif == autre`.
  final String? motifAutre;

  /// `medicament.sur_ordonnance`
  final bool surOrdonnance;

  /// `reservation_ligne.ordonnance_verifiee` (RG60).
  final bool ordonnanceVerifiee;

  LigneResa copyWith({
    StatutLigne? statut,
    MotifLigne? motif,
    String? motifAutre,
    bool? ordonnanceVerifiee,
  }) =>
      LigneResa(
        nom: nom,
        quantite: quantite,
        prix: prix,
        stockVendable: stockVendable,
        statut: statut ?? this.statut,
        motif: motif ?? this.motif,
        motifAutre: motifAutre ?? this.motifAutre,
        surOrdonnance: surOrdonnance,
        ordonnanceVerifiee: ordonnanceVerifiee ?? this.ordonnanceVerifiee,
      );
}

/// Une réservation (`reservation` + ses lignes).
class ReservationResume {
  const ReservationResume({
    required this.client,
    required this.statut,
    required this.limite,
    required this.lignes,
    this.motif,
    this.motifAnnulation,
  });

  final String client;
  final StatutResa statut;

  /// enAttente : `expire_le` ; confirmee : `retrait_limite_le` ;
  /// retiree : `retiree_le` ; refusee / expiree / annulee : date de clôture.
  final DateTime limite;
  final List<LigneResa> lignes;
  final MotifResa? motif;

  /// `fermeture_imprevue`, `incident` ou `produit_non_conforme` (RG71).
  final String? motifAnnulation;

  int get nbProduits => lignes.length;

  /// Vrai si au moins une ligne est sur ordonnance (RG60).
  bool get ordonnance => lignes.any((l) => l.surOrdonnance);

  ReservationResume copyWith({
    StatutResa? statut,
    DateTime? limite,
    List<LigneResa>? lignes,
    MotifResa? motif,
    String? motifAnnulation,
  }) =>
      ReservationResume(
        client: client,
        statut: statut ?? this.statut,
        limite: limite ?? this.limite,
        lignes: lignes ?? this.lignes,
        motif: motif ?? this.motif,
        motifAnnulation: motifAnnulation ?? this.motifAnnulation,
      );
}

class AlerteImportante {
  const AlerteImportante(this.niveau, this.texte);

  /// 'Urgent', 'Stock bas', 'À risque', 'Caisse' ou 'Retour'.
  final String niveau;
  final String texte;
}

class DonneesAccueil {
  const DonneesAccueil({
    required this.prenom,
    required this.nomPharmacie,
    required this.valeurStock,
    required this.reservationsJour,
    required this.produitsProchesExpiration,
    required this.ruptures,
    required this.clientsEnAttente,
    required this.ouverte,
    required this.ventes7Jours,
    required this.alertes,
    required this.reservations,
    this.derniereSynchroCaisse,
  });

  final String prenom;
  final String nomPharmacie;
  final double valeurStock;
  final int reservationsJour;
  final int produitsProchesExpiration;
  final int ruptures;
  final int clientsEnAttente;

  /// Calculé à l'instant d'après `horaire_pharmacie` et `garde_pharmacie`.
  final bool ouverte;

  /// `pharmacie.derniere_synchro_caisse` (null = jamais synchronisée).
  final DateTime? derniereSynchroCaisse;
  final List<double> ventes7Jours;
  final List<AlerteImportante> alertes;
  final List<ReservationResume> reservations;

  static DonneesAccueil factices() {
    final now = DateTime.now();
    return DonneesAccueil(
      prenom: 'Aya',
      nomPharmacie: 'Pharmacie Démo',
      valeurStock: 24850,
      reservationsJour: 12,
      produitsProchesExpiration: 8,
      ruptures: 3,
      clientsEnAttente: 7,
      ouverte: true,
      derniereSynchroCaisse: now.subtract(const Duration(minutes: 4)),
      ventes7Jours: const [120, 180, 95, 210, 160, 240, 305],
      alertes: const [
        AlerteImportante('Urgent', '2 lots expirent sous 30 jours'),
        AlerteImportante('Stock bas', '5 produits sous le seuil'),
        AlerteImportante('À risque', '1 réservation dépasse le stock'),
        AlerteImportante('Caisse', '1 vente à corriger'),
        AlerteImportante('Retour', '7 clients attendent un produit'),
      ],
      reservations: [
        ReservationResume(
          client: 'Sami Ben Ali',
          statut: StatutResa.enAttente,
          limite: now.add(const Duration(minutes: 12)),
          lignes: const [
            LigneResa(
                nom: 'Paracétamol 500 mg',
                quantite: 2,
                prix: 2.300,
                stockVendable: 14),
            LigneResa(
                nom: 'Amoxicilline 1 g',
                quantite: 1,
                prix: 7.800,
                stockVendable: 6,
                surOrdonnance: true),
          ],
        ),
        ReservationResume(
          client: 'Karim Trabelsi',
          statut: StatutResa.enAttente,
          limite: now.add(const Duration(minutes: 41)),
          lignes: const [
            LigneResa(
                nom: 'Ibuprofène 400 mg',
                quantite: 1,
                prix: 4.200,
                stockVendable: 9),
          ],
        ),
        ReservationResume(
          client: 'Leïla Med',
          statut: StatutResa.confirmee,
          limite: now.add(const Duration(minutes: 50)),
          lignes: const [
            LigneResa(
                nom: 'Amoxicilline 1 g',
                quantite: 1,
                prix: 7.800,
                stockVendable: 6,
                statut: StatutLigne.confirmee,
                surOrdonnance: true),
            LigneResa(
                nom: 'Vitamine C 1000 mg',
                quantite: 1,
                prix: 9.500,
                stockVendable: 11,
                statut: StatutLigne.confirmee),
            LigneResa(
                nom: 'Paracétamol 500 mg',
                quantite: 2,
                prix: 2.300,
                stockVendable: 14,
                statut: StatutLigne.confirmee),
          ],
        ),
        ReservationResume(
          client: 'Nadia Jaziri',
          statut: StatutResa.retiree,
          limite: now.subtract(const Duration(hours: 2)),
          lignes: const [
            LigneResa(
                nom: 'Paracétamol 500 mg',
                quantite: 1,
                prix: 2.300,
                statut: StatutLigne.retiree),
          ],
        ),
        ReservationResume(
          client: 'Omar Hamdi',
          statut: StatutResa.expiree,
          motif: MotifResa.sansReponse,
          limite: now.subtract(const Duration(hours: 3)),
          lignes: const [
            LigneResa(
                nom: 'Ibuprofène 400 mg',
                quantite: 1,
                prix: 4.200,
                statut: StatutLigne.annulee),
          ],
        ),
        ReservationResume(
          client: 'Hela Gharbi',
          statut: StatutResa.refusee,
          motif: MotifResa.stockIndisponible,
          limite: now.subtract(const Duration(hours: 5)),
          lignes: const [
            LigneResa(
                nom: 'Vitamine C 1000 mg',
                quantite: 2,
                prix: 9.500,
                statut: StatutLigne.refusee,
                motif: MotifLigne.stockIndisponible),
            LigneResa(
                nom: 'Paracétamol 500 mg',
                quantite: 1,
                prix: 2.300,
                statut: StatutLigne.refusee,
                motif: MotifLigne.refusGlobal),
          ],
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- formats

String formaterMontant(double v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b DT';
}

/// Prix avec 3 décimales (dinar tunisien) : 2,300 DT.
String formaterPrix(double v) =>
    '${v.toStringAsFixed(3).replaceAll('.', ',')} DT';

String heureMinute(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Libellé d'une réservation refusée, expirée ou annulée.
String libelleCloture(ReservationResume r) {
  switch (r.statut) {
    case StatutResa.expiree:
      return 'Expirée · sans réponse';
    case StatutResa.annulee:
      return switch (r.motif) {
        MotifResa.annuleeClient => 'Annulée par le client',
        MotifResa.annulationPharmacie => 'Annulée par la pharmacie',
        MotifResa.retraitNonEffectue => 'Retrait non effectué',
        _ => 'Annulée',
      };
    case StatutResa.refusee:
      return 'Refusée';
    default:
      return '';
  }
}

/// Libellé du motif d'une ligne refusée ou annulée.
String libelleMotifLigne(LigneResa l) => switch (l.motif) {
      MotifLigne.stockIndisponible => 'Plus disponible',
      MotifLigne.refusGlobal => 'Refusée avec le reste',
      MotifLigne.venduComptoir => 'Vendu au comptoir',
      MotifLigne.stockManquant => 'Stock manquant',
      MotifLigne.nonRetiree => 'Non retirée',
      MotifLigne.autre =>
        (l.motifAutre?.isNotEmpty ?? false) ? l.motifAutre! : 'Autre motif',
      null => l.statut == StatutLigne.refusee ? 'Refusée' : 'Annulée',
    };