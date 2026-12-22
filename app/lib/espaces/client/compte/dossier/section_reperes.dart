import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import 'dossier_modeles.dart';

/// Formulaire des repères médicaux. Tous les champs sont facultatifs.
class SectionReperes extends StatefulWidget {
  const SectionReperes({super.key, required this.reperes, required this.onEnregistrer});

  final Reperes reperes;

  /// Renvoie true si l'enregistrement a réussi.
  final Future<bool> Function(Reperes) onEnregistrer;

  @override
  State<SectionReperes> createState() => _SectionReperesState();
}

class _SectionReperesState extends State<SectionReperes> {
  final _formulaire = GlobalKey<FormState>();
  final _naissance = TextEditingController();
  final _taille = TextEditingController();
  final _poids = TextEditingController();
  final _contactNom = TextEditingController();
  final _contactTelephone = TextEditingController();
  final _notes = TextEditingController();
  String? _sexe, _groupe;
  bool _envoi = false;

  List<TextEditingController> get _champs => [_naissance, _taille, _poids, _contactNom, _contactTelephone, _notes];

  @override
  void initState() {
    super.initState();
    _remplir();
    for (final c in _champs) {
      c.addListener(_surSaisie);
    }
  }

  @override
  void didUpdateWidget(SectionReperes ancien) {
    super.didUpdateWidget(ancien);
    // Une actualisation ne doit jamais effacer une saisie en cours
    if (widget.reperes != ancien.reperes && _saisieBrute(ancien.reperes)) _remplir();
  }

  @override
  void dispose() {
    for (final c in _champs) {
      c.dispose();
    }
    super.dispose();
  }

  void _surSaisie() {
    if (mounted && !_remplissage) setState(() {});
  }

  bool _remplissage = false;

  static String _n(num? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : '$v'.replaceAll('.', ','));

  List<String> _textes(Reperes r) =>
      [r.naissance == null ? '' : dateSaisie(r.naissance!), _n(r.taille), _n(r.poids), r.contactNom ?? '', r.contactTelephone ?? '', r.notes ?? ''];

  void _remplir() {
    _remplissage = true;
    final r = widget.reperes, t = _textes(r);
    for (var i = 0; i < t.length; i++) {
      _champs[i].text = t[i];
    }
    _sexe = r.sexe;
    _groupe = r.groupe;
    _remplissage = false;
  }

  /// true si les champs affichent exactement [r].
  bool _saisieBrute(Reperes r) {
    final t = _textes(r);
    return _sexe == r.sexe && _groupe == r.groupe && [for (var i = 0; i < t.length; i++) _champs[i].text.trim() == t[i]].every((b) => b);
  }

  Future<void> _enregistrer() async {
    if (_envoi || !_formulaire.currentState!.validate()) return;
    setState(() => _envoi = true);
    await widget.onEnregistrer(Reperes(
      naissance: lireDate(_naissance.text),
      sexe: _sexe,
      groupe: _groupe,
      taille: lireNombre(_taille.text),
      poids: lireNombre(_poids.text),
      contactNom: texteOuNull(_contactNom.text),
      contactTelephone: texteOuNull(_contactTelephone.text),
      notes: texteOuNull(_notes.text),
    ));
    if (mounted) setState(() => _envoi = false);
  }

  @override
  Widget build(BuildContext context) {
    final modifie = !_saisieBrute(widget.reperes);
    final chiffres = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))];
    final naissance = TextFormField(
      controller: _naissance,
      keyboardType: TextInputType.datetime,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d/\-. ]'))],
      decoration: const InputDecoration(labelText: 'Date de naissance', hintText: 'JJ/MM/AAAA'),
      validator: erreurDate,
    );
    final sexe = DropdownButtonFormField<String?>(
      key: ValueKey('sexe-$_sexe'),
      initialValue: _sexe,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      decoration: const InputDecoration(labelText: 'Sexe'),
      items: const [
        DropdownMenuItem(value: null, child: Text('Non précisé')),
        DropdownMenuItem(value: 'femme', child: Text('Femme')),
        DropdownMenuItem(value: 'homme', child: Text('Homme')),
      ],
      onChanged: (v) => setState(() => _sexe = v),
    );
    final groupe = DropdownButtonFormField<String?>(
      key: ValueKey('groupe-$_groupe'),
      initialValue: _groupe,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      decoration: const InputDecoration(labelText: 'Groupe sanguin'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Je ne sais pas')),
        for (final g in {...groupesSanguins, ?_groupe}) DropdownMenuItem(value: g, child: Text(g)),
      ],
      onChanged: (v) => setState(() => _groupe = v),
    );
    final taille = TextFormField(
      controller: _taille,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: chiffres,
      decoration: const InputDecoration(labelText: 'Taille', suffixText: 'cm'),
      validator: (v) => erreurNombre(v, 40, 250, 'cm'),
    );
    final poids = TextFormField(
      controller: _poids,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: chiffres,
      decoration: const InputDecoration(labelText: 'Poids', suffixText: 'kg'),
      validator: (v) => erreurNombre(v, 2, 350, 'kg'),
    );
    final contactNom = TextFormField(
      controller: _contactNom,
      maxLength: 80,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(labelText: 'Nom du contact d’urgence', counterText: ''),
      validator: (v) => texteOuNull(v) == null && texteOuNull(_contactTelephone.text) != null ? 'Indiquez qui appeler à ce numéro.' : null,
    );
    final contactTelephone = TextFormField(
      controller: _contactTelephone,
      keyboardType: TextInputType.phone,
      decoration: const InputDecoration(labelText: 'Téléphone du contact'),
      validator: (v) => erreurTelephone(v) ?? (texteOuNull(v) == null && texteOuNull(_contactNom.text) != null ? 'Ajoutez son numéro.' : null),
    );
    final notes = TextFormField(
      controller: _notes,
      maxLength: 2000,
      minLines: 2,
      maxLines: 6,
      decoration: const InputDecoration(labelText: 'Notes pour vos soignants', alignLabelWithHint: true),
    );

    return Form(
      key: _formulaire,
      child: LayoutBuilder(builder: (context, c) {
        Widget rangee(List<Widget> w, int colonnes) {
          final largeur = (c.maxWidth - 12 * (colonnes - 1)) / colonnes;
          return Wrap(spacing: 12, runSpacing: 14, children: [for (final e in w) SizedBox(width: largeur, child: e)]);
        }

        final large = c.maxWidth >= 620;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          rangee([naissance, sexe, groupe], large ? 3 : 1),
          const SizedBox(height: 14),
          rangee([taille, poids], 2),
          const SizedBox(height: 14),
          rangee([contactNom, contactTelephone], large ? 2 : 1),
          const SizedBox(height: 14),
          notes,
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 8, children: [
            Text(
              modifie ? 'Modifications non enregistrées' : 'Tout est enregistré',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: modifie ? Teintes.ambre : Teintes.encreDouce),
            ),
            if (modifie && !_envoi) TextButton(onPressed: () => setState(_remplir), child: const Text('Annuler')),
            FilledButton(onPressed: modifie && !_envoi ? _enregistrer : null, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer')),
          ]),
        ]);
      }),
    );
  }
}
