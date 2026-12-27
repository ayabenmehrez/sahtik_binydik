import 'package:flutter_test/flutter_test.dart';
import 'package:healthconnect/espaces/pharmacie/ecrans/auth/ecran_connexion.dart';
import 'package:healthconnect/espaces/pharmacie/ecrans/auth/ecran_inscription.dart';
import 'package:material_ui/material_ui.dart';

/// Les écrans pharmacie doivent utiliser `material_ui`, comme `main.dart` : avec `flutter/material`, ils plantent.
void main() {
  for (final (nom, ecran) in const [('connexion', EcranConnexion()), ('inscription', EcranInscription())]) {
    testWidgets('pharmacie : $nom s’affiche', (t) async {
      await t.pumpWidget(MaterialApp(home: ecran));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  }
}
