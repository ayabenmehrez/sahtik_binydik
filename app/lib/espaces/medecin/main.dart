import '../../core/lancer_espace.dart';
import 'authentification/page_connexion_medecin.dart';

/// flutter run -d chrome -t lib/espaces/medecin/main.dart --dart-define-from-file=dart_defines.json
Future<void> main() => lancerEspace(const PageConnexionMedecin());
