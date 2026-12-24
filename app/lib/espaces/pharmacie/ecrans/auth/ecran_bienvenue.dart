import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import 'ecran_connexion.dart';
import 'entree_pharmacien.dart';

const _fondPage = Color(0xFFF6FBF9);

// Touches pastel
const _menthe = Color(0xFFBDEBD7);
const _rose = Color(0xFFFFD3DF);
const _ciel = Color(0xFFCBE6FF);
const _lavande = Color(0xFFDFD6FF);
const _peche = Color(0xFFFFDFC2);
const _citron = Color(0xFFFFF1B8);

/// Écran 1 : accueil de l'espace Pharmacie.
/// Grand écran : panneau coloré à gauche, carte d'accès à droite.
/// Téléphone : panneau en haut, carte dessous.
class EcranBienvenue extends StatelessWidget {
  const EcranBienvenue({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondPage,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Halos pastel très doux derrière la carte
          const CustomPaint(painter: _PeintreFond()),
          LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 900) {
              const t = 176.0;
              final largeurHero = c.maxWidth * 6 / 11;
              return Stack(
                children: [
                  const Row(
                    children: [
                      Expanded(flex: 6, child: _Hero(compact: false)),
                      Expanded(
                        flex: 5,
                        child: Center(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(80, 32, 32, 32),
                            child: _CarteAcces(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Symbole au milieu, à cheval sur la courbe
                  Positioned(
                    left: largeurHero - 40 - t / 2,
                    top: c.maxHeight / 2 - t / 2,
                    child: const _Medaillon(t),
                  ),
                ],
              );
            }
            return const SingleChildScrollView(
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _Hero(compact: true),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -25,
                        child: Center(child: _Medaillon(136)),
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 44, 20, 32),
                    child: Center(child: _CarteAcces()),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Taches de couleur diffuses sur le fond clair.
class _PeintreFond extends CustomPainter {
  const _PeintreFond();

  @override
  void paint(Canvas canvas, Size size) {
    void halo(double x, double y, double rayon, Color teinte) {
      final centre = Offset(size.width * x, size.height * y);
      final zone = Rect.fromCircle(center: centre, radius: rayon);
      canvas.drawCircle(
          centre,
          rayon,
          Paint()
            ..shader = RadialGradient(colors: [
              teinte.withValues(alpha: 0.65),
              teinte.withValues(alpha: 0),
            ]).createShader(zone));
    }

    halo(0.98, 0.05, 260, _rose);
    halo(0.92, 0.95, 300, _lavande);
    halo(0.55, 0.88, 240, _ciel);
    halo(0.62, 0.10, 200, _menthe);
    halo(0.05, 0.80, 220, _peche);
  }

  @override
  bool shouldRepaint(_PeintreFond ancien) => false;
}

// ------------------------------------------------------------------ panneau

class _Hero extends StatefulWidget {
  const _Hero({required this.compact});

  final bool compact;

  @override
  State<_Hero> createState() => _EtatHero();
}

class _EtatHero extends State<_Hero> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
      vsync: this, duration: const Duration(seconds: 8));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respecte le réglage « réduire les animations » du téléphone.
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.stop();
    } else if (!_anim.isAnimating) {
      _anim.repeat();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Widget _contenu() {
    final compact = widget.compact;
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 24 : 56, compact ? 48 : 40,
          compact ? 24 : 160, compact ? 150 : 90),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Marque(),
            SizedBox(height: compact ? 28 : 44),
            Text('Bienvenue dans votre',
                style: TextStyle(
                    fontSize: compact ? 16 : 19, color: _menthe)),
            const SizedBox(height: 6),
            Text('Espace Pharmacie',
                style: TextStyle(
                    fontSize: compact ? 30 : 42,
                    height: 1.15,
                    letterSpacing: -0.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
            const SizedBox(height: 14),
            Text(
                'Suivez votre stock lot par lot, vendez en un scan et répondez '
                'à vos clients avant la fin du délai.',
                style: TextStyle(
                    fontSize: 15,
                    height: 1.55,
                    color: Colors.white.withValues(alpha: 0.9))),
            const SizedBox(height: 26),
            const Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Tuile(Icons.inventory_2_outlined, 'Stock et lots', _peche),
                _Tuile(Icons.qr_code_scanner_rounded, 'Vente rapide', _ciel),
                _Tuile(Icons.shopping_bag_outlined, 'Réservations', _rose),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return ClipPath(
      clipper: _Courbe(compact),
      child: CustomPaint(
        foregroundPainter: _Lisere(compact),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                CouleursPharmacie.vertFonce,
                CouleursPharmacie.vert,
                Color.lerp(CouleursPharmacie.vert, _menthe, 0.38)!,
              ],
              stops: const [0, 0.68, 1],
            ),
          ),
          child: Stack(
            children: [
              // Dessins en filigrane, qui flottent doucement
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter: _PeintreDessins(compact, _anim)),
                ),
              ),
              // Battement de cœur animé
              Positioned(
                left: 0,
                right: 0,
                bottom: compact ? 75 : 22,
                height: compact ? 50 : 70,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, __) =>
                        CustomPaint(painter: _PeintreEcg(_anim.value)),
                  ),
                ),
              ),
              // Contenu : centré en hauteur sur grand écran
              if (compact)
                _contenu()
              else
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(child: _contenu()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bord courbe : en bas sur téléphone, à droite sur grand écran.
/// Une seule grande vague, plus calme pour l'œil.
Path _bordCourbe(Size s, bool compact) {
  final w = s.width;
  final h = s.height;
  if (compact) {
    return Path()
      ..moveTo(0, h - 48)
      ..cubicTo(w * 0.30, h - 8, w * 0.70, h - 88, w, h - 48);
  }
  return Path()
    ..moveTo(w - 56, 0)
    ..cubicTo(w + 14, h * 0.28, w - 94, h * 0.68, w - 28, h);
}

class _Courbe extends CustomClipper<Path> {
  const _Courbe(this.compact);

  final bool compact;

  @override
  Path getClip(Size size) {
    final p = _bordCourbe(size, compact);
    if (compact) {
      p
        ..lineTo(size.width, 0)
        ..lineTo(0, 0);
    } else {
      p
        ..lineTo(0, size.height)
        ..lineTo(0, 0);
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Courbe ancien) => ancien.compact != compact;
}

/// Double liseré pastel : un halo large et une ligne fine.
class _Lisere extends CustomPainter {
  const _Lisere(this.compact);

  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final bord = _bordCourbe(size, compact);
    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..color = _menthe.withValues(alpha: 0.28);
    canvas.drawPath(bord, trait);
    canvas.drawPath(
        bord,
        trait
          ..strokeWidth = 7
          ..color = _menthe);
  }

  @override
  bool shouldRepaint(_Lisere ancien) => ancien.compact != compact;
}

class _Medaillon extends StatelessWidget {
  const _Medaillon(this.taille);

  final double taille;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: taille,
      height: taille,
      padding: EdgeInsets.all(taille * 0.11),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: _menthe, width: 3),
        boxShadow: [
          BoxShadow(
            color: CouleursPharmacie.vertFonce.withValues(alpha: 0.14),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: const CustomPaint(painter: _PeintreSymbole()),
    );
  }
}

/// Objets de pharmacie dessinés au trait, très légers.
class _PeintreDessins extends CustomPainter {
  _PeintreDessins(this.compact, this.animation) : super(repaint: animation);

  final bool compact;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final t = compact ? 76.0 : 112.0;
    final temps = animation.value * 2 * math.pi;
    var rang = 0;

    // Place un dessin conçu sur une grille de 100 x 100,
    // posé sur une pastille de couleur à peine visible.
    void placer(double x, double y, double angle, Color teinte,
        void Function(Canvas, Paint) dessin,
        {double echelle = 1}) {
      final flottement = math.sin(temps + rang++ * 1.3) * 4;
      canvas.save();
      canvas.translate(size.width * x, size.height * y + flottement);
      canvas.rotate(angle);
      canvas.scale(t * echelle / 100);
      canvas.translate(-50, -50);
      canvas.drawCircle(const Offset(50, 50), 64,
          Paint()..color = teinte.withValues(alpha: 0.11));
      dessin(
          canvas,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = teinte.withValues(alpha: compact ? 0.34 : 0.42));
      canvas.restore();
    }

    if (compact) {
      // Moins de dessins sur téléphone, pour laisser respirer le texte.
      placer(0.86, 0.11, 0.2, _menthe, _flacon);
      placer(0.66, 0.06, -0.2, _citron, _feuilles, echelle: 0.8);
      placer(0.91, 0.36, 0.1, _ciel, _stethoscope);
      placer(0.90, 0.80, 0.15, _peche, _mortier);
      placer(0.09, 0.84, -0.3, _rose, _gelules);
      placer(0.50, 0.04, 0.0, _lavande, _croix, echelle: 0.5);
    } else {
      placer(0.09, 0.08, -0.3, _rose, _gelules);
      placer(0.36, 0.11, -0.1, _ciel, _stethoscope, echelle: 1.15);
      placer(0.60, 0.07, 0.15, _lavande, _coeur, echelle: 0.8);
      placer(0.82, 0.14, 0.2, _menthe, _flacon);
      placer(0.66, 0.25, 0.0, _citron, _croix, echelle: 0.55);
      placer(0.82, 0.37, -0.7, _ciel, _seringue);
      placer(0.86, 0.67, 0.15, _peche, _mortier);
      placer(0.10, 0.87, 0.2, _lavande, _sirop);
      placer(0.31, 0.83, -0.25, _peche, _plaquette, echelle: 0.85);
      placer(0.53, 0.89, -0.7, _rose, _pansement, echelle: 0.85);
      placer(0.73, 0.85, -0.2, _citron, _thermometre);
      placer(0.66, 0.73, 0.1, _menthe, _feuilles, echelle: 0.75);
    }

    // Petits points et petites croix pour lier l'ensemble
    const semis = <(double, double, Color)>[
      (0.22, 0.17, _menthe),
      (0.74, 0.05, _peche),
      (0.93, 0.26, _rose),
      (0.70, 0.55, _lavande),
      (0.19, 0.76, _citron),
      (0.45, 0.94, _ciel),
      (0.05, 0.42, _menthe),
    ];
    for (var i = 0; i < semis.length; i++) {
      final (x, y, teinte) = semis[i];
      final centre = Offset(size.width * x, size.height * y);
      final peinture = Paint()
        ..color = teinte.withValues(alpha: 0.6)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      if (i.isEven) {
        canvas.drawCircle(centre, 3, peinture);
      } else {
        canvas.drawLine(centre.translate(-6, 0), centre.translate(6, 0), peinture);
        canvas.drawLine(centre.translate(0, -6), centre.translate(0, 6), peinture);
      }
    }
  }

  RRect _bloc(double g, double h, double d, double b, double r) =>
      RRect.fromLTRBR(g, h, d, b, Radius.circular(r));

  void _flacon(Canvas c, Paint p) {
    c.drawRRect(_bloc(30, 10, 70, 24, 4), p); // bouchon
    c.drawRRect(_bloc(24, 24, 76, 92, 12), p);
    c.drawRRect(_bloc(32, 42, 68, 76, 4), p); // étiquette
    c.drawLine(const Offset(50, 50), const Offset(50, 68), p);
    c.drawLine(const Offset(41, 59), const Offset(59, 59), p);
  }

  void _gelules(Canvas c, Paint p) {
    c.drawRRect(_bloc(10, 26, 72, 50, 12), p);
    c.drawLine(const Offset(41, 26), const Offset(41, 50), p);
    c.drawCircle(const Offset(68, 74), 17, p); // comprimé
    c.drawLine(const Offset(56, 86), const Offset(80, 62), p);
  }

  void _seringue(Canvas c, Paint p) {
    c.drawRRect(_bloc(24, 40, 72, 60, 3), p);
    for (var x = 34.0; x <= 62; x += 9) {
      c.drawLine(Offset(x, 40), Offset(x, 48), p);
    }
    c.drawLine(const Offset(72, 50), const Offset(96, 50), p); // aiguille
    c.drawLine(const Offset(24, 50), const Offset(8, 50), p); // piston
    c.drawLine(const Offset(8, 40), const Offset(8, 60), p);
    c.drawLine(const Offset(24, 33), const Offset(24, 67), p);
  }

  void _mortier(Canvas c, Paint p) {
    c.drawLine(const Offset(16, 48), const Offset(84, 48), p);
    c.drawPath(
        Path()
          ..moveTo(21, 48)
          ..cubicTo(24, 76, 38, 84, 40, 84)
          ..lineTo(36, 92)
          ..lineTo(64, 92)
          ..lineTo(60, 84)
          ..cubicTo(62, 84, 76, 76, 79, 48),
        p);
    c.drawLine(const Offset(52, 48), const Offset(74, 12), p); // pilon
    c.drawLine(const Offset(62, 48), const Offset(83, 18), p);
    c.drawLine(const Offset(74, 12), const Offset(83, 18), p);
  }

  void _thermometre(Canvas c, Paint p) {
    c.drawPath(
        Path()
          ..moveTo(42, 66)
          ..lineTo(42, 16)
          ..arcToPoint(const Offset(58, 16), radius: const Radius.circular(8))
          ..lineTo(58, 66)
          ..arcToPoint(const Offset(42, 66),
              radius: const Radius.circular(16), largeArc: true),
        p);
    c.drawCircle(const Offset(50, 79), 7, p);
    c.drawLine(const Offset(50, 72), const Offset(50, 34), p);
    for (var y = 24.0; y <= 54; y += 10) {
      c.drawLine(Offset(58, y), Offset(65, y), p);
    }
  }

  void _sirop(Canvas c, Paint p) {
    c.drawRRect(_bloc(38, 8, 62, 20, 3), p);
    c.drawPath(
        Path()
          ..moveTo(42, 20)
          ..lineTo(42, 30)
          ..quadraticBezierTo(26, 34, 26, 48)
          ..lineTo(26, 84)
          ..quadraticBezierTo(26, 92, 34, 92)
          ..lineTo(66, 92)
          ..quadraticBezierTo(74, 92, 74, 84)
          ..lineTo(74, 48)
          ..quadraticBezierTo(74, 34, 58, 30)
          ..lineTo(58, 20),
        p);
    c.drawRRect(_bloc(34, 52, 66, 76, 3), p);
  }

  void _stethoscope(Canvas c, Paint p) {
    c.drawPath(
        Path()
          ..moveTo(28, 10)
          ..lineTo(20, 14)
          ..cubicTo(16, 40, 24, 56, 40, 56)
          ..cubicTo(56, 56, 64, 40, 60, 14)
          ..lineTo(52, 10),
        p);
    c.drawPath(
        Path()
          ..moveTo(40, 56)
          ..lineTo(40, 70)
          ..cubicTo(40, 96, 78, 96, 78, 70)
          ..lineTo(78, 60),
        p);
    c.drawCircle(const Offset(78, 50), 10, p);
    c.drawCircle(const Offset(78, 50), 4, p);
  }

  void _croix(Canvas c, Paint p) {
    c.drawPath(
        Path()
          ..moveTo(36, 12)
          ..lineTo(64, 12)
          ..lineTo(64, 36)
          ..lineTo(88, 36)
          ..lineTo(88, 64)
          ..lineTo(64, 64)
          ..lineTo(64, 88)
          ..lineTo(36, 88)
          ..lineTo(36, 64)
          ..lineTo(12, 64)
          ..lineTo(12, 36)
          ..lineTo(36, 36)
          ..close(),
        p);
  }

  void _coeur(Canvas c, Paint p) {
    c.drawPath(
        Path()
          ..moveTo(50, 86)
          ..cubicTo(-2, 54, 16, 8, 50, 32)
          ..cubicTo(84, 8, 102, 54, 50, 86),
        p);
    c.drawPath(
        Path()
          ..moveTo(24, 52)
          ..lineTo(38, 52)
          ..lineTo(45, 40)
          ..lineTo(54, 66)
          ..lineTo(61, 52)
          ..lineTo(76, 52),
        p);
  }

  void _plaquette(Canvas c, Paint p) {
    c.drawRRect(_bloc(18, 10, 82, 90, 10), p);
    for (final x in const [36.0, 64.0]) {
      for (final y in const [28.0, 50.0, 72.0]) {
        c.drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 18, height: 13), p);
      }
    }
  }

