import 'package:material_ui/material_ui.dart';

/// Couleurs et surfaces de l'espace client (mode clair, bleu cobalt).
abstract final class Teintes {
  static const cobalt = Color(0xFF1548B8);
  static const cobaltFonce = Color(0xFF0A2A66);
  static const glace = Color(0xFFE9F0FC);
  static const encre = Color(0xFF12213F);
  static const encreDouce = Color(0xFF536380);
  static const filet = Color(0xFFD7E1F1);
  static const fond = Color(0xFFEFF4FC);
  static const urgence = Color(0xFFC92A2A);
  static const urgenceFond = Color(0xFFFDF0EF);
  static const ambre = Color(0xFFB26A00);
  static const sarcelle = Color(0xFF0E7C8C);
}

/// `showDialog` aux couleurs de l'espace client : le contexte d'une page est au-dessus de son thème bleu,
/// la fenêtre prendrait donc le vert du thème général.
Future<T?> dialogueClient<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true}) => showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (c) => Theme(data: themeClient(Theme.of(c)), child: Builder(builder: builder)),
    );

/// Thème de l'espace client : le thème commun est vert, celui-ci passe les boutons et champs au cobalt.
ThemeData themeClient(ThemeData base, {double largeur = 600}) {
  OutlineInputBorder bord(Color c, [double l = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: l));
  final texteBouton = base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
  return base.copyWith(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Teintes.cobalt,
      primary: Teintes.cobalt,
      surface: Colors.white,
      onSurface: Teintes.encre,
      error: Teintes.urgence,
    ),
    scaffoldBackgroundColor: Teintes.fond,
    textTheme: base.textTheme.apply(bodyColor: Teintes.encre, displayColor: Teintes.encre),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Teintes.cobalt,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: texteBouton,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Teintes.cobalt,
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: Teintes.filet),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: texteBouton,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Teintes.cobalt, textStyle: texteBouton)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: bord(Teintes.filet),
      enabledBorder: bord(Teintes.filet),
      focusedBorder: bord(Teintes.cobalt, 1.6),
      errorBorder: bord(Teintes.urgence),
      focusedErrorBorder: bord(Teintes.urgence, 1.6),
      labelStyle: const TextStyle(color: Teintes.encreDouce),
      errorMaxLines: 3,
      helperMaxLines: 3,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Teintes.cobaltFonce,
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: Colors.white),
      actionTextColor: const Color(0xFFBBD2FF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: EdgeInsets.fromLTRB(largeur > 552 ? (largeur - 520) / 2 : 16, 0, largeur > 552 ? (largeur - 520) / 2 : 16, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: Teintes.cobalt, selectionColor: Color(0x331548B8), selectionHandleColor: Teintes.cobalt),
    dividerTheme: const DividerThemeData(color: Teintes.filet, space: 1),
  );
}

/// Surface « verre » : blanc translucide, bord lumineux et ombre longue teintée.
class Verre extends StatelessWidget {
  const Verre({super.key, required this.child, this.rayon = 24, this.marge = EdgeInsets.zero});

  final Widget child;
  final double rayon;
  final EdgeInsets marge;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(rayon),
          boxShadow: const [
            BoxShadow(color: Color(0x140A2A66), blurRadius: 40, spreadRadius: -8, offset: Offset(0, 18)),
            BoxShadow(color: Color(0x0D0A2A66), blurRadius: 3, offset: Offset(0, 1)),
          ],
        ),
        child: Material(
          color: Colors.white.withValues(alpha: .86),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(rayon),
            side: const BorderSide(color: Color(0xFFDCE5F4)),
          ),
          child: Padding(padding: marge, child: child),
        ),
      );
}

/// Fond de l'espace client : lumière froide et deux grandes courbes, très discrètes.
class FondClient extends StatelessWidget {
  const FondClient({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFE), Color(0xFFEAF1FC), Color(0xFFE3ECFA)],
          ),
        ),
        child: CustomPaint(painter: const _Courbes(), child: child),
      );
}

class _Courbes extends CustomPainter {
  const _Courbes();

  @override
  void paint(Canvas canvas, Size s) {
    void nappe(double y, double creux, Color c) {
      canvas.drawPath(
        Path()
          ..moveTo(0, s.height * y)
          ..cubicTo(s.width * .3, s.height * (y - creux), s.width * .62, s.height * (y + creux), s.width, s.height * (y - creux * .6))
          ..lineTo(s.width, s.height)
          ..lineTo(0, s.height)
          ..close(),
        Paint()..color = c,
      );
    }

    nappe(.42, .16, const Color(0x80FFFFFF));
    nappe(.70, .20, const Color(0x1A1548B8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Couleur d'une rubrique, les mêmes teintes que « Mon suivi ».
Color accentDe(IconData i) {
  if ([Icons.notifications_active_outlined, Icons.map_outlined, Icons.lock_outline, Icons.schedule_rounded].contains(i)) return const Color(0xFFB26A00);
  if ([Icons.history, Icons.auto_awesome_outlined, Icons.health_and_safety_outlined, Icons.place_outlined].contains(i)) return const Color(0xFF0E7C8C);
  if ([Icons.settings_outlined, Icons.document_scanner_outlined, Icons.person_outline, Icons.info_outline].contains(i)) return const Color(0xFF6B4FD8);
  return const Color(0xFF1548B8);
}
