import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'ecran_inscription.dart';
import 'ecran_telecharger_app.dart';

/// Point d'entrée à ouvrir quand l'utilisateur tape la carte « Pharmacien »
/// pour CRÉER un compte.
///  - web    : page « Téléchargez l'application mobile »
///  - mobile : formulaire d'inscription
class EntreePharmacien extends StatelessWidget {
  const EntreePharmacien({super.key});

  @override
  Widget build(BuildContext context) {
    return kIsWeb
        ? const EcranTelechargerApp(profession: 'pharmacien')
        : const EcranInscription();
  }
}