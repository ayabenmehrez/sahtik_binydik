import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Permet d'afficher un message depuis n'importe quel écran.
final messagerie = GlobalKey<ScaffoldMessengerState>();

const _cleVapid = String.fromEnvironment('FIREBASE_VAPID_KEY');

/// Notifications push (Android et navigateur).
class Notifications {
  static bool _ecoute = false;
  static String? _jeton;

  static bool get _disponible =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  /// À appeler quand un compte est connecté.
  static Future<void> activer() async {
    if (!_disponible) return;
    try {
      final fcm = FirebaseMessaging.instance;
      final reponse = await fcm.requestPermission();
      if (reponse.authorizationStatus == AuthorizationStatus.denied) return;

      if (!_ecoute) {
        _ecoute = true;
        fcm.onTokenRefresh.listen(_enregistrer);
        // Application ouverte : le système n'affiche rien, on le fait ici.
        FirebaseMessaging.onMessage.listen((m) {
          final n = m.notification;
          if (n == null) return;
          messagerie.currentState?.showSnackBar(SnackBar(
            content: Text('${n.title ?? ''}\n${n.body ?? ''}'),
            duration: const Duration(seconds: 6),
          ));
        });
      }

      final jeton =
          await fcm.getToken(vapidKey: kIsWeb ? _cleVapid : null);
      if (jeton != null) await _enregistrer(jeton);
    } catch (e) {
      debugPrint('Notifications non activées : $e');
    }
  }

  static Future<void> _enregistrer(String jeton) async {
    final db = Supabase.instance.client;
    if (db.auth.currentSession == null) return;
    _jeton = jeton;
    await db.rpc('enregistrer_appareil', params: {
      'p_jeton': jeton,
      'p_plateforme': kIsWeb ? 'web' : 'android',
    });
  }

  /// À appeler AVANT la déconnexion.
  static Future<void> desactiver() async {
    if (_jeton == null) return;
    try {
      await Supabase.instance.client
          .rpc('supprimer_appareil', params: {'p_jeton': _jeton});
    } catch (e) {
      debugPrint('Appareil non supprimé : $e');
    }
    _jeton = null;
  }
}