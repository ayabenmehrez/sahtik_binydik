import 'package:supabase_flutter/supabase_flutter.dart';

import 'donnees_stock.dart';

SupabaseClient get _db => Supabase.instance.client;

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Remplace le contenu de [catalogueStock] par les données de la base.
/// Lecture seule : la RLS limite déjà le stock et les lots à la pharmacie
/// du pharmacien connecté.
Future<void> rechargerCatalogueStock() async {
  final uid = _db.auth.currentUser?.id;
  if (uid == null) return;
  final ph = await _db
      .from('pharmacien')
      .select('pharmacie_id')
      .eq('id', uid)
      .maybeSingle();
  final pharmacieId = ph?['pharmacie_id'] as String?;
  if (pharmacieId == null) {
    catalogueStock.clear();
    return;
  }

  final meds = await _db
      .from('medicament')
      .select('id, nom_commercial, dci, dosage, forme, code_barres, sur_ordonnance')
      .order('nom_commercial');
  final stocks = await _db
      .from('stock_pharmacie')
      .select('id, medicament_id, prix, seuil_alerte')
      .eq('pharmacie_id', pharmacieId);
  final vue = await _db
      .from('v_stock_pharmacie')
      .select('stock_id, reserve')
      .eq('pharmacie_id', pharmacieId);
  final lots = await _db
      .from('lot')
      .select('id, stock_id, numero_lot, date_expiration, quantite, bloque_manuel');

  final stockParMed = {for (final s in stocks) s['medicament_id'] as String: s};
  final reserve = {
    for (final v in vue)
      v['stock_id'] as String: (v['reserve'] as num?)?.toInt() ?? 0
  };
  final lotsParStock = <String, List<Lot>>{};
  for (final l in lots) {
    lotsParStock.putIfAbsent(l['stock_id'] as String, () => []).add(Lot(
          id: l['id'] as String,
          numero: l['numero_lot'] as String,
          expiration: DateTime.parse(l['date_expiration'] as String),
          quantite: (l['quantite'] as num).toInt(),
          bloqueManuel: l['bloque_manuel'] as bool,
        ));
  }

  final liste = <ProduitStock>[];
  for (final m in meds) {
    final s = stockParMed[m['id'] as String];
    final stockId = s?['id'] as String?;
    final produit = ProduitStock(
      nom: m['nom_commercial'] as String,
      dci: m['dci'] as String,
      dosage: (m['dosage'] as String?) ?? '',
      forme: (m['forme'] as String?) ?? '',
      codeBarres: m['code_barres'] as String,
      surOrdonnance: m['sur_ordonnance'] as bool,
      prix: (s?['prix'] as num?)?.toDouble(),
      seuilAlerte: (s?['seuil_alerte'] as num?)?.toInt() ?? 5,
      reserve: reserve[stockId] ?? 0,
      lots: lotsParStock[stockId] ?? const [],
    );
    if (stockId != null) idStock[produit] = stockId;
    liste.add(produit);
  }
  catalogueStock
    ..clear()
    ..addAll(liste);
}

Map<String, dynamic> _json(dynamic r) => Map<String, dynamic>.from(r as Map);

/// Fonction SQL ajouter_medicament (RG59).
Future<Map<String, dynamic>> ajouterMedicamentDb({
  required String nomCommercial,
  required String dci,
  required String dosage,
  required String forme,
  required String conditionnement,
  required String laboratoire,
  required String codeBarres,
  required bool surOrdonnance,
}) async =>
    _json(await _db.rpc('ajouter_medicament', params: {
      'p_nom_commercial': nomCommercial,
      'p_dci': dci,
      'p_dosage': dosage,
      'p_forme': forme,
      'p_conditionnement': conditionnement,
      'p_laboratoire': laboratoire,
      'p_code_barres': codeBarres,
      'p_sur_ordonnance': surOrdonnance,
    }));

/// Fonction SQL receptionner_lot. Codes : ok, prix_requis,
/// date_differente, code_barres_inconnu.
Future<Map<String, dynamic>> receptionnerLot({
  required String code,
  required String numero,
  required DateTime expiration,
  required int quantite,
  double? prix,
  bool forcer = false,
}) async =>
    _json(await _db.rpc('receptionner_lot', params: {
      'p_code_barres': code,
      'p_numero_lot': numero,
      'p_date_expiration': _iso(expiration),
      'p_quantite': quantite,
      'p_prix': prix,
      'p_forcer_lot_distinct': forcer,
    }));

/// Fonction SQL vente_comptoir. Codes : ok (operation_id, total),
/// refuse (lignes en erreur), panier_invalide.
Future<Map<String, dynamic>> venteComptoirDb(
        Map<String, int> panier) async =>
    _json(await _db.rpc('vente_comptoir', params: {
      'p_lignes': [
        for (final e in panier.entries)
          {'code_barres': e.key, 'quantite': e.value}
      ],
    }));

/// Fonction SQL annuler_vente. Codes : ok, delai_depasse, non_annulable.
Future<Map<String, dynamic>> annulerVenteDb(String operationId) async =>
    _json(await _db.rpc('annuler_vente', params: {'p_operation_id': operationId}));

/// Identifiant en base de la ligne de stock d'un produit chargé.
final idStock = Expando<String>('idStock');

/// Fonction SQL bloquer_lot (le blocage automatique n'est pas levable).
Future<void> bloquerLotDb(String lotId, bool bloquer) async {
  await _db.rpc('bloquer_lot', params: {'p_lot_id': lotId, 'p_bloquer': bloquer});
}

/// Prix et seuil : seules colonnes modifiables directement (RLS stock_modif).
Future<void> modifierTarifDb(String stockId, double prix, int seuil) async {
  final r = await _db
      .from('stock_pharmacie')
      .update({'prix': prix, 'seuil_alerte': seuil})
      .eq('id', stockId)
      .select('id');
  if (r.isEmpty) throw Exception('Modification refusée');
}