  void _pansement(Canvas c, Paint p) {
    c.drawRRect(_bloc(6, 36, 94, 64, 14), p);
    c.drawLine(const Offset(34, 36), const Offset(34, 64), p);
    c.drawLine(const Offset(66, 36), const Offset(66, 64), p);
    for (final x in const [45.0, 55.0]) {
      for (final y in const [45.0, 55.0]) {
        c.drawCircle(Offset(x, y), 1.5, p);
      }
    }
  }

  void _feuilles(Canvas c, Paint p) {
    c.drawLine(const Offset(50, 92), const Offset(50, 46), p); // tige
    c.drawPath(
        Path()
          ..moveTo(50, 66)
          ..cubicTo(22, 66, 14, 44, 14, 30)
          ..cubicTo(38, 30, 52, 44, 50, 66),
        p);
    c.drawPath(
        Path()
          ..moveTo(50, 46)
          ..cubicTo(48, 22, 64, 8, 86, 8)
          ..cubicTo(88, 30, 74, 48, 50, 46),
        p);
  }

  @override
  bool shouldRepaint(_PeintreDessins ancien) => ancien.compact != compact;
}

/// Coupe et serpent (coupe d'Hygie) sur un losange pastel.
/// Dessiné en code : aucune image à ajouter au projet.
class _PeintreSymbole extends CustomPainter {
  const _PeintreSymbole();

