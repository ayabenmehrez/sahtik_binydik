import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'composants_auth.dart';
import 'page_code_email.dart';

class PageMotDePasseOublie extends StatefulWidget {
  const PageMotDePasseOublie({super.key});

  @override
  State<PageMotDePasseOublie> createState() => _PageMotDePasseOublieState();
}

class _PageMotDePasseOublieState extends State<PageMotDePasseOublie> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  bool _chargement = false;
  bool _envoye = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
  if (!_formKey.currentState!.validate()) return;

  setState(() => _chargement = true);

  try {
    await Supabase.instance.client.auth.resetPasswordForEmail(
      _emailCtrl.text.trim(),
    );

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => PageCodeEmail(
          email: _emailCtrl.text.trim(),
          recuperation: true,
        ),
      ),
    );
  } on AuthException catch (e) {
    if (mounted) {
      afficherMessage(
        context,
        e.message.toLowerCase().contains('rate')
            ? 'Trop de demandes. Réessayez dans quelques minutes.'
            : 'Envoi impossible : ${e.message}',
      );
    }
  } catch (_) {
    if (mounted) {
      afficherMessage(context, 'Envoi impossible. Vérifiez votre réseau.');
    }
  } finally {
    if (mounted) setState(() => _chargement = false);
  }
}
  @override
  Widget build(BuildContext context) {
    return CadreAuth(
      ligne1: 'Mot de passe',
      ligne2: 'oublié ?',
      description: 'Recevez un code de vérification\npar email.',
      enfant: _envoye
          ? Column(
              children: [
                const Icon(Icons.mark_email_read_outlined,
                    color: authBleu, size: 56),
                const SizedBox(height: 12),
                const Text(
                  'Si un compte existe pour cet email, un lien de '
                  'réinitialisation vient d\'être envoyé.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Retour à la connexion',
                      style: TextStyle(color: authBleu)),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    onFieldSubmitted: (_) => _envoyer(),
                    decoration: champAuth('Email', Icons.mail_outline),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                          ? null
                          : 'Saisissez un email valide';
                    },
                  ),
                  const SizedBox(height: 20),
                  BoutonPrincipal(
                      texte: 'Envoyer le lien',
                      chargement: _chargement,
                      onPressed: _envoyer),
                ],
              ),
            ),
    );
  }
}