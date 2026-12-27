import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/position.dart';

typedef Position2 = ({double lat, double lng});

/// Soin du référentiel `type_soin`.
class TypeSoin {
  const TypeSoin({required this.id, required this.nom, required this.dureeMin, this.surOrdonnance = false, this.autre = false});

  factory TypeSoin.depuis(Map<String, dynamic> m) => TypeSoin(
        id: '${m['id']}',
        nom: majuscule('${m['nom']}'),
        dureeMin: (m['duree_standard_min'] as num).toInt(),
        surOrdonnance: m['sur_ordonnance'] == true,
        autre: m['est_autre'] == true,
      );

  final String id, nom;
  final int dureeMin;
  final bool surOrdonnance, autre;
}

/// Adresse enregistrée dans le compte (`adresse_client`).
class AdresseClient {
  const AdresseClient({required this.id, required this.adresse, required this.position, this.libelle, this.acces, this.principale = false});

  factory AdresseClient.depuis(Map<String, dynamic> m) => AdresseClient(
        id: '${m['id']}',
        adresse: '${m['adresse']}',
        libelle: m['libelle'] as String?,
        acces: m['instructions_acces'] as String?,
        principale: m['est_principale'] == true,
        position: (lat: (m['latitude'] as num).toDouble(), lng: (m['longitude'] as num).toDouble()),
      );

  final bool principale;
  final String id, adresse;
  final String? libelle, acces;
  final Position2 position;
}

/// Tout ce que `creer_demande_soin` attend.
class DemandeSoin {
  const DemandeSoin({
    required this.soins,
    required this.adresse,
    required this.position,
    this.description,
    this.acces,
    this.date,
    this.recurrence = 'aucune',
    this.occurrences = 1,
    this.infirmierId,
    this.notes,
    this.ordonnanceVue = false,
    this.origineId,
  });

  final List<TypeSoin> soins;
  final String adresse;
  final Position2 position;
  final String? description, acces, infirmierId, notes, origineId;

  /// null = dès que possible.
  final DateTime? date;
  final String recurrence;
  final int occurrences;
  final bool ordonnanceVue;

  Map<String, dynamic> get parametres => {
        'p_items': [
          for (final s in soins) {'type_soin_id': s.id, 'quantite': 1, if (s.autre) 'description_libre': description},
        ],
        'p_mode': infirmierId == null ? 'diffusion' : 'direct',
        'p_infirmier_id': infirmierId,
        'p_adresse_texte': adresse,
        'p_latitude': position.lat,
        'p_longitude': position.lng,
        'p_instructions_acces': acces,
        'p_mode_horaire': date == null ? 'des_que_possible' : 'date_precise',
        'p_date_souhaitee': date?.toUtc().toIso8601String(),
        'p_recurrence': recurrence,
        'p_nb_occurrences': occurrences,
        'p_notes': notes,
        'p_ordonnance_info_vue': ordonnanceVue,
        'p_demande_origine_id': origineId,
      };
}

String majuscule(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// Instant réel pour une heure lue à Tunis (UTC+1 toute l'année).
DateTime instantTunis(int annee, int mois, int jour, [int heure = 0, int minute = 0]) => DateTime.utc(annee, mois, jour, heure - 1, minute);

/// Heure murale de Tunis d'un instant.
DateTime aTunis(DateTime d) => d.toUtc().add(const Duration(hours: 1));

String heureTunis(DateTime d) {
  final t = aTunis(d);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

const moisLibelles = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

/// « Mardi 9 décembre », à partir d'une heure murale.
String jourLong(DateTime t) => '${joursLibelles[t.weekday - 1]} ${t.day}${t.day == 1 ? 'er' : ''} ${moisLibelles[t.month - 1]}';

/// Un rendez-vous ou un soin daté commence au moins 2 heures après la demande (cahier §7.1 et §8.8).
const delaiMinimum = Duration(hours: 2);

/// Position de l'appareil. [demander] = false : ne montre jamais la demande d'autorisation.
Future<Position2?> lirePosition({bool demander = true}) async {
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied && demander) p = await Geolocator.requestPermission();
    if (p != LocationPermission.always && p != LocationPermission.whileInUse) return null;
    final pos = await Geolocator.getCurrentPosition(locationSettings: reglagesPosition(discret: !demander));
    // Hors de Tunisie, une distance de milliers de kilomètres n'aide personne
    if (!demander && !enTunisie(pos.latitude, pos.longitude)) return null;
    return (lat: pos.latitude, lng: pos.longitude);
  } catch (e) {
    debugPrint('Position : $e');
    return null;
  }
}

