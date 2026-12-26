import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';

/// Carte commune aux alertes de mot de passe : bandeau bleu, pastille, titre et contenu.
class CarteMotDePasse extends StatelessWidget {
  const CarteMotDePasse({super.key, required this.icone, required this.titre, required this.texte, required this.enfants});

  final IconData icone;
  final String titre, texte;
  final List<Widget> enfants;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.white,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 26),
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Teintes.cobaltFonce, Teintes.cobalt])),
                child: Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0x55FFFFFF), width: 6, strokeAlign: BorderSide.strokeAlignOutside)),
                    child: Icon(icone, color: Teintes.cobalt, size: 36),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Semantics(header: true, child: Text(titre, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Teintes.encre))),
                  const SizedBox(height: 8),
                  Text(texte, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.45, color: Teintes.encreDouce)),
                  const SizedBox(height: 20),
                  ...enfants,
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Bouton principal des alertes de mot de passe.
ButtonStyle styleBoutonAlerte() => FilledButton.styleFrom(
      backgroundColor: Teintes.cobalt,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(50),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );

/// Confirme à l'utilisateur que son nouveau mot de passe est actif.
Future<void> alerteMotDePasseModifie(BuildContext context) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => CarteMotDePasse(
        icone: Icons.verified_user_outlined,
        titre: 'Mot de passe modifié',
        texte: 'Votre compte est à jour. Utilisez ce nouveau mot de passe à votre prochaine connexion.',
        enfants: [FilledButton(style: styleBoutonAlerte(), autofocus: true, onPressed: () => Navigator.of(c).pop(), child: const Text('Continuer'))],
      ),
    );
