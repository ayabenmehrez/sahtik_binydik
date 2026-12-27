import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/accueil_visiteur.dart';
import 'core/notifications/push_service.dart';
import 'core/porte_role.dart';
import 'core/supabase.dart';
import 'core/theme.dart';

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
  ServicePush.instance.preparer(); // sans attendre : l'application s'affiche même si Firebase est lent
  runApp(const HealthConnectApp());
}

class HealthConnectApp extends StatelessWidget {
  const HealthConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sa7tik binydik',
      debugShowCheckedModeBanner: false,
      locale: langueApp,
      supportedLocales: const [langueApp],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: construireTheme(),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, _) {
          return supabase.auth.currentSession == null
              ? const AccueilVisiteur()
              : const PorteRole();
        },
      ),
    );
  }
}