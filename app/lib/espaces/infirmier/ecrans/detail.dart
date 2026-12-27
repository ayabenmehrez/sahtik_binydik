import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/message_app.dart';
import '../donnees/depot_infirmier.dart';
import '../theme/theme_infirmier.dart';

void message(BuildContext c, String t) => MessageApp.info(c, t);

/// Affiche le résultat d'une action : null = réussi.
void annoncer(BuildContext c, String? erreur, String succes) {
  if (!c.mounted) return;
  erreur == null ? MessageApp.succes(c, succes) : MessageApp.erreur(c, erreur);
}

Future<bool> confirmer(BuildContext c, String question) async =>
    await showDialog<bool>(context: c, builder: (x) => AlertDialog(title: Text(question), actions: [
      TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Non')),
      FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Confirmer')),
    ])) ?? false;

Future<void> accepterDemande(BuildContext c, DepotInfirmier depot, Demande d) async {
  Duration? arrivee;
  if (d.desQuePossible) {
    arrivee = await showDialog<Duration>(context: c, builder: (x) => SimpleDialog(title: const Text('Vous arrivez dans…'), children: [
      for (final m in [15, 30, 45, 60, 120]) SimpleDialogOption(onPressed: () => Navigator.pop(x, Duration(minutes: m)), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('$m minutes'))),
    ]));
    if (arrivee == null) return;
  }
  final erreur = await depot.accepter(d, arrivee);
  if (c.mounted) annoncer(c, erreur, 'Demande confirmée. Le patient est prévenu.');
}

Future<void> refuserDemande(BuildContext c, DepotInfirmier depot, Demande d) async {
  if (!await confirmer(c, 'Refuser cette demande ?')) return;
  final erreur = await depot.refuser(d);
  if (c.mounted) annoncer(c, erreur, 'Demande refusée.');
}

Future<void> choisirDate(BuildContext c, DepotInfirmier depot, Demande d) async {
  final now = DateTime.now();
  final jour = await showDatePicker(context: c, firstDate: now, lastDate: now.add(const Duration(days: 30)), initialDate: d.debut.isBefore(now) ? now : d.debut);
  if (jour == null || !c.mounted) return;
  final h = await showTimePicker(context: c, initialTime: TimeOfDay.fromDateTime(d.debut));
  if (h == null || !c.mounted) return;
  final erreur = await depot.deplacer(d, DateTime(jour.year, jour.month, jour.day, h.hour, h.minute));
  if (c.mounted) annoncer(c, erreur, 'Le patient est informé de la nouvelle date.');
}

/// Appel, dossier essentiel : lus à la demande (le patient peut révoquer l'accès).
class _InfosPatient extends StatefulWidget {
  const _InfosPatient(this.depot, this.d);
  final DepotInfirmier depot;
  final Demande d;
  @override
  State<_InfosPatient> createState() => _EtatInfosPatient();
}

class _EtatInfosPatient extends State<_InfosPatient> {
  late final contact = widget.depot.contact(widget.d.patientId!);
  Future<List<Map<String, dynamic>>>? dossier;

  static const _types = {'allergie': 'Allergie', 'traitement_en_cours': 'Traitement en cours', 'maladie_chronique': 'Maladie chronique'};

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return Column(children: [
      carte(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        titre(d.patient),
        Text(d.adresse ?? 'Adresse non renseignée'),
        if (d.acces != null) Text('Accès : ${d.acces}'),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FutureBuilder<Map<String, dynamic>>(future: contact, builder: (_, s) {
            final tel = s.data?['telephone'] as String?;
            return OutlinedButton.icon(
                icon: const Icon(Icons.phone_outlined),
                label: Text(s.connectionState != ConnectionState.done ? 'Chargement…' : tel == null || tel.isEmpty ? 'Téléphone indisponible' : tel),
                onPressed: tel == null || tel.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: tel)));
          }),
          FutureBuilder<Map<String, dynamic>>(future: contact, builder: (_, s) {
            var numero = '${s.data?['whatsapp'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
            if (numero.length == 8) numero = '216$numero';
            return numero.isEmpty
                ? const SizedBox.shrink()
                : OutlinedButton.icon(icon: const Icon(Icons.chat_outlined), label: const Text('WhatsApp'), onPressed: () => launchUrl(Uri.https('wa.me', '/$numero'), mode: LaunchMode.externalApplication));
          }),
          if (d.latitude != null) OutlinedButton.icon(icon: const Icon(Icons.map_outlined), label: const Text('Itinéraire'),
              onPressed: () => launchUrl(Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${d.latitude},${d.longitude}'}))),
        ]),
      ])),
      carte(ExpansionTile(
          leading: const Icon(Icons.folder_shared_outlined, color: rouge),
          title: const Text('Dossier essentiel (lecture seule)'),
          onExpansionChanged: (ouvert) {
            if (ouvert && dossier == null) setState(() => dossier = widget.depot.antecedents(d.patientId!));
          },
          children: [
            if (dossier != null) FutureBuilder<List<Map<String, dynamic>>>(future: dossier, builder: (_, s) {
              if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator());
              if (s.hasError) return const ListTile(title: Text('Dossier inaccessible.'));
              if (s.data!.isEmpty) return const ListTile(title: Text('Aucune information renseignée par le patient.'));
              return Column(children: [for (final a in s.data!) ListTile(title: Text('${a['libelle']}'), subtitle: Text(_types[a['type']] ?? '${a['type']}'))]);
            }),
          ])),
    ]);
  }
}

