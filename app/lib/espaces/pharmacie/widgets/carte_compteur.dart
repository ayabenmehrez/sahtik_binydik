import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

class CarteCompteur extends StatelessWidget {
  const CarteCompteur({
    super.key,
    required this.valeur,
    required this.libelle,
    required this.icone,
    this.couleur = CouleursPharmacie.vert,
    this.onTap,
  });

  final int valeur;
  final String libelle;
  final IconData icone;
  final Color couleur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CouleursPharmacie.bordure),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, color: couleur, size: 28),
              const SizedBox(height: 8),
              Text('$valeur',
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(libelle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12, color: CouleursPharmacie.texteDoux)),
            ],
          ),
        ),
      ),
    );
  }
}