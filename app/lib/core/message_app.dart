import 'package:material_ui/material_ui.dart';

enum TypeMessage { erreur, succes, info }

/// Message flottant aux couleurs de l'application (remplace le SnackBar sombre).
class MessageApp {
  static void erreur(BuildContext c, String texte) => afficher(c, texte, TypeMessage.erreur);
  static void succes(BuildContext c, String texte) => afficher(c, texte, TypeMessage.succes);
  static void info(BuildContext c, String texte) => afficher(c, texte, TypeMessage.info);

  static void afficher(BuildContext context, String texte, TypeMessage type) {
    final (titre, icone, couleur, fond) = switch (type) {
      TypeMessage.erreur => ('Attention', Icons.error_outline_rounded, const Color(0xFFC20E3A), const Color(0xFFFDE8ED)),
      TypeMessage.succes => ('C’est fait', Icons.check_circle_outline_rounded, const Color(0xFF1B7F5B), const Color(0xFFE6F5EF)),
      TypeMessage.info => ('Information', Icons.notifications_active_outlined, const Color(0xFF7A0C25), const Color(0xFFFBE9EE)),
    };
    final largeur = MediaQuery.sizeOf(context).width;
    final messager = ScaffoldMessenger.of(context);
    messager
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        width: largeur > 500 ? 460 : largeur - 32,
        backgroundColor: Colors.transparent,
        elevation: 0,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(bottom: 4),
        duration: const Duration(seconds: 5),
        content: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: fond, width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x267A0C25), blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Row(children: [
            Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: fond, shape: BoxShape.circle), child: Icon(icone, color: couleur, size: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: TextStyle(color: couleur, fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 2),
                Text(texte, style: const TextStyle(color: Color(0xFF1B1035), fontSize: 13.5)),
              ]),
            ),
            IconButton(tooltip: 'Fermer', icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF8A849C)), onPressed: messager.hideCurrentSnackBar),
          ]),
        ),
      ));
  }
}
