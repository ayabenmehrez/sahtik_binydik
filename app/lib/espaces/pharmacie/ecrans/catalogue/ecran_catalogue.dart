import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/nom_medicament.dart';
import '../../models/depot_stock.dart';
import '../../models/donnees_stock.dart';
import '../../widgets/scanner_camera.dart';
import '../../widgets/message_pharmacie.dart';

/// Ouvre le formulaire, avec le code déjà rempli s'il vient d'un scan.
Future<void> ajouterMedicament(BuildContext context, [String code = '']) =>
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _Formulaire(code: code)));

/// Catalogue partagé : lu depuis la base (liste chargée dans catalogueStock).
class EcranCatalogue extends StatefulWidget {
  const EcranCatalogue({super.key});

  @override
  State<EcranCatalogue> createState() => _EtatCatalogue();
}

class _EtatCatalogue extends State<EcranCatalogue> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final liste = catalogueStock.where((m) =>
        m.nom.toLowerCase().contains(q) ||
        m.dci.toLowerCase().contains(q) ||
        m.codeBarres.contains(q));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Catalogue',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            await ajouterMedicament(context);
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.add),
          label: const Text('Ajouter un médicament'),
        ),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(
              hintText: 'Nom, DCI ou code-barres',
              prefixIcon: Icon(Icons.search)),
        ),
        for (final m in liste)
          ListTile(
            title: Text(nomMedicament(m.nom, m.dosage)),
            subtitle: Text('${m.dci} · ${m.codeBarres}'),
            trailing: m.surOrdonnance ? const Text('Ordonnance') : null,
          ),
      ],
    );
  }
}

class _Formulaire extends StatefulWidget {
  const _Formulaire({required this.code});

  final String code;

  @override
  State<_Formulaire> createState() => _EtatFormulaire();
}

class _EtatFormulaire extends State<_Formulaire> {
  final _cle = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.code);
  final _nom = TextEditingController();
  final _dci = TextEditingController();
  final _dosage = TextEditingController();
  final _forme = TextEditingController();
  final _cond = TextEditingController();
  final _labo = TextEditingController();
  bool? _ordonnance; // RG59 : aucune valeur par défaut
  bool _enCours = false;

  @override
  void dispose() {
    for (final c in [_code, _nom, _dci, _dosage, _forme, _cond, _labo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  Future<void> _scanner() async {
    final code = await scannerAvecCamera(context);
    if (code == null || !mounted) return;
    _code.text = code;
    _message('Code détecté : $code');
  }

  Future<void> _enregistrer() async {
    if (!_cle.currentState!.validate()) return;
    if (_ordonnance == null) {
      _message('Indiquez si le médicament est sur ordonnance.');
      return;
    }
    setState(() => _enCours = true);
    try {
      final res = await ajouterMedicamentDb(
        nomCommercial: _nom.text.trim(),
        dci: _dci.text.trim(),
        dosage: _dosage.text.trim(),
        forme: _forme.text.trim(),
        conditionnement: _cond.text.trim(),
        laboratoire: _labo.text.trim(),
        codeBarres: _code.text.trim(),
        surOrdonnance: _ordonnance!,
      );
      if (res['code'] == 'deja_existant') {
        _message('Ce code-barres existe déjà dans le catalogue.');
        return;
      }
      await rechargerCatalogueStock();
      if (!mounted) return;
      _message('Médicament ajouté au catalogue.');
      Navigator.pop(context);
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    } catch (e) {
      _message('Erreur : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _champ(TextEditingController c, String libelle,
          {bool obligatoire = false, Widget? suffixe}) =>
      TextFormField(
        controller: c,
        decoration: InputDecoration(
            labelText: obligatoire ? '$libelle *' : libelle,
            suffixIcon: suffixe),
        validator: (v) => obligatoire && (v ?? '').trim().isEmpty
            ? 'Champ obligatoire'
            : null,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau médicament')),
      body: Form(
        key: _cle,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            _champ(_code, 'Code-barres',
                obligatoire: true,
                suffixe: cameraDisponible
                    ? IconButton(
                        icon: const Icon(Icons.photo_camera_outlined),
                        onPressed: _scanner)
                    : null),
            _champ(_nom, 'Nom commercial', obligatoire: true),
            _champ(_dci, 'DCI (molécule)', obligatoire: true),
            _champ(_dosage, 'Dosage'),
            _champ(_forme, 'Forme'),
            _champ(_cond, 'Conditionnement'),
            _champ(_labo, 'Laboratoire'),
            const SizedBox(height: 16),
            const Text('Sur ordonnance ? *'),
            Wrap(spacing: 8, children: [
              for (final v in [true, false])
                ChoiceChip(
                  label: Text(v ? 'Oui' : 'Non'),
                  selected: _ordonnance == v,
                  onSelected: (_) => setState(() => _ordonnance = v),
                ),
            ]),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: _enCours ? null : _enregistrer,
                child: Text(_enCours ? 'Enregistrement…' : 'Enregistrer')),
          ]),
        ),
      ),
    );
  }
}