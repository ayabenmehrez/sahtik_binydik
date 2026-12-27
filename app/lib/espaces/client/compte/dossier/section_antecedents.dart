import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_modeles.dart' show sansAccents;
import 'dossier_modeles.dart';

/// Les cinq familles d'antécédents du cahier des charges, avec ajout, modification et suppression.
class SectionAntecedents extends StatelessWidget {
  const SectionAntecedents({super.key, required this.antecedents, required this.onEnregistrer, required this.onSupprimer});

  final List<Antecedent> antecedents;
  final Future<bool> Function(Antecedent) onEnregistrer;
  final Future<bool> Function(Antecedent) onSupprimer;

  static const _icones = {
    'allergie': Icons.warning_amber_rounded,
    'traitement_en_cours': Icons.medication_outlined,
    'maladie_chronique': Icons.monitor_heart_outlined,
    'chirurgie': Icons.healing_outlined,
    'familial': Icons.family_restroom_outlined,
  };

  void _editer(BuildContext context, String type, [Antecedent? a]) => dialogueClient<void>(
        context: context,
        builder: (_) => _Fiche(existants: [for (final x in antecedents) if (x.type == type && x.id != a?.id) x.libelle], type: type, antecedent: a, onEnregistrer: onEnregistrer, onSupprimer: onSupprimer),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, (cle, titre, singulier, _)) in typesAntecedent.indexed) ...[
          if (i > 0) const Divider(height: 25),
          Row(children: [
            Icon(_icones[cle], size: 20, color: cle == 'allergie' ? Teintes.urgence : Teintes.cobalt),
            const SizedBox(width: 10),
            Expanded(child: Text(titre, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Teintes.encre))),
            TextButton.icon(
              onPressed: () => _editer(context, cle),
              icon: const Icon(Icons.add, size: 18),
              label: Text('Ajouter', semanticsLabel: 'Ajouter : $singulier'),
            ),
          ]),
          if (!antecedents.any((a) => a.type == cle))
            const Text('Rien de renseigné', style: TextStyle(fontSize: 13.5, color: Teintes.encreDouce))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in antecedents)
                if (a.type == cle) _Etiquette(antecedent: a, onTap: () => _editer(context, cle, a)),
            ]),
        ],
      ]);
}

class _Etiquette extends StatelessWidget {
  const _Etiquette({required this.antecedent, required this.onTap});
  final Antecedent antecedent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final allergie = antecedent.type == 'allergie';
    final couleur = allergie ? const Color(0xFF8E1B1B) : Teintes.encre;
    final detail = [antecedent.periode, antecedent.notes].nonNulls.join('. ');
    return Tooltip(
      message: 'Modifier',
      child: Material(
        color: allergie ? Teintes.urgenceFond : Teintes.glace,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(antecedent.libelle, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: couleur)),
                  if (detail.isNotEmpty) Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: couleur.withValues(alpha: .8))),
                ]),
              ),
              const SizedBox(width: 10),
              Icon(Icons.edit_outlined, size: 16, color: couleur.withValues(alpha: .7)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Fiche extends StatefulWidget {
  const _Fiche({required this.existants, required this.type, required this.antecedent, required this.onEnregistrer, required this.onSupprimer});
  final List<String> existants;
  final String type;
  final Antecedent? antecedent;
  final Future<bool> Function(Antecedent) onEnregistrer, onSupprimer;

  @override
  State<_Fiche> createState() => _FicheState();
}

class _FicheState extends State<_Fiche> {
  final _formulaire = GlobalKey<FormState>();
  late final _libelle = TextEditingController(text: widget.antecedent?.libelle);
  late final _debut = TextEditingController(text: _date(widget.antecedent?.debut));
  late final _fin = TextEditingController(text: _date(widget.antecedent?.fin));
  late final _notes = TextEditingController(text: widget.antecedent?.notes);
  bool _envoi = false;
  bool _confirmation = false;

  static String _date(DateTime? d) => d == null ? '' : dateSaisie(d);

  @override
  void dispose() {
    for (final c in [_libelle, _debut, _fin, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _faire(Future<bool> Function() action) async {
    if (_envoi) return;
    setState(() => _envoi = true);
    final ok = await action();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _envoi = false);
    }
  }

  void _enregistrer() {
    if (!_formulaire.currentState!.validate()) return;
    _faire(() => widget.onEnregistrer(Antecedent(
          id: widget.antecedent?.id,
          type: widget.type,
          libelle: _libelle.text.trim(),
          debut: lireDate(_debut.text),
          fin: lireDate(_fin.text),
          notes: texteOuNull(_notes.text),
        )));
  }

  @override
  Widget build(BuildContext context) {
    final (_, _, titre, exemple) = typesAntecedent.firstWhere((t) => t.$1 == widget.type);
    final chirurgie = widget.type == 'chirurgie';
    // Une allergie ou un antécédent familial n'a pas de période utile
    final dates = widget.type != 'allergie' && widget.type != 'familial';
    final existant = widget.antecedent;
    final suggestions = [for (final s in suggestionsAntecedent[widget.type] ?? const <String>[]) if (!widget.existants.contains(s)) s];
    return AlertDialog(
      title: Text(existant == null ? 'Ajouter : ${titre.toLowerCase()}' : 'Modifier : ${titre.toLowerCase()}'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formulaire,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _libelle,
                autofocus: true,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: titre, hintText: exemple, counterText: ''),
                validator: (v) {
                  if (texteOuNull(v) == null) return 'Écrivez de quoi il s’agit.';
                  return widget.existants.any((e) => sansAccents(e.trim()) == sansAccents(v!.trim())) ? 'C’est déjà dans votre dossier.' : null;
                },
              ),
              if (existant == null && suggestions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in suggestions)
                    ActionChip(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                      label: Text(s, overflow: TextOverflow.visible),
                      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.encre),
                      backgroundColor: Teintes.glace,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      onPressed: () => _libelle.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length)),
                    ),
                ]),
              ],
              if (dates) ...[
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: TextFormField(
                      controller: _debut,
                      keyboardType: TextInputType.datetime,
                      decoration: InputDecoration(labelText: chirurgie ? 'Date' : 'Début', hintText: 'JJ/MM/AAAA'),
                      validator: erreurDate,
                    ),
                  ),
                  if (!chirurgie) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _fin,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(labelText: 'Fin', hintText: 'JJ/MM/AAAA'),
                        validator: (v) {
                          if (texteOuNull(v) == null) return null;
                          // Un traitement peut avoir une fin prévue dans le futur
                          final f = lireDate(v!), d = lireDate(_debut.text);
                          if (f == null) return 'Écrivez la date comme 07/03/1990.';
                          return d != null && f.isBefore(d) ? 'La fin est avant le début.' : null;
                        },
                      ),
                    ),
                  ],
                ]),
              ],
              const SizedBox(height: 14),
              TextFormField(controller: _notes, maxLength: 500, minLines: 1, maxLines: 4, decoration: const InputDecoration(labelText: 'Précisions (facultatif)', counterText: '')),
            ]),
          ),
        ),
      ),
      actions: [
        if (existant != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Teintes.urgence),
            onPressed: _envoi ? null : () => _confirmation ? _faire(() => widget.onSupprimer(existant)) : setState(() => _confirmation = true),
            child: Text(_confirmation ? 'Confirmer la suppression' : 'Supprimer'),
          ),
        TextButton(onPressed: _envoi ? null : () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _enregistrer, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer')),
      ],
    );
  }
}
