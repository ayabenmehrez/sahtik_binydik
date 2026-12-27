import 'package:material_ui/material_ui.dart';

import 'marque.dart';
import '../espaces/commun_pro/deconnexion.dart';
import 'theme.dart';

/// Cadre commun aux 4 espaces : barre du haut avec le logo, le titre de
/// l'espace (avec sa couleur) et la déconnexion.
class EcranEspace extends StatelessWidget {
  const EcranEspace({
    super.key,
    required this.titre,
    required this.corps,
    this.couleur = Couleurs.primaire,
    this.actions = const [],
  });

  final String titre;
  final Widget corps;

  /// Couleur de l'espace (voir `Couleurs.pourRole`).
  final Color couleur;

  /// Boutons supplémentaires propres à l'espace (notifications, profil…).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 20,
        title: Row(
          children: [
            const PictogrammeLogo(taille: 34),
            const SizedBox(width: 12),
            Flexible(child: Text(titre, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 10),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
            ),
          ],
        ),
        actions: [
          ...actions,
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout_rounded),
            onPressed: deconnecterCompte,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: corps,
    );
  }
}
