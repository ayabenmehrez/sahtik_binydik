import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/ecoute_notifications.dart';
import '../../../core/supabase.dart';

enum Statut { attente, contreProposee, acceptee, refusee, desistement, terminee, annulee }

const libelles = ['En attente', 'Contre-proposition envoyée', 'Acceptée', 'Refusée', 'Désistement', 'Terminée', 'Annulée ou clôturée'];
const typesSoin = ['Injection', 'Prise de sang', 'Pansement simple', 'Pansement complexe', 'Perfusion', 'Aide à la toilette', 'Surveillance des constantes', 'Glycémie et insuline', 'Ablation de fils ou d’agrafes', 'Nébulisation', 'Pose ou retrait de sonde', 'Soins post-opératoires', 'Autre'];

/// La base écrit les soins en minuscules avec une apostrophe droite.
String _cle(String nom) => nom.toLowerCase().replaceAll('’', "'");
String _libelleSoin(String nom) => typesSoin.firstWhere((t) => _cle(t) == _cle(nom), orElse: () => nom);

DateTime? _date(Object? v) => v == null ? null : DateTime.parse('$v').toLocal();

class Demande {
  Demande({required this.id, required this.soin, required this.debut, required this.statut, this.km, this.desQuePossible = false, this.recurrence, this.broadcast = false});

  final String id, soin;
  final double? km;
  /// [broadcast] : demande diffusée à plusieurs infirmiers. On peut seulement l'accepter ou la refuser.
  final bool desQuePossible, broadcast;
  final String? recurrence;
  DateTime debut;
  Statut statut;

  // Visite (demande retenue seulement)
  String? visiteId, patientId, adresse, acces, telephone;
  double? latitude, longitude;
  String patient = '';
  DateTime? debutReel, finReelle;
  bool enRoute = false;
  int reports = 0;

  String get zone => adresse ?? 'Adresse visible après acceptation';
  String get distance => km == null ? '' : km! < 1 ? 'moins de 1 km' : '$km km';

  /// État affiché : une visite acceptée avance jusqu'à sa fin.
  String get etat => statut != Statut.acceptee ? libelles[statut.index] : debutReel != null ? 'En soin' : enRoute ? 'En route' : libelles[statut.index];
  bool get favorable => statut == Statut.acceptee || statut == Statut.terminee;
  bool get dejaDate => !desQuePossible || visiteId != null;
}

const _erreurs = {
  'deja_prise': 'Cette demande n’est plus disponible.',
  'deja_repondu': 'Vous avez déjà répondu à cette demande.',
  'reponse_tardive': 'Le délai de réponse est dépassé.',
  'date_requise': 'Indiquez votre heure d’arrivée.',
  'date_invalide': 'Date non valide : au moins 2 heures à l’avance, et pour un report au plus 7 jours après la date initiale.',
  'contre_proposition_impossible': 'Cette demande est diffusée à plusieurs infirmiers : acceptez-la ou refusez-la.',
  'creneau_occupe': 'Vous avez déjà une intervention sur ce créneau.',
  'infirmier_indisponible': 'Vous êtes indisponible sur ce créneau.',
  'non_desistable': 'La visite a déjà commencé.',
  'non_modifiable': 'Cette visite ne peut plus être modifiée.',
  'trop_tot': 'Possible seulement dans les 2 heures avant la visite.',
  'limite_reports_atteinte': 'Deux reports maximum par visite.',
};

/// Une notification reçue par l'infirmier.
class NotifInfirmier {
  const NotifInfirmier({required this.id, required this.titre, required this.detail, required this.date, required this.lue, required this.planning, this.demandeId});
  final String id, titre, detail;
  final DateTime date;
  final bool lue;

  /// true : changement de planning ; false : nouvelle demande.
  final bool planning;
  final String? demandeId;
}

/// Données de l'espace infirmier, lues et écrites dans Supabase.
class DepotInfirmier extends ChangeNotifier {
  DepotInfirmier() {
    _canal = ecouterNotifications((n) {
      surNouvelle?.call(_textes(n).$1);
      charger();
    });
    // Rattrape les expirations et les événements manqués (réseau coupé)
    _minuteur = Timer.periodic(const Duration(minutes: 1), (_) => charger());
    charger();
    chargerProfil();
  }

  RealtimeChannel? _canal;
  Timer? _minuteur;
  bool _ferme = false;
  int _lecture = 0;

  /// Appelé à chaque nouvelle notification reçue en direct.
  void Function(String texte)? surNouvelle;

