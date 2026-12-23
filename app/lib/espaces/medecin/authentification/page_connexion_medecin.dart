import 'package:material_ui/material_ui.dart';

import '../../../core/connexion.dart';
import '../../../core/role.dart';

/// Page d'authentification de l'espace medecin.
class PageConnexionMedecin extends StatelessWidget {
  const PageConnexionMedecin({super.key});

  @override
  Widget build(BuildContext context) =>
      const EcranConnexion(roleInitial: RoleUtilisateur.medecin);
}
