import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alerte_mot_de_passe.dart';
import 'composants_auth.dart';

/// Vrai pendant que [PageCodeEmail] change le mot de passe : l'espace client ne le redemande pas.
bool recuperationEnCours = false;

/// Échanges avec Supabase Auth ; remplacés dans les tests.
class ServiceCode {
  const ServiceCode();
  GoTrueClient get _auth => Supabase.instance.client.auth;

  Future<void> verifier(String email, String code, {required bool recuperation}) =>
      _auth.verifyOTP(email: email, token: code, type: recuperation ? OtpType.recovery : OtpType.signup);
  Future<void> renvoyer(String email, {required bool recuperation}) =>
      recuperation ? _auth.resetPasswordForEmail(email) : _auth.resend(type: OtpType.signup, email: email);
  Future<void> changerMotDePasse(String motDePasse) => _auth.updateUser(UserAttributes(password: motDePasse));
}

/// Code reçu par e-mail (cahier §2.1) : confirme un nouveau compte, ou permet de choisir un nouveau mot de passe.
class PageCodeEmail extends StatefulWidget {
  const PageCodeEmail({super.key, required this.email, this.recuperation = false, this.service = const ServiceCode()});
  final String email;
  final bool recuperation;
  final ServiceCode service;

  @override
  State<PageCodeEmail> createState() => _PageCodeEmailState();
}

class _PageCodeEmailState extends State<PageCodeEmail> {
  static const _attente = Duration(seconds: 60);

  final _cle = GlobalKey<FormState>();
  final _code = TextEditingController(), _mdp = TextEditingController();
  bool _cache = true, _chargement = false, _renvoi = false;

  /// Un code ne sert qu'une fois : s'il est accepté mais que le mot de passe est refusé, on ne le renvoie pas.
  bool _codeAccepte = false;
  DateTime _dernierEnvoi = DateTime.now();

  @override
  void initState() {
    super.initState();
    recuperationEnCours = widget.recuperation;
  }

  @override
  void dispose() {
    recuperationEnCours = false;
    _code.dispose();
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (_chargement || !_cle.currentState!.validate()) return;
    setState(() => _chargement = true);
    try {
      if (!_codeAccepte) {
        await widget.service.verifier(widget.email, _code.text.trim(), recuperation: widget.recuperation);
        _codeAccepte = true;
      }
      if (widget.recuperation) await widget.service.changerMotDePasse(_mdp.text);
      if (!mounted) return;
      if (widget.recuperation) {
        await alerteMotDePasseModifie(context);
        if (!mounted) return;
      } else {
        afficherMessage(context, 'E-mail confirmé. Bienvenue !');
      }
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      if (mounted) afficherMessage(context, _texte(e));
    } catch (e) {
      debugPrint('Code : $e');
      if (mounted) afficherMessage(context, 'Vérification impossible. Vérifiez votre réseau.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  String _texte(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('rate') || m.contains('seconds')) return 'Trop de demandes. Réessayez dans quelques minutes.';
    if (m.contains('should be different')) return 'Choisissez un mot de passe différent de l’ancien.';
    if (m.contains('password')) return 'Mot de passe refusé. Choisissez-en un plus long.';
    if (m.contains('expired') || m.contains('invalid')) return 'Code incorrect ou expiré. Vérifiez-le ou demandez-en un autre.';
    return 'Vérification impossible. Réessayez.';
  }

  Future<void> _renvoyer() async {
    final reste = _attente - DateTime.now().difference(_dernierEnvoi);
    if (reste > Duration.zero) {
      afficherMessage(context, 'Attendez ${reste.inSeconds + 1} s avant de demander un autre code.');
      return;
    }
    setState(() => _renvoi = true);
    try {
      await widget.service.renvoyer(widget.email, recuperation: widget.recuperation);
      _dernierEnvoi = DateTime.now();
      if (mounted) afficherMessage(context, 'Un nouveau code vient d’être envoyé.');
    } on AuthException catch (e) {
      if (mounted) afficherMessage(context, _texte(e));
    } catch (e) {
      debugPrint('Renvoi du code : $e');
      if (mounted) afficherMessage(context, 'Envoi impossible. Vérifiez votre réseau.');
    } finally {
      if (mounted) setState(() => _renvoi = false);
    }
  }

  @override
  Widget build(BuildContext context) => CadreAuth(
        ligne1: widget.recuperation ? 'Nouveau' : 'Confirmez',
        ligne2: widget.recuperation ? 'mot de passe' : 'votre e-mail',
        description: 'Saisissez le code reçu par e-mail.',
        enfant: Form(
          key: _cle,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              widget.recuperation ? 'Si un compte existe pour ${widget.email}, un code vient d’y être envoyé.' : 'Un code vient d’être envoyé à ${widget.email}.',
              textAlign: TextAlign.center,
              style: const TextStyle(height: 1.4, color: authBleuFonce),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _code,
              autofocus: true,
              readOnly: _codeAccepte,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              textInputAction: widget.recuperation ? TextInputAction.next : TextInputAction.done,
              onFieldSubmitted: (_) => widget.recuperation ? null : _valider(),
              style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w700, color: authBleuFonce),
              decoration: champAuth('Code reçu', Icons.pin_outlined).copyWith(hintStyle: const TextStyle(fontSize: 16, letterSpacing: 0, fontWeight: FontWeight.w400, color: Color(0xFF7B8CA8))),
              validator: (v) => (v ?? '').trim().length < 6 ? 'Saisissez le code complet' : null,
            ),
            if (widget.recuperation) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _mdp,
                obscureText: _cache,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) => _valider(),
                decoration: champAuth(
                  'Nouveau mot de passe',
                  Icons.lock_outline,
                  suffixe: IconButton(
                    tooltip: _cache ? 'Afficher' : 'Masquer',
                    icon: Icon(_cache ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: authBleu),
                    onPressed: () => setState(() => _cache = !_cache),
                  ),
                ).copyWith(helperText: 'Au moins 8 caractères'),
                validator: (v) => (v ?? '').length < 8 ? 'Au moins 8 caractères' : null,
              ),
            ],
            const SizedBox(height: 20),
            BoutonPrincipal(texte: widget.recuperation ? 'Changer le mot de passe' : 'Confirmer', chargement: _chargement, onPressed: _valider),
            const SizedBox(height: 8),
            TextButton(onPressed: _renvoi || _codeAccepte ? null : _renvoyer, child: Text(_renvoi ? 'Envoi…' : 'Renvoyer un code', style: const TextStyle(color: authBleu))),
            const Text('Pensez à regarder dans les courriers indésirables.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: authBleuFonce)),
          ]),
        ),
      );
}
