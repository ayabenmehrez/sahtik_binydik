import 'package:material_ui/material_ui.dart';
import 'palette.dart';

/// Fait apparaître son contenu en fondu + glissement, décalé selon `rang`.
class Apparition extends StatefulWidget {
  const Apparition({super.key, required this.rang, required this.child});
  final int rang;
  final Widget child;

  @override
  State<Apparition> createState() => _ApparitionState();
}

class _ApparitionState extends State<Apparition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final Animation<double> _a =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 60 * widget.rang), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _a,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
            .animate(_a),
        child: widget.child,
      ),
    );
  }
}

/// Point lumineux qui pulse.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.couleur});
  final Color couleur;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return SizedBox(
          width: 16,
          height: 16,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: 16 * t,
              height: 16 * t,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.couleur.withValues(alpha: 0.35 * (1 - t))),
            ),
            Container(
              width: 8,
              height: 8,
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: widget.couleur),
            ),
          ]),
        );
      },
    );
  }
}

/// Effet "bouton enfoncé" au toucher.
class Presse extends StatefulWidget {
  const Presse({super.key, required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<Presse> createState() => _PresseState();
}

class _PresseState extends State<Presse> {
  bool _bas = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _bas = true),
        onTapUp: (_) {
          setState(() => _bas = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _bas = false),
        child: AnimatedScale(
          scale: _bas ? 0.94 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Nombre qui défile jusqu'à sa valeur.
class Compteur extends StatelessWidget {
  const Compteur(this.n, this.style, {super.key});
  final int n;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: n.toDouble()),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('${v.round()}', style: style),
    );
  }
}

/// Cercle décoratif qui flotte lentement.
class Flottant extends StatefulWidget {
  const Flottant({
    super.key,
    required this.taille,
    required this.couleur,
    this.dx = 16,
    this.dy = 12,
    this.secondes = 7,
  });
  final double taille;
  final Color couleur;
  final double dx;
  final double dy;
  final int secondes;

  @override
  State<Flottant> createState() => _FlottantState();
}

class _FlottantState extends State<Flottant> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(seconds: widget.secondes))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Transform.translate(
            offset: Offset((t * 2 - 1) * widget.dx, (1 - t * 2) * widget.dy),
            child: child);
      },
      child: Container(
        width: widget.taille,
        height: widget.taille,
        decoration: BoxDecoration(shape: BoxShape.circle, color: widget.couleur),
      ),
    );
  }
}

/// Bloc gris-bleu qui respire, pendant le chargement.
class Squelette extends StatefulWidget {
  const Squelette({super.key, this.h = 16, this.l, this.rayon = 14});
  final double h;
  final double? l;
  final double rayon;

  @override
  State<Squelette> createState() => _SqueletteState();
}

class _SqueletteState extends State<Squelette> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        height: widget.h,
        width: widget.l,
        decoration: BoxDecoration(
          color: Color.lerp(Pal.b0, Pal.b1, _c.value),
          borderRadius: BorderRadius.circular(widget.rayon),
        ),
      ),
    );
  }
}