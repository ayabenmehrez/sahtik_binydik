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
      if (mounted)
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
              : 'Envoi impossible. Réessayez.',
        );
      }
    } catch (_) {
      if (mounted)
        afficherMessage(context, 'Envoi impossible. Vérifiez votre réseau.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CadreAuth(
      ligne1: 'Mot de passe',
      ligne2: 'oublié ?',
      description: 'Recevez un code par e-mail,\npuis choisissez un nouveau mot de passe.',
      enfant: Form(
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
              texte: 'Recevoir un code',
              chargement: _chargement,
              onPressed: _envoyer,
            ),
          ],
        ),
      ),
    );
  }
}
