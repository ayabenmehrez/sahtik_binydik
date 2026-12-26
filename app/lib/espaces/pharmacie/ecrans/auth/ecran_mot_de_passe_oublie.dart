import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/cadre_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import 'validateurs.dart';
import '../../widgets/message_pharmacie.dart';

class EcranMotDePasseOublie extends StatefulWidget {
  const EcranMotDePasseOublie({super.key});

  @override
  State<EcranMotDePasseOublie> createState() => _EtatMdpOublie();
}

class _EtatMdpOublie extends State<EcranMotDePasseOublie> {
  final _cle = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _mdp = TextEditingController();
  final _confirmation = TextEditingController();
  int _etape = 1;
  bool _enCours = false;

  @override
  void dispose() {
    for (final c in [_email, _code, _mdp, _confirmation]) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(messagePharmacie(t));
  }

  Future<void> _envoyerCode() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      await Supabase.instance.client.auth
          .resetPasswordForEmail(_email.text.trim());
      if (!mounted) return;
      setState(() => _etape = 2);
      // Message neutre : on ne révèle pas si le compte existe.
      _message('Si un compte existe avec cette adresse, un code vient d\'être envoyé.');
    } on AuthException catch (e) {
      _message('Erreur : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _changerMotDePasse() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    final auth = Supabase.instance.client.auth;
    try {
      await auth.verifyOTP(
        type: OtpType.recovery,
        email: _email.text.trim(),
        token: _code.text.trim(),
      );
      await auth.updateUser(UserAttributes(password: _mdp.text));
      await auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pop();
      _message('Mot de passe modifié. Connectez-vous.');
    } on AuthException catch (e) {
      _message('Échec : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final etape1 = _etape == 1;
    return Theme(
      data: themePharmacie(), // champs arrondis et couleurs Pharmacie
      child: CadrePharmacie(
        retour: true,
        carte: CarteAccueil(
          // La phrase dite par le chat change à la deuxième étape.
          bulle: etape1 ? 'Encore une fois ?!' : 'Ne l\'oublie plus !',
          child: Form(
            key: _cle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Mot de passe oublié',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                    etape1
                        ? 'Saisissez votre e-mail pour recevoir un code.'
                        : 'Entrez le code reçu et choisissez un nouveau mot de passe.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: CouleursPharmacie.texteDoux)),
                const SizedBox(height: 24),
                if (etape1)
                  ChampPharmacie(
                    hint: 'Adresse e-mail',
                    icone: Icons.mail_outline_rounded,
                    controller: _email,
                    type: TextInputType.emailAddress,
                    action: TextInputAction.done,
                    validator: validerEmail,
                  )
                else ...[
                  ChampPharmacie(
                    hint: 'Code reçu par e-mail',
                    icone: Icons.pin_outlined,
                    controller: _code,
                    type: TextInputType.number,
                    validator: (v) =>
                        RegExp(r'^\d{6,8}$').hasMatch((v ?? '').trim())
                            ? null
                            : 'Code à 6 chiffres ou plus',
                  ),
                  const SizedBox(height: 12),
                  ChampPharmacie(
                    hint: 'Nouveau mot de passe (8 caractères minimum)',
                    icone: Icons.lock_outline_rounded,
                    controller: _mdp,
                    motDePasse: true,
                    validator: (v) =>
                        (v == null || v.length < 8) ? 'Au moins 8 caractères' : null,
                  ),
                  const SizedBox(height: 12),
                  ChampPharmacie(
                    hint: 'Confirmer le mot de passe',
                    icone: Icons.lock_outline_rounded,
                    controller: _confirmation,
                    motDePasse: true,
                    action: TextInputAction.done,
                    validator: (v) => v != _mdp.text
                        ? 'Les mots de passe ne correspondent pas'
                        : null,
                  ),
                ],
                const SizedBox(height: 24),
                BoutonPharmacie(
                  texte: etape1 ? 'Envoyer le code' : 'Changer le mot de passe',
                  enCours: _enCours,
                  onPressed: etape1 ? _envoyerCode : _changerMotDePasse,
                ),
                if (!etape1)
                  TextButton(
                    onPressed: _enCours ? null : _envoyerCode,
                    child: const Text('Renvoyer le code'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}