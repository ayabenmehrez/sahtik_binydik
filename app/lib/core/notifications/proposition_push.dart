import 'package:material_ui/material_ui.dart';

import 'push_service.dart';

/// Explique à quoi servent les notifications avant la demande du système, qui ne peut être posée qu'une ou deux fois.
Future<void> proposerPush(BuildContext context, {ServicePush? service}) async {
  final push = service ?? ServicePush.instance;
  final oui = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.notifications_active_outlined),
      title: const Text('Être prévenu à temps ?'),
      content: const Text(
        'Recevez un message quand un rendez-vous, une réservation ou un soin change, même si l’application est fermée. '
        'Aucun nom de médicament ni détail médical ne s’affiche sur l’écran verrouillé.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Plus tard')),
        FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Activer')),
      ],
    ),
  );
  await push.propositionFaite();
  if (oui == true) await push.activer();
}