  @override
  void paint(Canvas canvas, Size size) {
    // Dessin conçu sur une grille de 100 x 100.
    canvas.scale(size.width / 100, size.height / 100);
    const encre = Color(0xFF1F4A3D);

    final losange = Path()
      ..moveTo(50, 8)
      ..lineTo(90, 48)
      ..lineTo(50, 88)
      ..lineTo(10, 48)
      ..close();
    canvas.drawPath(losange, Paint()..color = _menthe);

    final plein = Paint()..color = encre;
    final trait = Paint()
      ..color = encre
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    // Coupe, pied et base
    final coupe = Path()
      ..moveTo(13, 44)
      ..lineTo(87, 44)
      ..cubicTo(80, 56, 64, 60, 54, 61)
      ..lineTo(53, 87)
      ..quadraticBezierTo(62, 88, 68, 94)
      ..lineTo(32, 94)
      ..quadraticBezierTo(38, 88, 47, 87)
      ..lineTo(46, 61)
      ..cubicTo(36, 60, 20, 56, 13, 44)
      ..close();
    canvas.drawPath(coupe, plein);

    // Serpent au-dessus de la coupe
    final haut = Path()
      ..moveTo(51, 43)
      ..cubicTo(72, 34, 64, 24, 52, 22)
      ..cubicTo(36, 19, 38, 6, 56, 9);
    canvas.drawPath(haut, trait);

    // Tête
    canvas.drawOval(const Rect.fromLTWH(52, 5, 17, 10), plein);
    canvas.drawCircle(const Offset(61, 9), 1.3, Paint()..color = Colors.white);

    // Anneaux autour du pied, avec un liseré blanc pour les détacher
    final anneaux = Path()
      ..moveTo(50, 62)
      ..cubicTo(68, 64, 66, 72, 50, 73)
      ..cubicTo(34, 74, 36, 82, 52, 83)
      ..quadraticBezierTo(60, 84, 57, 89);
    canvas.drawPath(
        anneaux,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.5
          ..strokeCap = StrokeCap.round);
    canvas.drawPath(anneaux, trait..strokeWidth = 4.5);
  }