/// Lecture et envoi des rendez-vous et des soins. Aucune donnée fictive : tout vient de la base.
class DepotSante {
  const DepotSante();

  SupabaseClient get _db => Supabase.instance.client;
  static const _delai = Duration(seconds: 20);

  String? _avatar(Object? v) => v is String && v.startsWith('http') ? v : null;

  /// Par ordre alphabétique ; voir [trierParDistance].
  Future<List<Etablissement>> medecins() async {
    final l = await _db.from('annuaire_medecins').select().limit(1000).timeout(_delai);
    return [for (final m in l) medecinDepuis(m, _avatar(m['avatar_url']))]..sort((a, b) => sansAccents(a.nom).compareTo(sansAccents(b.nom)));
  }

  Future<Etablissement?> medecin(String id) async {
    final m = await _db.from('annuaire_medecins').select().eq('id', id).maybeSingle().timeout(_delai);
    return m == null ? null : medecinDepuis(m, _avatar(m['avatar_url']));
  }

  /// Débuts des créneaux libres d'un jour (date de Tunis), au moins 2 heures à l'avance.
  Future<List<DateTime>> creneaux(String medecinId, DateTime jour) async {
    final date = '${jour.year}-${jour.month.toString().padLeft(2, '0')}-${jour.day.toString().padLeft(2, '0')}';
    final r = await _db.rpc<dynamic>('creneaux_disponibles', params: {'p_medecin_id': medecinId, 'p_date': date}).timeout(_delai) as List;
    final limite = DateTime.now().add(delaiMinimum);
    return [
      for (final c in r)
        if (!DateTime.parse('${(c as Map)['debut']}').isBefore(limite)) DateTime.parse('${c['debut']}'),
    ];
  }

  Future<Map<String, dynamic>> _appeler(String fonction, Map<String, dynamic> p) async =>
      Map<String, dynamic>.from(await _db.rpc<dynamic>(fonction, params: p).timeout(_delai) as Map);

  Future<Map<String, dynamic>> demanderRendezVous(String medecinId, DateTime debut) =>
      _appeler('creer_rendez_vous', {'p_medecin_id': medecinId, 'p_debut': debut.toUtc().toIso8601String()});

  Future<List<TypeSoin>> typesSoin() async {
    final l = [for (final t in await _db.from('type_soin').select('id, nom, duree_standard_min, sur_ordonnance, est_autre').order('nom').timeout(_delai)) TypeSoin.depuis(t)];
    return [...l.where((t) => !t.autre), ...l.where((t) => t.autre)];
  }

  /// Infirmiers vérifiés, ceux dont la zone couvre l'adresse d'abord.
  Future<List<Etablissement>> infirmiers(Position2? lieu) async {
    final (l, soins) = await (
      _db.rpc<dynamic>('annuaire_infirmiers', params: {'p_latitude': lieu?.lat, 'p_longitude': lieu?.lng}),
      _db.from('infirmier_type_soin').select('infirmier_id, duree_min, tarif, type_soin(nom)').limit(1000),
    ).wait.timeout(_delai);
    final soinsDe = <String, List<SoinPropose>>{};
    for (final s in soins) {
      final nom = (s['type_soin'] as Map?)?['nom'];
      if (nom != null) {
        (soinsDe['${s['infirmier_id']}'] ??= []).add(SoinPropose(majuscule('$nom'), dureeMin: (s['duree_min'] as num?)?.toInt(), tarif: (s['tarif'] as num?)?.toDouble()));
      }
    }
    final r = [
      for (final i in l as List)
        infirmierDepuis(Map<String, dynamic>.from(i as Map), _avatar(i['avatar_url']), lieu?.lat ?? 0, lieu?.lng ?? 0, soinsDe['${i['id']}'] ?? const []),
    ];
    int rang(Etablissement e) => dansSaZone(e) ? 0 : 1;
    return r..sort((a, b) => rang(a) != rang(b) ? rang(a) - rang(b) : (a.distanceKm ?? 1e9).compareTo(b.distanceKm ?? 1e9));
  }

