import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../pharmacie/services/lecture_documents.dart';
import '../pharmacie/services/ocr_identite.dart';

/// Ce qui change d'une profession à l'autre dans la vérification d'identité.
class ProfessionVerifiee {
  const ProfessionVerifiee({required this.role, required this.exemple, required this.motif, required this.refusDiplome});

  final String role;

  /// Exemple d'intitulé affiché dans le champ.
  final String exemple;

  /// Mot recherché sur le diplôme par la caméra.
  final String motif;
  final String refusDiplome;

  static const infirmier = ProfessionVerifiee(
    role: 'infirmier',
    exemple: 'Diplôme d’infirmier',
    motif: 'infirmi',
    refusDiplome: 'L’intitulé du diplôme doit être celui d’un infirmier (« infirmier », « تمريض » ou « ممرض »).',
  );
}

String messageIdentite(String code, ProfessionVerifiee p) => switch (code) {
      'cin_invalide' => 'Numéro de CIN invalide : 8 chiffres.',
      'noms_differents' => 'Les noms de la CIN, du diplôme et de la saisie ne concordent pas.',
      'diplome_invalide' => p.refusDiplome,
      'cin_deja_utilisee' => 'Cette CIN est déjà associée à un autre compte.',
      'compte_non_vide' => 'Ce compte contient déjà des données (demande, rendez-vous, dossier…). Inscrivez-vous avec une autre adresse e-mail.',
      'non_authentifie' => 'Session expirée : reconnectez-vous.',
      _ => 'La vérification a échoué. Réessayez dans un instant.',
    };

/// CIN et diplôme : la caméra propose, la personne corrige, le serveur
/// (`inscrire-professionnel`) contrôle. Aucune image ne quitte l'appareil.
class FormulaireIdentite extends StatefulWidget {
  const FormulaireIdentite({super.key, required this.profession, required this.onVerifie});

  final ProfessionVerifiee profession;
  final VoidCallback onVerifie;

  @override
  State<FormulaireIdentite> createState() => _FormulaireIdentiteState();
}

class _FormulaireIdentiteState extends State<FormulaireIdentite> {
  final _form = GlobalKey<FormState>();
  final _champs = <String, TextEditingController>{};
  final _lus = <String, String>{};
  String _langue = 'fr';
  bool _envoi = false, _lecture = false;
  String? _refus, _infoScan;

  TextEditingController _c(String k) => _champs.putIfAbsent(
        k,
        () => TextEditingController(text: k == 'nom' || k == 'prenom' ? '${supabase.auth.currentUser?.userMetadata?[k] ?? ''}' : ''),
      );
  String _v(String k) => _c(k).text.trim();

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanner(void Function(String texte) lire) async {
    setState(() {
      _lecture = true;
      _infoScan = null;
    });
    String? texte;
    try {
      texte = await lireTexteCamera();
    } catch (e) {
      debugPrint('Lecture du document : $e');
      _infoScan = 'La caméra n’a pas pu lire le document. Saisissez les champs à la main.';
    }
    if (!mounted) return;
    setState(() {
      _lecture = false;
      if (texte != null) lire(texte);
    });
  }

  void _remplir(String cle, String? valeur) {
    if (valeur == null || valeur.isEmpty) return;
    _c(cle).text = valeur;
    _lus[cle] = valeur;
  }

  void _lireCin(String texte) {
    final cin = extraireCin(texte);
    _remplir('cin', cin);
    _infoScan = cin == null ? 'Aucun numéro à 8 chiffres reconnu. Rapprochez la carte ou saisissez le numéro.' : 'Numéro lu : vérifiez-le.';
  }

  void _lireDiplome(String texte) {
    final d = lireDiplome(texte, motif: widget.profession.motif);
    if (!d.vide) _langue = 'fr';
    _remplir('intitule', d.intitule);
    _remplir('nomDiplome', d.nom);
    _remplir('prenomDiplome', d.prenom);
    _infoScan = d.vide ? 'Rien de reconnu sur le diplôme. Saisissez les champs à la main.' : 'Diplôme lu : vérifiez et complétez les champs.';
  }

