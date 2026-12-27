import 'package:supabase_flutter/supabase_flutter.dart';

import 'donnees_accueil.dart';

import '../../../core/nom_medicament.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Identifiants en base des objets affichés (évite de modifier les modèles).
final idReservation = Expando<String>('idReservation');
final idLigne = Expando<String>('idLigne');

StatutResa _statut(String s) => switch (s) {
      'confirmee' => StatutResa.confirmee,
      'retiree' => StatutResa.retiree,
      'refusee' => StatutResa.refusee,
      'expiree' => StatutResa.expiree,
      'annulee' => StatutResa.annulee,
      _ => StatutResa.enAttente,
    };

MotifResa? _motif(String? s) => switch (s) {
      'sans_reponse' => MotifResa.sansReponse,
      'retrait_non_effectue' => MotifResa.retraitNonEffectue,
      'annulee_client' => MotifResa.annuleeClient,
      'stock_indisponible' => MotifResa.stockIndisponible,
      'refus_pharmacien' => MotifResa.refusPharmacien,
      'vendu_comptoir' => MotifResa.venduComptoir,
      'stock_manquant' => MotifResa.stockManquant,
      'annulation_pharmacie' => MotifResa.annulationPharmacie,
      _ => null,
    };

StatutLigne _statutLigne(String s) => switch (s) {
      'confirmee' => StatutLigne.confirmee,
      'refusee' => StatutLigne.refusee,
      'retiree' => StatutLigne.retiree,
      'annulee' => StatutLigne.annulee,
      _ => StatutLigne.enAttente,
    };

MotifLigne? _motifLigne(String? s) => switch (s) {
      'stock_indisponible' => MotifLigne.stockIndisponible,
      'refus_global' => MotifLigne.refusGlobal,
      'vendu_comptoir' => MotifLigne.venduComptoir,
      'stock_manquant' => MotifLigne.stockManquant,
      'non_retiree' => MotifLigne.nonRetiree,
      'autre' => MotifLigne.autre,
      _ => null,
    };

/// Réservations de la pharmacie du pharmacien connecté (100 plus récentes).
Future<List<ReservationResume>> chargerReservations() async {
  final uid = _db.auth.currentUser?.id;
  if (uid == null) return [];
  final ph = await _db
      .from('pharmacien')
      .select('pharmacie_id')
      .eq('id', uid)
      .maybeSingle();
  final pharmacieId = ph?['pharmacie_id'] as String?;
  if (pharmacieId == null) return [];

  final rows = await _db
      .from('reservation')
      .select('id, client_id, statut, motif, motif_annulation, expire_le, '
          'retrait_limite_le, retiree_le, maj_le, '
          'reservation_ligne(id, stock_id, quantite, prix_unitaire, statut, '
          'motif_refus, motif_autre, ordonnance_verifiee, '
          'medicament(nom_commercial, dosage, sur_ordonnance))')
      .eq('pharmacie_id', pharmacieId)
      .order('cree_le', ascending: false)
      .limit(100);

  final vue = await _db
      .from('v_stock_pharmacie')
      .select('stock_id, physique')
      .eq('pharmacie_id', pharmacieId);
  final physique = {
    for (final v in vue) v['stock_id'] as String: (v['physique'] as num).toInt()
  };

  // Noms des clients, lus par lire_contact_patient (RG64).
  final noms = <String, String>{};
  final ids = {for (final r in rows) r['client_id'] as String};
  await Future.wait(ids.map((id) async {
    try {
      final c = await _db
          .rpc('lire_contact_patient', params: {'p_client_id': id}) as Map;
      noms[id] = '${c['prenom'] ?? ''} ${c['nom'] ?? ''}'.trim();
    } catch (_) {} // accès expiré : « Client » reste affiché
  }));

  DateTime date(Object? v) => DateTime.parse(v as String).toLocal();

  final liste = <ReservationResume>[];
  for (final r in rows) {
    final statut = _statut(r['statut'] as String);
    final limite = switch (statut) {
      StatutResa.enAttente => r['expire_le'],
      StatutResa.confirmee => r['retrait_limite_le'],
      StatutResa.retiree => r['retiree_le'],
      _ => r['maj_le'],
    };
    final lignes = <LigneResa>[];
    for (final l in (r['reservation_ligne'] as List)) {
      final m = l['medicament'] as Map<String, dynamic>;
      final dosage = (m['dosage'] as String?) ?? '';
      final ligne = LigneResa(
        nom: nomMedicament(m['nom_commercial'], dosage),
        quantite: (l['quantite'] as num).toInt(),
        prix: (l['prix_unitaire'] as num).toDouble(),
        stockVendable: physique[l['stock_id']] ?? 0,
        statut: _statutLigne(l['statut'] as String),
        motif: _motifLigne(l['motif_refus'] as String?),
        motifAutre: l['motif_autre'] as String?,
        surOrdonnance: m['sur_ordonnance'] as bool,
        ordonnanceVerifiee: l['ordonnance_verifiee'] as bool,
      );
      idLigne[ligne] = l['id'] as String;
      lignes.add(ligne);
    }
    final resa = ReservationResume(
      client: (noms[r['client_id']] ?? '').isEmpty
          ? 'Client'
          : noms[r['client_id']]!,
      statut: statut,
      limite: date(limite ?? r['maj_le']),
      lignes: lignes,
      motif: _motif(r['motif'] as String?),
      motifAnnulation: r['motif_annulation'] as String?,
    );
    idReservation[resa] = r['id'] as String;
    liste.add(resa);
  }
  return liste;
}

Map<String, dynamic> _json(dynamic r) => Map<String, dynamic>.from(r as Map);

Future<Map<String, dynamic>> confirmerDb(String id) async => _json(
    await _db.rpc('confirmer_reservation', params: {'p_reservation_id': id}));

/// [motifs] : [{ligne_id, motif, motif_autre}]
Future<Map<String, dynamic>> refuserDb(
        String id, List<Map<String, dynamic>> motifs) async =>
    _json(await _db.rpc('refuser_reservation',
        params: {'p_reservation_id': id, 'p_motifs': motifs}));

/// [lignes] : [{ligne_id, action: retirer|non_retiree|perte, ordonnance_verifiee}]
Future<Map<String, dynamic>> retirerDb(
        String id, List<Map<String, dynamic>> lignes) async =>
    _json(await _db.rpc('retirer_reservation',
        params: {'p_reservation_id': id, 'p_lignes': lignes}));

Future<Map<String, dynamic>> annulerPharmacienDb(
        String id, String motif) async =>
    _json(await _db.rpc('annuler_reservation_pharmacien',
        params: {'p_reservation_id': id, 'p_motif': motif}));