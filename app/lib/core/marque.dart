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
            Text('HealthConnect',
                style: texte.titleMedium?.copyWith(
                    color: couleurTexte,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    fontSize: taille * 0.45)),
            if (sousTitre)
              Text('Sa7tik bin ydik',
                  style: texte.labelSmall?.copyWith(
                      color: clair ? Colors.white70 : Couleurs.encreDouce,
                      letterSpacing: 0.4)),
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
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(taille * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: clair
              ? const [Couleurs.mentheClaire, Color(0xFF14B8A6)]
              : const [Color(0xFF16B39C), Couleurs.primaireFonce],
        ),
        boxShadow: clair
            ? [
                BoxShadow(
                    color: Couleurs.mentheVive.withValues(alpha: 0.6),
                    blurRadius: 22,
                    spreadRadius: -6,
                    offset: const Offset(0, 8)),
              ]
            : null,
      ),
      child: Icon(Icons.health_and_safety_rounded,
          color: clair ? const Color(0xFF04302A) : Colors.white, size: taille * 0.56),
    );
  }
}
