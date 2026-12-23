import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

/// Logo simple (icônes Material). À remplacer plus tard par un SVG si besoin.
class LogoPharmacie extends StatelessWidget {
  const LogoPharmacie({super.key, this.taille = 84});

  final double taille;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(taille * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF26A69A), CouleursPharmacie.vertFonce],
        ),
        boxShadow: [
          BoxShadow(
            color: CouleursPharmacie.vert.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.add_rounded, color: Colors.white, size: taille * 0.72),
          Positioned(
            right: taille * 0.12,
            top: taille * 0.12,
            child: Icon(Icons.eco_rounded,
                color: const Color(0xFFB9F6CA), size: taille * 0.26),
          ),
        ],
      ),
    );
  }
}