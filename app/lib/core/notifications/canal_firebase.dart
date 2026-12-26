import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'clics_navigateur.dart' if (dart.library.js_interop) 'clics_navigateur_web.dart' as navigateur;
import 'push_service.dart';

/// Firebase Cloud Messaging sur Android et sur le Web. Sur iPhone, le push est hors MVP (cahier §2).
///
/// Android lit `android/app/google-services.json`. Le Web lit les valeurs publiques de `dart_defines.json`.
class CanalFirebase implements CanalPush {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _expediteur = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _projet = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _vapid = String.fromEnvironment('FIREBASE_VAPID_KEY');

  @override
  String get plateforme => kIsWeb ? 'web' : 'android';

  @override
  Future<bool> preparer() async {
    if (kIsWeb) {
      if ([_apiKey, _appId, _expediteur, _projet, _vapid].any((v) => v.isEmpty)) return false;
      await Firebase.initializeApp(
        options: const FirebaseOptions(apiKey: _apiKey, appId: _appId, messagingSenderId: _expediteur, projectId: _projet),
      );
      return FirebaseMessaging.instance.isSupported();
    }
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    await Firebase.initializeApp(); // échoue sans google-services.json : le push reste alors éteint
    return true;
  }

  bool _accepte(NotificationSettings s) => s.authorizationStatus == AuthorizationStatus.authorized;

  @override
  Future<bool> autorise() async => _accepte(await FirebaseMessaging.instance.getNotificationSettings());

  @override
  Future<bool> demanderAutorisation() async => _accepte(await FirebaseMessaging.instance.requestPermission());

  @override
  Future<void> inscrire() => FirebaseMessaging.instance.register(vapidKey: kIsWeb ? _vapid : null);

  @override
  Future<void> desinscrire() => FirebaseMessaging.instance.unregister();

  @override
  Stream<String> get identifiants => FirebaseMessaging.instance.onRegistered;

  static OuverturePush? _lire(Map<String, dynamic> d) => d['type'] is String ? (type: d['type'] as String, id: d['notification_id'] as String?) : null;

  @override
  Stream<OuverturePush> get ouvertures => (kIsWeb ? navigateur.clics() : FirebaseMessaging.onMessageOpenedApp.map((m) => m.data))
      .map(_lire)
      .where((o) => o != null)
      .cast<OuverturePush>();

  @override
  Future<OuverturePush?> ouvertureInitiale() async {
    if (kIsWeb) return _lire(navigateur.clicInitial());
    final m = await FirebaseMessaging.instance.getInitialMessage();
    return m == null ? null : _lire(m.data);
  }
}
