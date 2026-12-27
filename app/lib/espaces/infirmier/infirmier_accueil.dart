import 'package:flutter/material.dart';
import '../../core/ecran_espace.dart';
class InfirmierAccueil extends StatelessWidget {
const InfirmierAccueil({super.key});
@override
Widget build(BuildContext context) {
return const EcranEspace(
titre: 'Espace infirmier',
corps: Center(child: Text('Espace infirmier : a construire')),
);
}
}
