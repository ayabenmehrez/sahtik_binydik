import 'package:supabase_flutter/supabase_flutter.dart';
import 'explorer_modeles.dart';

/// Accès aux données de la page Explorer et des fiches.
///
/// ⚠️ Tant que [utiliserMock] est true, des données de démonstration sont
/// affichées (pour valider le design). Pour brancher le vrai backend, il faut
/// les signatures exactes des fonctions (guide §0 règle 1 et §9.1) et les
/// colonnes des tables (inventaire_colonnes.csv).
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
    // Chaque Etablissement doit recevoir : horaires, qualifications, soins, présentation, avatarUrl…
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

  // ---------- Données de démonstration ----------

  List<HoraireJour> _semaine({
    String d = '08:00',
    String f = '22:00',
    String sd = '08:00',
    String sf = '20:00',
    String? dd = '09:00',
    String? df = '18:00',
  }) =>
      [
        for (var j = 1; j <= 5; j++) HoraireJour(jour: j, debut: d, fin: f),
        HoraireJour(jour: 6, debut: sd, fin: sf),
        dd == null ? HoraireJour(jour: 7, ferme: true) : HoraireJour(jour: 7, debut: dd, fin: df),
      ];

  List<Etablissement> _mock(double lat, double lng) {
    Etablissement p(String id, String nom, double dLat, double dLng,
            {bool ouvert = true,
            String? jusqua = '22:00',
            bool garde = false,
            bool cnam = true,
            bool tpe = true,
            bool pmr = false,
            List<HoraireJour>? horaires}) =>
        Etablissement(
          id: id, type: TypeEtab.pharmacie, nom: nom, lat: lat + dLat, lng: lng + dLng,
          adresse: 'Avenue Habib Bourguiba, Tunis', telephone: '+21671000000', whatsapp: '+21671000000',
          cnam: cnam, tpe: tpe, pmr: pmr, deGarde: garde, ouvert: ouvert, ouvertJusqua: jusqua,
          dispoMaintenant: ouvert, horaires: horaires ?? _semaine(),
        );
    Etablissement m(String id, String nom, String spe, double dLat, double dLng, {bool sansRdv = false}) =>
        Etablissement(
          id: id, type: TypeEtab.medecin, nom: nom, sousTitre: spe, lat: lat + dLat, lng: lng + dLng,
          adresse: 'Cabinet médical, Avenue de la Liberté, Tunis', telephone: '+21671000001',
          whatsapp: '+21671000001', cnam: true, pmr: true, sansRdv: sansRdv, ouvert: true, dispoMaintenant: true,
          dureeConsultationMin: 20,
          presentation: 'Consultations de $spe. Suivi personnalisé et prise en charge à l\'écoute du patient. (texte de démonstration)',
          horaires: _semaine(d: '08:00', f: '18:00', sd: '08:00', sf: '12:00', dd: null),
          qualifications: [
            Qualification('Doctorat en médecine', etablissement: 'Faculté de médecine de Tunis', annee: 2008),
            Qualification('Spécialisation en $spe', etablissement: 'CHU Charles Nicolle', annee: 2013),
          ],
        );
    Etablissement i(String id, String nom, double dLat, double dLng) => Etablissement(
          id: id, type: TypeEtab.infirmier, nom: nom, lat: lat + dLat, lng: lng + dLng,
          telephone: '+21671000002', whatsapp: '+21671000002', cnam: true, ouvert: true, dispoMaintenant: true,
          zoneRayonKm: 20, modeDeplacement: 'voiture',
          presentation: 'Soins infirmiers à domicile : pansements, injections, prises de sang, suivi post-opératoire. (texte de démonstration)',
          qualifications: [Qualification('Diplôme d\'État d\'infirmier', etablissement: 'ISSAT Tunis', annee: 2015)],
          soins: [
            SoinPropose('Injection', dureeMin: 15, tarif: 15),
            SoinPropose('Pansement', dureeMin: 30, tarif: 25),
            SoinPropose('Prise de sang', dureeMin: 20, tarif: 20),
          ],
        );
    return [
      p('p1', 'Pharmacie Centrale', 0.004, 0.002, pmr: true),
      p('p2', 'Pharmacie El Manar', -0.006, 0.006, garde: true, jusqua: '02:00', horaires: _semaine(f: '23:00', sf: '23:00', df: '22:00')),
      p('p3', 'Pharmacie de la Marsa', 0.010, -0.007, ouvert: false, jusqua: null, tpe: false),
      p('p4', 'Pharmacie Ennasr', -0.003, -0.009),
      m('m1', 'Dr. Salma Ben Ali', 'Généraliste', 0.007, 0.004, sansRdv: true),
      m('m2', 'Dr. Karim Trabelsi', 'Cardiologue', -0.005, 0.003),
      i('i1', 'Amira Gharbi', 0.002, -0.006),
    ];
  }
}