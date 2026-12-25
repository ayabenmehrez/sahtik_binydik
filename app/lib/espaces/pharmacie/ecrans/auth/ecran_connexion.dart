import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/cadre_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/habillage_pharmacie.dart';
import '../../pharmacie_accueil.dart';
import 'ecran_identite.dart';
import 'ecran_mot_de_passe_oublie.dart';
import 'ecran_telecharger_app.dart';
import 'entree_pharmacien.dart';
import 'validateurs.dart';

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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  /// Remplace toutes les pages par [page] (retour impossible vers la connexion).
  void _aller(Widget page) {
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => page), (r) => false);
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
        _aller(const PharmacieAccueil());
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

  Future<void> _google() async {
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo:
            kIsWeb ? Uri.base.origin : 'io.supabase.flutter://login-callback/',
      );
    } on AuthException catch (e) {
      _message('Google : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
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
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('ou',
                          style:
                              TextStyle(color: CouleursPharmacie.texteDoux)),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 54,
                  child: OutlinedButton.icon(
                    onPressed: _google,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 32),
                    label: const Text('Continuer avec Google',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: encrePharmacie,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: sarcellePharmacie, width: 1.2),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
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