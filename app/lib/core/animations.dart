import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Courbe « douce » commune à toutes les apparitions.
const courbeDouce = Cubic(0.2, 0.7, 0.2, 1);

/// Fait apparaître [child] (fondu + glissement vers le haut) quand il entre
/// dans l'écran pendant le défilement, une seule fois. Hors défilement,
/// l'animation part tout de suite (avec [delai]).
class Apparition extends StatefulWidget {
  const Apparition({
    super.key,
    required this.child,
    this.delai = Duration.zero,
    this.decalage = 28,
    this.duree = const Duration(milliseconds: 850),
  });

  final Widget child;
  final Duration delai;
  final double decalage;
  final Duration duree;

  @override
  State<Apparition> createState() => _ApparitionState();
}

class _ApparitionState extends State<Apparition> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duree);
  late final _a = CurvedAnimation(parent: _c, curve: courbeDouce);
  ScrollPosition? _position;
  bool _lance = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_surDefilement);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_surDefilement);
    WidgetsBinding.instance.addPostFrameCallback((_) => _verifier());
  }

  bool _prevu = false;

  /// La position est notifiée avant la mise en page : on vérifie après la frame.
  void _surDefilement() {
    if (_prevu || _lance) return;
    _prevu = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prevu = false;
      _verifier();
    });
  }

  void _verifier() {
    if (_lance || !mounted) return;
    final boite = context.findRenderObject() as RenderBox?;
    if (boite == null || !boite.hasSize) return;
    final haut = boite.localToGlobal(Offset.zero).dy;
    if (haut < MediaQuery.sizeOf(context).height * 0.92) {
      _lance = true;
      _position?.removeListener(_surDefilement);
      Future.delayed(widget.delai, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_surDefilement);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (context, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _a.value) * widget.decalage),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Animation infinie générique (0 → 1), en boucle ou en aller-retour.
class Boucle extends StatefulWidget {
  const Boucle({
    super.key,
    required this.duree,
    required this.builder,
    this.allerRetour = false,
    this.depart = 0,
    this.child,
  });

  final Duration duree;
  final bool allerRetour;

  /// Position de départ (0 à 1), pour désynchroniser plusieurs boucles.
  final double depart;
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Widget? child;

  @override
  State<Boucle> createState() => _BoucleState();
}

class _BoucleState extends State<Boucle> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duree, value: widget.depart)
    ..repeat(reverse: widget.allerRetour);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) => widget.builder(context, _c.value, child),
        child: widget.child,
      );
}

/// Léger flottement vertical (cartes posées sur le héros).
class Flottement extends StatelessWidget {
  const Flottement({super.key, required this.child, this.depart = 0, this.amplitude = 12});
  final Widget child;
  final double depart;
  final double amplitude;

  @override
  Widget build(BuildContext context) => Boucle(
        duree: const Duration(seconds: 3),
        allerRetour: true,
        depart: depart,
        child: child,
        builder: (_, t, c) => Transform.translate(
          offset: Offset(0, -amplitude * Curves.easeInOut.transform(t)),
          child: c,
        ),
      );
}

/// Onde qui s'élargit et s'efface autour d'un point (statut « en direct », SOS…).
class Onde extends StatelessWidget {
  const Onde({super.key, required this.couleur, required this.child, this.taille = 52});
  final Color couleur;
  final Widget child;
  final double taille;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: taille,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Boucle(
              duree: const Duration(milliseconds: 2200),
              builder: (_, t, _) => Transform.scale(
                scale: 1 + t * 0.9,
                child: Opacity(
                  opacity: (1 - t) * 0.7,
                  child: Container(
                    width: taille,
                    height: taille,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: couleur, width: 2),
                    ),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      );
}

/// Halo lumineux qui dérive lentement (fond du héros).
class Lueur extends StatelessWidget {
  const Lueur({super.key, required this.couleur, required this.taille, this.inverse = false});
  final Color couleur;
  final double taille;
  final bool inverse;

