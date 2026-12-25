import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_pharmacie.dart';
import 'ecran_connexion.dart';
import 'entree_pharmacien.dart';

const _fond = Color(0xFFEEF5F8);
const _encre = Color(0xFF053F3C);
const _sarcelle = Color(0xFF0F766E);
const _violet = Color(0xFF9B7FD4);
const _image = 'assets/images/bienvenue_fond.jpg';
const _imageLarge = 'assets/images/bienvenue_large.jpg';

void _ouvrirConnexion(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => const EcranConnexion()));

void _ouvrirInscription(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => const EntreePharmacien()));

/// Écran 1 : accueil de l'espace Pharmacie.
/// Ordinateur : toute la largeur. Téléphone : une colonne.
class EcranBienvenue extends StatelessWidget {
  const EcranBienvenue({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fond,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final large =
              c.maxWidth >= 1000 && c.maxWidth > c.maxHeight * 1.25;
          return large
              ? _GrandEcran(c.maxWidth, c.maxHeight)
              : _Telephone(c.maxWidth, c.maxHeight);
        }),
      ),
    );
  }
}

// -------------------------------------------------------------- grand écran

/// La photo large couvre toute la fenêtre. Le texte est posé à gauche et
/// les boutons à droite, sur une toile agrandie à la taille de l'écran.
class _GrandEcran extends StatelessWidget {
  const _GrandEcran(this.largeur, this.hauteur);

  final double largeur;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    final echelle = math.min(largeur / 1440, hauteur / 760);
    final w = largeur / echelle;
    final h = hauteur / echelle;

    return SizedBox(
      width: largeur,
      height: hauteur,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Image(
            image: AssetImage(_imageLarge),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
          const CustomPaint(painter: _PeintreVagues(seulementBas: true)),
          FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: w,
              height: h,
              child: _Apparition(
                child: Stack(
                  children: [
                    // Ligne courbe qui sépare la photo et les boutons
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: w * 0.035 + 545,
                      child: const CustomPaint(painter: _PeintreSeparation()),
                    ),
                    Positioned(
                      left: w * 0.05,
                      top: 0,
                      bottom: 0,
                      width: 340,
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Marque(1.2),
                          SizedBox(height: 30),
                          _Titre(1.4),
                          SizedBox(height: 28),
                          SizedBox(
                              width: 270, child: _EtiquettesEmpilees()),
                        ],
                      ),
                    ),
                    Positioned(
                      right: w * 0.035,
                      top: 0,
                      bottom: 0,
                      width: 470,
                      child: const Center(
                        // Le formulaire est dessiné sur 400 de large puis
                        // agrandi à 470 : textes et boutons grandissent aussi.
                        child: SizedBox(
                          width: 470,
                          child: FittedBox(
                            fit: BoxFit.fitWidth,
                            child: SizedBox(
                              width: 400,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [_CarteAcces(), _Pied()],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Séparation discrète entre la photo et les boutons : deux fils très fins
/// qui se croisent et s'effacent en haut et en bas.
class _PeintreSeparation extends CustomPainter {
  const _PeintreSeparation();

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;

    Path fil(double haut, double c1, double c2, double bas) => Path()
      ..moveTo(haut, -10)
      ..cubicTo(c1, h * 0.32, c2, h * 0.68, bas, h + 10);

    final principal = fil(72, 4, 88, 30);
    final second = fil(46, 40, 44, 58);

    // Voile à peine visible du côté des boutons
    canvas.drawPath(
        Path.from(principal)
          ..lineTo(size.width, h + 10)
          ..lineTo(size.width, -10)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.16));

    void tracer(Path chemin, double epaisseur, Color teinte, double force) {
      canvas.drawPath(
          chemin,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = epaisseur
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                teinte.withValues(alpha: 0),
                teinte.withValues(alpha: force),
                teinte.withValues(alpha: force),
                teinte.withValues(alpha: 0),
              ],
              stops: const [0, 0.25, 0.75, 1],
            ).createShader(Offset.zero & size));
    }

    tracer(principal, 5, Colors.white, 0.45);
    tracer(principal, 1.2, _sarcelle, 0.50);
    tracer(second, 0.8, _violet, 0.45);
    tracer(second.shift(const Offset(5, 0)), 0.8, Colors.white, 0.90);
  }

  @override
  bool shouldRepaint(_PeintreSeparation ancien) => false;
}

/// La page arrive en glissant doucement.
class _Apparition extends StatelessWidget {
  const _Apparition({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, enfant) => Opacity(
        opacity: v,
        child:
            Transform.translate(offset: Offset(0, 24 * (1 - v)), child: enfant),
      ),
      child: child,
    );
  }
}

// ---------------------------------------------------------------- téléphone

class _Telephone extends StatelessWidget {
  const _Telephone(this.largeur, this.hauteur);

  final double largeur;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    final w = math.min(520.0, largeur);
    final e = w / 400; // échelle par rapport à un téléphone moyen

    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(minHeight: hauteur, minWidth: largeur),
        child: CustomPaint(
          painter: const _PeintreVagues(),
          child: Center(
            child: SizedBox(
              width: w,
              child: Column(
                children: [
                  SizedBox(
                    width: w,
                    child: Stack(
                      // La photo ne doit pas passer sous les étiquettes.
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: w * 0.25,
                          top: w * 0.10,
                          width: w * 0.75,
                          child: const _Photo(),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: w * 1.02),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                                18 * e, 22 * e, 18 * e, 16 * e),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Marque(e),
                                SizedBox(height: 40 * e),
                                _Titre(e),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: _Etiquettes(),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 30, 18, 0),
                    child: _CarteAcces(),
                  ),
                  const _Pied(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- éléments communs

/// Photo dont les quatre bords se fondent dans la couleur du fond.
class _Photo extends StatelessWidget {
  const _Photo();

  Widget _voile(Alignment debut, Alignment fin, List<double> arrets) {
    final vide = _fond.withValues(alpha: 0);
    // Le voile dépasse un peu de la photo pour qu'aucun bord ne se voie.
    return Positioned(
      left: -2,
      right: -2,
      top: -2,
      bottom: -2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: debut,
            end: fin,
            colors: [_fond, vide, vide, _fond],
            stops: arrets,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const AspectRatio(
          aspectRatio: 736 / 896,
          child: Image(
            image: AssetImage(_image),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
        ),
        _voile(Alignment.centerLeft, Alignment.centerRight,
            const [0.02, 0.28, 0.80, 1]),
        _voile(Alignment.topCenter, Alignment.bottomCenter,
            const [0, 0.14, 0.76, 1]),
      ],
    );
  }
}

/// Logo, nom en français et en arabe, devise.
class _Marque extends StatelessWidget {
  const _Marque(this.e);

  final double e;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 74 * e,
          height: 64 * e,
          child: const CustomPaint(painter: _PeintreLogo()),
        ),
        SizedBox(width: 10 * e),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sa7tik binydik',
                style: TextStyle(
                    fontSize: 21 * e,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: _sarcelle)),
            Text('صحتك بين يديك',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                    fontSize: 18 * e,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: _encre)),
            Text('Votre santé, notre priorité',
                style: TextStyle(
                    fontSize: 11.5 * e,
                    color: CouleursPharmacie.texteDoux)),
            CustomPaint(
                size: Size(150 * e, 10 * e), painter: const _PeintreArc()),
          ],
        ),
      ],
    );
  }
}

