import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/carte_publique.dart';
import 'composants_auth.dart';
import 'page_code_email.dart';
import 'page_inscription_client.dart';
import 'page_mot_de_passe_oublie.dart';

const Color _bleu = authBleu;
const Color _bleuFonce = authBleuFonce;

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
    afficherMessage(context, texte);
  }

  /// Remplace cette page, pour que « retour » ne passe pas d'un onglet à l'autre.
  void _inscription() {
    final nav = Navigator.of(context);
    final route = MaterialPageRoute<void>(builder: (_) => const PageInscriptionClient());
    nav.canPop() ? nav.pushReplacement(route) : nav.push(route);
  }

  void _ouvrir(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return CadreAuth(
      ligne1: 'Bienvenue',
      ligne2: 'Cher Patient !',
      description:
          'Accédez à votre espace santé\npour gérer vos rendez-vous,\nsuivre votre santé et bien plus encore.',
      connexionActif: true,
      onInscription: _inscription,
      enfant: _formulaire(),
    );
  }

  // ---------- Carte ----------

  Widget _formulaire() {
    return Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _identifiantCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration:
                  champAuth('Email', Icons.mail_outline),
              validator: (v) => !(v ?? '').contains('@')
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
                Icons.lock,
                suffixe: IconButton(
                  icon: Icon(
                      _motDePasseCache
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: _bleuFonce),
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
                          color: _bleu, decoration: TextDecoration.underline)),
                ),
            ),
            const SizedBox(height: 6),
            BoutonPrincipal(
                texte: 'Se connecter',
                chargement: _chargement,
                onPressed: _seConnecter),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Row(children: [
                Expanded(child: Divider()),
                Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Text('Ou', style: TextStyle(color: _bleuFonce))),
                Expanded(child: Divider()),
              ]),
            ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _ouvrir(Scaffold(
                    appBar: AppBar(title: const Text('Accès invité')),
                    body: const CartePublique())),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _bleuFonce,
                  side: const BorderSide(color: _bleu, width: 1.4),
                  padding: const EdgeInsets.all(14),
                  shape: const StadiumBorder(),
                ),
                child: const Column(children: [
                  Text('Accès invité',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text('Consulter la carte et les établissements',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          ],
        ),
      );
  }
}