// Style commun à la page Profil et à ses sous-pages.
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'visuel_sante.dart';

const bleu = Color(0xFF0B5CF0);
const bleuNuit = Color(0xFF0A1F5C);
const gris = Color(0xFF6B7598);
const fond = Color(0xFFEEF2FF);
const largeurMax = 430.0;

SupabaseClient get db => Supabase.instance.client;

void message(BuildContext context, String texte) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(texte), behavior: SnackBarBehavior.floating),
  );
}

BoxDecoration carte({double rayon = 20}) => BoxDecoration(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(rayon),
      border: Border.all(color: Colors.white),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A1B3FA8),
          blurRadius: 18,
          offset: Offset(0, 8),
        ),
      ],
    );

InputDecoration champ(String libelle, IconData icone) => InputDecoration(
      labelText: libelle,
      prefixIcon: Icon(icone, color: bleu),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );

/// Fond dégradé avec vagues et feuilles, comme sur la maquette.
class FondElegant extends StatelessWidget {
  const FondElegant({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFD3DEFF), fond, Color(0xFFF9FAFF)],
        ),
      ),
      child: CustomPaint(painter: _Decor(), child: child),
    );
  }
}

class _Decor extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final l = size.width;

    void vague(double y, Color couleur) {
      final chemin = Path()
        ..moveTo(0, y)
        ..cubicTo(l * .25, y - 55, l * .55, y + 55, l, y - 20)
        ..lineTo(l, y + 60)
        ..cubicTo(l * .6, y + 110, l * .3, y + 20, 0, y + 75)
        ..close();
      canvas.drawPath(chemin, Paint()..color = couleur);
    }

    vague(170, Colors.white.withValues(alpha: .55));
    vague(205, const Color(0xFFBFD0FF).withValues(alpha: .30));

    void feuille(Offset base, double angle, double taille, Color couleur) {
      canvas
        ..save()
        ..translate(base.dx, base.dy)
        ..rotate(angle);
      final chemin = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(taille * .45, -taille * .38, taille, 0)
        ..quadraticBezierTo(taille * .45, taille * .38, 0, 0);
      canvas
        ..drawPath(chemin, Paint()..color = couleur)
        ..restore();
    }

    const vert = Color(0x994FA89B);
    const vertClair = Color(0x7786C7B8);
    feuille(Offset(l + 6, 205), -2.55, 85, vert);
    feuille(Offset(l + 6, 205), -2.05, 70, vertClair);
    feuille(Offset(l + 6, 205), -3.05, 60, vertClair);
    feuille(const Offset(-8, 215), -.75, 55, vertClair);
    feuille(const Offset(-8, 215), -.2, 45, const Color(0x558FB0FF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Gabarit des sous-pages : bannière pleine largeur, contenu dans un panneau centré.
class PageElegante extends StatelessWidget {
  const PageElegante({super.key, required this.titre, required this.child, this.largeur = 1100});

  final String titre;
  final Widget child;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(colorScheme: ColorScheme.fromSeed(seedColor: bleu)),
      child: Scaffold(
        backgroundColor: fond,
        body: Stack(children: [
          const SizedBox(height: 230, width: double.infinity, child: VisuelSante(scene: Scene.coeur, child: SizedBox.expand())),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: largeur),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Column(children: [
                    Row(children: [
                      BoutonRond(icone: Icons.arrow_back, aide: 'Retour', onPressed: () => Navigator.of(context).pop()),
                      const SizedBox(width: 16),
                      Expanded(child: Text(titre, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -.5))),
                    ]),
                    const SizedBox(height: 26),
                    Expanded(
                      child: Material(
                        color: const Color(0xFFF7F9FF),
                        elevation: 10,
                        shadowColor: const Color(0x401B3FA8),
                        borderRadius: BorderRadius.circular(30),
                        clipBehavior: Clip.antiAlias,
                        child: child,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class BoutonRond extends StatelessWidget {
  const BoutonRond({
    super.key,
    required this.icone,
    required this.aide,
    required this.onPressed,
  });

  final IconData icone;
  final String aide;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: aide,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: bleuNuit,
        fixedSize: const Size(46, 46),
        elevation: 4,
        shadowColor: const Color(0x401B3FA8),
      ),
      icon: Icon(icone, size: 22),
    );
  }
}

class LigneMenu extends StatelessWidget {
  const LigneMenu({
    super.key,
    required this.icone,
    required this.titre,
    required this.onTap,
    this.couleur = bleu,
  });

  final IconData icone;
  final String titre;
  final VoidCallback onTap;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: carte(rayon: 18),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: couleur.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icone, color: couleur, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    titre,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: bleuNuit,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: bleuNuit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}