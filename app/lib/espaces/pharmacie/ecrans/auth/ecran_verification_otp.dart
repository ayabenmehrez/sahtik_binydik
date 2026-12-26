import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/page_auth.dart';
import 'ecran_identite.dart';
import '../../widgets/message_pharmacie.dart';

/// Écran 3 : saisie du code à 6 chiffres envoyé par e-mail.
class EcranVerificationOtp extends StatefulWidget {
  const EcranVerificationOtp({super.key, required this.email});

  final String email;

  @override
  State<EcranVerificationOtp> createState() => _EcranVerificationOtpState();
}

class _EcranVerificationOtpState extends State<EcranVerificationOtp> {
  static const _longueur = 6;
  static const _delaiRenvoi = 60;

  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _minuteur;
  int _reste = _delaiRenvoi;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
    _focus.addListener(() => setState(() {}));
    _demarrerMinuteur();
  }

  void _demarrerMinuteur() {
    _minuteur?.cancel();
    setState(() => _reste = _delaiRenvoi);
    _minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_reste <= 1) t.cancel();
      if (mounted) setState(() => _reste = _reste - 1);
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _chrono =>
      '${(_reste ~/ 60).toString().padLeft(2, '0')}:${(_reste % 60).toString().padLeft(2, '0')}';

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(messagePharmacie(texte));
  }

  Future<void> _verifier() async {
    setState(() => _enCours = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: widget.email,
        token: _code.text,
      );
      if (!mounted) return;
      _message('E-mail vérifié. Complétez maintenant votre identité.');
      // On ne revient plus au code : il ne sert qu'une fois.
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EcranIdentite()),
          (route) => route.isFirst);
    } on AuthException catch (e) {
      _message('Code refusé : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _renvoyer() async {
    try {
      await Supabase.instance.client.auth
          .resend(type: OtpType.signup, email: widget.email);
      _demarrerMinuteur();
      _message('Un nouveau code a été envoyé.');
    } on AuthException catch (e) {
      _message('Erreur : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
    }
  }

  Widget _case(int i) {
    final texte = _code.text;
    final rempli = i < texte.length;
    final actif = _focus.hasFocus && i == texte.length.clamp(0, _longueur - 1);
    return Container(
      width: 46,
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: actif ? CouleursPharmacie.vert : CouleursPharmacie.bordure,
          width: actif ? 2 : 1,
        ),
      ),
      child: Text(rempli ? texte[i] : '',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageAuth(
      retour: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Vérifiez votre e-mail',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 24),
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.8),
                shape: BoxShape.circle,
                border: Border.all(color: CouleursPharmacie.bordure),
              ),
              child: const Icon(Icons.mark_email_read_rounded,
                  size: 48, color: CouleursPharmacie.vert),
            ),
          ),
          const SizedBox(height: 20),
          Text('Entrez le code à $_longueur chiffres envoyé à\n${widget.email}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: CouleursPharmacie.texteDoux)),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: _focus.requestFocus,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Les cases rétrécissent si l'écran est étroit.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _longueur; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        _case(i),
                      ],
                    ],
                  ),
                ),
                // Champ réel, invisible : gère clavier, collage et suppression.
                Positioned.fill(
                  child: Opacity(
                    opacity: 0,
                    child: TextField(
                      controller: _code,
                      focusNode: _focus,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(_longueur),
                      ],
                      enableInteractiveSelection: false,
                      decoration: const InputDecoration(counterText: ''),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: _reste > 0
                ? Text('Renvoyer le code dans $_chrono',
                    style: const TextStyle(color: CouleursPharmacie.texteDoux))
                : TextButton(
                    onPressed: _renvoyer,
                    child: const Text('Renvoyer le code',
                        style: TextStyle(color: CouleursPharmacie.vert)),
                  ),
          ),
          const SizedBox(height: 16),
          BoutonPharmacie(
            texte: 'Vérifier',
            enCours: _enCours,
            onPressed: _code.text.length == _longueur ? _verifier : null,
          ),
        ],
      ),
    );
  }
}