  Future<List<AdresseClient>> adresses() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    final l = await _db
        .from('adresse_client')
        .select('id, libelle, adresse, latitude, longitude, instructions_acces, est_principale')
        .eq('client_id', uid)
        .order('est_principale', ascending: false)
        .order('cree_le', ascending: false)
        .limit(10)
        .timeout(_delai);
    return [for (final a in l) AdresseClient.depuis(a)];
  }

  /// Ajoute une adresse, ou modifie celle de [id].
  Future<void> garderAdresse(String adresse, Position2 p, String? acces, {String? id, String? libelle}) async {
    final v = {'adresse': adresse, 'latitude': p.lat, 'longitude': p.lng, 'instructions_acces': acces};
    final t = _db.from('adresse_client');
    await (id == null ? t.insert({...v, 'client_id': _db.auth.currentUser!.id, 'libelle': libelle}) : t.update({...v, 'libelle': libelle}).eq('id', id)).timeout(_delai);
  }

  Future<void> supprimerAdresse(String id) => _db.from('adresse_client').delete().eq('id', id).timeout(_delai);

  /// Une seule adresse principale par client (index unique) : l'ancienne est retirée d'abord.
  Future<void> choisirPrincipale(String id) async {
    final t = _db.from('adresse_client');
    await t.update({'est_principale': false}).eq('client_id', _db.auth.currentUser!.id).eq('est_principale', true).timeout(_delai);
    await t.update({'est_principale': true}).eq('id', id).timeout(_delai);
  }

  /// Cherche une adresse en Tunisie (Nominatim : une recherche par appui, jamais pendant la frappe).
  Future<Position2?> localiser(String adresse) async {
    final r = await http.get(
      Uri.https('nominatim.openstreetmap.org', '/search', {'q': adresse, 'format': 'json', 'limit': '1', 'countrycodes': 'tn'}),
      headers: kIsWeb ? null : const {'User-Agent': 'Sa7tikBinydik/1.0'},
    ).timeout(const Duration(seconds: 12));
    final l = jsonDecode(r.body) as List;
    if (l.isEmpty) return null;
    return (lat: double.parse('${(l[0] as Map)['lat']}'), lng: double.parse('${(l[0] as Map)['lon']}'));
  }

  Future<Map<String, dynamic>> envoyerDemande(DemandeSoin d) => _appeler('creer_demande_soin', d.parametres);

  /// Même forme que `lire_demande_soin`, lue directement sous RLS : cette fonction échouait pour tous les clients
  /// (« record v_dest is not assigned yet »). Corrigée par la migration 20261222210000, appliquée le 2026-12-22.
  Future<Map<String, dynamic>> lireDemande(String id) async {
    final (d, annuaire) = await (
      _db
          .from('demande_soin')
          .select('id, statut, mode, mode_horaire, date_souhaitee, duree_estimee_min, recurrence, nb_occurrences, expire_le, notes, adresse_texte, latitude, longitude, instructions_acces, '
              'demande_soin_item(type_soin_id, quantite, description_libre, type_soin(nom)), '
              'demande_soin_destinataire(infirmier_id, reponse, date_proposee, distance_km, hors_zone), '
              'visite(id, occurrence, statut, debut_prevu, fin_prevue, debut_reel, fin_reelle, nb_reports)')
          .eq('id', id)
          .single(),
      _db.rpc<dynamic>('annuaire_infirmiers', params: {'p_latitude': null, 'p_longitude': null}),
    ).wait.timeout(_delai);
    return demandeDepuis(d, annuaire as List);
  }
}