class _PeintreArc extends CustomPainter {
  const _PeintreArc();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.15, size.height)
          ..quadraticBezierTo(
              size.width * 0.55, 0, size.width, size.height * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = _sarcelle);
  }

  @override
  bool shouldRepaint(_PeintreArc ancien) => false;
}

class _Titre extends StatelessWidget {
  const _Titre(this.e);

  final double e;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bienvenue dans votre',
            style: TextStyle(fontSize: 15 * e, color: _encre)),
        SizedBox(height: 4 * e),
        Text('Espace\nPharmacie',
            style: TextStyle(
                fontSize: 39 * e,
                height: 1.08,
                letterSpacing: -0.8,
                fontWeight: FontWeight.w800,
                color: _encre)),
        SizedBox(height: 12 * e),
        Container(
          width: 54 * e,
          height: 4,
          decoration: BoxDecoration(
            color: _sarcelle,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        SizedBox(height: 14 * e),
        Text('Gérez votre stock,\nservez vos clients,\nen toute simplicité.',
            style: TextStyle(fontSize: 14 * e, height: 1.45, color: _encre)),
      ],
    );
  }
}

/// Version grand écran : une étiquette par ligne, sous le texte.
class _EtiquettesEmpilees extends StatelessWidget {
  const _EtiquettesEmpilees();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        _Ligne(Icons.inventory_2_outlined, 'Stock et lots', 'Suivi lot par lot',
            _sarcelle, Color(0xFFD5EFEC)),
        SizedBox(height: 8),
        _Ligne(Icons.bolt_rounded, 'Vente rapide', 'En un seul scan', _violet,
            Color(0xFFE6DCF9)),
        SizedBox(height: 8),
        _Ligne(Icons.event_available_outlined, 'Réservations',
            'Réponses à temps', _sarcelle, Color(0xFFD5EFEC)),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(
      this.icone, this.libelle, this.detail, this.couleur, this.teinte);

  final IconData icone;
  final String libelle;
  final String detail;
  final Color couleur;
  final Color teinte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: _encre.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: teinte,
            child: Icon(icone, color: couleur, size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(libelle,
                    style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: _encre)),
                Text(detail,
                    style: const TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: CouleursPharmacie.texteDoux)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Trois étiquettes d'information (non cliquables).
class _Etiquettes extends StatelessWidget {
  const _Etiquettes();

