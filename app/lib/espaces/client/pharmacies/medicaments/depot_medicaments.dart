import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../sante_ia/agent_service.dart' show MedicamentChoisi;
import '../explorer_modeles.dart';

/// Résultat de `rechercher_medicaments`.
class Medicament {
  const Medicament({required this.id, required this.nom, this.dci, this.forme, this.conditionnement, this.surOrdonnance = false});

  factory Medicament.depuis(Map<String, dynamic> m) => Medicament(
        id: '${m['id']}',
        nom: '${m['nom_commercial']}',
        dci: m['dci'] as String?,
        forme: m['forme'] as String?,
        conditionnement: m['conditionnement'] as String?,
        surOrdonnance: m['sur_ordonnance'] == true,
      );

  factory Medicament.choisi(MedicamentChoisi m) => Medicament(id: m.id, nom: m.nom, dci: m.dci, surOrdonnance: m.surOrdonnance);

  final String id, nom;
  final String? dci, forme, conditionnement;
  final bool surOrdonnance;

  String get detail => [dci, forme, conditionnement].whereType<String>().where((t) => t.isNotEmpty).join(', ');
  MedicamentChoisi get choisi => MedicamentChoisi(id: id, nom: nom, dci: dci, surOrdonnance: surOrdonnance);
}

/// Disponibilité indicative d'un médicament dans une pharmacie. La base ne donne jamais le nombre de boîtes.
class Offre {
  const Offre(this.disponibilite, this.prix);
  final String disponibilite;
  final double? prix;

  bool get reservable => disponibilite != 'indisponible';
  String get libelle => switch (disponibilite) {
        'disponible' => 'Disponible',
        'quantite_limitee' => 'Quantité limitée, à confirmer',
        'a_confirmer' => 'À confirmer',
        _ => 'Indisponible',
      };
}

class PharmacieOffres {
  PharmacieOffres({required this.id, required this.nom, required this.lat, required this.lng, this.adresse, this.telephone, this.distanceKm, this.ouverte = false, Map<String, Offre>? offres}) : offres = offres ?? {};

  final String id, nom;
  final double lat, lng;
  final String? adresse, telephone;
  final double? distanceKm;
  final bool ouverte;

  /// Par identifiant de médicament.
  final Map<String, Offre> offres;

  int get nbReservables => offres.values.where((o) => o.reservable).length;
}

/// Regroupe les lignes de `rechercher_pharmacies` : le plus de médicaments d'abord, puis la plus proche.
List<PharmacieOffres> grouperOffres(List<dynamic> lignes) {
  final par = <String, PharmacieOffres>{};
  for (final l in lignes.cast<Map<dynamic, dynamic>>()) {
    final p = par.putIfAbsent(
      '${l['pharmacie_id']}',
      () => PharmacieOffres(
        id: '${l['pharmacie_id']}',
        nom: '${l['nom']}',
        lat: (l['latitude'] as num).toDouble(),
        lng: (l['longitude'] as num).toDouble(),
        adresse: l['adresse'] as String?,
        telephone: l['telephone'] as String?,
        distanceKm: (l['distance_km'] as num?)?.toDouble(),
        ouverte: l['ouverte_maintenant'] == true,
      ),
    );
    p.offres['${l['medicament_id']}'] = Offre('${l['disponibilite']}', (l['prix'] as num?)?.toDouble());
  }
  return par.values.toList()..sort((a, b) => a.nbReservables != b.nbReservables ? b.nbReservables - a.nbReservables : (a.distanceKm ?? 1e9).compareTo(b.distanceKm ?? 1e9));
}

String prixDinars(num p) => '${p.toStringAsFixed(3).replaceAll('.', ',')} DT';