  @override
  bool shouldRepaint(_PeintreSymbole ancien) => false;
}

/// Logo de l'application : le cœur, la personne et la croix.
/// Dessiné en code : aucune image ni dossier à ajouter, et toujours net.
class _PeintreLogo extends CustomPainter {
  const _PeintreLogo();

  @override
  void paint(Canvas canvas, Size size) {
    // Le dessin occupe la zone x : 3 à 167, y : 2 à 141.
    final echelle = math.min(size.width / 164, size.height / 139);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(echelle);
    canvas.translate(-85, -71.5);

    final coeur = Path()
      ..moveTo(87, 29)
      ..cubicTo(80, 16, 65, 2, 44, 2)
      ..cubicTo(20, 2, 3, 20, 3, 43)
      ..cubicTo(3, 64, 14, 77, 30, 92)
      ..lineTo(80, 138)
      ..quadraticBezierTo(87, 144, 95, 138)
      ..lineTo(145, 93)
      ..cubicTo(160, 79, 167, 68, 167, 50)
      ..cubicTo(167, 25, 148, 7, 125, 7)
      ..cubicTo(108, 7, 96, 17, 87, 29)
      ..close();
    canvas.drawPath(
        coeur,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF007A63), Color(0xFF12AF8A), Color(0xFF18D080)],
          ).createShader(const Rect.fromLTRB(3, 2, 167, 141)));

    final blanc = Paint()..color = const Color(0xFFFAFFFD);
    final personne = Path()
      ..moveTo(40, 62)
      ..cubicTo(50, 68, 58, 70, 68, 70)
      ..cubicTo(80, 70, 87, 65, 93, 55)
      ..cubicTo(101, 42, 111, 32, 125, 32)
      ..cubicTo(143, 32, 158, 52, 153, 74)
      ..cubicTo(149, 60, 139, 49, 125, 49)
      ..cubicTo(107, 49, 93, 70, 93, 92)
      ..cubicTo(93, 110, 94, 126, 89, 141)
      ..lineTo(85, 139)
      ..cubicTo(82, 120, 76, 100, 65, 85)
      ..cubicTo(58, 76, 48, 71, 40, 62)
      ..close();
    canvas.drawPath(personne, blanc);
    canvas.drawCircle(const Offset(72, 50.5), 12, blanc); // tête

    // Croix
    const rayon = Radius.circular(2);
    canvas.drawRRect(RRect.fromLTRBR(116, 66, 128, 100, rayon), blanc);
    canvas.drawRRect(RRect.fromLTRBR(104, 78, 139, 89, rayon), blanc);
  }

  @override
  bool shouldRepaint(_PeintreLogo ancien) => false;
}