void trierParDistance(List<Etablissement> l, Position2 moi) {
  for (final e in l) {
    if (e.surCarte) e.distanceKm = distanceEntre(moi.lat, moi.lng, e.lat, e.lng);
  }
  l.sort((a, b) => (a.distanceKm ?? 1e9).compareTo(b.distanceKm ?? 1e9));
}

/// Ligne de `demande_soin` et ses tables liées, remise à la forme de `lire_demande_soin`.
Map<String, dynamic> demandeDepuis(Map<String, dynamic> d, List<dynamic> annuaire) {
  final noms = {for (final i in annuaire.cast<Map<dynamic, dynamic>>()) '${i['id']}': i};
  List<Map<String, dynamic>> liste(String cle) => [for (final x in d[cle] as List? ?? const []) Map<String, dynamic>.from(x as Map)];
  return {
    for (final MapEntry(:key, :value) in d.entries)
      if (value is! List) key: value,
    'adresse': {'texte': d['adresse_texte'], 'latitude': d['latitude'], 'longitude': d['longitude'], 'instructions_acces': d['instructions_acces']},
    'soins': [
      for (final s in liste('demande_soin_item')) {...s, 'nom': (s['type_soin'] as Map?)?['nom']}..remove('type_soin'),
    ],
    'destinataires': [
      for (final x in liste('demande_soin_destinataire')) {...x, 'nom': noms['${x['infirmier_id']}']?['nom'], 'prenom': noms['${x['infirmier_id']}']?['prenom']},
    ],
    'visites': liste('visite')..sort((a, b) => (a['occurrence'] as num).compareTo(b['occurrence'] as num)),
  };
}

bool dansSaZone(Etablissement e) => e.distanceKm != null && e.zoneRayonKm != null && e.distanceKm! <= e.zoneRayonKm!;

/// Raison d'un refus, en clair, avec ce que le client peut faire.
String messageCode(Object? code) => switch (code) {
      'creneau_indisponible' => 'Ce créneau vient d’être pris ou n’est plus proposé. Choisissez-en un autre.',
      'demande_deja_en_cours' => 'Vous avez déjà une demande en attente chez ce médecin. Attendez sa réponse ou annulez-la.',
      'client_deja_occupe' => 'Vous avez déjà un rendez-vous confirmé à cette heure.',
      'medecin_introuvable' => 'Ce médecin ne prend plus de rendez-vous dans l’application.',
      'demande_deja_en_attente' => 'Vous avez déjà une demande de soin en attente. Annulez-la avant d’en envoyer une autre.',
      'aucun_infirmier' => 'Aucun infirmier disponible pour ce soin, à cette adresse et à ce moment. Choisissez un infirmier précis ou une autre date.',
      'infirmier_introuvable' => 'Cet infirmier n’est plus disponible dans l’application. Choisissez-en un autre.',
      'soin_non_propose' => 'Cet infirmier ne pratique pas tous les soins demandés. Choisissez-en un autre, ou diffusez la demande.',
      'ordonnance_info_requise' => 'Confirmez que vous avez lu l’information sur l’ordonnance.',
      'date_invalide' => 'Choisissez une date à venir.',
      'recurrence_invalide' => 'Le nombre de visites doit être compris entre 2 et 30.',
      'adresse_invalide' => 'Indiquez une adresse et sa position.',
      'soins_invalides' => 'Choisissez entre 1 et 10 soins.',
      'demande_origine_invalide' => 'Cette ancienne demande ne peut plus être relancée. Créez une nouvelle demande.',
      _ => 'L’envoi n’a pas abouti. Vérifiez votre connexion puis réessayez.',
    };
