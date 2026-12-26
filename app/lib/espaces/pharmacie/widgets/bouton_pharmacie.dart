import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

class BoutonPharmacie extends StatelessWidget {
  const BoutonPharmacie({
    super.key,
    required this.texte,
    required this.onPressed,
    this.contour = false,
    this.icone,
    this.enCours = false,
  });

  final String texte;
  final VoidCallback? onPressed;
  final bool contour;
  final IconData? icone;
  final bool enCours;

  @override
  Widget build(BuildContext context) {
    final forme = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    final contenu = enCours
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: contour ? CouleursPharmacie.vert : Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(texte,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 16,
                        height: 1.2,
                        fontWeight: FontWeight.w600)),
              ),
              if (icone != null) ...[
                const SizedBox(width: 8),
                Icon(icone, size: 20),
              ],
            ],
          );
    final action = enCours ? null : onPressed;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: contour
          ? OutlinedButton(
              onPressed: action,
              style: OutlinedButton.styleFrom(
                foregroundColor: CouleursPharmacie.vert,
                side: const BorderSide(color: CouleursPharmacie.vert, width: 1.6),
                shape: forme,
                backgroundColor: Colors.white.withValues(alpha: 0.6),
              ),
              child: contenu,
            )
          : FilledButton(
              onPressed: action,
              style: FilledButton.styleFrom(
                backgroundColor: CouleursPharmacie.vert,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    CouleursPharmacie.vert.withValues(alpha: 0.35),
                disabledForegroundColor: Colors.white,
                shape: forme,
              ),
              child: contenu,
            ),
    );
  }
}