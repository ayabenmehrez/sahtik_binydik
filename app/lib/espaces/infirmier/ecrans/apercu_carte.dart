import 'package:material_ui/material_ui.dart';
import '../theme/theme_infirmier.dart';

/// Illustration de carte (pas une vraie carte).
class ApercuCarte extends StatelessWidget {
  const ApercuCarte({super.key, required this.rayon, this.hauteur = 170});
  final double hauteur;
  final double rayon;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: hauteur, width: double.infinity, child: CustomPaint(painter: _Plan(rayon), child: const Center(child: Icon(Icons.location_on, color: rouge, size: 40))))));
}

class _Plan extends CustomPainter {
  _Plan(this.rayon);
  final double rayon;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEDF1EC));
    final rue = Paint()..color = Colors.white..strokeWidth = 5;
    for (var x = -s.height; x < s.width; x += 46) {
      c.drawLine(Offset(x, 0), Offset(x + s.height, s.height), rue);
      c.drawLine(Offset(x + s.height, 0), Offset(x + s.height * .6, s.height), rue);
    }
    c.drawCircle(s.center(Offset.zero), 25 + rayon * 2, Paint()..color = rouge.withValues(alpha: .18));
  }

  @override
  bool shouldRepaint(_Plan old) => old.rayon != rayon;
}
