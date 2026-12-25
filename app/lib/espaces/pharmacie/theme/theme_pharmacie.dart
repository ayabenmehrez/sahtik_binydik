import 'package:material_ui/material_ui.dart';

class CouleursPharmacie {
  static const vert = Color(0xFF00796B);
  static const vertFonce = Color(0xFF00574B);
  static const vertClair = Color(0xFFE0F2F1);

  static const fondHaut = Color(0xFFEAF6F9);
  static const fondBas = Color(0xFFE4F3EC);

  static const texte = Color(0xFF16323A);
  static const texteDoux = Color(0xFF5F7A80);

  static const bordure = Color(0xFFD3E5E3);
  static const erreur = Color(0xFFD64545);
}

OutlineInputBorder _bordure(
  Color couleur, [
  double largeur = 1,
]) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(
      color: couleur,
      width: largeur,
    ),
  );
}

ThemeData themePharmacie() {
  final schema = ColorScheme.fromSeed(
    seedColor: CouleursPharmacie.vert,
    brightness: Brightness.light,
  ).copyWith(
    primary: CouleursPharmacie.vert,
    error: CouleursPharmacie.erreur,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: schema,

    scaffoldBackgroundColor: CouleursPharmacie.fondHaut,

    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: CouleursPharmacie.texte,
      displayColor: CouleursPharmacie.texte,
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,

      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),

      hintStyle: const TextStyle(
        color: CouleursPharmacie.texteDoux,
      ),

      border: _bordure(CouleursPharmacie.bordure),

      enabledBorder: _bordure(
        CouleursPharmacie.bordure,
      ),

      focusedBorder: _bordure(
        CouleursPharmacie.vert,
        1.8,
      ),

      errorBorder: _bordure(
        CouleursPharmacie.erreur,
      ),

      focusedErrorBorder: _bordure(
        CouleursPharmacie.erreur,
        1.8,
      ),
    ),
  );
}