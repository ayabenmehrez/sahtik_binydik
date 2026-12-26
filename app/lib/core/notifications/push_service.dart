import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'canal_firebase.dart';

/// Notification touchée par l'utilisateur : son type (ex. « rdv_confirme ») et son identifiant en base.
typedef OuverturePush = ({String type, String? id});

/// Ce que le service attend de Firebase. Remplacé par un faux dans les tests.
abstract interface class CanalPush {
  /// 'android' ou 'web' (type `plateforme_appareil` de la base).
  String get plateforme;

  /// Faux si l'appareil n'est pas pris en charge ou si la configuration Firebase est absente.
  Future<bool> preparer();
  Future<bool> autorise();
  Future<bool> demanderAutorisation();

  /// L'identifiant de l'appareil arrive ensuite par [identifiants].
  Future<void> inscrire();
  Future<void> desinscrire();
  Stream<String> get identifiants;
  Stream<OuverturePush> get ouvertures;
  Future<OuverturePush?> ouvertureInitiale();
}

enum EtatPush { indisponible, desactive, active }

/// Notifications push de cet appareil : autorisation, inscription du compte connecté, déconnexion.
///
/// Application ouverte, rien n'est affiché ici : l'espace client écoute déjà la base en direct.
class ServicePush extends ChangeNotifier {
  ServicePush({CanalPush? canal, SupabaseClient? db}) : _canal = canal ?? CanalFirebase(), _dbTest = db;

  static final instance = ServicePush();

  static const _cleCoupe = 'push_coupe', _clePropose = 'push_propose', _cleIdentifiant = 'push_identifiant';

  final CanalPush _canal;
  final SupabaseClient? _dbTest;
  SupabaseClient get _db => _dbTest ?? Supabase.instance.client;

  EtatPush _etat = EtatPush.indisponible;
  EtatPush get etat => _etat;

  /// Notification qui vient d'être touchée, à ouvrir puis à vider avec [ouvertureTraitee].
  OuverturePush? get ouverture => _ouverture;
  OuverturePush? _ouverture;

  Future<bool>? _pret;

  /// Une seule opération à la fois : une déconnexion ne croise jamais une nouvelle inscription.
  Future<void> _file = Future.value();
  Future<void> _ensuite(Future<void> Function() f) => _file = _file.then((_) => f()).catchError((Object e) {
        debugPrint('Push : $e');
      });

  /// À appeler au lancement, après `Supabase.initialize`. Ne lance jamais d'erreur.
  Future<bool> preparer() => _pret ??= _preparer();

  Future<bool> _preparer() async {
    try {
      if (!await _canal.preparer()) return false;
      _canal.identifiants.listen((id) => _ensuite(() => _enregistrer(id)));
      _canal.ouvertures.listen(_ouvrir);
      _db.auth.onAuthStateChange.listen((e) {
        // Toute fin de session (déconnexion, session expirée, compte supprimé) coupe les envois à cet appareil
        if (e.session == null) _ensuite(_oublier);
      }, onError: (Object e) => debugPrint('Push : $e'));
      _changer(EtatPush.desactive);
      final initiale = await _canal.ouvertureInitiale();
      if (initiale != null) _ouvrir(initiale);
      return true;
    } catch (e) {
      debugPrint('Push indisponible : $e');
      _changer(EtatPush.indisponible);
      return false;
    }
  }

  /// À l'ouverture d'un espace connecté. Rend vrai s'il faut proposer les notifications (une seule fois par appareil).
  Future<bool> demarrer() async {
    if (!await preparer()) return false;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_cleCoupe) ?? false) return false;
      if (await _canal.autorise()) {
        await _inscrire();
        return false;
      }
      return !(p.getBool(_clePropose) ?? false);
    } catch (e) {
      debugPrint('Push : $e');
      return false;
    }
  }

  /// La proposition a été montrée : elle ne revient plus. Le réglage reste dans les paramètres.
  Future<void> propositionFaite() async => (await SharedPreferences.getInstance()).setBool(_clePropose, true);

  /// Rend faux si l'utilisateur, le système ou le réseau a refusé.
  Future<bool> activer() async {
    if (!await preparer()) return false;
    try {
      if (!await _canal.demanderAutorisation()) return false;
      await (await SharedPreferences.getInstance()).setBool(_cleCoupe, false);
      return await _inscrire();
    } catch (e) {
      debugPrint('Push : $e');
      return false;
    }
  }

  Future<void> desactiver() async {
    await (await SharedPreferences.getInstance()).setBool(_cleCoupe, true);
    await avantDeconnexion();
    await _ensuite(_oublier);
  }

  /// À appeler avant `signOut`, tant que le compte peut encore écrire (cahier §3 : le jeton est supprimé).
  Future<void> avantDeconnexion() => _ensuite(() async {
        final id = (await SharedPreferences.getInstance()).getString(_cleIdentifiant);
        if (id == null) return;
        // Sans réseau, la déconnexion n'attend pas : la désinscription Firebase prend le relais
        await _db.rpc<dynamic>('supprimer_appareil', params: {'p_jeton': id}).timeout(const Duration(seconds: 4));
      });

  /// La notification touchée est aussi marquée comme lue.
  void ouvertureTraitee() {
    final id = _ouverture?.id;
    _ouverture = null;
    if (id == null || _db.auth.currentSession == null) return;
    _db.rpc<dynamic>('marquer_notifications_lues', params: {'p_ids': [id]}).then((_) {}, onError: (Object e) => debugPrint('Push : $e'));
  }

  Future<bool> _inscrire() async {
    var ok = false;
    await _ensuite(() async {
      await _canal.inscrire();
      ok = true;
    });
    if (ok) _changer(EtatPush.active);
    return ok;
  }

  Future<void> _enregistrer(String id) async {
    final p = await SharedPreferences.getInstance();
    if (_db.auth.currentSession == null || (p.getBool(_cleCoupe) ?? false)) return;
    // Gardé avant l'envoi : si la réponse se perd, la déconnexion saura quand même quoi supprimer
    await p.setString(_cleIdentifiant, id);
    await _db.rpc<dynamic>('enregistrer_appareil', params: {'p_jeton': id, 'p_plateforme': _canal.plateforme});
  }

  /// Désinscrit l'appareil. En cas d'échec (hors ligne), l'identifiant reste noté et l'essai reprend au prochain lancement.
  Future<void> _oublier() async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_cleIdentifiant) == null) return;
    _changer(EtatPush.desactive);
    await _canal.desinscrire();
    await p.remove(_cleIdentifiant);
  }

  void _ouvrir(OuverturePush o) {
    _ouverture = o;
    notifyListeners();
  }

  void _changer(EtatPush e) {
    if (e == _etat) return;
    _etat = e;
    notifyListeners();
  }
}
