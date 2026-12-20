import 'package:supabase_flutter/supabase_flutter.dart';
import 'explorer_modeles.dart';

/// Accès aux données de la page Explorer.
///
/// ⚠️ Tant que [utiliserMock] est true, des données de démonstration sont
/// affichées (pour valider le design). Pour brancher le vrai backend, il faut
/// les signatures exactes des fonctions (guide §0 règle 1 et §9.1) : exécuter la
/// requête du §9.1 dans le SQL Editor et la coller dans la conversation.
class ExplorerDepot {
  static const bool utiliserMock = true;

  final SupabaseClient _db = Supabase.instance.client;

  Future<List<Etablissement>> charger({required double lat, required double lng}) async {
    if (utiliserMock) return _mock(lat, lng);

    // À BRANCHER (noms issus du récap v13, paramètres À VÉRIFIER) :
    //  - pharmacies : vue/fonction publique des pharmacies + horaire_pharmacie + garde_pharmacie
    //  - médecins   : vue annuaire_medecins (+ plages pour « disponible maintenant »)
    //  - infirmiers : fonction annuaire_infirmiers (position du client en paramètre)
    //  - visiteur   : fonction carte_publique (latitude, longitude, rayon) -> type + position seulement
    throw UnimplementedError('Brancher les fonctions de recherche');
  }

  Future<List<String>> specialites() async {
    if (utiliserMock) {
      return ['Généraliste', 'Dermatologue', 'Pédiatre', 'Cardiologue', 'Gynécologue'];
    }
    final r = await _db.from('specialite').select('nom').order('nom');
    return (r as List).map((e) => e['nom'] as String).toList();
  }

  /// `compter_notifications_non_lues` existe (guide §5, migration 20) ; sa signature exacte est à vérifier.
  Future<int> notificationsNonLues() async {
    if (utiliserMock) return 2;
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

  List<Etablissement> _mock(double lat, double lng) {
    Etablissement p(String id, String nom, double dLat, double dLng,
            {bool ouvert = true, String? jusqua = '22:00', bool garde = false, bool cnam = true, bool tpe = true, bool pmr = false}) =>
        Etablissement(
          id: id, type: TypeEtab.pharmacie, nom: nom, lat: lat + dLat, lng: lng + dLng,
          adresse: 'Avenue Habib Bourguiba, Tunis', telephone: '+21671000000',
          cnam: cnam, tpe: tpe, pmr: pmr, deGarde: garde, ouvert: ouvert, ouvertJusqua: jusqua,
          dispoMaintenant: ouvert,
        );
    Etablissement m(String id, String nom, String spe, double dLat, double dLng, {bool sansRdv = false}) =>
        Etablissement(
          id: id, type: TypeEtab.medecin, nom: nom, sousTitre: spe, lat: lat + dLat, lng: lng + dLng,
          adresse: 'Cabinet, Tunis', cnam: true, pmr: true, sansRdv: sansRdv, ouvert: true, dispoMaintenant: true,
        );
    Etablissement i(String id, String nom, double dLat, double dLng) => Etablissement(
          id: id, type: TypeEtab.infirmier, nom: nom, lat: lat + dLat, lng: lng + dLng,
          cnam: true, ouvert: true, dispoMaintenant: true,
        );
    return [
      p('p1', 'Pharmacie Centrale', 0.004, 0.002, pmr: true),
      p('p2', 'Pharmacie El Manar', -0.006, 0.006, garde: true, jusqua: '02:00'),
      p('p3', 'Pharmacie de la Marsa', 0.010, -0.007, ouvert: false, jusqua: null, tpe: false),
      p('p4', 'Pharmacie Ennasr', -0.003, -0.009),
      m('m1', 'Dr. Salma Ben Ali', 'Généraliste', 0.007, 0.004, sansRdv: true),
      m('m2', 'Dr. Karim Trabelsi', 'Cardiologue', -0.005, 0.003),
      i('i1', 'Amira Gharbi', 0.002, -0.006),
    ];
  }
}