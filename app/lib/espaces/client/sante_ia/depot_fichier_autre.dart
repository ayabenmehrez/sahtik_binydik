import 'dart:typed_data';

/// Le glisser-déposer n'existe que dans un navigateur.
const depotPossible = false;

void Function() ecouterDepot({required void Function(bool survol) onSurvol, required void Function(Uint8List octets) onFichier}) => () {};
