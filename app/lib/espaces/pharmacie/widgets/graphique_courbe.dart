import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

class GraphiqueCourbe extends StatelessWidget {
  const GraphiqueCourbe({
    super.key,
    required this.valeurs,
    this.hauteur = 180,
  });

  final List<double> valeurs;
  final double hauteur;

  static const _jours = [
    'Lun',
    'Mar',
    'Mer',
    'Jeu',
    'Ven',
    'Sam',
    'Dim',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Column(
      children: [
        SizedBox(
          height: hauteur,
          width: double.infinity,
          child: CustomPaint(
            painter: _CourbePainter(valeurs),
          ),
        ),

        const SizedBox(height: 8),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < valeurs.length; i++)
              Text(
                _jours[i % 7],
                style: i == valeurs.length - 1
                    ? t.labelSmall?.copyWith(
                        color: CouleursPharmacie.texte,
                        fontWeight: FontWeight.w600,
                      )
                    : t.labelSmall,
              ),
          ],
        ),
      ],
    );
  }
}

class _CourbePainter extends CustomPainter {
  _CourbePainter(this.v);

  final List<double> v;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;

    final maxV = v.reduce(
      (a, b) => a > b ? a : b,
    ) * 1.15;

    if (maxV <= 0) return;

    final w = size.width;
    final h = size.height;

    // Grille horizontale
    final grille = Paint()
      ..color = CouleursPharmacie.bordure
      ..strokeWidth = 1;

    for (var i = 0; i <= 3; i++) {
      final y = h * i / 3;

      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        grille,
      );
    }

    // Points du graphique
    final pts = <Offset>[
      for (var i = 0; i < v.length; i++)
        Offset(
          w * i / (v.length - 1),
          h - (v[i] / maxV) * h,
        ),
    ];

    // Tracé de la courbe
    final ligne = Path()
      ..moveTo(
        pts.first.dx,
        pts.first.dy,
      );

    for (final p in pts.skip(1)) {
      ligne.lineTo(p.dx, p.dy);
    }

    // Dessiner la ligne
    canvas.drawPath(
      ligne,
      Paint()
        ..color = CouleursPharmacie.vert
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Dessiner le dernier point
    canvas.drawCircle(
      pts.last,
      4,
      Paint()..color = CouleursPharmacie.vert,
    );
  }

  @override
  bool shouldRepaint(covariant _CourbePainter old) {
    return old.v != v;
  }
}