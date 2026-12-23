import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../compte/pages_profil.dart' show PageActivites, PageAlertes;
import 'donnees_accueil.dart' show dateCourte;
import 'style_accueil.dart';

/// Textes des notifications reçues par le client (cahier §11).
const libellesNotification = {
  'reservation_confirmee': 'Votre réservation est confirmée. Pensez à apporter votre ordonnance si besoin.',
  'reservation_refusee': 'Votre réservation a été refusée.',
  'reservation_modifiee': 'Un produit de votre réservation n’est plus disponible.',
  'reservation_expiree': 'Votre réservation a expiré sans réponse de la pharmacie.',
  'reservation_retrait_non_effectue': 'Votre réservation est annulée : le retrait n’a pas été fait à temps.',
  'reservation_rappel_retrait': 'Il reste peu de temps pour retirer votre réservation.',
  'reservation_annulee_pharmacie': 'La pharmacie a annulé votre réservation.',
  'retour_stock': 'Un médicament que vous suivez est de nouveau disponible.',
  'rdv_confirme': 'Votre rendez-vous est confirmé.',
  'rdv_refuse': 'Votre demande de rendez-vous a été refusée. Choisissez un autre créneau.',
  'rdv_contre_proposition': 'Le médecin vous propose un autre créneau.',
  'rdv_annule_medecin': 'Le médecin a annulé votre rendez-vous.',
  'rdv_expire': 'Votre demande de rendez-vous a expiré.',
  'rdv_rappel': 'Rappel : vous avez un rendez-vous bientôt.',
  'soin_acceptee': 'Un infirmier a accepté votre demande de soin.',
  'soin_refusee': 'Votre demande de soin a été refusée.',
  'soin_contre_proposition': 'Un infirmier vous propose un autre horaire.',
  'soin_desistement': 'L’infirmier n’est plus disponible pour votre demande.',
  'soin_visite_en_route': 'L’infirmier est en route.',
  'soin_visite_reportee': 'La visite de l’infirmier est reportée.',
  'soin_expiree': 'Votre demande de soin a expiré sans réponse.',
};

String texteNotification(String type) => libellesNotification[type] ?? 'Nouvelle activité sur votre compte.';

/// Page qui montre l'activité dont parle la notification.
Widget? pageNotification(String type) => switch (type.split('_').first) {
      'rdv' => const PageActivites(),
      'reservation' => const PageActivites(onglet: 1),
      'soin' => const PageActivites(onglet: 2),
      'retour' => const PageAlertes(),
      _ => null,
    };

/// Affiche les 50 dernières notifications, puis les marque comme lues.
Future<void> ouvrirNotifications(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => Theme(data: themeClient(Theme.of(c)), child: const FractionallySizedBox(heightFactor: .7, child: _Feuille())),
    );

class _Feuille extends StatefulWidget {
  const _Feuille();

  @override
  State<_Feuille> createState() => _FeuilleState();
}

class _FeuilleState extends State<_Feuille> {
  late Future<List<Map<String, dynamic>>> _liste = _charger();

  Future<List<Map<String, dynamic>>> _charger() async {
    final db = Supabase.instance.client;
    final l = await db.from('notification').select('id, type, lue, cree_le').order('cree_le', ascending: false).limit(50);
    final nonLues = [for (final n in l) if (n['lue'] != true) n['id']];
    if (nonLues.isNotEmpty) {
      db.rpc<dynamic>('marquer_notifications_lues', params: {'p_ids': nonLues}).then((_) {}, onError: (Object e) => debugPrint('Notifications : $e'));
    }
    return l;
  }

  bool _suppression = false;

  /// [id] null : toutes.
  Future<void> _supprimer([Object? id]) async {
    if (_suppression) return;
    if (id == null) {
      final oui = await dialogueClient<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Effacer toutes les notifications ?'),
          content: const Text('Vos rendez-vous, réservations et soins ne changent pas.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Garder')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Effacer')),
          ],
        ),
      );
      if (oui != true || !mounted) return;
    }
    setState(() {
      _suppression = true;
      _echec = false;
    });
    try {
      await Supabase.instance.client.rpc<dynamic>('supprimer_notifications', params: {'p_ids': id == null ? null : [id]});
      final l = await _charger();
      if (mounted) setState(() => _liste = Future.value(l));
    } catch (e) {
      debugPrint('Notifications : $e');
      if (mounted) setState(() => _echec = true);
    }
    if (mounted) setState(() => _suppression = false);
  }

  bool _echec = false;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 12),
          child: Row(children: [
            Expanded(child: Text('Notifications', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Teintes.encre))),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _liste,
              builder: (_, s) => (s.data ?? const []).isEmpty ? const SizedBox.shrink() : TextButton(onPressed: _suppression ? null : _supprimer, child: const Text('Tout effacer')),
            ),
          ]),
        ),
        if (_echec) const Padding(padding: EdgeInsets.fromLTRB(24, 0, 24, 10), child: Text('Suppression impossible. Réessayez.', style: TextStyle(color: Teintes.urgence))),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _liste,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (s.hasError) {
                return Center(
                  child: TextButton.icon(onPressed: () => setState(() => _liste = _charger()), icon: const Icon(Icons.refresh), label: const Text('Chargement impossible. Réessayer')),
                );
              }
              final l = s.data!;
              if (l.isEmpty) return const Center(child: Text('Aucune notification pour le moment.', style: TextStyle(color: Teintes.encreDouce)));
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                itemCount: l.length,
                separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
                itemBuilder: (_, i) {
                  final n = l[i];
                  final nouvelle = n['lue'] != true;
                  final page = pageNotification('${n['type']}');
                  return ListTile(
                    onTap: page == null
                        ? null
                        : () {
                            final nav = Navigator.of(context);
                            nav.pop();
                            nav.push(MaterialPageRoute<void>(builder: (_) => page));
                          },
                    contentPadding: const EdgeInsets.only(left: 16, right: 4),
                    trailing: IconButton(tooltip: 'Supprimer', onPressed: _suppression ? null : () => _supprimer(n['id']), icon: const Icon(Icons.close, size: 19, color: Teintes.encreDouce)),
                    leading: Icon(nouvelle ? Icons.circle : Icons.circle_outlined, size: 10, color: nouvelle ? Teintes.cobalt : Teintes.filet, semanticLabel: nouvelle ? 'Nouvelle' : null),
                    title: Text(texteNotification('${n['type']}'), style: TextStyle(fontSize: 14.5, fontWeight: nouvelle ? FontWeight.w700 : FontWeight.w500, color: Teintes.encre)),
                    subtitle: Text(dateCourte(DateTime.parse('${n['cree_le']}')), style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
                  );
                },
              );
            },
          ),
        ),
      ]);
}