/// Clé unique d'un envoi : un double appui ou une coupure ne crée jamais deux réservations.
String nouvelleCle() {
  final a = Random.secure();
  final o = List.generate(16, (_) => a.nextInt(256));
  o[6] = (o[6] & 0x0f) | 0x40;
  o[8] = (o[8] & 0x3f) | 0x80;
  final h = o.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class DepotMedicaments {
  const DepotMedicaments();

  SupabaseClient get _db => Supabase.instance.client;
  static const _delai = Duration(seconds: 20);

  /// Nom, DCI ou code-barres (8 chiffres et plus). 20 résultats au plus.
  Future<List<Medicament>> chercher(String texte) async {
    final t = texte.trim(), code = t.replaceAll(' ', '');
    final barres = RegExp(r'^\d{8,14}$').hasMatch(code);
    final r = await _db.rpc<dynamic>('rechercher_medicaments', params: barres ? {'p_code_barres': code} : {'p_texte': t}).timeout(_delai);
    return [for (final m in r as List) Medicament.depuis(Map<String, dynamic>.from(m as Map))];
  }

  Future<List<PharmacieOffres>> pharmacies(List<String> medicaments, double lat, double lng, {double rayonKm = 10}) async => grouperOffres(
      await _db.rpc<dynamic>('rechercher_pharmacies', params: {'p_medicament_ids': medicaments, 'p_latitude': lat, 'p_longitude': lng, 'p_rayon_km': rayonKm}).timeout(_delai) as List);

  /// Les offres d'une seule pharmacie, ou null si elle n'accepte pas de réservation.
  Future<PharmacieOffres?> offresDe(String pharmacieId, List<String> medicaments, double lat, double lng) async =>
      (await pharmacies(medicaments, lat, lng, rayonKm: .5)).where((p) => p.id == pharmacieId).firstOrNull;

  Future<Etablissement?> pharmacie(String id) async {
    final p = await _db.from('pharmacies_publiques').select().eq('id', id).maybeSingle().timeout(_delai);
    return p == null ? null : pharmacieDepuis(p, const [], const []);
  }

  Future<Map<String, dynamic>> reserver(String pharmacieId, Map<Medicament, int> panier, {required bool ordonnanceVue, required String cle}) async =>
      Map<String, dynamic>.from(await _db.rpc<dynamic>('creer_reservation', params: {
        'p_pharmacie_id': pharmacieId,
        'p_lignes': [
          for (final e in panier.entries) {'medicament_id': e.key.id, 'quantite': e.value, 'ordonnance_info_vue': e.key.surOrdonnance && ordonnanceVue},
        ],
        'p_cle_idempotence': cle,
      }).timeout(_delai) as Map);

  /// Alerte dans une pharmacie précise, ou autour d'une position (1 à 20 km).
  Future<String> alerter(String medicamentId, {String? pharmacieId, double? lat, double? lng, int rayonKm = 5}) async {
    final r = await _db.rpc<dynamic>('creer_alerte_retour_stock', params: {
      'p_medicament_id': medicamentId,
      'p_pharmacie_id': pharmacieId,
      'p_latitude': lat,
      'p_longitude': lng,
      'p_rayon_km': rayonKm,
    }).timeout(_delai);
    return '${(r as Map)['code']}';
  }
}

String messageAlerte(String? code) => switch (code) {
      'ok' => 'Alerte créée pour 30 jours. Vous serez prévenu dès le retour en stock.',
      'deja_disponible' => 'Ce médicament est déjà disponible dans cette zone.',
      'alerte_deja_active' => 'Vous suivez déjà ce médicament.',
      'limite_alertes_atteinte' => 'Vous avez déjà 10 alertes actives. Annulez-en une dans « Alertes de stock ».',
      'pharmacie_introuvable' => 'Cette pharmacie n’accepte plus de réservation.',
      _ => 'L’alerte n’a pas pu être créée. Réessayez.',
    };

String messageReservation(Object? code) => switch (code) {
      'stock_indisponible' || 'limite_depassee' => 'Rien n’a été réservé : un ou plusieurs médicaments posent problème.',
      'limite_journaliere_atteinte' => 'Vous avez déjà fait 3 réservations aujourd’hui, annulées comprises. Réessayez demain ou appelez la pharmacie.',
      'pharmacie_inactive' => 'Cette pharmacie n’accepte pas de réservation pour le moment. Choisissez-en une autre.',
      'panier_invalide' => 'Le panier doit contenir entre 1 et 10 médicaments différents.',
      _ => 'La réservation n’a pas abouti. Réessayez.',
    };
