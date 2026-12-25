import '../../../core/message_app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/carte_publique.dart';
import 'composants_auth.dart';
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
  bool _souvenir = false; // visuel : supabase_flutter garde déjà la session
  bool _chargement = false;

  @override
  void dispose() {
    _identifiantCtrl.dispose();
    _motDePasseCtrl.dispose();
    super.dispose();
  }

  String _normaliserTelephone(String saisie) {
    final c = saisie.replaceAll(RegExp(r'[^0-9+]'), '');
    if (c.startsWith('+')) return c;
    if (c.length == 8) return '+216$c';
    if (c.startsWith('216')) return '+$c';
    return c;
  }

  Future<void> _seConnecter() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _chargement = true);

    final identifiant = _identifiantCtrl.text.trim();
    final motDePasse = _motDePasseCtrl.text;

    try {
      final auth = Supabase.instance.client.auth;
      if (identifiant.contains('@')) {
        await auth.signInWithPassword(email: identifiant, password: motDePasse);
      } else {
        await auth.signInWithPassword(
            phone: _normaliserTelephone(identifiant), password: motDePasse);
      }
      // Revient à la racine : le StreamBuilder de main.dart affiche l'espace.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      _message(_messageErreur(e));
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
      return 'Votre compte n\'est pas encore confirmé.';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'Trop de tentatives. Réessayez dans quelques minutes.';
    }
    return 'Connexion impossible : ${e.message}';
  }

  void _message(String texte) {
    if (!mounted) return;
    MessageApp.info(context, texte);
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
      onInscription: () => _ouvrir(const PageInscriptionClient()),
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
                  champAuth('Email ou numéro de téléphone', Icons.mail_outline),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Saisissez votre email ou téléphone'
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
            Row(
              children: [
                Checkbox(
                  value: _souvenir,
                  side: const BorderSide(color: _bleu, width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6)),
                  onChanged: (v) => setState(() => _souvenir = v ?? false),
                ),
                const Expanded(
                    child: Text('Se souvenir de moi',
                        style: TextStyle(color: _bleuFonce))),
                TextButton(
                  onPressed: () => _ouvrir(const PageMotDePasseOublie()),
                  child: const Text('Mot de passe oublié ?',
                      style: TextStyle(
                          color: _bleu, decoration: TextDecoration.underline)),
                ),
              ],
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