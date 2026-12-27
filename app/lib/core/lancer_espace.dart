import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'porte_role.dart';
import 'supabase.dart';
import 'theme.dart';

/// Démarre un espace seul, avec sa propre page de connexion.
Future<void> lancerEspace(Widget connexion) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    publishableKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  runApp(MaterialApp(
    title: 'Sa7tik binydik',
    debugShowCheckedModeBanner: false,
    locale: langueApp,
    supportedLocales: const [langueApp],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: construireTheme(),
    home: StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (_, _) => supabase.auth.currentSession == null ? connexion : const PorteRole(),
    ),
  ));
}
