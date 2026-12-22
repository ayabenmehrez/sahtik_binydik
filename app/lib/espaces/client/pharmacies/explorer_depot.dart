import 'package:supabase_flutter/supabase_flutter.dart';
import 'explorer_modeles.dart';

/// Accès aux données de l'Explorer et des fiches détail.
///
/// [utiliserMock] = true : la LISTE des établissements est fictive (design).
/// Les fonctions publiques de recherche (pharmacies, annuaire_medecins,
/// annuaire_infirmiers) n'ont pas de signature connue : exécuter la requête du
/// guide §9.1 et la coller dans la conversation pour les brancher.
///
/// Les FICHES détail lisent déjà les vraies tables connues (colonnes du récap v13) :
/// horaire_pharmacie, garde_pharmacie, qualification_medecin, horaire_travail.
class ExplorerDepot {
  static const bool utiliserMock = true;

  final SupabaseClient _db = Supabase.instance.client;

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
    if (utiliserMock) return _mock(lat, lng);
    // À BRANCHER : vue/fonction publique des pharmacies, annuaire_medecins, annuaire_infirmiers.
    // Colonnes à remplir : voir Etablissement (avatarUrl = profiles.avatar_url, whatsapp = profiles.whatsapp…).
    throw UnimplementedError('Brancher les fonctions de recherche');
  }

  Future<List<String>> specialites() async {
    if (utiliserMock) return ['Généraliste', 'Dermatologue', 'Pédiatre', 'Cardiologue', 'Gynécologue'];
    final r = await _db.from('specialite').select('nom').order('nom');
    return (r as List).map((e) => e['nom'] as String).toList();
  }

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

  // ---------- Fiches détail ----------

  Future<List<HoraireJour>> horairesPharmacie(String id) async {
    if (utiliserMock) return _horairesMock();
    try {
      final r = await _db.from('horaire_pharmacie').select('jour, heure_debut, heure_fin, ferme').eq('pharmacie_id', id).order('jour').order('heure_debut');
      return (r as List)
          .map((m) => HoraireJour(jour: m['jour'] as int, debut: hhmm(m['heure_debut']?.toString()), fin: hhmm(m['heure_fin']?.toString()), ferme: m['ferme'] == true))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<PeriodeGarde>> gardes(String id) async {
    if (utiliserMock) return [];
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
    if (utiliserMock) {
      return [
        Qualification('Doctorat en médecine', etablissement: 'Faculté de Médecine de Tunis', annee: 2012),
        Qualification('Spécialisation en médecine générale', etablissement: 'CHU Charles Nicolle', annee: 2016),
      ];
    }
    try {
      final r = await _db.from('qualification_medecin').select('intitule, etablissement, annee').eq('medecin_id', medecinId).order('annee', ascending: false);
      return (r as List).map((m) => Qualification(m['intitule'] as String, etablissement: m['etablissement'] as String?, annee: m['annee'] as int?)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<HoraireJour>> horairesTravail(String proId) async {
    if (utiliserMock) {
      return [
        for (var j = 1; j <= 5; j++) HoraireJour(jour: j, debut: '09:00', fin: '17:00', mode: 'sur_rendez_vous'),
        HoraireJour(jour: 6, debut: '09:00', fin: '12:00', mode: 'sans_rendez_vous'),
      ];
    }
    try {
      final r = await _db.from('horaire_travail').select('jour, heure_debut, heure_fin, mode').eq('professionnel_id', proId).order('jour').order('heure_debut');
      return (r as List)
          .map((m) => HoraireJour(jour: m['jour'] as int, debut: hhmm(m['heure_debut']?.toString()), fin: hhmm(m['heure_fin']?.toString()), mode: m['mode'] as String?))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ---------- Données de démonstration ----------

  List<HoraireJour> _horairesMock() => [
        for (var j = 1; j <= 5; j++) HoraireJour(jour: j, debut: '08:00', fin: '22:00'),
        HoraireJour(jour: 6, debut: '08:00', fin: '20:00'),
        HoraireJour(jour: 7, debut: '09:00', fin: '18:00'),
      ];

  List<Etablissement> _mock(double lat, double lng) {
    Etablissement p(String id, String nom, double dLat, double dLng,
            {bool ouvert = true, String? jusqua = '22:00', bool garde = false, bool cnam = true, bool tpe = true, bool pmr = false, String tel = '+21671240000'}) =>
        Etablissement(
          id: id, type: TypeEtab.pharmacie, nom: nom, lat: lat + dLat, lng: lng + dLng,
          adresse: 'Avenue Habib Bourguiba, Tunis', telephone: tel,
          cnam: cnam, tpe: tpe, pmr: pmr, deGarde: garde, ouvert: ouvert, ouvertJusqua: jusqua, dispoMaintenant: ouvert,
        );
    return [
      p('p1', 'Pharmacie Centrale', 0.004, 0.002, pmr: true),
      p('p2', 'Pharmacie El Manar', -0.006, 0.006, garde: true, jusqua: '02:00'),
      p('p3', 'Pharmacie de la Marsa', 0.010, -0.007, ouvert: false, jusqua: null, tpe: false),
      p('p4', 'Pharmacie Ennasr', -0.003, -0.009),
      Etablissement(
        id: 'm1', type: TypeEtab.medecin, nom: 'Dr. Salma Ben Ali', sousTitre: 'Généraliste',
        lat: lat + 0.007, lng: lng + 0.004, adresse: '12 rue de Marseille, Tunis',
        telephone: '+21698765432', whatsapp: '+21698765432', cnam: true, tpe: true, pmr: true, sansRdv: true,
        ouvert: true, dispoMaintenant: true, dureeConsultationMin: 30,
        presentation: 'Médecin généraliste, je suis mes patients de tout âge : bilans de santé, suivi des maladies chroniques et consultations de médecine générale.',
      ),
      Etablissement(
        id: 'm2', type: TypeEtab.medecin, nom: 'Dr. Karim Trabelsi', sousTitre: 'Cardiologue',
        lat: lat - 0.005, lng: lng + 0.003, adresse: '5 avenue de la Liberté, Tunis',
        telephone: '+21671000111', cnam: true, pmr: true, ouvert: true, dispoMaintenant: true, dureeConsultationMin: 45,
        presentation: 'Cardiologue : consultations, électrocardiogramme et suivi de l\'hypertension.',
      ),
      Etablissement(
        id: 'i1', type: TypeEtab.infirmier, nom: 'Amira Gharbi',
        lat: lat + 0.002, lng: lng - 0.006, telephone: '+21655123456', whatsapp: '+21655123456',
        cnam: true, tpe: false, ouvert: true, dispoMaintenant: true, zoneRayonKm: 15, modeDeplacement: 'Voiture',
        presentation: 'Infirmière diplômée d\'État, soins à domicile sur Tunis et sa banlieue : injections, pansements, prises de sang.',
        soins: [
          SoinPropose('Injection', dureeMin: 15, tarif: 8),
          SoinPropose('Pansement', dureeMin: 30, tarif: 15),
          SoinPropose('Prise de sang', dureeMin: 20, tarif: 12),
        ],
      ),
    ];
  }
}
