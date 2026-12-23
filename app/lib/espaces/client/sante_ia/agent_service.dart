import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pharmacies/position.dart';
import 'langue.dart';

/// Accès à l'IA Agent (Edge Function `chat-agent`, cahier client §9).
/// Flutter n'appelle jamais Gemini directement : tout passe par l'Edge Function.

class ReponseAgent {
  ReponseAgent({
    required this.code,
    required this.message,
    this.urgence = false,
    this.intention,
    this.reformulation,
    this.question,
    this.resultats,
    this.motsCles = const [],
    this.points = const [],
    this.signesAlerte = const [],
    this.reponsesRapides = const [],
    this.restant,
    this.parler = Parler.fr,
  });

  /// ok | mode_degrade
  final String code;
  final String message;
  final bool urgence;
  final String? intention;
  final String? reformulation;
  final String? question;

  /// Résultats interactifs : `type` = medecins | infirmiers | medicaments_a_confirmer
  /// | ouvrir_scanner | position_requise | erreur | pharmacies | pharmacies_proches | suivi | fiche_medicament
  final Map<String, dynamic>? resultats;
  final List<String> motsCles;

  /// Informations clés (puces), signes d'alerte et réponses proposées au client.
  final List<String> points;
  final List<String> signesAlerte;
  final List<String> reponsesRapides;
  final int? restant;

  /// Langue de la réponse, identique à celle du message du client.
  final Parler parler;

  static List<String> _textes(dynamic v) =>
      v is List ? v.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList() : const [];

  bool get modeDegrade => code == 'mode_degrade';

  factory ReponseAgent.depuisJson(Map<String, dynamic> d) => ReponseAgent(
        code: (d['code'] ?? 'ok').toString(),
        message: d['diagnostic'] == 'aucune_cle_ia_configuree'
            ? "${d['message'] ?? ''}\n(Configuration : aucune clé d'IA n'est définie sur le serveur.)"
            : (d['message'] ?? '').toString(),
        urgence: d['urgence'] == true,
        intention: d['intention']?.toString(),
        reformulation: d['reformulation']?.toString(),
        question: d['question']?.toString(),
        resultats: d['resultats'] is Map ? Map<String, dynamic>.from(d['resultats'] as Map) : null,
        motsCles: _textes(d['mots_cles']),
        points: _textes(d['points']),
        signesAlerte: _textes(d['signes_alerte']),
        reponsesRapides: _textes(d['reponses_rapides']),
        restant: (d['restant'] as num?)?.toInt(),
        parler: parlerDepuisCode(d['parler']?.toString()),
      );
}

/// Un message de la conversation, en mémoire seulement (jamais en base, §9.10).
class MessageChat {
  MessageChat.client(this.texte)
      : deClient = true,
        reponse = null;
  MessageChat.agent(ReponseAgent r)
      : deClient = false,
        texte = r.message,
        reponse = r;

  final bool deClient;
  final String texte;
  final ReponseAgent? reponse;
  bool sauvegarde = false;

  /// Question restée sans réponse (erreur, service saturé) : elle n'est plus envoyée avec les suivantes.
  bool echec = false;

  /// Résultats déjà traités (confirmation faite, recherche lancée) : on masque les boutons.
  bool traite = false;

  /// false pendant l'affichage progressif de la réponse (elle est déjà reçue et contrôlée en entier).
  bool revele = true;
}

/// Médicament confirmé par le client avant la recherche multi-pharmacies.
class MedicamentChoisi {
  MedicamentChoisi({required this.id, required this.nom, this.dci, this.surOrdonnance = false});
  final String id;
  final String nom;
  final String? dci;
  final bool surOrdonnance;

  Map<String, dynamic> toJson() => {'id': id, 'nom': nom, 'dci': dci, 'sur_ordonnance': surOrdonnance};
}

class AgentException implements Exception {
  AgentException(this.message, {this.code});
  final String message;
  final String? code;
}

class AgentService {
  AgentService({SupabaseClient? db}) : _db = db ?? Supabase.instance.client;
  final SupabaseClient _db;

  ({double lat, double lon})? _position;
  bool _positionRefusee = false;

