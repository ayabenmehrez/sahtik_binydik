import 'dart:math' as math;

import 'package:flutter/material.dart';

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
                  SizedBox(height: 28 * e),
                  SizedBox(
                    width: 270 * e,
                    child: FittedBox(
                      fit: BoxFit.fitWidth,
                      child: const SizedBox(
                          width: 270, child: EtiquettesPharmacie()),
                    ),
                  ),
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
          painter: const PeintreVaguesPharmacie(),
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Apparition(child: carte),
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
  const CarteAccueil({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final etroit = MediaQuery.sizeOf(context).width < 600;
    return Apparition(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding:
              EdgeInsets.fromLTRB(etroit ? 18 : 24, 26, etroit ? 18 : 24, 20),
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
          child: child,
        ),
      ),
    );
  }
}