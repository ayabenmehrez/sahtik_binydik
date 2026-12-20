import 'package:material_ui/material_ui.dart';

import 'animations.dart';
import 'main_tendue_data.dart';
import 'theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Fin de page : « Prenez soin de vous, » + main tendue + ligne d'urgence.
//  Fond clair (blanc → menthe très pâle), titre vert forêt, pied de page d'une
//  seule ligne. L'image de la main est intégrée dans main_tendue_data.dart.
// ─────────────────────────────────────────────────────────────────────────────

const _largeurMax = 1180.0;
const _vert = Color(0xFF0B4A3F);
const _menthe = Color(0xFF2DD4BF);
const _mentheDouce = Color(0xFF9FE7DA);
const _mentheTresDouce = Color(0xFFBDEDE3);

class BandeauCloture extends StatelessWidget {
  // Les deux boutons ne sont plus affichés ici (la barre du haut les contient) ;
  // les paramètres restent pour ne pas changer l'appel dans accueil_visiteur.dart.
  const BandeauCloture({super.key, this.onInscription, this.onConnexion});
  final VoidCallback? onInscription;
  final VoidCallback? onConnexion;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final w = MediaQuery.sizeOf(context).width;
    final large = w >= 1100;

    final texte = Apparition(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Prenez soin de vous,',
            style: t.displaySmall?.copyWith(
              color: _vert,
              fontSize: large ? 56 : 38,
              fontWeight: FontWeight.w800,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Text(
              "Et en cas d'urgence, appelez le 190 (SAMU) ou le 198 (Protection civile).",
              style: t.bodyLarge?.copyWith(
                color: const Color(0xFF14463C),
                fontSize: large ? 21 : 18,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 28),
          const _PastilleUrgence(),
        ],
      ),
    );

    final copyright = Padding(
      padding: const EdgeInsets.only(bottom: 22, top: 4),
      child: Text(
        '© HealthConnect • Sa7tek bin ydik • Fait en Tunisie',
        textAlign: TextAlign.center,
        style: t.bodyMedium?.copyWith(color: Couleurs.encreDouce, fontSize: 14.5),
      ),
    );

    final decor = const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Couleurs.fond, Color(0xFFE6F6F1)],
      ),
    );

    if (!large) {
      return Container(
        decoration: decor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(24, 64, 24, 36), child: texte),
            Apparition(
              decalage: 40,
              delai: const Duration(milliseconds: 150),
              child: const _SceneMain(),
            ),
            copyright,
          ],
        ),
      );
    }

    final largeurMain = (w * 0.45).clamp(520.0, 720.0).toDouble();
    return Container(
      decoration: decor,
      height: 470,
      child: Stack(
        children: [
          // La main sort du bord droit de l'écran.
          Positioned(
            right: 0,
            top: 0,
            bottom: 44,
            child: Align(
              alignment: Alignment.centerRight,
              child: Apparition(
                decalage: 40,
                delai: const Duration(milliseconds: 150),
                child: SizedBox(width: largeurMain, child: const _SceneMain()),
              ),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _largeurMax),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      Expanded(child: Align(alignment: Alignment.centerLeft, child: texte)),
                      copyright,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PastilleUrgence extends StatelessWidget {
  const _PastilleUrgence();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 20, 11),
        decoration: BoxDecoration(
          color: const Color(0xFFE3F5F0),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: const Color(0xFFBFE6DC)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.phone_outlined, size: 19, color: _vert),
            SizedBox(width: 10),
            Text('Urgence : 190 · 198',
                style: TextStyle(color: _vert, fontWeight: FontWeight.w700, fontSize: 15.5)),
          ],
        ),
      );
}

// ─────────────────────────── Main + étincelles ───────────────────────────

enum _Genre { point, etincelle, croix }

class _Deco {
  const _Deco(this.genre, this.fx, this.fy, this.taille, this.couleur);
  final _Genre genre;

  /// Position du centre, en fraction de la scène (0 à 1).
  final double fx;
  final double fy;

  /// Taille en pixels pour une scène large de 648 px (mise à l'échelle ensuite).
  final double taille;
  final Color couleur;
}

const _decos = [
  _Deco(_Genre.point, 0.167, 0.059, 8, _mentheDouce),
  _Deco(_Genre.point, 0.610, 0.059, 12, _mentheTresDouce),
  _Deco(_Genre.etincelle, 0.219, 0.146, 42, _menthe),
  _Deco(_Genre.etincelle, 0.270, 0.211, 18, _mentheDouce),
  _Deco(_Genre.croix, 0.710, 0.191, 32, _mentheTresDouce),
  _Deco(_Genre.point, 0.810, 0.284, 10, _menthe),
  _Deco(_Genre.croix, 0.165, 0.697, 32, _mentheDouce),
  _Deco(_Genre.point, 0.097, 0.593, 8, _mentheDouce),
  _Deco(_Genre.point, 0.344, 0.803, 8, _mentheDouce),
  _Deco(_Genre.point, 0.602, 0.792, 16, _mentheTresDouce),
  _Deco(_Genre.etincelle, 0.503, 0.837, 16, _menthe),
];

class _SceneMain extends StatelessWidget {
  const _SceneMain();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 648 / 356,
      child: LayoutBuilder(builder: (context, c) {
        final echelle = c.maxWidth / 648;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Image.memory(
                mainTendueOctets,
                gaplessPlayback: true,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.high,
              ),
            ),
            for (var i = 0; i < _decos.length; i++)
              _placer(_decos[i], i, c.maxWidth, c.maxHeight, echelle),
          ],
        );
      }),
    );
  }

  Widget _placer(_Deco d, int i, double largeur, double hauteur, double echelle) {
    final taille = d.taille * echelle;
    final Widget forme = switch (d.genre) {
      _Genre.point => DecoratedBox(decoration: BoxDecoration(color: d.couleur, shape: BoxShape.circle)),
      _Genre.croix => CustomPaint(painter: _PeintreCroix(d.couleur)),
      _Genre.etincelle => Boucle(
          duree: const Duration(milliseconds: 2400),
          allerRetour: true,
          depart: (i * 0.19) % 1,
          builder: (_, v, _) {
            final e = Curves.easeInOut.transform(v);
            return Opacity(
              opacity: 0.55 + 0.45 * e,
              child: Transform.scale(scale: 0.78 + 0.32 * e, child: CustomPaint(painter: _PeintreEtincelle(d.couleur))),
            );
          },
        ),
    };
    return Positioned(
      left: d.fx * largeur - taille / 2,
      top: d.fy * hauteur - taille / 2,
      width: taille,
      height: taille,
      child: forme,
    );
  }
}

class _PeintreEtincelle extends CustomPainter {
  const _PeintreEtincelle(this.couleur);
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = couleur);
  }

  @override
  bool shouldRepaint(_PeintreEtincelle old) => old.couleur != couleur;
}

class _PeintreCroix extends CustomPainter {
  const _PeintreCroix(this.couleur);
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final epaisseur = size.width * 0.34;
    final rayon = Radius.circular(epaisseur * 0.3);
    final p = Paint()..color = couleur;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: size.width, height: epaisseur), rayon), p);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: epaisseur, height: size.height), rayon), p);
  }

  @override
  bool shouldRepaint(_PeintreCroix old) => old.couleur != couleur;
}