class PageDetail extends StatelessWidget {
  const PageDetail(this.depot, this.demande, {super.key});
  final DepotInfirmier depot;
  final Demande demande;

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(demande.soin)),
      body: ListenableBuilder(listenable: depot, builder: (context, _) {
        final d = depot.trouver(demande);
        final retenu = d.statut == Statut.acceptee;
        return page([
          carte(Column(children: [
            CircleAvatar(radius: 44, backgroundColor: rose, child: Icon(iconeSoin(d.soin), size: 44, color: rouge)),
            const SizedBox(height: 10),
            Text(d.soin, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              pastille(d.dejaDate ? dateHeure(d.debut) : 'Dès que possible', Icons.schedule),
              pastille(d.km == null ? 'Distance inconnue' : d.distance, Icons.place_outlined),
              pastille(d.recurrence ?? 'Ponctuelle', Icons.repeat),
            ]),
          ])),
          carte(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            titre(libelles[d.statut.index]),
            if (retenu || d.statut == Statut.terminee) ...[
              LinearProgressIndicator(value: d.finReelle != null ? 1 : d.debutReel != null ? .66 : d.enRoute ? .33 : .05, minHeight: 8, borderRadius: BorderRadius.circular(8), backgroundColor: rose),
              const SizedBox(height: 6),
              const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Acceptée'), Text('En route'), Text('En soin'), Text('Terminée')]),
              const SizedBox(height: 12),
            ],
            Text('${d.dejaDate ? 'Prévue le ${dateHeure(d.debut)}' : 'Dès que possible'}\n${d.zone}'),
            if (d.debutReel != null) Text('Début : ${dateHeure(d.debutReel!)}'),
            if (d.finReelle != null) Text('Fin : ${dateHeure(d.finReelle!)}'),
          ])),
          if (d.statut == Statut.attente) ...[
            carte(const ListTile(leading: Icon(Icons.lock_outline, color: rouge), title: Text('Informations du patient protégées'), subtitle: Text('Nom, adresse et téléphone sont visibles après acceptation.'))),
            FilledButton(onPressed: () => accepterDemande(context, depot, d), child: const Text('Accepter la demande')),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => refuserDemande(context, depot, d), child: const Text('Refuser')),
            if (!d.broadcast) TextButton(onPressed: () => choisirDate(context, depot, d), child: const Text('Proposer une autre date')),
          ],
          if (retenu && d.visiteId != null) ...[
            _InfosPatient(depot, d),
            if (d.debutReel == null) ...[
              FilledButton.tonalIcon(icon: const Icon(Icons.directions_car), label: Text(d.enRoute ? 'En route ✓' : 'Je suis en route'), onPressed: d.enRoute ? null : () async {
                final erreur = await depot.enRoute(d);
                if (context.mounted) annoncer(context, erreur, 'Le patient est prévenu de votre arrivée.');
              }),
              const SizedBox(height: 8),
              FilledButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('Commencer l’intervention'), onPressed: () async {
                var erreur = await depot.commencer(d);
                // La base exige la vérification pour les soins sur ordonnance
                if (erreur != null && erreur.contains('ordonnance') && context.mounted) {
                  if (!await confirmer(context, 'Avez-vous vérifié l’ordonnance papier originale ?')) return;
                  erreur = await depot.commencer(d, ordonnanceVerifiee: true);
                }
                if (context.mounted) annoncer(context, erreur, 'Intervention commencée.');
              }),
              TextButton(onPressed: () => choisirDate(context, depot, d), child: Text('Reporter (${d.reports}/2)')),
              TextButton(onPressed: () async {
                if (!await confirmer(context, 'Annuler l’intervention ? Le patient sera prévenu.')) return;
                final erreur = await depot.seDesister(d);
                if (context.mounted) annoncer(context, erreur, 'Intervention annulée. Le patient est prévenu.');
              }, child: const Text('Annuler l’intervention')),
            ] else if (d.finReelle == null)
              FilledButton.icon(icon: const Icon(Icons.check_circle), label: const Text('Terminer l’intervention'), onPressed: () async {
                if (!await confirmer(context, 'Confirmez-vous que cette intervention est terminée ?')) return;
                final erreur = await depot.terminer(d);
                if (context.mounted) annoncer(context, erreur, 'Intervention terminée.');
              }),
          ],
        ]);
      }));
}
