import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import '../commun_pro/ecran_acces.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/session_role.dart';
import 'porte_medecin.dart';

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
    final base = ThemeData(colorSchemeSeed: Pal.b4, useMaterial3: true);
    return MaterialApp(
      title: 'Sa7tik binydik · Espace médecin',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        scaffoldBackgroundColor: Pal.fond,
        textTheme: GoogleFonts.poppinsTextTheme(base.textTheme),
      ),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, _) => supabase.auth.currentSession == null
            ? const EcranAcces()
            : ValueListenableBuilder<int>(
                valueListenable: rafraichirRole,
                // La clé force la relecture du rôle quand il change.
                builder: (context, v, _) => PorteMedecin(key: ValueKey(v)),
              ),
      ),
    );
  }
}