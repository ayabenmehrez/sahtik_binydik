import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/message_app.dart';
import '../../../core/supabase.dart';
import '../theme/theme_infirmier.dart';
import '../widgets/composants.dart';

/// Les 4 étapes de l'inscription (cahier infirmier §2). [actuelle] commence à 0.
Widget etapesInscription(int actuelle) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) Expanded(child: Container(height: 2, color: i <= actuelle ? rouge : const Color(0xFFF3D5DA))),
          CircleAvatar(radius: 16, backgroundColor: i <= actuelle ? rouge : const Color(0xFFFBE3E8), child: i < actuelle ? const Icon(Icons.check, size: 17, color: Colors.white) : Text('${i + 1}', style: TextStyle(color: i == actuelle ? Colors.white : rougeFonce, fontWeight: FontWeight.w800))),
        ],
      ]),
      const SizedBox(height: 10),
      Text(const ['Vos informations', 'Sécurité du compte', 'Code reçu par e-mail', 'Vérification d’identité'][actuelle], style: const TextStyle(fontWeight: FontWeight.w800)),
    ]));

/// CIN et diplôme, contrôlés par la fonction serveur `inscrire-professionnel`.
/// La saisie est manuelle : l'OCR sur téléphone pourra préremplir ces champs.
class EcranIdentiteInfirmier extends StatefulWidget {
  const EcranIdentiteInfirmier({super.key, required this.onTermine});

  /// Le rôle a changé : il faut le relire.
  final VoidCallback onTermine;

  @override
  State<EcranIdentiteInfirmier> createState() => _Etat();
}

class _Etat extends State<EcranIdentiteInfirmier> {
  final _form = GlobalKey<FormState>();
  final _champs = <String, TextEditingController>{};
  String _langue = 'fr';
  bool _envoi = false;
  String? _refus;

  TextEditingController _c(String k) => _champs.putIfAbsent(
      k, () => TextEditingController(text: k == 'nom' || k == 'prenom' ? '${supabase.auth.currentUser?.userMetadata?[k] ?? ''}' : ''));
  String _v(String k) => _c(k).text.trim();

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _traduire(String code) => switch (code) {
        'cin_invalide' => 'Numéro de CIN invalide : 8 chiffres.',
        'noms_differents' => 'Les noms de la CIN, du diplôme et de la saisie ne concordent pas.',
        'diplome_invalide' => 'L’intitulé du diplôme doit être celui d’un infirmier (« infirmier », « تمريض » ou « ممرض »).',
        'cin_deja_utilisee' => 'Cette CIN est déjà associée à un autre compte.',
        'compte_non_vide' => 'Ce compte contient déjà des données (demande, rendez-vous, dossier…). Inscrivez-vous avec une autre adresse e-mail.',
        'non_authentifie' => 'Session expirée : reconnectez-vous.',
        _ => 'La vérification a échoué. Réessayez dans un instant.',
      };