  List<Demande> demandes = [];

  /// Une ligne par visite : un soin répété en a plusieurs.
  List<Demande> visites = [];
  List<NotifInfirmier> notifications = [];
  int nonLues = 0;
  bool chargement = true, panne = false, profilCharge = false;

  final soins = <String>{...typesSoin};
  final jours = <int>{1, 2, 3, 4, 5, 6};
  TimeOfDay ouverture = const TimeOfDay(hour: 8, minute: 0), fermeture = const TimeOfDay(hour: 19, minute: 0);
  double rayon = 10;
  double? zoneLatitude, zoneLongitude;
  DateTimeRange? absence;
  bool disponible = true;
  String telephone = '', whatsapp = '', presentation = '';

  bool get zoneDefinie => zoneLatitude != null && zoneLongitude != null;

  /// Éléments obligatoires déjà enregistrés en base (cahier §2.3 et §3.1).
  final _faits = <String>{};
  static const _obligatoires = {'informations': 'Téléphone et WhatsApp', 'soins': 'Types de soins acceptés', 'horaires': 'Jours et horaires de travail', 'zone': 'Zone d’intervention'};
  Map<String, String> get manquant => {for (final e in _obligatoires.entries) if (!_faits.contains(e.key)) e.key: e.value};
  bool get profilIncomplet => profilCharge && manquant.isNotEmpty;

  List<Demande> get nouvelles => demandes.where((d) => d.statut == Statut.attente).toList();
  /// Visites à venir ou en cours, par date.
  List<Demande> get acceptees => visites.where((d) => d.statut == Statut.acceptee).toList();
  List<Demande> get terminees => visites.where((d) => d.statut == Statut.terminee).toList().reversed.toList();
  List<Demande> get historique => [
        ...visites.where((d) => d.statut != Statut.acceptee),
        ...demandes.where((d) => d.statut.index >= Statut.refusee.index && d.visiteId == null),
      ]..sort((a, b) => b.debut.compareTo(a.debut));

  /// Version à jour d'une demande (la liste est reconstruite à chaque lecture).
  Demande trouver(Demande d) =>
      visites.where((x) => d.visiteId != null && x.visiteId == d.visiteId).firstOrNull ?? demandes.firstWhere((x) => x.id == d.id, orElse: () => d);

  @override
  void dispose() {
    _ferme = true;
    _minuteur?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    super.dispose();
  }

  void maj() {
    if (!_ferme) notifyListeners();
  }

  // ---------- Lectures ----------

  Future<List<Map<String, dynamic>>> _rpcListe(String fonction) async {
    final r = await supabase.rpc<dynamic>(fonction) as List;
    return [for (final e in r) Map<String, dynamic>.from(e as Map)];
  }

  Future<void> charger() async {
    final n = ++_lecture;
    try {
      final (recues, lues, notifs) = await (
        _rpcListe('lire_demandes_recues'),
        _rpcListe('lire_mes_visites'),
        supabase.from('notification').select('id, type, parametres, reference_id, lue, cree_le').order('cree_le', ascending: false).limit(50),
      ).wait;
      if (_ferme || n != _lecture) return;

      // Par demande : la prochaine visite à faire, sinon la dernière
      final parDemande = <String, Map<String, dynamic>>{};
      lues.sort((a, b) => '${a['debut_prevu']}'.compareTo('${b['debut_prevu']}'));
      for (final v in lues) {
        final actuelle = parDemande['${v['demande_id']}'];
        if (actuelle == null || !const ['planifiee', 'en_route', 'en_cours'].contains(actuelle['statut'])) {
          parDemande['${v['demande_id']}'] = v;
        }
      }

      demandes = [for (final r in recues) _demande(r, parDemande['${r['id']}'])];
      final parId = {for (final r in recues) '${r['id']}': r};
      visites = [
        for (final v in lues)
          if (parId['${v['demande_id']}'] case final r? when r['retenu'] == true) _demande(r, v, uneVisite: true),
      ];
      notifications = [for (final x in notifs) _notification(x)];
      nonLues = notifications.where((x) => !x.lue).length;
      panne = false;
    } catch (e) {
      debugPrint('Demandes infirmier : $e');
      panne = true;
    }
    chargement = false;
    maj();
  }

