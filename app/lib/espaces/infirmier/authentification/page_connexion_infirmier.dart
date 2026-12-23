import 'package:material_ui/material_ui.dart';

import '../../../core/connexion.dart';
import '../../../core/role.dart';

/// Page d'authentification de l'espace infirmier.
class PageConnexionInfirmier extends StatelessWidget {
  const PageConnexionInfirmier({super.key});

  @override
  Widget build(BuildContext context) =>
      const EcranConnexion(roleInitial: RoleUtilisateur.infirmier);
}
