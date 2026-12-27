import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase.dart';

/// Change à chaque notification reçue par l'espace client : les listes ouvertes se relisent.
final signalNotification = ValueNotifier<int>(0);

/// Prévient à chaque nouvelle notification de l'utilisateur connecté (temps réel).
/// Null si personne n'est connecté. Fermer avec `supabase.removeChannel`.
RealtimeChannel? ecouterNotifications(void Function(Map<String, dynamic> notification) surNouvelle) {
  final uid = supabase.auth.currentUser?.id;
  if (uid == null) return null;
  return supabase
      .channel('notifications:$uid:${DateTime.now().microsecondsSinceEpoch}')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notification',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'destinataire_id', value: uid),
        callback: (p) => surNouvelle(p.newRecord),
      )
      .subscribe();
}
