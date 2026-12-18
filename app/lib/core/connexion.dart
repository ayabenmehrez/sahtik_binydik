import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase.dart';

class EcranConnexion extends StatefulWidget {
  const EcranConnexion({super.key});

  @override
  State<EcranConnexion> createState() => _EcranConnexionState();
}

class _EcranConnexionState extends State<EcranConnexion> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  final _nom = TextEditingController();
  final _prenom = TextEditingController();
  final _telephone = TextEditingController();
  bool _inscription = false;
  bool _chargement = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _nom.dispose();
    _prenom.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _chargement = true;
      _message = null;
    });
    try {
      if (_inscription) {
        final r = await supabase.auth.signUp(
          email: _email.text.trim(),
          password: _motDePasse.text,
          data: {
            'nom': _nom.text.trim(),
            'prenom': _prenom.text.trim(),
            'telephone': _telephone.text.trim(),
            'langue': 'fr',
          },
        );
        if (r.session == null && mounted) {
          setState(() => _message =
              'Compte créé. Vérifiez votre boîte e-mail pour confirmer votre adresse.');
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _motDePasse.text,
        );
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Erreur réseau, réessayez.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  String? _obligatoire(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('HealthConnect',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 24),
                  if (_inscription) ...[
                    TextFormField(
                      controller: _prenom,
                      decoration: const InputDecoration(labelText: 'Prénom'),
                      validator: _obligatoire,
                    ),
                    TextFormField(
                      controller: _nom,
                      decoration: const InputDecoration(labelText: 'Nom'),
                      validator: _obligatoire,
                    ),
                    TextFormField(
                      controller: _telephone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Téléphone (+216…)'),
                      validator: _obligatoire,
                    ),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    validator: (v) => (v == null || !v.contains('@'))
                        ? 'E-mail invalide'
                        : null,
                  ),
                  TextFormField(
                    controller: _motDePasse,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: 'Mot de passe'),
                    validator: (v) => (v == null || v.length < 8)
                        ? '8 caractères minimum'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_message!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
                  FilledButton(
                    onPressed: _chargement ? null : _valider,
                    child: _chargement
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_inscription ? 'Créer mon compte' : 'Se connecter'),
                  ),
                  TextButton(
                    onPressed: _chargement
                        ? null
                        : () => setState(() {
                              _inscription = !_inscription;
                              _message = null;
                            }),
                    child: Text(_inscription
                        ? 'J\'ai déjà un compte'
                        : 'Créer un compte client'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}