  Future<void> _envoyer() async {
    if (_envoi || !_form.currentState!.validate()) return;
    setState(() {
      _envoi = true;
      _refus = null;
    });
    String code;
    try {
      final res = await supabase.functions.invoke('inscrire-professionnel', body: {
        'role': widget.profession.role,
        'cin': _v('cin'),
        'nomCinAr': _v('nomAr'),
        'prenomCinAr': _v('prenomAr'),
        'nom': _v('nom'),
        'prenom': _v('prenom'),
        'diplome': {
          'langue': _langue,
          'intitule': _v('intitule'),
          'nom': _v('nomDiplome'),
          'prenom': _v('prenomDiplome'),
          'etablissement': _v('etablissement'),
        },
      });
      code = res.data is Map ? '${res.data['code']}' : 'erreur_serveur';
    } on FunctionException catch (e) {
      final d = e.details;
      code = d is Map && d['code'] != null ? '${d['code']}' : 'erreur_serveur';
    } catch (e) {
      debugPrint('Vérification d’identité : $e');
      code = 'erreur_serveur';
    }
    if (!mounted) return;
    setState(() {
      _envoi = false;
      if (code != 'ok') _refus = messageIdentite(code, widget.profession);
    });
    if (code == 'ok') widget.onVerifie();
  }

  static String? _arabe(String v) => RegExp(r'[\u0621-\u064A]').hasMatch(v) ? null : 'Écrivez en arabe, comme sur la CIN';

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      );

  Widget _boutonScan(String texte, void Function(String) lire) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(
          onPressed: _lecture || _envoi ? null : () => _scanner(lire),
          icon: _lecture ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_camera_outlined),
          label: Text(texte),
        ),
      );

  Widget _champ(String cle, String nom, IconData icone, {bool facultatif = false, TextInputType? clavier, String? Function(String)? regle}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ListenableBuilder(
          listenable: _c(cle),
          builder: (context, _) => TextFormField(
            key: ValueKey('identite-$cle'),
            controller: _c(cle),
            keyboardType: clavier,
            validator: (v) => (v ?? '').trim().isEmpty ? (facultatif ? null : 'Champ obligatoire') : regle?.call(v!.trim()),
            decoration: InputDecoration(
              labelText: nom,
              prefixIcon: Icon(icone, color: Theme.of(context).colorScheme.primary),
              helperText: _lus[cle] != null && _lus[cle] == _c(cle).text ? 'Lu par la caméra : vérifiez' : null,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _titre('Carte d’identité'),
          if (ocrDisponible) _boutonScan('Scanner la CIN (numéro)', _lireCin),
          _champ('cin', 'Numéro de CIN', Icons.credit_card, clavier: TextInputType.number, regle: (v) => RegExp(r'^\d{8}$').hasMatch(v) ? null : '8 chiffres'),
          _champ('nomAr', 'Nom sur la CIN (en arabe)', Icons.badge_outlined, regle: _arabe),
          _champ('prenomAr', 'Prénom sur la CIN (en arabe)', Icons.person_outline, regle: _arabe),
          _titre('Votre nom en lettres latines'),
          _champ('nom', 'Nom', Icons.badge_outlined),
          _champ('prenom', 'Prénom', Icons.person_outline),
          _titre('Diplôme professionnel'),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('Arabe'))],
            selected: {_langue},
            onSelectionChanged: (s) => setState(() => _langue = s.first),
          ),
          const SizedBox(height: 12),
          if (ocrDisponible) _boutonScan('Scanner le diplôme (français)', _lireDiplome),
          _champ('intitule', 'Intitulé (ex. ${widget.profession.exemple})', Icons.school_outlined),
          _champ('nomDiplome', 'Nom écrit sur le diplôme', Icons.badge_outlined),
          _champ('prenomDiplome', 'Prénom écrit sur le diplôme', Icons.person_outline),
          _champ('etablissement', 'Établissement (facultatif)', Icons.account_balance_outlined, facultatif: true),
          if (_infoScan != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_infoScan!, style: const TextStyle(fontWeight: FontWeight.w600))),
          if (_refus != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_refus!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700)),
            ),
          FilledButton(onPressed: _envoi || _lecture ? null : _envoyer, child: Text(_envoi ? 'Vérification…' : 'Vérifier mon identité')),
        ]),
      );
}
