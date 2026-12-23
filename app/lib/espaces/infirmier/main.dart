import '../../core/lancer_espace.dart';
import 'authentification/page_connexion_infirmier.dart';

/// flutter run -d chrome -t lib/espaces/infirmier/main.dart --dart-define-from-file=dart_defines.json
Future<void> main() => lancerEspace(const PageConnexionInfirmier());
