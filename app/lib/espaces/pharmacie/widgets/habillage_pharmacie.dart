import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

/// Éléments visuels de la page de bienvenue, partagés avec les écrans de compte.
const fondPharmacie = Color(0xFFEEF5F8);
const encrePharmacie = Color(0xFF053F3C);
const sarcellePharmacie = Color(0xFF0F766E);
const violetPharmacie = Color(0xFF9B7FD4);
const imageTelephone = 'assets/images/bienvenue_fond.jpg';
const imageLarge = 'assets/images/bienvenue_large.jpg';

/// Apparition douce (glissement + fondu).
class Apparition extends StatelessWidget {
  const Apparition({super.key, required this.child});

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

/// Logo, nom en français et en arabe, devise.
class MarquePharmacie extends StatelessWidget {
  const MarquePharmacie(this.e, {super.key});

  final double e;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 74 * e,
          height: 64 * e,
          child: const CustomPaint(painter: PeintreLogoPharmacie()),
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
                    color: sarcellePharmacie)),
            Text('صحتك بين يديك',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                    fontSize: 18 * e,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: encrePharmacie)),
            Text('Votre santé, notre priorité',
                style: TextStyle(
                    fontSize: 11.5 * e, color: CouleursPharmacie.texteDoux)),
          ],
        ),
      ],
    );
  }
}

/// « Bienvenue dans votre Espace Pharmacie » et la phrase d'accroche.
class TitrePharmacie extends StatelessWidget {
  const TitrePharmacie(this.e, {super.key});

  final double e;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bienvenue dans votre',
            style: TextStyle(fontSize: 15 * e, color: encrePharmacie)),
        SizedBox(height: 4 * e),
        Text('Espace\nPharmacie',
            style: TextStyle(
                fontSize: 39 * e,
                height: 1.08,
                letterSpacing: -0.8,
                fontWeight: FontWeight.w800,
                color: encrePharmacie)),
        SizedBox(height: 12 * e),
        Container(
          width: 54 * e,
          height: 4,
          decoration: BoxDecoration(
              color: sarcellePharmacie, borderRadius: BorderRadius.circular(2)),
        ),
        SizedBox(height: 14 * e),
        Text.rich(
          TextSpan(
            style:
                TextStyle(fontSize: 16 * e, height: 1.5, color: encrePharmacie),
            children: const [
              TextSpan(text: 'Votre '),
              TextSpan(
                  text: 'stock',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: sarcellePharmacie)),
              TextSpan(text: ', vos '),
              TextSpan(
                  text: 'ventes',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: sarcellePharmacie)),
              TextSpan(text: '\net vos '),
              TextSpan(
                  text: 'réservations',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: sarcellePharmacie)),
              TextSpan(
                  text: ',\ntout au même endroit.',
                  style: TextStyle(fontStyle: FontStyle.italic)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Trois étiquettes d'information, une par ligne.
class EtiquettesPharmacie extends StatelessWidget {
  const EtiquettesPharmacie({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        _Ligne(Icons.inventory_2_outlined, 'Stock et lots', 'Suivi lot par lot',
            sarcellePharmacie, Color(0xFFD5EFEC)),
        SizedBox(height: 8),
        _Ligne(Icons.bolt_rounded, 'Vente rapide', 'En un seul scan',
            violetPharmacie, Color(0xFFE6DCF9)),
        SizedBox(height: 8),
        _Ligne(Icons.event_available_outlined, 'Réservations',
            'Réponses à temps', sarcellePharmacie, Color(0xFFD5EFEC)),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.icone, this.libelle, this.detail, this.couleur, this.teinte);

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
              color: encrePharmacie.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Row(children: [
        CircleAvatar(
            radius: 19,
            backgroundColor: teinte,
            child: Icon(icone, color: couleur, size: 21)),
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
                      color: encrePharmacie)),
              Text(detail,
                  style: const TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: CouleursPharmacie.texteDoux)),
            ],
          ),
        ),
      ]),
    );
  }
}

/// « Données de santé protégées » entre deux traits.
class PiedPharmacie extends StatelessWidget {
  const PiedPharmacie({super.key});

  @override
  Widget build(BuildContext context) {
    const trait = SizedBox(
        width: 34, child: Divider(color: sarcellePharmacie, thickness: 1.2));
    return const Padding(
      // La marge du bas laisse la place aux gélules dessinées.
      padding: EdgeInsets.fromLTRB(16, 16, 16, 62),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          trait,
          SizedBox(width: 10),
          Icon(Icons.verified_user, size: 20, color: sarcellePharmacie),
          SizedBox(width: 8),
          Flexible(
            child: Text('Données de santé protégées',
                style: TextStyle(fontSize: 12, color: encrePharmacie)),
          ),
          SizedBox(width: 10),
          trait,
        ],
      ),
    );
  }
}

/// Rubans pastel et gélules.
class PeintreVaguesPharmacie extends CustomPainter {
  const PeintreVaguesPharmacie({this.seulementBas = false});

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
          Paint()..color = sarcellePharmacie);
      canvas.restore();
    }

    gelule(Offset(w - 78, h - 20), -0.25);
    gelule(Offset(w - 36, h - 40), -0.55);
  }

  @override
  bool shouldRepaint(PeintreVaguesPharmacie ancien) => false;
}

/// Fils très fins qui séparent la photo et le formulaire (grand écran).
class PeintreSeparationPharmacie extends CustomPainter {
  const PeintreSeparationPharmacie();

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;

    Path fil(double haut, double c1, double c2, double bas) => Path()
      ..moveTo(haut, -10)
      ..cubicTo(c1, h * 0.32, c2, h * 0.68, bas, h + 10);

    final principal = fil(72, 4, 88, 30);
    final second = fil(46, 40, 44, 58);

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
    tracer(principal, 1.2, sarcellePharmacie, 0.50);
    tracer(second, 0.8, violetPharmacie, 0.45);
    tracer(second.shift(const Offset(5, 0)), 0.8, Colors.white, 0.90);
  }

  @override
  bool shouldRepaint(PeintreSeparationPharmacie ancien) => false;
}

/// Logo de l'application : le cœur, la personne et la croix.
class PeintreLogoPharmacie extends CustomPainter {
  const PeintreLogoPharmacie();

  @override
  void paint(Canvas canvas, Size size) {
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
    canvas.drawCircle(const Offset(72, 50.5), 12, blanc);

    const rayon = Radius.circular(2);
    canvas.drawRRect(RRect.fromLTRBR(116, 66, 128, 100, rayon), blanc);
    canvas.drawRRect(RRect.fromLTRBR(104, 78, 139, 89, rayon), blanc);
  }

  @override
  bool shouldRepaint(PeintreLogoPharmacie ancien) => false;
}