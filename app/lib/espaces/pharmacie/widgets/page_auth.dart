import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';
import 'fond_vagues.dart';

/// Cadre commun des écrans d'authentification : fond, marges, largeur max (Web).
class PageAuth extends StatelessWidget {
  const PageAuth({super.key, required this.child, this.retour = false});

  final Widget child;
  final bool retour;

  @override
  Widget build(BuildContext context) {
    return Theme(data: themePharmacie(), child: Scaffold(
      backgroundColor: Colors.transparent,
      body: FondVagues(
        child: SafeArea(
          child: Column(
            children: [
              if (retour)
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: CouleursPharmacie.texte),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}