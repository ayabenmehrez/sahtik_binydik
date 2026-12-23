import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'composants_auth.dart';
import 'page_code_email.dart';
import 'page_inscription_client.dart';
import 'page_mot_de_passe_oublie.dart';

class PageConnexionClient extends StatefulWidget {
  const PageConnexionClient({super.key});

  @override
  State<PageConnexionClient> createState() => _PageConnexionClientState();
}

class _PageConnexionClientState extends State<PageConnexionClient> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantCtrl = TextEditingController();
  final _motDePasseCtrl = TextEditingController();

  bool _motDePasseCache = true;
  bool _chargement = false;

  @override
  void dispose() {
    _identifiantCtrl.dispose();
    _motDePasseCtrl.dispose();
    super.dispose();
  }

  Future<void> _seConnecter() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _chargement = true);

    final identifiant = _identifiantCtrl.text.trim();
    final motDePasse = _motDePasseCtrl.text;

    try {
      final auth = Supabase.instance.client.auth;
      await auth.signInWithPassword(email: identifiant, password: motDePasse);
      // Revient à la racine : le StreamBuilder de main.dart affiche l'espace.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      _message(_messageErreur(e));
      // Compte créé sans avoir saisi le code : on le demande maintenant
      if (mounted && e.message.toLowerCase().contains('not confirmed')) _ouvrir(PageCodeEmail(email: identifiant));
    } catch (_) {
      _message('Connexion impossible. Vérifiez votre réseau.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  String _messageErreur(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) {
      return 'Identifiant ou mot de passe incorrect.';
    }
    if (m.contains('not confirmed')) {
      return 'Saisissez le code reçu par e-mail pour confirmer votre compte.';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
    return 'Connexion impossible. Réessayez.';
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }

  void _ouvrir(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  /// Remplace cette page, pour que « retour » ne passe pas d'un onglet à l'autre.
  void _inscription() {
    final nav = Navigator.of(context);
    final route =
        MaterialPageRoute<void>(builder: (_) => const PageInscriptionClient());
    nav.canPop() ? nav.pushReplacement(route) : nav.push(route);
  }

  @override
  Widget build(BuildContext context) => CadreAuth(
        ligne1: 'Bienvenue',
        ligne2: 'Cher Patient !',
        description:
            'Accédez à votre espace personnel\npour gérer votre santé en toute simplicité.',
        connexionActif: true,
        onInscription: _inscription,
        enfant: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _identifiantCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                decoration: champAuth('Email', Icons.mail_outline),
                validator: (v) => !(v ?? '').trim().contains('@')
                    ? 'Saisissez votre email'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _motDePasseCtrl,
                obscureText: _motDePasseCache,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _seConnecter(),
                decoration: champAuth(
                  'Mot de passe',
                  Icons.lock_outline,
                  suffixe: IconButton(
                    tooltip: _motDePasseCache ? 'Afficher' : 'Masquer',
                    icon: Icon(
                        _motDePasseCache
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: authBleu),
                    onPressed: () =>
                        setState(() => _motDePasseCache = !_motDePasseCache),
                  ),
                ),
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Saisissez votre mot de passe'
                    : null,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _ouvrir(const PageMotDePasseOublie()),
                  child: const Text('Mot de passe oublié ?',
                      style: TextStyle(
                          color: authBleu,
                          decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(height: 6),
              BoutonPrincipal(
                  texte: 'Se connecter',
                  chargement: _chargement,
                  onPressed: _seConnecter),
            ],
          ),
        ),
      );
}
