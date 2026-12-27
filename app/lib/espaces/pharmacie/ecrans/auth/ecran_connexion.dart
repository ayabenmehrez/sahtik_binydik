import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/cadre_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/habillage_pharmacie.dart';
import 'ecran_identite.dart';
import 'ecran_mot_de_passe_oublie.dart';
import 'ecran_telecharger_app.dart';
import 'ecran_verification_otp.dart';
import 'entree_pharmacien.dart';
import 'validateurs.dart';
import '../../widgets/message_pharmacie.dart';

/// Connexion. Le rôle réel est lu dans profiles.role : le choix de
/// l'utilisateur n'est jamais une preuve.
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
    ScaffoldMessenger.of(context).showSnackBar(messagePharmacie(texte));
  }

  /// Ouvre [page] juste au-dessus de la première page de l'app, qu'on garde
  /// pour pouvoir y revenir à la déconnexion.
  void _aller(Widget page) {
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => page), (r) => r.isFirst);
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
          .select('role')
          .eq('id', user.id)
          .single();
      final role = profil['role'] as String?;
      if (!mounted) return;

      if (role == 'pharmacien') {
        // La première page de l'app affiche déjà l'espace pharmacien
        // dès que la session est ouverte : il suffit d'y revenir.
        Navigator.of(context).popUntil((r) => r.isFirst);
      } else if (role == 'client') {
        // Compte pas encore vérifié : l'inscription pro se fait sur mobile.
        if (kIsWeb) {
          await client.auth.signOut();
          _aller(const EcranTelechargerApp(profession: 'pharmacien'));
        } else {
          _aller(const EcranIdentite());
        }
      } else {
        await client.auth.signOut();
        _message('Ce compte n\'est pas un compte pharmacien.');
      }
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed') {
        _message('Adresse non confirmée : vérifiez le code reçu par e-mail.');
        // Inscription interrompue avant le code : on la reprend à cette étape.
        final email = _email.text.trim();
        if (!kIsWeb && mounted) {
          Supabase.instance.client.auth
              .resend(type: OtpType.signup, email: email)
              .then((_) {}, onError: (_) {}); // un code récent reste valable
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => EcranVerificationOtp(email: email)));
        }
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
    return Theme(
      data: themePharmacie(),
      child: CadrePharmacie(
        formulaire: true,
        retour: true,
        carte: CarteAccueil(
          bulle: 'Bonjour ! 👋',
          child: Form(
            key: _cle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Bon retour !',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: encrePharmacie)),
                const SizedBox(height: 6),
                const Text('Votre officine vous attend.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: CouleursPharmacie.texteDoux)),
                const SizedBox(height: 22),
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
                  onValider: _enCours ? null : _connecter,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Saisissez votre mot de passe'
                      : null,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const EcranMotDePasseOublie())),
                    child: const Text('Mot de passe oublié ?',
                        style: TextStyle(color: sarcellePharmacie)),
                  ),
                ),
                const SizedBox(height: 4),
                BoutonPharmacie(
                    texte: 'Se connecter',
                    icone: Icons.arrow_forward_rounded,
                    enCours: _enCours,
                    onPressed: _connecter),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Pas encore de compte ?'),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const EntreePharmacien())),
                      child: const Text('Créer un compte',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: sarcellePharmacie)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}