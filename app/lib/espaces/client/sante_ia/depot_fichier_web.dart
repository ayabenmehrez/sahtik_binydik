import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const depotPossible = true;

/// Écoute un fichier déposé n'importe où dans la page. Sans cela, le navigateur ouvrirait
/// le fichier à la place de l'application. Renvoie la fonction qui arrête l'écoute.
void Function() ecouterDepot({required void Function(bool survol) onSurvol, required void Function(Uint8List octets) onFichier}) {
  final survol = ((web.Event e) {
    e.preventDefault();
    onSurvol(true);
  }).toJS;
  final sortie = ((web.Event e) => onSurvol(false)).toJS;
  final depot = ((web.DragEvent e) {
    e.preventDefault();
    onSurvol(false);
    final fichiers = e.dataTransfer?.files;
    final f = fichiers == null || fichiers.length == 0 ? null : fichiers.item(0);
    if (f == null) return;
    f.arrayBuffer().toDart.then((b) => onFichier(b.toDart.asUint8List()));
  }).toJS;
  final d = web.document;
  d.addEventListener('dragover', survol);
  d.addEventListener('dragleave', sortie);
  d.addEventListener('drop', depot);
  return () {
    d.removeEventListener('dragover', survol);
    d.removeEventListener('dragleave', sortie);
    d.removeEventListener('drop', depot);
  };
}
