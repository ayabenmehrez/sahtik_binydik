import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/page_auth.dart';
import '../accueil/ecran_tableau_bord.dart';
import 'ecran_bienvenue.dart';

/// Écran 5 : vérification d'identité (saisie manuelle de la CIN et du diplôme).
/// L'OCR sur téléphone remplira plus tard ces mêmes champs.
class EcranIdentite extends StatefulWidget {
  const EcranIdentite({super.key});

  @override
  State<EcranIdentite> createState() => _EcranIdentiteState();
}

class _EcranIdentiteState extends State<EcranIdentite> {
  final _cle = GlobalKey<FormState>();
  final _cin = TextEditingController();
  final _nomAr = TextEditingController();
  final _prenomAr = TextEditingController();
  final _nomLat = TextEditingController();
  final _prenomLat = TextEditingController();
  final _intitule = TextEditingController();
  final _etablissement = TextEditingController();
  final _nomDiplome = TextEditingController();
  final _prenomDiplome = TextEditingController();
  String _langue = 'fr';
  bool _enCours = false;

  @override
  void dispose() {
    for (final c in [
      _cin, _nomAr, _prenomAr, _nomLat, _prenomLat,
      _intitule, _etablissement, _nomDiplome, _prenomDiplome
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  String _traduire(String code) {
    switch (code) {
      case 'cin_invalide':
        return 'Numéro de CIN invalide (8 chiffres).';
      case 'noms_differents':
        return 'Les noms de la CIN, du diplôme et de la saisie ne concordent pas.';
      case 'diplome_invalide':
        return 'L\'intitulé du diplôme ne correspond pas à la profession de pharmacien.';
      case 'cin_deja_utilisee':
        return 'Cette CIN est déjà associée à un autre compte.';
      case 'compte_non_vide':
        return 'Ce compte contient déjà des données : utilisez une autre adresse e-mail.';
      case 'non_authentifie':
        return 'Session expirée : reconnectez-vous.';
      default:
        return 'Erreur : $code';
    }
  }

  Future<void> _envoyer() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'inscrire-professionnel',
        body: {
          'role': 'pharmacien',
          'cin': _cin.text.trim(),
          'nomCinAr': _nomAr.text.trim(),
          'prenomCinAr': _prenomAr.text.trim(),
          'nom': _nomLat.text.trim(),
          'prenom': _prenomLat.text.trim(),
          'diplome': {
            'langue': _langue,
            'intitule': _intitule.text.trim(),
            'nom': _nomDiplome.text.trim(),
            'prenom': _prenomDiplome.text.trim(),
            'etablissement': _etablissement.text.trim(),
          },
        },
      );
      final code = (res.data is Map ? res.data['code'] : null) as String?;
      if (code == 'ok') {
        _message('Identité vérifiée : votre compte est pharmacien.');
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const EcranTableauBord()),
            (route) => false);
      } else {
        _message(_traduire(code ?? 'inconnu'));
      }
    } on FunctionException catch (e) {
      final d = e.details;
      final code = d is Map ? d['code'] as String? : null;
      _message(_traduire(code ?? 'erreur_serveur'));
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _deconnecter() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      _message('Déconnexion impossible : $e');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EcranBienvenue()),
        (route) => false);
  }

  String? _oblig(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    return PageAuth(
      retour: Navigator.of(context).canPop(),
      child: Form(
        key: _cle,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Vérification d\'identité',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Aucune image n\'est envoyée ni conservée.',
                textAlign: TextAlign.center,
                style: TextStyle(color: CouleursPharmacie.texteDoux)),
            _titre('Carte d\'identité (CIN)'),
            ChampPharmacie(
              hint: 'Numéro de CIN (8 chiffres)',
              icone: Icons.badge_outlined,
              controller: _cin,
              type: TextInputType.number,
              validator: (v) => RegExp(r'^\d{8}$').hasMatch((v ?? '').trim())
                  ? null
                  : '8 chiffres',
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Nom sur la CIN (en arabe)',
                icone: Icons.person_outline_rounded,
                controller: _nomAr,
                validator: _oblig),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Prénom sur la CIN (en arabe)',
                icone: Icons.person_outline_rounded,
                controller: _prenomAr,
                validator: _oblig),
            _titre('Votre nom en lettres latines'),
            ChampPharmacie(
                hint: 'Nom',
                icone: Icons.person_outline_rounded,
                controller: _nomLat,
                validator: _oblig),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Prénom',
                icone: Icons.person_outline_rounded,
                controller: _prenomLat,
                validator: _oblig),
            _titre('Diplôme'),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'fr', label: Text('Français')),
                ButtonSegment(value: 'ar', label: Text('Arabe')),
              ],
              selected: {_langue},
              onSelectionChanged: (s) => setState(() => _langue = s.first),
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Intitulé (ex. Diplôme de pharmacien)',
                icone: Icons.school_outlined,
                controller: _intitule,
                validator: _oblig),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Établissement (facultatif)',
                icone: Icons.account_balance_outlined,
                controller: _etablissement),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Nom sur le diplôme',
                icone: Icons.person_outline_rounded,
                controller: _nomDiplome,
                validator: _oblig),
            const SizedBox(height: 12),
            ChampPharmacie(
                hint: 'Prénom sur le diplôme',
                icone: Icons.person_outline_rounded,
                controller: _prenomDiplome,
                action: TextInputAction.done,
                validator: _oblig),
            const SizedBox(height: 24),
            BoutonPharmacie(
                texte: 'Valider mon identité',
                enCours: _enCours,
                onPressed: _envoyer),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _enCours ? null : _deconnecter,
              child: const Text('Se déconnecter'),
            ),
          ],
        ),
      ),
    );
  }
}