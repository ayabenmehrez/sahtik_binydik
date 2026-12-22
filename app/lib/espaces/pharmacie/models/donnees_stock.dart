/// Modèle du stock. Les données viennent de Supabase (voir depot_stock.dart).
/// Valeurs par défaut de parametre_pharmacie (cahier V16, annexe B).
const delaiBlocageAutoJ = 15;
const seuilExpirationInfoJ = 90;
const seuilExpirationUrgentJ = 30;

DateTime aujourdhui() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String formaterDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

bool memeJour(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Accepte `MM/AAAA` (dernier jour du mois, RG75) ou `JJ/MM/AAAA`.
DateTime? parserExpiration(String texte) {
  final t = texte.trim();
  final mois = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(t);
  if (mois != null) {
    final m = int.parse(mois.group(1)!);
    final a = int.parse(mois.group(2)!);
    if (m < 1 || m > 12) return null;
    return DateTime(a, m + 1, 0);
  }
  final jour = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(t);
  if (jour != null) {
    final j = int.parse(jour.group(1)!);
    final m = int.parse(jour.group(2)!);
    final a = int.parse(jour.group(3)!);
    if (m < 1 || m > 12 || j < 1) return null;
    final d = DateTime(a, m, j);
    return d.month == m ? d : null;
  }
  return null;
}

enum EtatLot { vendable, bloque, expire }

/// Un lot (`lot`). [id] est l'identifiant en base (null pour un lot local).
class Lot {
  const Lot({
    this.id,
    required this.numero,
    required this.expiration,
    required this.quantite,
    this.bloqueManuel = false,
  });

  final String? id;
  final String numero;
  final DateTime expiration;
  final int quantite;
  final bool bloqueManuel;

  int get joursRestants =>
      DateTime(expiration.year, expiration.month, expiration.day)
          .difference(aujourdhui())
          .inDays;

  bool get expire => joursRestants < 0;

  /// Blocage automatique à J-15, non levable.
  bool get bloqueAuto => !expire && joursRestants <= delaiBlocageAutoJ;

  EtatLot get etat => expire
      ? EtatLot.expire
      : (bloqueManuel || bloqueAuto ? EtatLot.bloque : EtatLot.vendable);

  Lot copyWith({int? quantite, bool? bloqueManuel}) => Lot(
        id: id,
        numero: numero,
        expiration: expiration,
        quantite: quantite ?? this.quantite,
        bloqueManuel: bloqueManuel ?? this.bloqueManuel,
      );
}

/// Un médicament du catalogue, avec sa ligne de stock s'il y en a une.
/// `prix == null` : le produit n'a pas encore de ligne `stock_pharmacie`
/// (première réception : prix obligatoire, RG66).
class ProduitStock {
  const ProduitStock({
    required this.nom,
    required this.dci,
    required this.dosage,
    required this.forme,
    required this.codeBarres,
    required this.surOrdonnance,
    this.prix,
    this.seuilAlerte = 5,
    this.reserve = 0,
    this.lots = const [],
  });

  final String nom;
  final String dci;
  final String dosage;
  final String forme;
  final String codeBarres;
  final bool surOrdonnance;
  final double? prix;
  final int seuilAlerte;

  /// Quantité réservée (jamais stockée en base : calculée par la vue).
  final int reserve;
  final List<Lot> lots;

  bool get enStock => prix != null;
  bool get premiereReception => prix == null;

  /// Physique vendable : lots non expirés et non bloqués.
  int get physique => lots
      .where((l) => l.etat == EtatLot.vendable)
      .fold(0, (a, l) => a + l.quantite);

  int get disponible => physique > reserve ? physique - reserve : 0;

  bool get rupture => disponible == 0;
  bool get stockBas => disponible > 0 && disponible <= seuilAlerte;
  bool get expireBientot => lots.any((l) =>
      l.quantite > 0 && !l.expire && l.joursRestants <= seuilExpirationInfoJ);
  bool get aLotBloque =>
      lots.any((l) => l.quantite > 0 && l.etat == EtatLot.bloque);

  /// FEFO : vendables par expiration croissante, puis bloqués, puis expirés.
  List<Lot> get lotsTries {
    int cmp(Lot a, Lot b) => a.expiration.compareTo(b.expiration);
    List<Lot> de(EtatLot e) => lots.where((l) => l.etat == e).toList()..sort(cmp);
    return [...de(EtatLot.vendable), ...de(EtatLot.bloque), ...de(EtatLot.expire)];
  }

  Lot? get premierLotFefo {
    for (final l in lotsTries) {
      if (l.etat == EtatLot.vendable && l.quantite > 0) return l;
    }
    return null;
  }

  ProduitStock copyWith({double? prix, int? seuilAlerte, List<Lot>? lots}) =>
      ProduitStock(
        nom: nom,
        dci: dci,
        dosage: dosage,
        forme: forme,
        codeBarres: codeBarres,
        surOrdonnance: surOrdonnance,
        prix: prix ?? this.prix,
        seuilAlerte: seuilAlerte ?? this.seuilAlerte,
        reserve: reserve,
        lots: lots ?? this.lots,
      );
}

/// Liste en mémoire, remplie depuis la base par rechargerCatalogueStock().
final List<ProduitStock> catalogueStock = <ProduitStock>[];