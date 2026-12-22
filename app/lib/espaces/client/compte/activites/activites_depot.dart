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

  Future<List<dynamic>> rendezVous() => lireListe('lire_mes_rendez_vous');
  Future<List<dynamic>> reservations() => lireListe('lire_mes_reservations');
  Future<List<dynamic>> soins() => lireListe('lire_mes_demandes_soin');
  Future<List<dynamic>> visites() => lireListe('lire_mes_visites');
  Future<List<dynamic>> alertes() => lireListe('lire_mes_alertes_retour_stock');

  /// Lecture directe des tables : la fonction SQL lire_demande_soin échoue pour les patients.
  Future<Map<String, dynamic>> demandeSoin(String id) => const DepotSante().lireDemande(id);

  /// Exécute une fonction métier et renvoie son code (« ok » si réussi).
  Future<String> agir(String fonction, Map<String, dynamic> params) async {
    final r = await Supabase.instance.client.rpc<dynamic>(fonction, params: params);
    return r is Map ? '${r['code']}' : 'erreur';
  }
}
