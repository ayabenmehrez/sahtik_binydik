import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Logo HealthConnect : pictogramme + nom (+ sous-titre facultatif).
class Logo extends StatelessWidget {
  const Logo({super.key, this.taille = 40, this.sousTitre = true, this.clair = false});

  final double taille;
  final bool sousTitre;

  /// Version blanche, pour un fond foncé.
  final bool clair;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    final couleurTexte = clair ? Colors.white : Couleurs.encre;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PictogrammeLogo(taille: taille, clair: clair),
        SizedBox(width: taille * 0.3),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sa7tik binydik',
                style: texte.titleMedium?.copyWith(
                    color: couleurTexte,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    fontSize: taille * 0.45)),
          ],
        ),
      ],
    );
  }
}

class PictogrammeLogo extends StatelessWidget {
  const PictogrammeLogo({super.key, this.taille = 40, this.clair = false});

  final double taille;
  final bool clair;

  @override
  Widget build(BuildContext context) {
    return Image.asset(clair ? 'assets/images/logo_sa7tik_clair.png' : 'assets/images/logo_sa7tik_vert.png',
        width: taille, height: taille, fit: BoxFit.contain, filterQuality: FilterQuality.high);
  }
}
