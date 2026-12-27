import '../../core/notifications/push_service.dart';
import '../../core/supabase.dart';

/// Ferme la session. L'appareil est d'abord retiré du compte : les notifications
/// d'un professionnel ne doivent plus arriver sur un téléphone déconnecté.
Future<void> deconnecterCompte() async {
  await ServicePush.instance.avantDeconnexion();
  await supabase.auth.signOut();
}