  @override
  Widget build(BuildContext context) {
    return const IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
              child: _Etiquette(Icons.inventory_2_outlined, 'Stock et lots',
                  'Suivi lot par lot', _sarcelle, Color(0xFFD5EFEC))),
          SizedBox(width: 12),
          Expanded(
              child: _Etiquette(Icons.bolt_rounded, 'Vente rapide',
                  'En un seul scan', _violet, Color(0xFFE6DCF9))),
          SizedBox(width: 12),
          Expanded(
              child: _Etiquette(Icons.event_available_outlined, 'Réservations',
                  'Réponses à temps', _sarcelle, Color(0xFFD5EFEC))),
        ],
      ),
    );
  }
}

class _Etiquette extends StatelessWidget {
  const _Etiquette(
      this.icone, this.libelle, this.detail, this.couleur, this.teinte);

  final IconData icone;
  final String libelle;
  final String detail;
  final Color couleur;
  final Color teinte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white, width: 1.5),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.94),
            Colors.white.withValues(alpha: 0.82),
            teinte,
          ],
          stops: const [0, 0.55, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: _encre.withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: teinte,
            child: Icon(icone, color: couleur, size: 26),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(libelle,
                maxLines: 1,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _encre)),
          ),
          const SizedBox(height: 2),
          Text(detail,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 11, color: CouleursPharmacie.texteDoux)),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- carte d'accès

class _CarteAcces extends StatelessWidget {
  const _CarteAcces();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _encre.withValues(alpha: 0.10),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Accédez à votre pharmacie',
                style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: _encre)),
          ),
          const SizedBox(height: 8),
          const Text(
              'Connectez-vous ou créez votre compte pharmacien en quelques minutes.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  height: 1.4, color: CouleursPharmacie.texteDoux)),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => _ouvrirConnexion(context),
            style: FilledButton.styleFrom(
              backgroundColor: CouleursPharmacie.vertFonce,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
              elevation: 4,
            ),
            child: const Row(
              children: [
                SizedBox(width: 24),
                Expanded(
                    child: _LibelleBouton(Icons.person, 'Se connecter')),
                Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _ouvrirInscription(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: _encre,
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
              side: const BorderSide(color: _sarcelle, width: 1.4),
            ),
            child: const _LibelleBouton(Icons.add_rounded, 'Créer un compte'),
          ),
        ],
      ),
    );
  }
}

class _LibelleBouton extends StatelessWidget {
  const _LibelleBouton(this.icone, this.texte);

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icone, size: 24),
        const SizedBox(width: 10),
        Flexible(
          child: Text(texte,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------- pied

class _Pied extends StatelessWidget {
  const _Pied();

  @override
  Widget build(BuildContext context) {
    const trait = SizedBox(
        width: 34, child: Divider(color: _sarcelle, thickness: 1.2));
    return const Padding(
      // La marge du bas laisse la place aux gélules dessinées.
      padding: EdgeInsets.fromLTRB(16, 16, 16, 62),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          trait,
          SizedBox(width: 10),
          Icon(Icons.verified_user, size: 20, color: _sarcelle),
          SizedBox(width: 8),
          Flexible(
            child: Text('Données de santé protégées',
                style: TextStyle(fontSize: 12, color: _encre)),
          ),
          SizedBox(width: 10),
          trait,
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- décoration

/// Rubans pastel et gélules.
class _PeintreVagues extends CustomPainter {
  const _PeintreVagues({this.seulementBas = false});

  final bool seulementBas;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    void ruban(double y, double creux, double epaisseur, Color teinte) {
      final chemin = Path()
        ..moveTo(0, y)
        ..cubicTo(w * 0.3, y + creux, w * 0.65, y - creux * 0.4, w, y - creux)
        ..lineTo(w, y - creux + epaisseur)
        ..cubicTo(w * 0.65, y - creux * 0.4 + epaisseur * 1.6, w * 0.3,
            y + creux + epaisseur * 0.6, 0, y + epaisseur * 0.4)
        ..close();
      canvas.drawPath(chemin, Paint()..color = teinte);
    }

    const menthe = Color(0x4D7FCFC4);
    const mauve = Color(0x40B39DDB);
    final milieu = math.min(h * 0.50, 440.0);
    if (!seulementBas) {
      ruban(milieu, 60, 46, menthe);
      ruban(milieu + 55, 80, 30, mauve);
    }
    ruban(h - 70, 30, 40, menthe);
    ruban(h - 34, 55, 24, mauve);

    void gelule(Offset centre, double angle) {
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(angle);
      final forme = RRect.fromLTRBR(-27, -11, 27, 11, const Radius.circular(11));
      canvas.drawRRect(forme.shift(const Offset(2, 4)),
          Paint()..color = const Color(0x22000000));
      canvas.drawRRect(forme, Paint()..color = Colors.white);
      canvas.clipRRect(forme);
      canvas.drawRect(const Rect.fromLTRB(0, -11, 27, 11),
          Paint()..color = _sarcelle);
      canvas.restore();
    }

    gelule(Offset(w - 78, h - 20), -0.25);
    gelule(Offset(w - 36, h - 40), -0.55);
  }

  @override
  bool shouldRepaint(_PeintreVagues ancien) => false;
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