// Aperçu autonome de l'espace Pharmacie : ne touche pas main.dart.
// Lancer depuis le dossier app/ :
//   flutter run -d chrome -t lib/espaces/pharmacie/apercu_pharmacie.dart --dart-define-from-file=dart_defines.json
import '../../core/lancer_espace.dart';
import 'authentification/page_connexion_pharmacie.dart';

Future<void> main() => lancerEspace(const PageConnexionPharmacie());
