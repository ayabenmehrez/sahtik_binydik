import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import 'scan_ordonnance_service.dart';

/// Médicaments lus sur l'ordonnance : le patient confirme, corrige ou complète la liste (cahier §9.7).
class ListeMedicamentsLus extends StatefulWidget {
  const ListeMedicamentsLus({super.key, required this.resultat, required this.lignes, required this.onChange});

  final ResultatScan resultat;

  /// Liste modifiable, partagée avec la page.
  final List<LigneOrdonnance> lignes;
  final VoidCallback onChange;

  @override
  State<ListeMedicamentsLus> createState() => _ListeMedicamentsLusState();
}

class _ListeMedicamentsLusState extends State<ListeMedicamentsLus> {
  final _ajout = TextEditingController();

  @override
  void dispose() {
    _ajout.dispose();
    super.dispose();
  }

  void _ajouter() {
    final t = _ajout.text.trim();
    if (t.isEmpty) return;
    widget.lignes.add(LigneOrdonnance(lu: t));
    _ajout.clear();
    widget.onChange();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.resultat, lignes = widget.lignes;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        header: true,
        child: Text('Vérifie la liste', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3, color: Teintes.encre)),
      ),
      const SizedBox(height: 4),
      Text(r.avertissement ?? 'La lecture automatique peut se tromper. Compare avec ton ordonnance.',
          style: const TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encreDouce)),
      const SizedBox(height: 14),
      if (lignes.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('Aucun médicament dans la liste. Écris son nom ci-dessous.', style: TextStyle(color: Teintes.encreDouce)),
        ),
      for (final l in lignes)
        _Ligne(
          key: ObjectKey(l),
          ligne: l,
          onChoix: (c) {
            l.choix = l.choix == c ? null : c;
            widget.onChange();
          },
          onRetirer: () {
            lignes.remove(l);
            widget.onChange();
          },
        ),
      const SizedBox(height: 6),
      TextField(
        controller: _ajout,
        onSubmitted: (_) => _ajouter(),
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: 'Ajouter un médicament oublié',
          suffixIcon: IconButton(tooltip: 'Ajouter', onPressed: _ajouter, icon: const Icon(Icons.add, color: Teintes.cobalt)),
        ),
      ),
      if (r.restant != null) ...[
        const SizedBox(height: 10),
        Text('Demandes restantes à Sa7tik aujourd’hui : ${r.restant}', style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
      ],
    ]);
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({super.key, required this.ligne, required this.onChoix, required this.onRetirer});

  final LigneOrdonnance ligne;
  final ValueChanged<Correspondance> onChoix;
  final VoidCallback onRetirer;

  String? get _alerte {
    final l = ligne;
    if (l.correspondances.isEmpty) return 'Absent du catalogue : il ne sera pas recherché. Demande à ton pharmacien.';
    if (l.substance != null) return 'Marque absente du catalogue. Ces produits ont la même substance (${l.substance}) ; à confirmer avec le pharmacien.';
    if (l.dosageAVerifier && l.choix == null) return 'Dosage absent du catalogue. Choisis un produit seulement s’il correspond à ton ordonnance.';
    if (l.choix == null) return 'Choisis le produit qui correspond à ton ordonnance.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = ligne, alerte = _alerte;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Teintes.filet)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(l.choix == null ? Icons.help_outline : Icons.check_circle, size: 20, color: l.choix == null ? Teintes.ambre : Teintes.sarcelle),
          const SizedBox(width: 10),
          Expanded(child: Text(l.affichage, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Teintes.encre))),
          IconButton(tooltip: 'Retirer ${l.lu}', onPressed: onRetirer, icon: const Icon(Icons.close, size: 20, color: Teintes.encreDouce)),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 30, right: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Lu : ${[l.lu, if (l.detail.isNotEmpty) l.detail].join(', ')}', style: const TextStyle(fontSize: 13, color: Teintes.encreDouce)),
            if (alerte != null) ...[
              const SizedBox(height: 6),
              Text(alerte, style: const TextStyle(fontSize: 13, height: 1.35, color: Teintes.ambre)),
            ],
            if (l.correspondances.length > 1 || (l.correspondances.isNotEmpty && l.choix == null)) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in l.correspondances)
                  ChoiceChip(
                    label: Text(c.libelle),
                    selected: l.choix == c,
                    showCheckmark: false,
                    selectedColor: Teintes.cobalt,
                    backgroundColor: Teintes.glace,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: l.choix == c ? Colors.white : Teintes.encre),
                    onSelected: (_) => onChoix(c),
                  ),
              ]),
            ],
            if (l.surOrdonnance) ...[
              const SizedBox(height: 8),
              const Text('Sur ordonnance : apporte l’original au retrait.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.urgence)),
            ],
          ]),
        ),
      ]),
    );
  }
}