  /// [uneVisite] : le statut affiché est celui de la visite [v], pas celui de toute la demande.
  Demande _demande(Map<String, dynamic> r, Map<String, dynamic>? v, {bool uneVisite = false}) {
    final retenu = r['retenu'] == true;
    final reponse = r['ma_reponse'];
    final expiree = DateTime.parse('${r['expire_le']}').isBefore(DateTime.now());
    final statut = switch (r['statut']) {
      _ when uneVisite && v?['statut'] == 'realisee' => Statut.terminee,
      _ when uneVisite && v?['statut'] == 'annulee' => r['statut'] == 'desistement_infirmier' ? Statut.desistement : Statut.annulee,
      'acceptee' when retenu => Statut.acceptee,
      'terminee' when retenu => Statut.terminee,
      'desistement_infirmier' when retenu => Statut.desistement,
      _ when reponse == 'refuse' => Statut.refusee,
      'en_attente' when reponse == 'contre_propose' && !expiree => Statut.contreProposee,
      'en_attente' when reponse == 'en_attente' && !expiree => Statut.attente,
      _ => Statut.annulee,
    };
    final d = Demande(
      id: '${r['id']}',
      soin: [for (final s in r['soins'] as List) _libelleSoin('$s')].join(', '),
      debut: _date(v?['debut_prevu']) ?? _date(r['date_proposee']) ?? _date(r['date_souhaitee']) ?? _date(r['cree_le'])!,
      statut: statut,
      km: (r['distance_km'] as num?)?.toDouble(),
      desQuePossible: r['mode_horaire'] == 'des_que_possible',
      broadcast: r['mode'] == 'diffusion',
      recurrence: r['recurrence'] == 'aucune' ? null : '${r['recurrence']} (${r['nb_occurrences']} visites)',
    );
    if (retenu && v != null) {
      final p = v['patient'] as Map;
      d
        ..visiteId = '${v['id']}'
        ..patientId = '${p['id']}'
        ..patient = '${p['prenom'] ?? ''} ${p['nom'] ?? ''}'.trim()
        ..adresse = v['adresse_texte'] as String?
        ..acces = v['instructions_acces'] as String?
        ..latitude = (v['latitude'] as num?)?.toDouble()
        ..longitude = (v['longitude'] as num?)?.toDouble()
        ..debutReel = _date(v['debut_reel'])
        ..finReelle = _date(v['fin_reelle'])
        ..enRoute = v['statut'] == 'en_route'
        ..reports = (v['nb_reports'] as num?)?.toInt() ?? 0;
    }
    return d;
  }

  /// Titre et explication selon le type.
  (String, String) _textes(Map<String, dynamic> n) {
    final p = n['parametres'];
    return switch (n['type']) {
      'soin_demande_recue' => ('Nouvelle demande de soin', 'Un patient attend votre réponse.'),
      'soin_annulee' => p is Map && p['motif'] == 'visite_non_effectuee'
          ? ('Visite annulée', 'Elle n’a pas été démarrée dans l’application.')
          : ('Demande annulée', 'Le patient a annulé sa demande.'),
      'soin_contre_proposition_reponse' => p is Map && p['acceptee'] == true
          ? ('Horaire accepté', 'Le patient a accepté votre proposition.')
          : ('Horaire refusé', 'Le patient a refusé votre proposition.'),
      _ => ('Activité sur votre compte', 'Consultez vos demandes.'),
    };
  }

  NotifInfirmier _notification(Map<String, dynamic> n) {
    final (titre, detail) = _textes(n);
    return NotifInfirmier(
      id: '${n['id']}',
      titre: titre,
      detail: detail,
      date: _date(n['cree_le'])!,
      lue: n['lue'] == true,
      planning: n['type'] != 'soin_demande_recue',
      demandeId: n['reference_id'] as String?,
    );
  }

  /// Sans [id] : toutes les notifications.
  Future<void> marquerLues([String? id]) async {
    try {
      await supabase.rpc<dynamic>('marquer_notifications_lues', params: {if (id != null) 'p_ids': [id]});
      await charger();
    } catch (e) {
      debugPrint('Notifications : $e');
    }
  }

  /// Téléphone du patient (autorisé une fois la demande acceptée).
  Future<Map<String, dynamic>> contact(String patientId) async =>
      Map<String, dynamic>.from(await supabase.rpc<dynamic>('lire_contact_patient', params: {'p_client_id': patientId}) as Map);

  /// Allergies, traitements et maladies chroniques. La consultation est journalisée.
  Future<List<Map<String, dynamic>>> antecedents(String patientId) async {
    final r = await supabase.rpc<dynamic>('lire_dossier_patient', params: {'p_client_id': patientId}) as Map;
    return [for (final a in r['antecedents'] as List) Map<String, dynamic>.from(a as Map)];
  }

