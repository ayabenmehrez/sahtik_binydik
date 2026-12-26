import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../theme/theme_pharmacie.dart';
import 'habillage_pharmacie.dart';

/// Cadre commun de l'accueil et des écrans de compte, dans le style de la page
/// de bienvenue : photo, marque et titre à gauche, formulaire à droite.
/// Téléphone : bandeau avec la marque, puis la carte dessous.
class CadrePharmacie extends StatelessWidget {
  const CadrePharmacie({
    super.key,
    required this.carte,
    this.formulaire = false, // conservé pour compatibilité
    this.retour = false,
  });

  final Widget carte;
  final bool formulaire;
  final bool retour;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fondPharmacie,
      body: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(builder: (context, c) {
            final large = c.maxWidth >= 900 && c.maxWidth > c.maxHeight * 1.2;
            return large
                ? _GrandEcran(c.maxWidth, c.maxHeight, carte)
                : _Telephone(c.maxWidth, c.maxHeight, carte);
          }),
          if (retour)
            Positioned(
              left: 8,
              top: MediaQuery.paddingOf(context).top + 8,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: CouleursPharmacie.vertFonce),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
        ],
      ),
    );
  }
}

class _GrandEcran extends StatelessWidget {
  const _GrandEcran(this.largeur, this.hauteur, this.carte);

  final double largeur;
  final double hauteur;
  final Widget carte;

  @override
  Widget build(BuildContext context) {
    final e = math.min(largeur / 1440, hauteur / 760).clamp(0.75, 1.3).toDouble();
    final panneau = math.min(560.0, largeur * 0.42);

    return Stack(
      fit: StackFit.expand,
      children: [
        const Image(
            image: AssetImage(imageLarge),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium),
        const CustomPaint(painter: PeintreVaguesPharmacie(seulementBas: true)),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: panneau + 40,
          child: const CustomPaint(painter: PeintreSeparationPharmacie()),
        ),
        Apparition(
          child: Stack(children: [
            Positioned(
              left: largeur * 0.05,
              top: 0,
              bottom: 0,
              width: 340 * e,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarquePharmacie(1.2 * e),
                  SizedBox(height: 30 * e),
                  TitrePharmacie(1.4 * e),
                ],
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: panneau,
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(40 * e, 24, 28, 24),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [carte, const PiedPharmacie()]),
                ),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

class _Telephone extends StatelessWidget {
  const _Telephone(this.largeur, this.hauteur, this.carte);

  final double largeur;
  final double hauteur;
  final Widget carte;

  @override
  Widget build(BuildContext context) {
    final w = math.min(520.0, largeur);
    final e = w / 400;
    final haut = MediaQuery.paddingOf(context).top;
    final bandeau = w * 0.50 + haut;

    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: hauteur, minWidth: largeur),
        child: CustomPaint(
          painter: const PeintreVaguesPharmacie(seulementBas: true),
          child: Center(
            child: SizedBox(
              width: w,
              child: Column(children: [
                SizedBox(
                  height: bandeau,
                  child: Stack(children: [
                    Positioned(
                      right: 0,
                      top: 0,
                      width: w * 0.62,
                      height: bandeau,
                      child: const _PhotoBandeau(),
                    ),
                    Positioned(
                      left: 18 * e,
                      top: haut + 56 * e,
                      child: MarquePharmacie(e),
                    ),
                  ]),
                ),
                // Sur une page courte, la carte descend jusqu'au pied (98).
                SizedBox(
                  width: math.min(w - 32, 420.0),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        minHeight: math.max(0.0, hauteur - bandeau - 98)),
                    child: Apparition(child: carte),
                  ),
                ),
                const PiedPharmacie(),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Photo du bandeau, dont les bords gauche et bas se fondent dans le fond.
class _PhotoBandeau extends StatelessWidget {
  const _PhotoBandeau();

  @override
  Widget build(BuildContext context) {
    final vide = fondPharmacie.withValues(alpha: 0);
    Widget voile(Alignment a, Alignment b, List<double> arrets) => Positioned(
          left: -1,
          right: -1,
          top: -1,
          bottom: -1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: a,
                  end: b,
                  colors: [fondPharmacie, vide],
                  stops: arrets),
            ),
          ),
        );
    return Stack(children: [
      const Positioned.fill(
        child: Image(
            image: AssetImage(imageTelephone),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium),
      ),
      voile(Alignment.centerLeft, Alignment.centerRight, const [0, 0.5]),
      voile(Alignment.bottomCenter, Alignment.topCenter, const [0, 0.4]),
    ]);
  }
}

/// Carte blanche translucide, commune à tous les formulaires de compte.
class CarteAccueil extends StatelessWidget {
  const CarteAccueil({super.key, required this.child, this.bulle});

  final Widget child;

  /// Petite phrase dite par l'image (facultative).
  final String? bulle;

  @override
  Widget build(BuildContext context) {
    final etroit = MediaQuery.sizeOf(context).width < 600;
    return Apparition(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding:
              EdgeInsets.fromLTRB(etroit ? 18 : 24, 36, etroit ? 18 : 24, 30),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: encrePharmacie.withValues(alpha: 0.10),
                  blurRadius: 30,
                  offset: const Offset(0, 12)),
            ],
          ),
          child: _AvecDessin(bulle: bulle, child: child),
        ),
      ),
    );
  }
}

