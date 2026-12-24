import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/notifications.dart';
import 'core/porte_role.dart';
import 'core/supabase.dart';
import 'espaces/pharmacie/ecrans/auth/ecran_bienvenue.dart';
import 'firebase_options.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Configuration manquante : lancez l\'application avec\n'
              '--dart-define-from-file=dart_defines.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ));
    return;
  }
  await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseAnonKey);
  // Firebase : seulement pour Android et le navigateur.
  if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
      // Enregistre l'appareil dès qu'un compte est connecté.
      supabase.auth.onAuthStateChange.listen((etat) {
        if (etat.session != null &&
            (etat.event == AuthChangeEvent.initialSession ||
                etat.event == AuthChangeEvent.signedIn)) {
          Notifications.activer();
        }
      });
    } catch (e) {
      debugPrint('Firebase non démarré : $e');
    }
  }
  runApp(const HealthConnectApp());
}

class HealthConnectApp extends StatelessWidget {
  const HealthConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HealthConnect',
      scaffoldMessengerKey: messagerie,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0E8F7E),
        useMaterial3: true,
      ),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, _) {
          return supabase.auth.currentSession == null
              ? const EcranBienvenue()
              : const PorteRole();
        },
      ),
    );
  }
}