class _Marque extends StatelessWidget {
  const _Marque();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(6),
          child: const CustomPaint(painter: _PeintreLogo()),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sa7tik binydik',
                style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
            Text('صحتك بين يديك',
                textDirection: TextDirection.rtl,
                style: TextStyle(fontSize: 13, color: Colors.white70)),
          ],
        ),
      ],
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile(this.icone, this.libelle, this.teinte);

  final IconData icone;
  final String libelle;
  final Color teinte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: teinte.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, color: CouleursPharmacie.vertFonce, size: 18),
          const SizedBox(width: 8),
          Text(libelle,
              style: const TextStyle(
                  color: CouleursPharmacie.vertFonce,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Ligne d'électrocardiogramme : une trace claire qui se déplace sur un
/// tracé plus pâle.
class _PeintreEcg extends CustomPainter {
  _PeintreEcg(this.progres);

  final double progres;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final chemin = _traceEcg(size);
    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawPath(chemin, trait);

    final mesure = chemin.computeMetrics().first;
    final fin = mesure.length * progres;
    final debut = math.max(0.0, fin - mesure.length * 0.3);
    canvas.drawPath(
        mesure.extractPath(debut, fin),
        trait
          ..strokeWidth = 2.5
          ..color = _menthe.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(_PeintreEcg ancien) => ancien.progres != progres;
}

/// Tracé d'électrocardiogramme, avec des ondes arrondies.
Path _traceEcg(Size size) {
  final h = size.height;
  final y = h / 2;
  const pas = 240.0;

  final chemin = Path()..moveTo(0, y);
  for (var x = 0.0; x < size.width; x += pas) {
    chemin
      ..lineTo(x + pas * 0.28, y)
      ..quadraticBezierTo(x + pas * 0.34, y - h * 0.18, x + pas * 0.40, y)
      ..lineTo(x + pas * 0.48, y + h * 0.08)
      ..lineTo(x + pas * 0.54, y - h * 0.38)
      ..lineTo(x + pas * 0.60, y + h * 0.24)
      ..lineTo(x + pas * 0.66, y)
      ..quadraticBezierTo(x + pas * 0.76, y - h * 0.24, x + pas * 0.86, y)
      ..lineTo(x + pas, y);
  }
  return chemin;
}

// -------------------------------------------------------------------- carte

/// Petit trait pastel au sommet de la carte.
class _Accent extends StatelessWidget {
  const _Accent(this.teinte, this.largeur);

  final Color teinte;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: largeur,
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: teinte,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

class _CarteAcces extends StatelessWidget {
  const _CarteAcces();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(Colors.white, _menthe, 0.22)!,
                Colors.white,
                Color.lerp(Colors.white, _rose, 0.28)!,
              ],
            ),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
                color: CouleursPharmacie.bordure.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: CouleursPharmacie.vert.withValues(alpha: 0.09),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Accent(_menthe, 30),
                  _Accent(_rose, 14),
                  _Accent(_lavande, 14),
                  _Accent(_peche, 14),
                ],
              ),
              const SizedBox(height: 18),
              const Text('Accédez à votre pharmacie',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: CouleursPharmacie.vertFonce)),
              const SizedBox(height: 8),
              const Text(
                  'Connectez-vous ou créez votre compte pharmacien en quelques minutes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      height: 1.5, color: CouleursPharmacie.texteDoux)),
              const SizedBox(height: 26),
              BoutonPharmacie(
                texte: 'Se connecter',
                icone: Icons.arrow_forward_rounded,
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EcranConnexion())),
              ),
              const SizedBox(height: 12),
              BoutonPharmacie(
                texte: 'Créer un compte',
                contour: true,
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EntreePharmacien())),
              ),
              const SizedBox(height: 20),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline_rounded,
                      size: 14, color: CouleursPharmacie.texteDoux),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text('Données de santé protégées',
                        style: TextStyle(
                            fontSize: 12, color: CouleursPharmacie.texteDoux)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}