  /// Ville choisie par le client quand sa position est inconnue (ordinateur, localisation refusée).
  ({double lat, double lon})? centreChoisi;
  bool _consentement = false;
  List<String>? _allergies;
  DateTime? _allergiesLe;
  DateTime? _positionLe;

  // ---------- Préparation ----------

  /// À l'ouverture de la page : consentement, allergies et position sont lus d'avance pour que le premier
  /// message parte tout de suite. La position n'est préparée que si elle est déjà autorisée.
  Future<void> preparer() async {
    try {
      final p = await Geolocator.checkPermission();
      final autorisee = p == LocationPermission.always || p == LocationPermission.whileInUse;
      await Future.wait([consentementDonne(), allergies(), if (autorisee) position()]);
    } catch (_) {
      // Simple optimisation : l'envoi refera la lecture
    }
  }

  // ---------- Conversation ----------

  /// [surTexte] reçoit le texte en direct : phrases déjà contrôlées par le serveur, cumulées (vide = effacer).
  /// [surRecherche] : le texte est écrit, le serveur interroge la base.
  Future<ReponseAgent> envoyer(List<MessageChat> historique,
      {void Function(String texte)? surTexte, void Function()? surRecherche}) async {
    // Tours alternés user/model : deux messages consécutifs du même côté sont fusionnés
    final messages = <Map<String, String>>[];
    for (final m in historique.where((m) => m.texte.trim().isNotEmpty)) {
      final role = m.deClient ? 'user' : 'model';
      // La question de l'agent fait partie du tour : sans elle, « oui » ou « 2 jours » n'a plus de sens
      final question = m.reponse?.question;
      final texte = question == null || m.texte.contains(question) ? m.texte : '${m.texte}\n$question';
      if (messages.isNotEmpty && messages.last['role'] == role) {
        messages.last['text'] = '${messages.last['text']}\n$texte';
      } else {
        messages.add({'role': role, 'text': texte});
      }
    }
    // Position non bloquante : si elle a été refusée, on n'interroge plus le système à chaque message
    final lecturePosition = _positionRefusee ? Future.value(null) : position();
    final lectureAllergies = allergies();
    final pos = await lecturePosition;
    final d = await _invoquer({
      'mode': 'discussion',
      'messages': messages.length > 20 ? messages.sublist(messages.length - 20) : messages,
      if (pos != null) 'position': {'latitude': pos.lat, 'longitude': pos.lon},
      'allergies': await lectureAllergies,
      if (surTexte != null) 'flux': true,
    }, surTexte: surTexte, surRecherche: surRecherche);
    return ReponseAgent.depuisJson(d);
  }

  /// Recherche multi-pharmacies d'une liste confirmée (sans appel au modèle, pas de quota).
  Future<Map<String, dynamic>> chercherPharmacies(List<MedicamentChoisi> medicaments, {int rayonKm = 10}) async {
    final pos = await position() ?? centreChoisi;
    if (pos == null) {
      throw AgentException('Active ta localisation pour trouver les pharmacies proches.', code: 'position_requise');
    }
    return _invoquer({
      'mode': 'pharmacies',
      'medicaments': medicaments.map((m) => m.toJson()).toList(),
      'position': {'latitude': pos.lat, 'longitude': pos.lon},
      'rayon_km': rayonKm,
      'allergies': await allergies(),
    });
  }

