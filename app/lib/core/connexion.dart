import 'package:flutter/material.dart';

import '../espaces/client/authentification/page_connexion_client.dart';

/// Point d'entrée de la connexion : pour l'instant, seul l'espace client existe.
/// (À remplacer plus tard par l'écran de sélection des espaces.)
class EcranConnexion extends StatelessWidget {
  const EcranConnexion({super.key});

  @override
  Widget build(BuildContext context) => const PageConnexionClient();
}