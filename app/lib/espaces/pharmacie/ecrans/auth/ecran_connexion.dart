import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/page_auth.dart';
import 'ecran_identite.dart';
import 'validateurs.dart';

/// Écran 4 : connexion par e-mail et mot de passe.
class EcranConnexion extends StatefulWidget {
  const EcranConnexion({super.key});

  @override
  State<EcranConnexion> createState() => _EcranConnexionState();
}

class _EcranConnexionState extends State<EcranConnexion> {
  final _cle = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _email.dispose();
    _mdp.dispose();
    super.dispose();
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<void> _connecter() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      final client = Supabase.instance.client;
      final res = await client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _mdp.text,
      );
      final user = res.user;
      if (user == null) {
        _message('Connexion impossible.');
        return;
      }

      // On liste toujours les colonnes (jamais select *).
      final profil = await client
          .from('profiles')
          .select('role, identite_verifiee')
          .eq('id', user.id)
          .single();
      final role = profil['role'] as String?;

      if (!mounted) return;
      if (role == 'client') {
        // Compte tout juste créé : il doit passer par la vérification d'identité.
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const EcranIdentite()));
      } else {
        // TODO : pharmacien -> tableau de bord.
        _message('Connecté. Rôle : $role');
      }
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed') {
        _message('Adresse non confirmée : vérifiez le code reçu par e-mail.');
      } else if (e.code == 'invalid_credentials') {
        _message('E-mail ou mot de passe incorrect.');
      } else {
        _message('Erreur : ${e.message}');
      }
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageAuth(
      retour: true,
      child: Form(
        key: _cle,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Bon retour',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Connectez-vous à PharmaConnect',
                textAlign: TextAlign.center,
                style: TextStyle(color: CouleursPharmacie.texteDoux)),
            const SizedBox(height: 28),
            ChampPharmacie(
              hint: 'Adresse e-mail',
              icone: Icons.mail_outline_rounded,
              controller: _email,
              type: TextInputType.emailAddress,
              validator: validerEmail,
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
              hint: 'Mot de passe',
              icone: Icons.lock_outline_rounded,
              controller: _mdp,
              motDePasse: true,
              action: TextInputAction.done,
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Saisissez votre mot de passe' : null,
            ),
            const SizedBox(height: 24),
            BoutonPharmacie(
                texte: 'Se connecter', enCours: _enCours, onPressed: _connecter),
          ],
        ),
      ),
    );
  }
}