  Future<void> _envoyer() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _envoi = true;
      _refus = null;
    });
    String code;
    try {
      final res = await supabase.functions.invoke('inscrire-professionnel', body: {
        'role': 'infirmier',
        'cin': _v('cin'),
        'nomCinAr': _v('nomAr'),
        'prenomCinAr': _v('prenomAr'),
        'nom': _v('nom'),
        'prenom': _v('prenom'),
        'diplome': {'langue': _langue, 'intitule': _v('intitule'), 'nom': _v('nomDiplome'), 'prenom': _v('prenomDiplome'), 'etablissement': _v('etablissement')},
      });
      code = res.data is Map ? '${res.data['code']}' : 'erreur_serveur';
    } on FunctionException catch (e) {
      final d = e.details;
      code = d is Map && d['code'] != null ? '${d['code']}' : 'erreur_serveur';
    } catch (e) {
      debugPrint('Identité infirmier : $e');
      code = 'erreur_serveur';
    }
    if (!mounted) return;
    setState(() {
      _envoi = false;
      if (code != 'ok') _refus = _traduire(code);
    });
    if (code == 'ok') {
      MessageApp.succes(context, 'Identité vérifiée. Complétez maintenant votre profil.');
      widget.onTermine();
    } else {
      MessageApp.erreur(context, _traduire(code));
    }
  }

  Future<void> _resterClient() async {
    try {
      await supabase.auth.updateUser(UserAttributes(data: {'role_demande': null}));
      widget.onTermine();
    } catch (_) {
      if (mounted) MessageApp.erreur(context, 'Connexion impossible. Réessayez.');
    }
  }

  Widget _champ(String cle, String aide, IconData icone, {bool facultatif = false, TextInputType? clavier, String? Function(String)? regle}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
          controller: _c(cle),
          keyboardType: clavier,
          validator: (v) => (v ?? '').trim().isEmpty ? (facultatif ? null : 'Champ obligatoire') : regle?.call(v!.trim()),
          decoration: InputDecoration(labelText: aide, prefixIcon: Icon(icone, color: rougeFonce))));

  List<Widget> _formulaire() {
    String? arabe(String v) => RegExp(r'[\u0621-\u064A]').hasMatch(v) ? null : 'Écrivez en arabe, comme sur la CIN';
    return [
      titre('Carte d’identité'),
      _champ('cin', 'Numéro de CIN', Icons.credit_card, clavier: TextInputType.number, regle: (v) => RegExp(r'^\d{8}$').hasMatch(v) ? null : '8 chiffres'),
      _champ('nomAr', 'Nom sur la CIN (en arabe)', Icons.badge_outlined, regle: arabe),
      _champ('prenomAr', 'Prénom sur la CIN (en arabe)', Icons.person_outline, regle: arabe),
      titre('Votre nom en lettres latines'),
      _champ('nom', 'Nom', Icons.badge_outlined),
      _champ('prenom', 'Prénom', Icons.person_outline),
      titre('Diplôme professionnel'),
      SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('Arabe'))],
          selected: {_langue},
          onSelectionChanged: (s) => setState(() => _langue = s.first)),
      const SizedBox(height: 12),
      _champ('intitule', 'Intitulé (ex. Diplôme d’infirmier)', Icons.school_outlined),
      _champ('nomDiplome', 'Nom écrit sur le diplôme', Icons.badge_outlined),
      _champ('prenomDiplome', 'Prénom écrit sur le diplôme', Icons.person_outline),
      _champ('etablissement', 'Établissement (facultatif)', Icons.account_balance_outlined, facultatif: true),
      if (_refus != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_refus!, style: const TextStyle(color: rouge, fontWeight: FontWeight.w700))),
      FilledButton(onPressed: _envoi ? null : _envoyer, child: Text(_envoi ? 'Vérification…' : 'Vérifier mon identité')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Cahier §2.1 : la vérification se fait sur mobile. Permise sur le web en développement pour tester.
    const bloqueSurWeb = kIsWeb && kReleaseMode;
    return Theme(
        data: themeInfirmier(),
        child: Builder(builder: (context) => Scaffold(
            body: SafeArea(child: Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: carte(Form(
                        key: _form,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Center(child: LogoSa7tik(taille: 64, clair: false)),
                          const SizedBox(height: 8),
                          const Text('Vérification d’identité', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          const Text('Aucune image n’est envoyée ni conservée.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF6B6480))),
                          const SizedBox(height: 18),
                          etapesInscription(3),
                          if (bloqueSurWeb)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Terminez votre inscription sur l’application mobile (Android ou iOS) avec le même e-mail.', textAlign: TextAlign.center))
                          else
                            ..._formulaire(),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _resterClient, child: const Text('Utiliser ce compte comme client')),
                          TextButton.icon(onPressed: () => supabase.auth.signOut(), icon: const Icon(Icons.logout, size: 18), label: const Text('Se déconnecter')),
                        ]))))))))));
  }
}
