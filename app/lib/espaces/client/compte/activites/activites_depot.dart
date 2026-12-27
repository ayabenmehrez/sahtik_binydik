import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../sante_rendez_vous/depot_sante.dart' show DepotSante;

/// Lit la liste renvoyée par une fonction Supabase.
Future<List<dynamic>> lireListe(String fonction) async {
  final reponse = await Supabase.instance.client.rpc<dynamic>(fonction);
  if (reponse is! List) throw FormatException('$fonction : format non reconnu');
  return reponse;
}

/// Lectures et actions des activités du patient. Remplacé dans les tests.
class ActivitesDepot {
  const ActivitesDepot();

  SupabaseClient get _db => Supabase.instance.client;

  /// Un complément qui échoue ne cache jamais la liste.
  Future<List<dynamic>> _complement(String quoi, Future<List<dynamic>> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('$quoi : $e');
      return const [];
    }
  }

  /// Ajoute le numéro WhatsApp du professionnel, que ces fonctions ne renvoient pas.
  static List<dynamic> _avecWhatsapp(List<dynamic> lignes, String cle, List<dynamic> annuaire) {
    final numeros = {for (final p in annuaire) (p as Map)['id']: p['whatsapp']};
    return [
      for (final l in lignes)
        if (l is Map && l[cle] is Map) {...l, cle: {...l[cle] as Map, 'whatsapp': numeros[(l[cle] as Map)['id']]}} else l,
    ];
  }

  Future<List<dynamic>> rendezVous() async {
    final l = await lireListe('lire_mes_rendez_vous');
    final ids = {for (final r in l) if (r is Map && r['medecin'] is Map) (r['medecin'] as Map)['id']}.nonNulls.toList();
    if (ids.isEmpty) return l;
    return _avecWhatsapp(l, 'medecin', await _complement('WhatsApp', () => _db.from('annuaire_medecins').select('id, whatsapp').inFilter('id', ids)));
  }

  /// Avec le texte du pharmacien quand le motif du refus est « autre ».
  Future<List<dynamic>> reservations() async {
    final l = await lireListe('lire_mes_reservations');
    final autres = [for (final r in l) for (final x in ((r as Map)['lignes'] as List?) ?? const []) if ((x as Map)['motif_refus'] == 'autre') x];
    if (autres.isEmpty) return l;
    final textes = {
      for (final t in await _complement('Motifs', () => _db.from('reservation_ligne').select('id, motif_autre').inFilter('id', [for (final x in autres) x['id']]))) (t as Map)['id']: t['motif_autre'],
    };
    for (final x in autres) {
      x['motif_autre'] = textes[x['id']];
    }
    return l;
  }

  Future<List<dynamic>> soins() => lireListe('lire_mes_demandes_soin');
  Future<List<dynamic>> visites() async {
    final l = await lireListe('lire_mes_visites');
    if (l.isEmpty) return l;
    return _avecWhatsapp(l, 'infirmier', await _complement('WhatsApp', () async => await _db.rpc<dynamic>('annuaire_infirmiers', params: {'p_latitude': null, 'p_longitude': null}) as List));
  }

  Future<List<dynamic>> alertes() => lireListe('lire_mes_alertes_retour_stock');

  /// Lecture directe des tables : la fonction SQL lire_demande_soin échoue pour les patients.
  Future<Map<String, dynamic>> demandeSoin(String id) => const DepotSante().lireDemande(id);

  /// Exécute une fonction métier et renvoie son code (« ok » si réussi).
  Future<String> agir(String fonction, Map<String, dynamic> params) async {
    final r = await Supabase.instance.client.rpc<dynamic>(fonction, params: params);
    return r is Map ? '${r['code']}' : 'erreur';
  }
}
