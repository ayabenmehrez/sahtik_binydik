import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/cadre_pharmacie.dart';
import '../../widgets/message_pharmacie.dart';

/// À remplacer par le vrai lien (Firebase App Distribution, Google Play...).
const lienTelechargementApp = 'https://exemple.com/telecharger-pharmaconnect';

/// Affiché sur le web quand un professionnel veut créer un compte.
class EcranTelechargerApp extends StatelessWidget {
  const EcranTelechargerApp({super.key, this.profession = 'professionnel'});

  final String profession;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: themePharmacie(),
      child: CadrePharmacie(
        formulaire: true,
        retour: true,
        carte: CarteAccueil(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    shape: BoxShape.circle,
                    border: Border.all(color: CouleursPharmacie.bordure),
                  ),
                  child: const Icon(Icons.smartphone_rounded,
                      size: 48, color: CouleursPharmacie.vert),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Inscription sur l\'application mobile',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text(
                'Pour des raisons de sécurité, la création d\'un compte '
                '$profession se fait uniquement depuis l\'application mobile : '
                'vos documents y sont vérifiés directement sur votre téléphone.\n\n'
                'Téléchargez l\'application, puis créez votre compte. '
                'Une fois inscrit, vous pourrez aussi vous connecter depuis ce site.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: CouleursPharmacie.texteDoux, height: 1.4),
              ),
              const SizedBox(height: 28),
              BoutonPharmacie(
                texte: 'Copier le lien de téléchargement',
                icone: Icons.download_rounded,
                onPressed: () async {
                  await Clipboard.setData(
                      const ClipboardData(text: lienTelechargementApp));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(messagePharmacie('Lien copié. Ouvrez-le sur votre téléphone.'));
                  }
                },
              ),
              const SizedBox(height: 12),
              BoutonPharmacie(
                texte: 'J\'ai déjà un compte : me connecter',
                contour: true,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}