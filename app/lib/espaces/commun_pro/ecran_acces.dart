import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import 'animations.dart';
import 'inscription_medecin.dart';
import 'logo_sa7tik.dart';
import 'palette.dart';
import 'ui_auth.dart';

/// Écran de connexion de l'espace médecin (cahier §2.2),
/// avec accès à la création de compte.
class EcranAcces extends StatefulWidget {
  const EcranAcces({super.key});

  @override
  State<EcranAcces> createState() => _EtatAcces();
}

class _EtatAcces extends State<EcranAcces> {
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

  static final _reEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String _traduire(String m) {
    if (m.contains('Invalid login credentials')) {
      return 'E-mail ou mot de passe incorrect.';
    }
    if (m.contains('Email not confirmed')) {
      return 'Adresse e-mail non confirmée. Vérifiez votre boîte mail.';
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
      setState(() => _erreur = 'Trop de tentatives échouées. Réessayez dans $reste s.');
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
      // La session change : l'application ouvre l'espace du rôle.
    } on AuthException catch (e) {
      _echecs++;
      if (_echecs >= 5) {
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
    if (!_reEmail.hasMatch(email)) {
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
      body: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 900) {
          return Row(children: [
            Expanded(flex: 11, child: _hero()),
            Expanded(
              flex: 10,
              child: Container(
                color: Pal.fond,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Apparition(rang: 1, child: _carte()),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }
        return Stack(children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Pal.b4, Pal.b6, Pal.b8],
                ),
              ),
            ),
          ),
          const Positioned(
              top: -70,
              right: -70,
              child: Flottant(taille: 240, couleur: Color(0x1465B6E4), secondes: 9)),
          const Positioned(
              bottom: -60,
              left: -60,
              child: Flottant(taille: 200, couleur: Color(0x14FFFFFF), secondes: 11)),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Apparition(
                        rang: 0, child: LogoSa7tik(taille: 54, clair: true, arabe: true)),
                    const SizedBox(height: 24),
                    Apparition(rang: 1, child: _carte()),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _hero() {
    Widget atout(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(i, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Text(t, style: const TextStyle(color: Colors.white, fontSize: 15)),
          ]),
        );

    return Stack(children: [
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Pal.b4, Pal.b6, Pal.b8],
            ),
          ),
        ),
      ),
      const Positioned(
          top: -90,
          right: -90,
          child: Flottant(taille: 320, couleur: Color(0x1465B6E4), secondes: 9)),
      const Positioned(
          bottom: -80,
          left: -60,
          child: Flottant(taille: 260, couleur: Color(0x14FFFFFF), secondes: 11)),
      Padding(
        padding: const EdgeInsets.all(48),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Apparition(
              rang: 0, child: LogoSa7tik(taille: 64, clair: true, arabe: true)),
          const Spacer(),
          Apparition(
            rang: 1,
            child: Text('Espace Médecin',
                style: GoogleFonts.poppins(
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.1)),
          ),
          const SizedBox(height: 12),
          const Apparition(
            rang: 2,
            child: Text(
                'Accédez à votre espace professionnel\nen toute sécurité.',
                style: TextStyle(color: Pal.b0, fontSize: 17, height: 1.4)),
          ),
          const SizedBox(height: 32),
          Apparition(
            rang: 3,
            child: Column(children: [
              atout(Icons.verified_user_outlined, 'Comptes de médecins vérifiés'),
              atout(Icons.event_available_outlined, 'Rendez-vous et disponibilités centralisés'),
              atout(Icons.folder_shared_outlined, 'Dossiers patients en lecture sécurisée'),
            ]),
          ),
          const Spacer(),
          Text('Ensemble pour une meilleure santé',
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: Colors.white.withValues(alpha: 0.85))),
        ]),
      ),
    ]);
  }

  Widget _carte() {
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
              color: Pal.b6.withValues(alpha: 0.18),
              blurRadius: 40,
              offset: const Offset(0, 16)),
        ],
      ),
      child: Form(
        key: _cle,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const LogoSa7tik(
  taille: 64,
  seulIcone: true,
),
          const SizedBox(height: 14),
          Text('Connexion',
              style: GoogleFonts.poppins(
                  fontSize: 26, fontWeight: FontWeight.w700, color: Pal.b8)),
          const SizedBox(height: 4),
          const Text('Connectez-vous à votre espace médecin',
              style: TextStyle(color: Pal.gris)),
          const SizedBox(height: 22),
          if (_erreur != null) Bandeau(_erreur!, erreur: true),
          if (_info != null) Bandeau(_info!),
          ChampPro(
            controleur: _email,
            libelle: 'Adresse e-mail',
            icone: Icons.mail_outline,
            type: TextInputType.emailAddress,
            validateur: (v) => (v == null || !_reEmail.hasMatch(v.trim()))
                ? 'Adresse e-mail invalide'
                : null,
          ),
          ChampPro(
            controleur: _mdp,
            libelle: 'Mot de passe',
            icone: Icons.lock_outline,
            cache: !_voir,
            validateur: (v) => (v == null || v.isEmpty) ? 'Champ obligatoire' : null,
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
                  style: TextStyle(color: Pal.b4, fontSize: 13)),
            ),
          ),
          const SizedBox(height: 4),
          BoutonPlein(
              texte: 'Se connecter  →',
              chargement: _chargement,
              onTap: _connecter),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(child: Divider(color: Pal.b1)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('Ou', style: TextStyle(color: Pal.gris)),
            ),
            const Expanded(child: Divider(color: Pal.b1)),
          ]),
          const SizedBox(height: 16),
          Presse(
            onTap: () => Navigator.of(context)
                .push(routeDouce(const InscriptionMedecin())),
            child: Container(
              height: 54,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Pal.b4, width: 1.5),
              ),
              child: const Text('Créer un compte médecin',
                  style: TextStyle(
                      color: Pal.b4, fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ),
        ]),
      ),
    );
  }
}