  // ---------- Actions : renvoient null si réussi, sinon le message d'erreur ----------

  Future<String?> _agir(String fonction, Map<String, dynamic> params) async {
    try {
      final r = await supabase.rpc<dynamic>(fonction, params: params) as Map;
      await charger();
      return r['code'] == 'ok' ? null : _erreurs[r['code']] ?? 'Action impossible (${r['code']}).';
    } on PostgrestException catch (e) {
      return e.message.contains('ordonnance') ? 'Vérifiez d’abord l’ordonnance.' : 'Action refusée : ${e.message}';
    } catch (_) {
      return 'Connexion impossible. Réessayez.';
    }
  }

  Future<String?> _repondre(Demande d, String reponse, [DateTime? date]) => _agir('repondre_demande_soin', {
        'p_demande_id': d.id,
        'p_reponse': reponse,
        'p_date_proposee': date?.toUtc().toIso8601String(),
      });

  /// [arrivee] : obligatoire pour une demande « dès que possible ».
  Future<String?> accepter(Demande d, [Duration? arrivee]) => _repondre(d, 'accepter', arrivee == null ? null : DateTime.now().add(arrivee));
  Future<String?> refuser(Demande d) => _repondre(d, 'refuser');
  Future<String?> seDesister(Demande d) => _agir('se_desister', {'p_demande_id': d.id});
  Future<String?> enRoute(Demande d) => _agir('demarrer_trajet', {'p_visite_id': d.visiteId});
  Future<String?> commencer(Demande d, {bool ordonnanceVerifiee = false}) => _agir('demarrer_visite', {'p_visite_id': d.visiteId, 'p_ordonnance_verifiee': ordonnanceVerifiee});
  Future<String?> terminer(Demande d) => _agir('cloturer_visite', {'p_visite_id': d.visiteId});

  /// Avant acceptation : propose un autre horaire. Après : reporte la visite.
  Future<String?> deplacer(Demande d, DateTime t) => d.statut == Statut.acceptee
      ? _agir('reporter_visite', {'p_visite_id': d.visiteId, 'p_nouveau_debut': t.toUtc().toIso8601String()})
      : _repondre(d, 'contre_proposer', t);

  // ---------- Profil ----------

  String get _uid => supabase.auth.currentUser!.id;

  Future<void> chargerProfil() async {
    try {
      final uid = _uid;
      final p = await supabase.from('profiles').select('telephone, whatsapp').eq('id', uid).single();
      final i = await supabase.from('infirmier').select('zone_latitude, zone_longitude, zone_rayon_km, presentation').eq('id', uid).maybeSingle();
      final types = await supabase.from('infirmier_type_soin').select('type_soin(nom)').eq('infirmier_id', uid);
      final horaires = await supabase.from('horaire_travail').select('jour, heure_debut, heure_fin').eq('professionnel_id', uid);
      final absences = await supabase.from('indisponibilite').select('debut, fin, motif').eq('professionnel_id', uid).gt('fin', DateTime.now().toUtc().toIso8601String());
      if (_ferme) return;

      telephone = '${p['telephone'] ?? ''}';
      whatsapp = '${p['whatsapp'] ?? ''}';
      presentation = '${i?['presentation'] ?? ''}';
      zoneLatitude = (i?['zone_latitude'] as num?)?.toDouble();
      zoneLongitude = (i?['zone_longitude'] as num?)?.toDouble();
      rayon = ((i?['zone_rayon_km'] as num?)?.toDouble() ?? 10).clamp(1, 30);
      if (types.isNotEmpty) {
        soins
          ..clear()
          ..addAll([for (final t in types) _libelleSoin('${(t['type_soin'] as Map)['nom']}')]);
      }
      if (horaires.isNotEmpty) {
        TimeOfDay heure(Object? v) => TimeOfDay(hour: int.parse('$v'.substring(0, 2)), minute: int.parse('$v'.substring(3, 5)));
        jours
          ..clear()
          ..addAll([for (final h in horaires) (h['jour'] as num).toInt()]);
        ouverture = heure(horaires.first['heure_debut']);
        fermeture = heure(horaires.first['heure_fin']);
      }
      disponible = !absences.any((a) => a['motif'] == 'pause');
      final a = absences.where((a) => a['motif'] == 'absence').firstOrNull;
      absence = a == null ? null : DateTimeRange(start: _date(a['debut'])!, end: _date(a['fin'])!.subtract(const Duration(days: 1)));
      _faits
        ..clear()
        ..addAll([
          if (telephone.trim().isNotEmpty && whatsapp.trim().isNotEmpty) 'informations',
          if (types.isNotEmpty) 'soins',
          if (horaires.isNotEmpty) 'horaires',
          if (zoneDefinie && i?['zone_rayon_km'] != null) 'zone',
        ]);
      profilCharge = true;
      maj();
    } catch (e) {
      debugPrint('Profil infirmier : $e');
    }
  }

