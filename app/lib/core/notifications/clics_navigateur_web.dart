import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Clic sur une notification alors qu'un onglet de l'application existe :
/// `web/firebase-messaging-sw.js` lui envoie le type et l'identifiant.
Stream<Map<String, dynamic>> clics() {
  final sortie = StreamController<Map<String, dynamic>>();
  web.window.navigator.serviceWorker
    ..addEventListener(
      'message',
      (web.MessageEvent e) {
        final d = e.data.dartify();
        if (d is Map && d['source'] == 'push-sa7tik') sortie.add({'type': d['type'], 'notification_id': d['notification_id']});
      }.toJS,
    )
    ..startMessages();
  return sortie.stream;
}

/// Clic qui a ouvert un nouvel onglet : les valeurs sont dans l'adresse, puis en sont retirées.
Map<String, dynamic> clicInitial() {
  final p = Uri.base.queryParameters;
  if (p['push'] == null) return const {};
  web.window.history.replaceState(null, '', Uri.base.path);
  return {'type': p['push'], 'notification_id': p['n']};
}
