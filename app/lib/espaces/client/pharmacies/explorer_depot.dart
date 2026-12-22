import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'explorer_modeles.dart';

/// Accès aux données de l'Explorer et des fiches détail.
///
/// Sources réelles (migration 20261217020450) : vues `pharmacies_publiques` et `annuaire_medecins`,
/// fonction `annuaire_infirmiers`, tables `horaire_pharmacie` et `garde_pharmacie`.
class ExplorerDepot {
  ExplorerDepot({SupabaseClient? db}) : _db = db ?? Supabase.instance.client;

  final SupabaseClient _db;

  /// Photo de profil d'un médecin / infirmier = `profiles.avatar_url`, définie dans son propre espace.
  /// La valeur peut être une URL complète ou un chemin dans le stockage.
  /// ⚠️ À VÉRIFIER : nom du bucket des photos de profil (aucun bucket public de photos
  /// n'est décrit dans les documents ; seul `documents-patients`, privé, est cité).
  static const String bucketAvatars = 'avatars';

  String? urlAvatar(String? valeur) {
    if (valeur == null || valeur.isEmpty) return null;
    if (valeur.startsWith('http')) return valeur;
    return _db.storage.from(bucketAvatars).getPublicUrl(valeur);
  }

  Future<List<Etablissement>> charger({required double lat, required double lng}) async {
    final (pharmacies, horaires, gardes, medecins, infirmiers, soins, disponibles) = await (
      _db.from('pharmacies_publiques').select().limit(1000),
      // Seul le jour en cours sert à savoir si la pharmacie est ouverte ; la fiche lit la semaine entière
      _db
          .from('horaire_pharmacie')
          .select('pharmacie_id, jour, heure_debut, heure_fin, ferme')
          .eq('jour', maintenantTunis().weekday)
          .limit(1000),
      _db
          .from('garde_pharmacie')
          .select('pharmacie_id, debut, fin')
          .gte('fin', DateTime.now().toUtc().toIso8601String())
          .limit(1000),
      _db.from('annuaire_medecins').select().limit(1000),
      _db.rpc('annuaire_infirmiers', params: {'p_latitude': lat, 'p_longitude': lng}),
      _db.from('infirmier_type_soin').select('infirmier_id, duree_min, tarif, type_soin(nom)').limit(1000),
      _disponibles(),
    ).wait;

    final horairesDe = <String, List<HoraireJour>>{};
    for (final h in horaires) {
      (horairesDe['${h['pharmacie_id']}'] ??= []).add(_horaire(h));
    }
    final gardesDe = <String, List<PeriodeGarde>>{};
    for (final g in gardes) {
      (gardesDe['${g['pharmacie_id']}'] ??= []).add(PeriodeGarde(DateTime.parse(g['debut']), DateTime.parse(g['fin'])));
    }
    final soinsDe = <String, List<SoinPropose>>{};
    for (final s in soins) {
      final nom = (s['type_soin'] as Map?)?['nom'];
      if (nom == null) continue;
      (soinsDe['${s['infirmier_id']}'] ??= [])
          .add(SoinPropose('$nom', dureeMin: (s['duree_min'] as num?)?.toInt(), tarif: (s['tarif'] as num?)?.toDouble()));
    }
    final liste = [
      for (final p in pharmacies) pharmacieDepuis(p, horairesDe['${p['id']}'] ?? const [], gardesDe['${p['id']}'] ?? const []),
      for (final m in medecins) medecinDepuis(m, urlAvatar(m['avatar_url'] as String?)),
      for (final i in (infirmiers as List)) infirmierDepuis(Map<String, dynamic>.from(i as Map), urlAvatar(i['avatar_url'] as String?), lat, lng, soinsDe['${i['id']}'] ?? const []),
    ];
    _marquerDisponibles(liste, disponibles);
    return liste;
  }

  /// « Disponible maintenant » des médecins et infirmiers (cahier §4.2), calculé par la base.
  /// Vide si la fonction ne répond pas : la disponibilité reste « à confirmer », jamais « absente ».
  Future<Map<String, bool>> _disponibles() async {
    try {
      final r = await _db.rpc<dynamic>('professionnels_disponibles') as List;
      return {for (final x in r.cast<Map<dynamic, dynamic>>()) '${x['id']}': x['disponible'] == true};
    } catch (e) {
      debugPrint('Disponibilités : $e');
      return const {};
    }
  }

  static void _marquerDisponibles(List<Etablissement> liste, Map<String, bool> disponibles) {
    for (final e in liste) {
      final d = disponibles[e.id];
      if (d == null || e.type == TypeEtab.pharmacie) continue;
      e.dispoMaintenant = d;
      e.dispoConnue = true;
    }
  }

  static HoraireJour _horaire(Map<String, dynamic> m) => HoraireJour(
        jour: (m['jour'] as num).toInt(),
        debut: m['heure_debut'] == null ? null : hhmm('${m['heure_debut']}'),
        fin: m['heure_fin'] == null ? null : hhmm('${m['heure_fin']}'),
        ferme: m['ferme'] == true,
        mode: m['mode'] as String?,
      );

  Future<List<String>> specialites() async {
    final r = await _db.from('specialite').select('nom').order('nom');
    return (r as List).map((e) => e['nom'] as String).toList();
  }

  Future<int> notificationsNonLues() async {
    try {
      final r = await _db.rpc('compter_notifications_non_lues');
      return (r as num).toInt();
    } catch (_) {
      return 0;
    }
  }

  Future<String?> avatarUrl() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final r = await _db.from('profiles').select('avatar_url').eq('id', uid).maybeSingle();
      return r?['avatar_url'] as String?;
    } catch (_) {
      return null;
    }
  }

  // ---------- Fiches détail ----------

  Future<List<HoraireJour>> horairesPharmacie(String id) async {
    try {
      final r = await _db.from('horaire_pharmacie').select('jour, heure_debut, heure_fin, ferme').eq('pharmacie_id', id).order('jour').order('heure_debut');
      return (r as List)
          .map((m) => _horaire(Map<String, dynamic>.from(m as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Horaires habituels d'un médecin ; vide s'ils ne sont pas renseignés ou pas lisibles.
  Future<List<HoraireJour>> horairesMedecin(String id) async {
    try {
      final r = await _db.rpc<dynamic>('horaires_medecin', params: {'p_medecin_id': id}) as List;
      return [for (final m in r) _horaire(Map<String, dynamic>.from(m as Map))];
    } catch (e) {
      debugPrint('Horaires du médecin : $e');
      return [];
    }
  }

  Future<List<PeriodeGarde>> gardes(String id) async {
    try {
      final r = await _db
          .from('garde_pharmacie')
          .select('debut, fin')
          .eq('pharmacie_id', id)
          .gte('fin', DateTime.now().toUtc().toIso8601String())
          .order('debut')
          .limit(5);
      return (r as List).map((m) => PeriodeGarde(DateTime.parse(m['debut']), DateTime.parse(m['fin']))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Qualification>> qualifications(String medecinId) async {
    try {
      final r = await _db.from('qualification_medecin').select('intitule, etablissement, annee').eq('medecin_id', medecinId).order('annee', ascending: false);
      return (r as List).map((m) => Qualification(m['intitule'] as String, etablissement: m['etablissement'] as String?, annee: m['annee'] as int?)).toList();
    } catch (_) {
      return [];
    }
  }
}