  @override
  Widget build(BuildContext context) => Boucle(
        duree: Duration(seconds: inverse ? 18 : 14),
        allerRetour: true,
        depart: inverse ? 1 : 0,
        builder: (_, t, _) {
          final e = Curves.easeInOut.transform(t);
          return Transform.translate(
            offset: Offset(-50 * e, 40 * e),
            child: Transform.scale(
              scale: 1 + 0.1 * e,
              child: Container(
                width: taille,
                height: taille,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [couleur, couleur.withValues(alpha: 0)],
                    stops: const [0, 0.65],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Quadrillage discret du héros.
class Quadrillage extends CustomPainter {
  const Quadrillage();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Tracé d'électrocardiogramme avec une impulsion lumineuse qui le parcourt.
class LigneEcg extends StatelessWidget {
  const LigneEcg({super.key, this.hauteur = 150});
  final double hauteur;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: hauteur,
        width: double.infinity,
        child: Boucle(
          duree: const Duration(milliseconds: 5500),
          builder: (_, t, _) => CustomPaint(painter: _PeintreEcg(t)),
        ),
      );
}

class _PeintreEcg extends CustomPainter {
  _PeintreEcg(this.t);
  final double t;

  Path _trace(Size s) {
    final y = s.height / 2;
    final p = Path()..moveTo(0, y);
    void battement(double x0) {
      final u = s.width / 1440;
      p
        ..lineTo(x0, y)
        ..lineTo(x0 + 14 * u, y - 8)
        ..lineTo(x0 + 28 * u, y)
        ..lineTo(x0 + 62 * u, y)
        ..lineTo(x0 + 72 * u, y + 20)
        ..lineTo(x0 + 88 * u, y - 60)
        ..lineTo(x0 + 108 * u, y + 58)
        ..lineTo(x0 + 120 * u, y)
        ..lineTo(x0 + 150 * u, y)
        ..lineTo(x0 + 166 * u, y - 16)
        ..lineTo(x0 + 188 * u, y);
    }

    battement(s.width * 0.23);
    battement(s.width * 0.646);
    p.lineTo(s.width, y);
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final trace = _trace(size);
    canvas.drawPath(
      trace,
      Paint()
        ..color = Couleurs.menthe.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    // Segment lumineux qui avance le long du tracé.
    for (final m in trace.computeMetrics()) {
      final longueur = m.length * 0.12;
      final debut = t * (m.length + longueur) - longueur;
      final segment = m.extractPath(math.max(0, debut), math.min(m.length, debut + longueur));
      canvas.drawPath(
        segment,
        Paint()
          ..color = Couleurs.mentheVive
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawPath(
        segment,
        Paint()
          ..color = const Color(0xFF7DF3DF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PeintreEcg old) => old.t != t;
}

/// Bouton principal « menthe » : dégradé, reflet qui passe, et léger soulèvement au survol.
class BoutonMenthe extends StatefulWidget {
  const BoutonMenthe({
    super.key,
    required this.libelle,
    required this.onPressed,
    this.icone,
    this.grand = false,
    this.compact = false,
  });

  final String libelle;
  final VoidCallback onPressed;
  final IconData? icone;
  final bool grand;
  final bool compact;

  @override
  State<BoutonMenthe> createState() => _BoutonMentheState();
}

class _BoutonMentheState extends State<BoutonMenthe> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final hauteur = widget.compact ? 44.0 : (widget.grand ? 58.0 : 52.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          transform: Matrix4.translationValues(0, _survol ? -3 : 0, 0),
          height: hauteur,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            gradient: const LinearGradient(
              colors: [Couleurs.mentheClaire, Couleurs.mentheVive],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Couleurs.mentheVive.withValues(alpha: _survol ? 0.9 : 0.6),
                blurRadius: _survol ? 40 : 28,
                spreadRadius: -8,
                offset: Offset(0, _survol ? 18 : 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Reflet qui traverse le bouton toutes les 5 secondes.
                Positioned.fill(
                  child: Boucle(
                    duree: const Duration(seconds: 5),
                    builder: (_, t, _) {
                      final p = t < 0.62 ? -0.6 : -0.6 + (t - 0.62) / 0.38 * 2;
                      return FractionallySizedBox(
                        widthFactor: 0.4,
                        alignment: Alignment(p * 2 - 1, 0),
                        child: Transform(
                          transform: Matrix4.skewX(-0.35),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Color(0x00FFFFFF),
                                Color(0xB3FFFFFF),
                                Color(0x00FFFFFF),
                              ]),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: widget.compact ? 20 : 28),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.libelle,
                          style: TextStyle(
                            color: const Color(0xFF04302A),
                            fontWeight: FontWeight.w700,
                            fontSize: widget.grand ? 16 : 15,
                          )),
                      if (widget.icone != null) ...[
                        const SizedBox(width: 8),
                        AnimatedSlide(
                          duration: const Duration(milliseconds: 250),
                          offset: Offset(_survol ? 0.25 : 0, 0),
                          child: Icon(widget.icone, size: 18, color: const Color(0xFF04302A)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton secondaire « verre » pour fond sombre.
class BoutonVerre extends StatefulWidget {
  const BoutonVerre({super.key, required this.libelle, required this.onPressed, this.icone});
  final String libelle;
  final VoidCallback onPressed;
  final IconData? icone;

  @override
  State<BoutonVerre> createState() => _BoutonVerreState();
}

class _BoutonVerreState extends State<BoutonVerre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            transform: Matrix4.translationValues(0, _survol ? -3 : 0, 0),
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: _survol ? 0.18 : 0.08),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icone != null) ...[
                  Icon(widget.icone, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                ],
                Text(widget.libelle,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              ],
            ),
          ),
        ),
      );
}

/// Bandeau qui défile en continu (mots-clés de santé).
class Defilant extends StatelessWidget {
  const Defilant({super.key, required this.elements, this.duree = const Duration(seconds: 42)});
  final List<Widget> elements;
  final Duration duree;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const LinearGradient(
        colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
        stops: [0, 0.08, 0.92, 1],
      ).createShader(r),
      blendMode: BlendMode.dstIn,
      child: ClipRect(
        child: LayoutBuilder(builder: (context, c) {
          return Boucle(
            duree: duree,
            builder: (_, t, child) => OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: double.infinity,
              child: FractionalTranslation(translation: Offset(-t / 2, 0), child: child),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [...elements, ...elements],
            ),
          );
        }),
      ),
    );
  }
}

/// Fait défiler plusieurs phrases, une à la fois (statut « en direct »).
class TexteTournant extends StatelessWidget {
  const TexteTournant({super.key, required this.phrases, this.style});
  final List<String> phrases;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Boucle(
        duree: Duration(seconds: 3 * phrases.length),
        builder: (_, t, _) {
          final i = (t * phrases.length).floor() % phrases.length;
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            layoutBuilder: (actuel, precedents) => Stack(
              alignment: Alignment.centerLeft,
              children: [...precedents, ?actuel],
            ),
            transitionBuilder: (enfant, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                child: enfant,
              ),
            ),
            child: Text(phrases[i], key: ValueKey(i), style: style),
          );
        },
      );
}