  Future<String?> _ecrire(Future<void> Function() ecriture, [String? fait]) async {
    // Sans lecture préalable, on écraserait le profil avec les valeurs par défaut
    if (!profilCharge) return 'Profil pas encore chargé. Réessayez.';
    try {
      await ecriture();
      if (fait != null) {
        _faits.add(fait);
        maj();
      }
      return null;
    } catch (e) {
      debugPrint('Enregistrement : $e');
      return 'Enregistrement impossible.';
    }
  }

  /// En pause : une indisponibilité bloque l'envoi de nouvelles demandes.
  Future<String?> changerDisponibilite(bool v) async {
    final avant = disponible;
    disponible = v;
    maj();
    final erreur = await _ecrire(() async {
      await supabase.from('indisponibilite').delete().eq('professionnel_id', _uid).eq('motif', 'pause');
      if (!v) {
        final n = DateTime.now().toUtc();
        await supabase.from('indisponibilite').insert({'professionnel_id': _uid, 'motif': 'pause', 'debut': n.toIso8601String(), 'fin': n.add(const Duration(days: 365)).toIso8601String()});
      }
    });
    if (erreur != null) {
      disponible = avant;
      maj();
    }
    return erreur;
  }

  Future<String?> enregistrerInformations() async {
    if (telephone.trim().isEmpty || whatsapp.trim().isEmpty) return 'Le téléphone et le numéro WhatsApp sont obligatoires.';
    return _ecrire(() async {
      await supabase.from('profiles').update({'telephone': telephone.trim(), 'whatsapp': whatsapp.trim()}).eq('id', _uid);
      await supabase.from('infirmier').update({'presentation': presentation.trim()}).eq('id', _uid);
    }, 'informations');
  }

  Future<String?> enregistrerSoins() async {
    // Aucune ligne en base voudrait dire « tous les soins »
    if (soins.isEmpty) return 'Choisissez au moins un soin.';
    return _ecrire(() async {
      final types = await supabase.from('type_soin').select('id, nom');
      final choisis = {for (final s in soins) _cle(s)};
      await supabase.from('infirmier_type_soin').delete().eq('infirmier_id', _uid);
      await supabase.from('infirmier_type_soin').insert([
        for (final t in types)
          if (choisis.contains(_cle('${t['nom']}'))) {'infirmier_id': _uid, 'type_soin_id': t['id']},
      ]);
    }, 'soins');
  }

  Future<String?> enregistrerZone() async {
    if (!zoneDefinie) return 'Touchez la carte ou « Utiliser ma position actuelle ».';
    return _ecrire(() => supabase.from('infirmier').update({'zone_latitude': zoneLatitude, 'zone_longitude': zoneLongitude, 'zone_rayon_km': rayon.round()}).eq('id', _uid), 'zone');
  }

  Future<String?> enregistrerHoraires() async {
    if (jours.isEmpty) return 'Choisissez au moins un jour.';
    if (fermeture.hour * 60 + fermeture.minute <= ouverture.hour * 60 + ouverture.minute) return 'La fin doit être après le début.';
    String h(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return _ecrire(() async {
      await supabase.from('horaire_travail').delete().eq('professionnel_id', _uid);
      await supabase.from('horaire_travail').insert([
        for (final j in jours) {'professionnel_id': _uid, 'jour': j, 'heure_debut': h(ouverture), 'heure_fin': h(fermeture)},
      ]);
      await supabase.from('indisponibilite').delete().eq('professionnel_id', _uid).eq('motif', 'absence');
      final a = absence;
      if (a != null) {
        await supabase.from('indisponibilite').insert({
          'professionnel_id': _uid,
          'motif': 'absence',
          'debut': a.start.toUtc().toIso8601String(),
          'fin': a.end.add(const Duration(days: 1)).toUtc().toIso8601String(),
        });
      }
    }, 'horaires');
  }
}