/// Place le contenu en haut de la carte et dessine dans la place qui reste.
class _AvecDessin extends SingleChildRenderObjectWidget {
  const _AvecDessin({this.bulle, required super.child});

  final String? bulle;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenduDessin(bulle);

  @override
  void updateRenderObject(BuildContext context, _RenduDessin rendu) {
    if (rendu.bulle == bulle) return;
    rendu.bulle = bulle;
    rendu.markNeedsLayout();
  }
}

class _RenduDessin extends RenderProxyBox {
  _RenduDessin(this.bulle);

  String? bulle;

  static const _photo = DecorationImage(
    image: AssetImage('assets/images/9atous.jpeg'),
    fit: BoxFit.contain, // l'image entière, sans rien couper
    filterQuality: FilterQuality.medium,
  );

  DecorationImagePainter? _peintre;

  @override
  void performLayout() {
    // Le contenu garde sa hauteur naturelle : aucun débordement possible.
    child!.layout(BoxConstraints.tightFor(width: constraints.maxWidth),
        parentUsesSize: true);
    // Avec une bulle, on réserve la place de l'image sur tous les écrans.
    final reserve = bulle == null ? 0.0 : 14.0 + 46 + 150;
    size = constraints
        .constrain(Size(child!.size.width, child!.size.height + reserve));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final libre = size.height - child!.size.height - 14;
    if (libre < 60) return; // pas assez de place : pas de photo

    // La bulle prend 46 pixels au-dessus de l'image.
    final placeBulle = bulle == null ? 0.0 : 46.0;
    if (libre - placeBulle < 60) return;

    // Zone carrée, centrée en largeur et en hauteur dans la place libre.
    final cote = math.min(libre - placeBulle, size.width);
    final zone = Rect.fromLTWH(
        offset.dx + (size.width - cote) / 2,
        offset.dy + child!.size.height + 14 +
            (libre - cote - placeBulle) / 2 +
            placeBulle,
        cote,
        cote);

    final canvas = context.canvas;
    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(zone, const Radius.circular(20)));
    _peintre ??= _photo.createPainter(markNeedsPaint);
    _peintre!.paint(canvas, zone, null, ImageConfiguration.empty);
    canvas.restore();

    if (bulle != null) _peindreBulle(canvas, zone.topCenter, size.width);
  }

  /// Bulle de bande dessinée, avec sa pointe vers l'image.
  void _peindreBulle(Canvas canvas, Offset pointe, double largeurMax) {
    final texte = TextPainter(
      text: TextSpan(
        text: bulle,
        style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: CouleursPharmacie.vertFonce),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: largeurMax - 32);

    final cadre = Rect.fromCenter(
        center: pointe.translate(0, -27),
        width: texte.width + 32,
        height: 36);
    final forme = Path.combine(
      PathOperation.union,
      Path()
        ..addRRect(
            RRect.fromRectAndRadius(cadre, const Radius.circular(18))),
      Path()
        ..moveTo(pointe.dx - 8, cadre.bottom - 1)
        ..lineTo(pointe.dx, cadre.bottom + 8)
        ..lineTo(pointe.dx + 8, cadre.bottom - 1)
        ..close(),
    );
    canvas.drawPath(forme, Paint()..color = const Color(0xFFE0F2F1));
    canvas.drawPath(
        forme,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = CouleursPharmacie.vert);
    texte.paint(canvas,
        cadre.center - Offset(texte.width / 2, texte.height / 2));
    texte.dispose();
  }

  @override
  void detach() {
    _peintre?.dispose();
    _peintre = null;
    super.detach();
  }
}