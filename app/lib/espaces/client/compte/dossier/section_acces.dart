import 'package:material_ui/material_ui.dart';

import '../../accueil/donnees_accueil.dart' show dateCourte;
import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_modeles.dart' show sansAccents;
import 'dossier_modeles.dart';

/// Soignants autorisés à lire le dossier. Le patient ouvre et retire chaque accès.
class SectionAcces extends StatelessWidget {
  const SectionAcces({super.key, required this.acces, required this.soignants, required this.onAccorder, required this.onRevoquer, required this.onRecharger, this.lectures});

  final List<AccesDossier> acces;

  /// Dernières lectures par un soignant. null = journal illisible.
  final List<LectureDossier>? lectures;

  /// null tant que l'annuaire n'est pas lu.
  final List<Soignant>? soignants;
  final Future<bool> Function(Soignant, int jours) onAccorder;
  final Future<bool> Function(AccesDossier) onRevoquer;
  final VoidCallback onRecharger;

  Soignant? _qui(AccesDossier a) => soignants?.where((s) => s.id == a.professionnelId).firstOrNull;

  Future<void> _retirer(BuildContext context, AccesDossier a) async {
    final nom = _qui(a)?.nom ?? 'Ce soignant';
    final oui = await dialogueClient<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Retirer l’accès ?'),
        content: Text('$nom ne pourra plus lire votre dossier. Vous pourrez redonner l’accès plus tard.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Retirer l’accès')),
        ],
      ),
    );
    if (oui == true) await onRevoquer(a);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (acces.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text('Personne n’a accès à votre dossier. Autorisez un médecin ou un infirmier avant une consultation ou un soin.',
                style: TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encreDouce)),
          ),
        for (final a in acces)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              const Icon(Icons.verified_user_outlined, color: Teintes.sarcelle),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_qui(a)?.nom ?? (a.niveau == 'dossier_complet' ? 'Médecin' : 'Infirmier'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: Teintes.encre)),
                  Text('${a.portee}${a.expireLe == null ? '' : ', jusqu’au ${dateSaisie(a.expireLe!.toUtc().add(const Duration(hours: 1)))}'}',
                      style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
                ]),
              ),
              TextButton(onPressed: () => _retirer(context, a), child: const Text('Retirer')),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: soignants == null
              ? OutlinedButton.icon(onPressed: onRecharger, icon: const Icon(Icons.refresh, size: 18), label: const Text('Charger les soignants'))
              : OutlinedButton.icon(
                  onPressed: () => dialogueClient<void>(context: context, builder: (_) => _Choix(soignants: soignants!, onAccorder: onAccorder)),
                  icon: const Icon(Icons.person_add_alt_outlined, size: 19),
                  label: const Text('Autoriser un soignant'),
                ),
        ),
        if (lectures != null) ...[
          const Divider(height: 33),
          const Text('Dernières lectures', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Teintes.encre)),
          const SizedBox(height: 6),
          if (lectures!.isEmpty) const Text('Aucun soignant n’a encore lu votre dossier.', style: TextStyle(fontSize: 13.5, color: Teintes.encreDouce)),
          for (final l in lectures!)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Icon(l.document ? Icons.description_outlined : Icons.visibility_outlined, size: 18, color: Teintes.encreDouce),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${soignants?.where((s) => s.id == l.acteurId).firstOrNull?.nom ?? 'Un soignant'} a lu ${l.document ? 'un document' : 'le dossier'}, ${dateCourte(l.le)}',
                    style: const TextStyle(fontSize: 13.5, height: 1.35, color: Teintes.encre),
                  ),
                ),
              ]),
            ),
        ],
      ]);
}

class _Choix extends StatefulWidget {
  const _Choix({required this.soignants, required this.onAccorder});
  final List<Soignant> soignants;
  final Future<bool> Function(Soignant, int) onAccorder;

  @override
  State<_Choix> createState() => _ChoixState();
}

class _ChoixState extends State<_Choix> {
  String _recherche = '';
  Soignant? _choisi;
  int _jours = 30;
  bool _envoi = false;

  Future<void> _valider() async {
    setState(() => _envoi = true);
    final ok = await widget.onAccorder(_choisi!, _jours);
    if (!mounted) return;
    ok ? Navigator.of(context).pop() : setState(() => _envoi = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = sansAccents(_recherche.trim());
    final l = [for (final s in widget.soignants) if (sansAccents('${s.nom} ${s.precision ?? ''}').contains(q)) s];
    final choisi = _choisi;
    return AlertDialog(
      title: const Text('Autoriser un soignant'),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            decoration: const InputDecoration(hintText: 'Nom ou spécialité', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _recherche = v),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SizedBox(
              height: 230,
              child: l.isEmpty
                  ? const Center(child: Text('Aucun soignant trouvé.', style: TextStyle(color: Teintes.encreDouce)))
                  : ListView.builder(
                      itemCount: l.length,
                      itemBuilder: (_, i) => ListTile(
                        selected: l[i].id == choisi?.id,
                        selectedTileColor: Teintes.glace,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        title: Text(l[i].nom),
                        subtitle: Text(l[i].medecin ? l[i].precision ?? 'Médecin' : 'Infirmier'),
                        trailing: l[i].id == choisi?.id ? const Icon(Icons.check, color: Teintes.cobalt) : null,
                        onTap: () => setState(() => _choisi = l[i]),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _jours,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Durée de l’accès'),
            items: const [
              DropdownMenuItem(value: 30, child: Text('30 jours')),
              DropdownMenuItem(value: 90, child: Text('3 mois')),
              DropdownMenuItem(value: 180, child: Text('6 mois')),
              DropdownMenuItem(value: 365, child: Text('1 an')),
            ],
            onChanged: (v) => setState(() => _jours = v ?? 30),
          ),
          if (choisi != null) ...[
            const SizedBox(height: 12),
            Text(
              choisi.medecin
                  ? '${choisi.nom} pourra lire tout votre dossier et vos documents.'
                  : '${choisi.nom} pourra lire vos allergies, traitements et maladies chroniques, rien d’autre.',
              style: const TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encreDouce),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _envoi ? null : () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: choisi == null || _envoi ? null : _valider, child: Text(_envoi ? 'Envoi…' : 'Autoriser')),
      ],
    );
  }
}
