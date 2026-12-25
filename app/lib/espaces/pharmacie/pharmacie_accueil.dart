import 'package:material_ui/material_ui.dart';
import 'ecrans/accueil/ecran_tableau_bord.dart';
import 'theme/theme_pharmacie.dart';

class PharmacieAccueil extends StatelessWidget {
  const PharmacieAccueil({super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(data: themePharmacie(), child: const EcranTableauBord());
  }
}