import 'package:supabase_flutter/supabase_flutter.dart';

import 'depot_stock.dart';
import 'donnees_accueil.dart';
import 'donnees_stock.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Tableau de bord vide, affiché pendant le chargement.
DonneesAccueil accueilVide() => const DonneesAccueil(
      prenom: 'Pharmacien',
      nomPharmacie: '…',
      valeurStock: 0,
      reservationsJour: 0,
      produitsProchesExpiration: 0,
      ruptures: 0,
      clientsEnAttente: 0,
      ouverte: false,
      ventes7Jours: [0, 0, 0, 0, 0, 0, 0],
      alertes: [],
      reservations: [],
    );

/// Calcule le tableau de bord à partir de la base (lecture seule).
Future<DonneesAccueil> chargerAccueil() async {
  final uid = _db.auth.currentUser?.id;
  if (uid == null) return accueilVide();
  final ph = await _db
      .from('pharmacien')
      .select('pharmacie_id')
      .eq('id', uid)
      .maybeSingle();
  final pid = ph?['pharmacie_id'] as String?;
  if (pid == null) return accueilVide();

  await rechargerCatalogueStock();
  final pharmacie = await _db
      .from('pharmacie')
      .select('nom, derniere_synchro_caisse')
      .eq('id', pid)
      .single();

  var prenom = 'Pharmacien';
  try {
    final p = await _db.from('profiles').select('prenom').eq('id', uid).maybeSingle();
    final v = (p?['prenom'] as String?)?.trim();
    if (v != null && v.isNotEmpty) prenom = v;
  } catch (_) {}

  // Indicateurs de stock : mêmes règles que l'écran Stock.
  final enStock = catalogueStock.where((p) => p.enStock).toList();
  final valeur = enStock.fold<double>(0, (s, p) => s + p.prix! * p.physique);
  final proches = enStock.where((p) => p.expireBientot).length;
  final ruptures = enStock.where((p) => p.rupture).length;

  final now = DateTime.now();
  final debutJour = DateTime(now.year, now.month, now.day);

  final resJour = await _db
      .from('reservation')
      .select('id')
      .eq('pharmacie_id', pid)
      .gte('cree_le', debutJour.toUtc().toIso8601String());
  final enAttente = await _db
      .from('reservation')
      .select('id')
      .eq('pharmacie_id', pid)
      .eq('statut', 'en_attente');

  // Ventes des 7 derniers jours (ventes annulées exclues).
  // Semaine en cours, du lundi au dimanche : colle aux étiquettes Lun…Dim.
  final debut7 = debutJour.subtract(Duration(days: now.weekday - 1));
  final ventes = await _db
      .from('operation_vente')
      .select('total, cree_le')
      .eq('pharmacie_id', pid)
      .isFilter('annulee_le', null)
      .gte('cree_le', debut7.toUtc().toIso8601String());
  final v7 = List<double>.filled(7, 0);
  for (final v in ventes) {
    final d = DateTime.parse(v['cree_le'] as String).toLocal();
    final i = DateTime(d.year, d.month, d.day).difference(debut7).inDays;
    if (i >= 0 && i < 7) v7[i] += (v['total'] as num?)?.toDouble() ?? 0;
  }

  // Alertes ouvertes (table alerte) + ventes de caisse à corriger.
  final nb = <String, int>{};
  final al = await _db
      .from('alerte')
      .select('type')
      .eq('pharmacie_id', pid)
      .neq('etat', 'resolue');
  for (final a in al) {
    nb.update(a['type'] as String, (c) => c + 1, ifAbsent: () => 1);
  }
  final caisse = await _db
      .from('evenement_integration')
      .select('id')
      .eq('pharmacie_id', pid)
      .eq('statut', 'a_corriger');

  final alertes = <AlerteImportante>[];
  void ajouter(String niveau, int c, String un, String plusieurs) {
    if (c > 0) alertes.add(AlerteImportante(niveau, '$c ${c > 1 ? plusieurs : un}'));
  }

  ajouter('Urgent', nb['rupture'] ?? 0, 'produit en rupture', 'produits en rupture');
  ajouter('Urgent', nb['expiration_30'] ?? 0, 'lot expire sous 30 jours',
      'lots expirent sous 30 jours');
  ajouter('Urgent', nb['lot_expire'] ?? 0, 'lot expiré', 'lots expirés');
  ajouter('Stock bas', nb['stock_bas'] ?? 0, 'produit sous le seuil',
      'produits sous le seuil');
  ajouter('À risque', nb['reservation_a_risque'] ?? 0,
      'réservation dépasse le stock', 'réservations dépassent le stock');
  ajouter('Caisse', caisse.length, 'vente à corriger', 'ventes à corriger');

  // Ouverte maintenant : horaire du jour ou garde en cours.
  var ouverte = false;
  try {
    int minutes(String t) =>
        int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
    final hor = await _db
        .from('horaire_pharmacie')
        .select('jour, heure_debut, heure_fin, ferme')
        .eq('pharmacie_id', pid);
    final m = now.hour * 60 + now.minute;
    for (final h in hor) {
      if (h['jour'] == now.weekday &&
          h['ferme'] != true &&
          h['heure_debut'] != null &&
          h['heure_fin'] != null &&
          m >= minutes(h['heure_debut'] as String) &&
          m < minutes(h['heure_fin'] as String)) {
        ouverte = true;
      }
    }
    final gardes = await _db
        .from('garde_pharmacie')
        .select('debut, fin')
        .eq('pharmacie_id', pid);
    for (final g in gardes) {
      final d = DateTime.parse(g['debut'] as String).toLocal();
      final f = DateTime.parse(g['fin'] as String).toLocal();
      if (!now.isBefore(d) && now.isBefore(f)) ouverte = true;
    }
  } catch (_) {}

  final synchro = pharmacie['derniere_synchro_caisse'] as String?;
  return DonneesAccueil(
    prenom: prenom,
    nomPharmacie: pharmacie['nom'] as String,
    valeurStock: valeur,
    reservationsJour: resJour.length,
    produitsProchesExpiration: proches,
    ruptures: ruptures,
    clientsEnAttente: enAttente.length,
    ouverte: ouverte,
    derniereSynchroCaisse: synchro == null ? null : DateTime.parse(synchro).toLocal(),
    ventes7Jours: v7,
    alertes: alertes,
    reservations: const [],
  );
}