import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../accueil/donnees_accueil.dart' show agePour;
import '../../accueil/style_accueil.dart';
import 'dossier_modeles.dart';

/// Repères médicaux : lus d'un coup d'œil, puis modifiables. Tous les champs sont facultatifs.
class SectionReperes extends StatefulWidget {
  const SectionReperes({super.key, required this.reperes, required this.onEnregistrer});

  final Reperes reperes;

  /// Renvoie true si l'enregistrement a réussi.
  final Future<bool> Function(Reperes) onEnregistrer;

  @override
  State<SectionReperes> createState() => SectionReperesState();
}

class SectionReperesState extends State<SectionReperes> {
  final _formulaire = GlobalKey<FormState>();
  final _naissance = TextEditingController();
  final _taille = TextEditingController();
  final _poids = TextEditingController();
  final _contactNom = TextEditingController();
  final _contactTelephone = TextEditingController();
  final _notes = TextEditingController();
  String? _sexe, _groupe;
  bool _envoi = false;
  late bool _edition = widget.reperes.vide;
  final _foyers = {for (final c in ChampRepere.values) c: FocusNode()};

  /// Ouvre le formulaire, sur le champ demandé.
  void modifier([ChampRepere? champ]) {
    setState(() => _edition = true);
    if (champ == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foyers[champ]!.requestFocus();
    });
  }

  void _annuler() => setState(() {
        _remplir();
        _edition = widget.reperes.vide;
      });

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
    for (final f in _foyers.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _surSaisie() {
    if (mounted && !_remplissage) setState(() {});
  }

  bool _remplissage = false;

  static String nombre(num? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : '$v'.replaceAll('.', ','));

  List<String> _textes(Reperes r) =>
      [r.naissance == null ? '' : dateSaisie(r.naissance!), nombre(r.taille), nombre(r.poids), r.contactNom ?? '', r.contactTelephone ?? '', r.notes ?? ''];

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
    final r = Reperes(
      naissance: lireDate(_naissance.text),
      sexe: _sexe,
      groupe: _groupe,
      taille: lireNombre(_taille.text),
      poids: lireNombre(_poids.text),
      contactNom: texteOuNull(_contactNom.text),
      contactTelephone: texteOuNull(_contactTelephone.text),
      notes: texteOuNull(_notes.text),
    );
    final ok = await widget.onEnregistrer(r);
    if (!mounted) return;
    setState(() {
      _envoi = false;
      if (ok) _edition = r.vide;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_edition) return _Lecture(reperes: widget.reperes, onModifier: modifier);
    final modifie = !_saisieBrute(widget.reperes);
    final chiffres = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))];
    final naissance = TextFormField(
      controller: _naissance,
      keyboardType: TextInputType.datetime,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d/\-. ]'))],
      focusNode: _foyers[ChampRepere.naissance],
      decoration: const InputDecoration(labelText: 'Date de naissance', hintText: 'JJ/MM/AAAA'),
      validator: erreurDate,
    );
    final sexe = DropdownButtonFormField<String?>(
      key: ValueKey('sexe-$_sexe'),
      initialValue: _sexe,
      focusNode: _foyers[ChampRepere.sexe],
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
      focusNode: _foyers[ChampRepere.groupe],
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
      focusNode: _foyers[ChampRepere.taille],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: chiffres,
      decoration: const InputDecoration(labelText: 'Taille', suffixText: 'cm'),
      validator: (v) => erreurNombre(v, 40, 250, 'cm'),
    );
    final poids = TextFormField(
      controller: _poids,
      focusNode: _foyers[ChampRepere.poids],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: chiffres,
      decoration: const InputDecoration(labelText: 'Poids', suffixText: 'kg'),
      validator: (v) => erreurNombre(v, 2, 350, 'kg'),
    );
    final contactNom = TextFormField(
      controller: _contactNom,
      focusNode: _foyers[ChampRepere.contact],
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
            if (modifie) const Text('Modifications non enregistrées', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.ambre)),
            if (!_envoi && (modifie || !widget.reperes.vide)) TextButton(onPressed: _annuler, child: const Text('Annuler')),
            FilledButton(onPressed: modifie && !_envoi ? _enregistrer : null, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer')),
          ]),
        ]);
      }),
    );
  }
}

/// Repères enregistrés. Un champ vide ouvre directement sa saisie.
class _Lecture extends StatelessWidget {
  const _Lecture({required this.reperes, required this.onModifier});
  final Reperes reperes;
  final void Function([ChampRepere?]) onModifier;

  @override
  Widget build(BuildContext context) {
    final r = reperes;
    final age = agePour(r.naissance, DateTime.now());
    String? unite(num? v, String u) => v == null ? null : '${SectionReperesState.nombre(v)} $u';
    Widget case_(ChampRepere c, String? valeur, [String? detail]) => Material(
          color: valeur == null ? Colors.white : Teintes.glace.withValues(alpha: .75),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: valeur == null ? Teintes.filet : Colors.transparent)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onModifier(c),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
                const SizedBox(height: 3),
                Text(
                  valeur ?? 'Ajouter',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16.5, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -.2, color: valeur == null ? Teintes.cobalt : Teintes.encre),
                ),
                if (detail != null) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
              ]),
            ),
          ),
        );
    final contact = r.contactNom ?? r.contactTelephone;
    return LayoutBuilder(builder: (context, c) {
      final colonnes = c.maxWidth >= 560 ? 3 : 2;
      final cases = [
        case_(ChampRepere.naissance, r.naissance == null ? null : dateSaisie(r.naissance!), age == null ? null : '$age ans'),
        case_(ChampRepere.sexe, switch (r.sexe) { 'femme' => 'Femme', 'homme' => 'Homme', final s => s }),
        case_(ChampRepere.groupe, r.groupe),
        case_(ChampRepere.taille, unite(r.taille, 'cm')),
        case_(ChampRepere.poids, unite(r.poids, 'kg')),
        case_(ChampRepere.contact, contact, contact == r.contactTelephone ? null : r.contactTelephone),
      ];
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < cases.length; i += colonnes) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = i; j < i + colonnes; j++) ...[if (j > i) const SizedBox(width: 10), Expanded(child: cases[j])],
            ]),
          ),
        ],
        if (r.notes != null) ...[
          const SizedBox(height: 16),
          const Text('Notes pour vos soignants', style: TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
          const SizedBox(height: 3),
          Text(r.notes!, style: const TextStyle(fontSize: 14.5, height: 1.45, color: Teintes.encre)),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: onModifier, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Modifier les repères')),
        ),
      ]);
    });
  }
}
