import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'role.dart';

/// Palette commune à toute l'application (visiteur + 4 espaces).
abstract final class Couleurs {
  static const primaire = Color(0xFF0E8F7E); // vert santé
  static const primaireFonce = Color(0xFF0A6B5F);
  static const primaireClair = Color(0xFFE6F4F1);
  static const encre = Color(0xFF0B2420); // texte principal
  static const encreDouce = Color(0xFF4B635D); // texte secondaire
  static const fond = Color(0xFFF4FAF7);
  static const surface = Colors.white;
  static const bordure = Color(0xFFDCEBE5);
  static const urgence = Color(0xFFDC2626);
  static const nuit = Color(0xFF052E29); // vert profond du héros
  static const nuitClaire = Color(0xFF0A3D36);
  static const menthe = Color(0xFF5EEAD4);
  static const mentheVive = Color(0xFF2DD4BF);
  static const mentheClaire = Color(0xFF8BF5E4);
  static const ambre = Color(0xFFFBBF24);

  // Une couleur par type de lieu / par espace.
  static const pharmacie = Color(0xFF12875A);
  static const medecin = Color(0xFF0B7FAB);
  static const infirmier = Color(0xFFD13B55);
  static const client = Color(0xFF2450B2);

  static Color pourRole(RoleUtilisateur role) => switch (role) {
        RoleUtilisateur.client => client,
        RoleUtilisateur.pharmacien => pharmacie,
        RoleUtilisateur.medecin => medecin,
        RoleUtilisateur.infirmier => infirmier,
      };

  /// Couleur en notation #RRGGBB (pour les styles de la carte).
  static String hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

abstract final class Rayons {
  static const petit = 10.0;
  static const moyen = 14.0;
  static const grand = 20.0;
  static const carte = 28.0;
}

/// Ombre douce utilisée pour les cartes mises en avant.
const ombreDouce = [
  BoxShadow(color: Color(0x140F1B2D), blurRadius: 32, offset: Offset(0, 12)),
  BoxShadow(color: Color(0x0A0F1B2D), blurRadius: 6, offset: Offset(0, 2)),
];

/// Langue des composants Flutter (calendriers, horloge, « Retour », « Annuler »…).
const langueApp = Locale('fr');

ThemeData construireTheme() {
  final schema = ColorScheme.fromSeed(
    seedColor: Couleurs.primaire,
    primary: Couleurs.primaire,
    surface: Couleurs.surface,
    error: Couleurs.urgence,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: schema);
  final texte = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
    bodyColor: Couleurs.encre,
    displayColor: Couleurs.encre,
  );

  final bordureChamp = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Rayons.moyen),
    borderSide: const BorderSide(color: Couleurs.bordure),
  );

  return base.copyWith(
    scaffoldBackgroundColor: Couleurs.fond,
    textTheme: texte.copyWith(
      displayMedium: GoogleFonts.bricolageGrotesque(textStyle: texte.displayMedium)
          .copyWith(fontWeight: FontWeight.w800, letterSpacing: -2, height: 1.02),
      displaySmall: GoogleFonts.bricolageGrotesque(textStyle: texte.displaySmall)
          .copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.05),
      headlineLarge: GoogleFonts.bricolageGrotesque(textStyle: texte.headlineLarge)
          .copyWith(fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.08),
      headlineMedium: GoogleFonts.bricolageGrotesque(textStyle: texte.headlineMedium)
          .copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1),
      headlineSmall: GoogleFonts.bricolageGrotesque(textStyle: texte.headlineSmall)
          .copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
      titleLarge: texte.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: texte.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: texte.bodyLarge?.copyWith(color: Couleurs.encreDouce, height: 1.6),
      bodyMedium: texte.bodyMedium?.copyWith(color: Couleurs.encreDouce, height: 1.5),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Couleurs.surface,
      foregroundColor: Couleurs.encre,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      shape: const Border(bottom: BorderSide(color: Couleurs.bordure)),
      titleTextStyle: texte.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: Couleurs.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rayons.grand),
        side: const BorderSide(color: Couleurs.bordure),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
        textStyle: texte.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        foregroundColor: Couleurs.encre,
        side: const BorderSide(color: Couleurs.bordure, width: 1.5),
        shape: const StadiumBorder(),
        textStyle: texte.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Couleurs.primaireFonce,
        textStyle: texte.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Couleurs.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: bordureChamp,
      enabledBorder: bordureChamp,
      focusedBorder: bordureChamp.copyWith(
          borderSide: const BorderSide(color: Couleurs.primaire, width: 1.8)),
      errorBorder: bordureChamp.copyWith(
          borderSide: const BorderSide(color: Couleurs.urgence)),
      labelStyle: const TextStyle(color: Couleurs.encreDouce),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Couleurs.surface,
      side: const BorderSide(color: Couleurs.bordure),
      shape: const StadiumBorder(),
      labelStyle: texte.labelLarge?.copyWith(color: Couleurs.encre),
    ),
    dividerTheme: const DividerThemeData(color: Couleurs.bordure, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Couleurs.encre,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rayons.moyen)),
    ),
  );
}