  Future<Map<String, dynamic>> _invoquer(Map<String, dynamic> corps,
      {void Function(String)? surTexte, void Function()? surRecherche}) async {
    try {
      final r = await _db.functions.invoke('chat-agent', body: corps).timeout(const Duration(seconds: 70));
      // Urgence, quota et refus arrivent en JSON immédiat ; le reste en direct
      final brut = r.data;
      final d = brut is Stream<List<int>>
          ? await lireFluxAgent(brut.timeout(const Duration(seconds: 40)), surTexte: surTexte, surRecherche: surRecherche)
          : brut;
      if (d is! Map) throw AgentException('Réponse inattendue du serveur.');
      return Map<String, dynamic>.from(d);
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['code']?.toString() : null;
      switch (code) {
        case 'limite_atteinte':
          throw AgentException(
              'Tu as atteint la limite de 30 questions par jour. Réessaie demain ou utilise la recherche directe.',
              code: code);
        case 'consentement_requis':
          throw AgentException('Ton consentement au traitement des données de santé est requis.', code: code);
        case 'reserve_aux_clients':
          throw AgentException("L'assistant est réservé aux comptes client.", code: code);
        case 'non_authentifie':
          throw AgentException('Session expirée : reconnecte-toi.', code: code);
        case 'position_requise':
          throw AgentException('Active ta localisation pour trouver les pharmacies proches.', code: code);
        case 'ia_indisponible':
          throw AgentException(
              "Le service d'IA ne répond pas (clé Gemini absente ou quota épuisé côté serveur). "
              'Utilise la recherche directe en attendant.',
              code: code);
        default:
          // Code technique affiché pour aider l'équipe à diagnostiquer (jamais de donnée de santé)
          throw AgentException(
              "L'assistant est indisponible pour le moment. Utilise la recherche directe. "
              '(${code ?? 'erreur'} · HTTP ${e.status})',
              code: code);
      }
    } on AgentException {
      rethrow;
    } on TimeoutException {
      throw AgentException("L'assistant met trop de temps à répondre. Réessaie dans un instant.");
    } catch (_) {
      throw AgentException('Connexion impossible. Vérifie ta connexion internet.');
    }
  }

  // ---------- Consentement santé (requis par chat-agent) ----------

  /// Lu une seule fois par session une fois donné (évite une requête à chaque message).
  Future<bool> consentementDonne() async {
    if (_consentement) return true;
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final r = await _db.from('profiles').select('consentement_sante_le').eq('id', uid).maybeSingle();
      _consentement = r?['consentement_sante_le'] != null;
    } catch (_) {
      return false;
    }
    return _consentement;
  }

  Future<void> donnerConsentement() async {
    await _db.rpc('donner_consentement_sante');
    _consentement = true;
  }

  // ---------- Contexte transmis sans identité ----------

  /// Allergies du dossier médical, transmises à l'agent sans identité (§9.8, §10.3).
  Future<List<String>> allergies() async {
    // Relues toutes les 2 minutes : le dossier peut changer pendant la conversation
    if (_allergies != null && DateTime.now().difference(_allergiesLe!) < const Duration(minutes: 2)) return _allergies!;
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final r = await _db.from('antecedent_medical').select('libelle').eq('client_id', uid).eq('type', 'allergie');
      _allergies = (r as List).map((e) => (e['libelle'] ?? '').toString()).where((s) => s.isNotEmpty).toList();
      _allergiesLe = DateTime.now();
    } catch (_) {
      // Échec de lecture : jamais retenu comme « aucune allergie », la prochaine demande relira le dossier
    }
    return _allergies ?? const [];
  }

  Future<({double lat, double lon})?>? _lecturePosition;

  /// Une seule lecture à la fois : l'envoi réutilise celle lancée à l'ouverture de la page.
  Future<({double lat, double lon})?> position() =>
      _lecturePosition ??= _lirePosition().whenComplete(() => _lecturePosition = null);

  Future<({double lat, double lon})?> _lirePosition() async {
    if (_position != null && DateTime.now().difference(_positionLe!) < const Duration(minutes: 10)) return _position;
    try {
      if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) {
        _positionRefusee = true;
        return null;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        _positionRefusee = true;
        return null;
      }
      // Dernière position connue d'abord (instantanée), sinon une mesure limitée à 6 s
      final connue = kIsWeb ? null : await Geolocator.getLastKnownPosition();
      final pos = connue ??
          await Geolocator.getCurrentPosition(
            locationSettings: reglagesPosition(discret: true, precision: LocationAccuracy.medium, duree: const Duration(seconds: 6)),
          );
      _position = (lat: pos.latitude, lon: pos.longitude);
      _positionLe = DateTime.now();
      _positionRefusee = false;
    } catch (_) {
      _positionRefusee = true;
      return null;
    }
    return _position;
  }

  /// Nouvel essai demandé par le client (bouton « Activer ma localisation »).
  void oublierPosition() {
    _position = null;
    _positionRefusee = false;
  }

  // ---------- Actions confirmées par le client ----------

  /// Alerte de retour en stock sur la zone (5 km), créée seulement après un appui du client.
  Future<String> creerAlerte(String medicamentId) async {
    final pos = await position();
    if (pos == null) return 'position_invalide';
    try {
      final r = await _db.rpc('creer_alerte_retour_stock', params: {
        'p_medicament_id': medicamentId,
        'p_latitude': pos.lat,
        'p_longitude': pos.lon,
        'p_rayon_km': 5,
      });
      return (r is Map ? r['code'] : null)?.toString() ?? 'ok';
    } catch (_) {
      return 'erreur';
    }
  }
}

