import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/porte_role.dart';
import '../../core/supabase.dart';
import '../commun_pro/ecran_acces.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/session_role.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _cle = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: _url, publishableKey: _cle);
  runApp(const _AppMedecin());
}

class _AppMedecin extends StatelessWidget {
  const _AppMedecin();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HealthConnect médecin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Pal.b4, useMaterial3: true),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, _) => supabase.auth.currentSession == null
            ? const EcranAcces()
            // La clé change après l'inscription : PorteRole relit alors le rôle
            // (médecin) au lieu de garder « client ».
            : ValueListenableBuilder<int>(
                valueListenable: rafraichirRole,
                builder: (_, n, __) => PorteRole(key: ValueKey(n)),
              ),
      ),
    );
  }
}