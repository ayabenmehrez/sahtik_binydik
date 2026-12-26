import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';
import 'cadre_pharmacie.dart';

/// Cadre des écrans d'authentification (identité, mot de passe oublié,
/// vérification du code, inscription) : reprend le style de la bienvenue.
class PageAuth extends StatelessWidget {
  const PageAuth({super.key, required this.child, this.retour = false});

  final Widget child;
  final bool retour;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: themePharmacie(),
      child: CadrePharmacie(
        formulaire: true,
        retour: retour,
        carte: CarteAccueil(child: child),
      ),
    );
  }
}