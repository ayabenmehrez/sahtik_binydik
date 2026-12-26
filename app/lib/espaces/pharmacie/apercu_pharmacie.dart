// Aperçu autonome de l'espace Pharmacie : ne touche pas main.dart.
// Lancer depuis le dossier app/ :
//   flutter run -d chrome -t lib/espaces/pharmacie/apercu_pharmacie.dart --dart-define-from-file=dart_defines.json
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ecrans/auth/ecran_bienvenue.dart';
import 'pharmacie_accueil.dart';
import 'theme/theme_pharmacie.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  runApp(const ApercuPharmacie());
}

class ApercuPharmacie extends StatelessWidget {
  const ApercuPharmacie({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PharmaConnect',
      theme: themePharmacie(),
      home: StreamBuilder<AuthState>(
        stream: Supabase.instance.client.auth.onAuthStateChange,
        builder: (_, _) => Supabase.instance.client.auth.currentSession == null
            ? const EcranBienvenue()
            : const PharmacieAccueil(),
      ),
    );
  }
}