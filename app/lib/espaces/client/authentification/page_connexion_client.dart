import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'composants_auth.dart';
import 'page_inscription_client.dart';
import 'page_mot_de_passe_oublie.dart';

const Color _bleu = Color(0xFF0B3A8C);
const Color _bleuFonce = Color(0xFF0A2A66);
const Color _bleuVif = Color(0xFF2F7BD6);
const Color _bordure = Color(0xFFC9D8F0);

// Images optionnelles (à déposer dans assets/images/ et déclarer dans pubspec.yaml).
// Tant qu'elles n'existent pas, des illustrations de remplacement s'affichent.
const String _assetLogo = 'assets/images/logo_sa7tik.png';
const String _assetHero = 'assets/images/login_hero.png';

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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }

  void _ouvrir(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  InputDecoration _champ(String hint, IconData icone, {Widget? suffixe}) {
    OutlineInputBorder bordure(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide(color: c, width: 1.2),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF7B8CA8), fontSize: 16),
      prefixIcon: Icon(icone, color: _bleuFonce, size: 28),
      suffixIcon: suffixe,
      filled: true,
      fillColor: const Color(0xFFF1F6FE),
      contentPadding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      border: bordure(_bordure),
      enabledBorder: bordure(_bordure),
      focusedBorder: bordure(_bleu),
      errorBorder: bordure(Colors.red),
      focusedErrorBorder: bordure(Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FondAuth(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    _entete(),
                    const SizedBox(height: 14),
                    _carte(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- En-tête : marque, bienvenue, illustration, langue ----------

  Widget _entete() {
    return SizedBox(
      height: 330,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
              right: -18, top: 150, width: 300, height: 169, child: PhotoMainsAuth()),
          const Positioned(right: 110, top: 52, child: CoeurPulseAuth()),
          // Sélecteur de langue (visuel pour l'instant)
          Positioned(
            right: 0,
            top: 0,
            child: GestureDetector(
              onTap: () => _message('Choix de la langue : bientôt disponible.'),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A0B3A8C), blurRadius: 8)
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.language, size: 20, color: _bleuFonce),
                    SizedBox(width: 6),
                    Text('FR',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: _bleuFonce)),
                    Icon(Icons.keyboard_arrow_down,
                        size: 20, color: _bleuFonce),
                  ],
                ),
              ),
            ),
          ),
          // Textes à gauche
          Positioned.fill(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: Image.asset(
                        _assetLogo,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.favorite,
                            size: 62,
                            color: _bleuVif),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sa7tik',
                            style: TextStyle(
                                fontSize: 32,
                                height: 1.0,
                                fontWeight: FontWeight.w800,
                                color: _bleuFonce)),
                        Text('binydik',
                            style: TextStyle(
                                fontSize: 32,
                                height: 1.05,
                                fontWeight: FontWeight.w800,
                                color: _bleuFonce)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Text('Votre santé, notre priorité',
                      style: TextStyle(
                          fontStyle: FontStyle.italic,
                          fontSize: 14,
                          color: _bleuFonce)),
                ),
                const SizedBox(height: 26),
                const Text('Bienvenue',
                    style: TextStyle(
                        fontSize: 38,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: _bleuFonce)),
                const SizedBox(height: 2),
                const Text('Cher Patient !',
                    style: TextStyle(
                        fontSize: 34,
                        height: 1.1,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w500,
                        color: _bleuVif)),
                const SizedBox(height: 8),
                const Text(
                    'Accédez à votre espace personnel\npour gérer votre santé en toute simplicité.',
                    style: TextStyle(
                        fontStyle: FontStyle.italic,
                        fontSize: 14,
                        color: _bleuFonce)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Carte ----------

  Widget _carte() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(34),
        border: Border.all(color: const Color(0xFFFFFFFF), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x1F0B3A8C), blurRadius: 28, offset: Offset(0, 10))
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            _onglets(),
            const SizedBox(height: 18),
            TextFormField(
              controller: _identifiantCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration:
                  _champ('Email ou numéro de téléphone', Icons.mail_outline),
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
              decoration: _champ(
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
            _boutonConnexion(),
          ],
        ),
      ),
    );
  }

  Widget _onglets() {
    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF1FC),
        borderRadius: BorderRadius.circular(31),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: Container(
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(31),
                  right: Radius.circular(40),
                ),
                gradient: LinearGradient(colors: [_bleuFonce, Color(0xFF1450B8)]),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person, color: Colors.white, size: 28),
                  SizedBox(width: 10),
                  Text('Connexion',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 10,
            child: InkWell(
              borderRadius: BorderRadius.circular(31),
              onTap: () => _ouvrir(const PageInscriptionClient()),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person_add_alt_1, color: _bleuFonce, size: 26),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text('Créer un compte',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: _bleuFonce,
                            fontSize: 17,
                            fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _boutonConnexion() {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(31),
          gradient: const LinearGradient(
              colors: [_bleuFonce, Color(0xFF1450B8)]),
          boxShadow: const [
            BoxShadow(
                color: Color(0x550B3A8C), blurRadius: 14, offset: Offset(0, 6))
          ],
        ),
        child: ElevatedButton(
          onPressed: _chargement ? null : _seConnecter,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(31)),
          ),
          child: _chargement
              ? const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                      strokeWidth: 3, color: Colors.white))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Se connecter',
                        style: TextStyle(
                            fontSize: 21, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 14),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.arrow_forward, color: _bleuFonce),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}