import 'package:material_ui/material_ui.dart';

/// Poses de la mascotte. Images détourées, jamais recadrées : elles s'affichent toujours en entier.
enum PoseSa7tik {
  /// Fait signe de la main : en-tête de l'assistant et barre « Demander ».
  salut(426 / 640),

  /// De face : à côté du message d'accueil.
  face(349 / 640),

  /// Tête seule : à côté des messages.
  tete(704 / 640);

  const PoseSa7tik(this.proportion);

  /// Largeur / hauteur de l'image.
  final double proportion;
}

class MascotteSa7tik extends StatelessWidget {
  const MascotteSa7tik({super.key, required this.pose, required this.hauteur, this.ombre = false});
  final PoseSa7tik pose;
  final double hauteur;

  /// Ombre au sol, pour le relief.
  final bool ombre;

  @override
  Widget build(BuildContext context) {
    final largeur = hauteur * pose.proportion;
    final image = Image.asset(
      'assets/images/sa7tik_${pose.name}.png',
      width: largeur,
      height: hauteur,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => SizedBox(width: largeur, height: hauteur),
    );
    if (!ombre) return image;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(
        left: largeur * .12,
        right: largeur * .2,
        bottom: -hauteur * .035,
        height: hauteur * .09,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.elliptical(60, 10)),
            boxShadow: [BoxShadow(color: Color(0x590A2A66), blurRadius: 7)],
          ),
        ),
      ),
      image,
    ]);
  }
}

/// Place de la mascotte dans l'en-tête de l'assistant.
abstract final class PlaceMascotte {
  static const hauteur = 94.0;

  /// Dépassement au-dessus et à gauche du panneau.
  static const haut = 28.0, gauche = 13.0;

  /// Largeur laissée libre par l'en-tête, depuis le bord du panneau.
  static const reserve = 58.0;
}
