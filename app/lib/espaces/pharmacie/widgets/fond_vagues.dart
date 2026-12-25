import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

/// Fond dégradé avec vagues vertes dans les coins, dessiné en code (aucune image).
class FondVagues extends StatelessWidget {
  const FondVagues({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [CouleursPharmacie.fondHaut, CouleursPharmacie.fondBas],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _VaguesPainter())),
          child,
        ],
      ),
    );
  }
}

class _VaguesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final haut = Path()
      ..moveTo(w, 0)
      ..lineTo(w * 0.5, 0)
      ..quadraticBezierTo(w * 0.78, h * 0.05, w, h * 0.17)
      ..close();
    canvas.drawPath(
        haut, Paint()..color = CouleursPharmacie.vert.withValues(alpha: 0.10));

    final basClair = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.84)
      ..quadraticBezierTo(w * 0.35, h * 0.78, w * 0.7, h * 0.89)
      ..quadraticBezierTo(w * 0.9, h * 0.94, w, h * 0.90)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
        basClair, Paint()..color = CouleursPharmacie.vert.withValues(alpha: 0.10));

    final basFonce = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.93)
      ..quadraticBezierTo(w * 0.4, h * 0.88, w * 0.75, h * 0.96)
      ..quadraticBezierTo(w * 0.9, h * 0.985, w, h * 0.97)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
        basFonce, Paint()..color = CouleursPharmacie.vert.withValues(alpha: 0.18));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}