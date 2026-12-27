import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import 'animations.dart';
import 'inscription_medecin.dart';
import 'palette.dart';
import 'ui_auth.dart';

/// Connexion du médecin par e-mail et mot de passe (cahier §2.2).
class EcranSeConnecter extends StatefulWidget {
  const EcranSeConnecter({super.key});

  @override
  State<EcranSeConnecter> createState() => _EtatSeConnecter();
}

class _EtatSeConnecter extends State<EcranSeConnecter> {
  final _cle = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  bool _voir = false;
  bool _chargement = false;
  String? _erreur;
  String? _info;
  int _echecs = 0;
  DateTime? _verrou;

  @override
  void dispose() {
    _email.dispose();
    _mdp.dispose();
    super.dispose();
  }

  String _traduire(String m) {
    if (m.contains('Invalid login credentials')) {
      return 'E-mail ou mot de passe incorrect.';
    }
    if (m.contains('Email not confirmed')) {
      return "Adresse e-mail non confirmée. Vérifiez votre boîte mail.";
    }
    if (m.contains('For security purposes') || m.contains('rate limit')) {
      return 'Trop de tentatives. Patientez un instant puis réessayez.';
    }
    return m;
  }

  Future<void> _connecter() async {
    if (!_cle.currentState!.validate()) return;
    final v = _verrou;
    if (v != null && v.isAfter(DateTime.now())) {
      final reste = v.difference(DateTime.now()).inSeconds + 1;
      setState(() => _erreur =
          'Trop de tentatives échouées. Réessayez dans $reste s.');
      return;
    }
    setState(() {
      _chargement = true;
      _erreur = null;
      _info = null;
    });
    try {
      await supabase.auth.signInWithPassword(
          email: _email.text.trim(), password: _mdp.text);
      // La session change : l'application affiche l'espace correspondant au rôle.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthException catch (e) {
      _echecs++;
      if (_echecs >= 5) {
        // Blocage temporaire (cahier §2.2) : côté écran seulement.
        _verrou = DateTime.now().add(const Duration(seconds: 60));
        _echecs = 0;
      }
      if (mounted) setState(() => _erreur = _traduire(e.message));
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Erreur réseau, réessayez.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<void> _motDePasseOublie() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() {
        _info = null;
        _erreur = "Saisissez d'abord votre adresse e-mail ci-dessus.";
      });
      return;
    }
    try {
      await supabase.auth.resetPasswordForEmail(email);
      if (mounted) {
        setState(() {
          _erreur = null;
          _info = 'Un lien de réinitialisation a été envoyé à $email.';
        });
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _erreur = _traduire(e.message));
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Erreur réseau, réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.fond,
      body: Column(children: [
        const EnteteAuth(
            grand: true,
            titre: 'Bon retour, docteur',
            sousTitre: 'Connectez-vous à votre espace médecin'),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Apparition(
                  rang: 1,
                  child: Form(
                    key: _cle,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (_erreur != null) Bandeau(_erreur!, erreur: true),
                      if (_info != null) Bandeau(_info!),
                      ChampPro(
                        controleur: _email,
                        libelle: 'Adresse e-mail',
                        icone: Icons.mail_outline,
                        type: TextInputType.emailAddress,
                        validateur: (v) =>
                            (v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()))
                                ? 'Adresse e-mail invalide'
                                : null,
                      ),
                      ChampPro(
                        controleur: _mdp,
                        libelle: 'Mot de passe',
                        icone: Icons.lock_outline,
                        cache: !_voir,
                        validateur: (v) =>
                            (v == null || v.isEmpty) ? 'Champ obligatoire' : null,
                        suffixe: IconButton(
                          icon: Icon(
                              _voir ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              color: Pal.gris),
                          onPressed: () => setState(() => _voir = !_voir),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _motDePasseOublie,
                          child: const Text('Mot de passe oublié ?',
                              style: TextStyle(color: Pal.b4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      BoutonPlein(
                          texte: 'Se connecter',
                          chargement: _chargement,
                          onTap: _connecter),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Pas encore de compte ?',
                              style: TextStyle(color: Pal.gris)),
                          TextButton(
                            onPressed: () => Navigator.of(context)
                                .pushReplacement(
                                    routeDouce(const InscriptionMedecin())),
                            child: const Text('Créer un compte',
                                style: TextStyle(
                                    color: Pal.b4,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}