/// Lit la réponse en direct de `chat-agent` (text/event-stream) et renvoie la réponse finale complète.
Future<Map<String, dynamic>> lireFluxAgent(Stream<List<int>> octets,
    {void Function(String texte)? surTexte, void Function()? surRecherche}) async {
  await for (final ligne in octets.transform(utf8.decoder).transform(const LineSplitter())) {
    if (!ligne.startsWith('data:')) continue;
    final e = jsonDecode(ligne.substring(5));
    if (e is! Map) continue;
    switch (e['type']) {
      case 'texte':
        surTexte?.call('${e['texte'] ?? ''}');
      case 'recherche':
        surRecherche?.call();
      case 'fin':
        final r = Map<String, dynamic>.from(e['reponse'] as Map);
        if (r['code'] == 'ok' || r['code'] == 'mode_degrade') return r;
        throw AgentException("L'assistant est indisponible pour le moment. Réessaie dans un instant.", code: '${r['code']}');
    }
  }
  // Connexion coupée avant la fin : jamais une réponse incomplète présentée comme complète
  throw AgentException('La réponse a été interrompue. Réessaie.');
}

/// Mémoire LOCALE de l'agent (§9.10) : seuls les mots-clés et les réponses que le client
/// choisit de garder sont enregistrés, sur l'appareil, par compte. Rien n'est stocké en base.
class MemoireAgent {
  static const _maxMotsCles = 30;
  static const _maxReponses = 20;

  String get _uid => Supabase.instance.client.auth.currentUser?.id ?? 'anonyme';
  String get _cleMots => 'ia_agent_mots_cles_$_uid';
  String get _cleReponses => 'ia_agent_reponses_$_uid';

  Future<List<String>> motsCles() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_cleMots) ?? const [];
  }

  Future<void> ajouterMotsCles(List<String> mots) async {
    if (mots.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final liste = [...(p.getStringList(_cleMots) ?? const <String>[])];
    for (final m in mots) {
      liste.removeWhere((x) => x.toLowerCase() == m.toLowerCase());
      liste.insert(0, m);
    }
    await p.setStringList(_cleMots, liste.take(_maxMotsCles).toList());
  }

  Future<List<({String texte, DateTime le})>> reponsesUtiles() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_cleReponses) ?? const []).map((s) {
      final m = jsonDecode(s) as Map<String, dynamic>;
      return (texte: m['t'].toString(), le: DateTime.tryParse(m['d'].toString()) ?? DateTime.now());
    }).toList();
  }

  Future<void> garderReponse(String texte) async {
    final p = await SharedPreferences.getInstance();
    final liste = [...(p.getStringList(_cleReponses) ?? const <String>[])];
    liste.insert(0, jsonEncode({'t': texte, 'd': DateTime.now().toIso8601String()}));
    await p.setStringList(_cleReponses, liste.take(_maxReponses).toList());
  }

  Future<void> supprimerReponse(int index) async {
    final p = await SharedPreferences.getInstance();
    final liste = [...(p.getStringList(_cleReponses) ?? const <String>[])];
    if (index >= 0 && index < liste.length) liste.removeAt(index);
    await p.setStringList(_cleReponses, liste);
  }

  Future<void> toutEffacer() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_cleMots);
    await p.remove(_cleReponses);
  }
}
