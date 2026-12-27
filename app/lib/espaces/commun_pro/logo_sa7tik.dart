
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'palette.dart';

/// Logo « Sa7tik binydik » avec l'image officielle.
class LogoSa7tik extends StatelessWidget {
  const LogoSa7tik({
    super.key,
    this.taille = 44,
    this.clair = false,
    this.seulIcone = false,
    this.arabe = false,
  });

  /// Hauteur de l'icône (le texte s'adapte).
  final double taille;

  /// true : version claire, pour les fonds bleus.
  final bool clair;
  final bool seulIcone;

  /// Affiche « صحتك بين ديك » sous le nom.
  final bool arabe;

  @override
  Widget build(BuildContext context) {
    final couleur = clair ? Colors.white : Pal.b5;

    // Nouveau logo officiel, affiché dans un cercle.
    final icone = SizedBox(
      width: taille,
      height: taille,
      child: ClipOval(
        child: Image.asset(
          'logo_healthconnect.webp',
          width: taille,
          height: taille,
          fit: BoxFit.cover,
        ),
      ),
    );

    if (seulIcone) return icone;

    TextStyle style(double f) => GoogleFonts.poppins(
          fontSize: taille * f,
          fontWeight: FontWeight.w700,
          color: couleur,
          height: 1.05,
        );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icone,
        SizedBox(width: taille * 0.26),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sa7tik', style: style(0.5)),
            Text('binydik', style: style(0.5)),
            if (arabe)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'صحتك بين ديك',
                  style: TextStyle(
                    fontSize: taille * 0.26,
                    color: couleur.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
