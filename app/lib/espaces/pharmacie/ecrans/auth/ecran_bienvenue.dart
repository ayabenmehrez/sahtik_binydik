import 'package:material_ui/material_ui.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/logo_pharmacie.dart';
import '../../widgets/page_auth.dart';
import 'ecran_connexion.dart';
import 'entree_pharmacien.dart';

/// Écran 1 : accueil / splash (aperçu de l'espace Pharmacie).
class EcranBienvenue extends StatelessWidget {
  const EcranBienvenue({super.key});

  @override
  Widget build(BuildContext context) {
    return PageAuth(
      retour: Navigator.of(context).canPop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LogoPharmacie(),
          const SizedBox(height: 20),
          const Text('PharmaConnect',
              style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: CouleursPharmacie.vertFonce)),
          const SizedBox(height: 6),
          const Text('Santé • Confiance • Innovation',
              style: TextStyle(color: CouleursPharmacie.texteDoux)),
          const SizedBox(height: 36),
          Container(
            width: 200,
            height: 160,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: CouleursPharmacie.bordure),
            ),
            child: const Icon(Icons.storefront_rounded,
                size: 84, color: CouleursPharmacie.vert),
          ),
          const SizedBox(height: 40),
          BoutonPharmacie(
            texte: 'Se connecter',
            icone: Icons.arrow_forward_rounded,
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EcranConnexion())),
          ),
          const SizedBox(height: 12),
          BoutonPharmacie(
            texte: 'Créer un compte',
            contour: true,
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EntreePharmacien())),
          ),
        ],
      ),
    );
  }
}