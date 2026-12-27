import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/message_app.dart';
import '../../../core/supabase.dart';
import '../../pharmacie/ecrans/auth/validateurs.dart';
import '../theme/theme_infirmier.dart';
import '../widgets/composants.dart';
import 'ecran_identite_infirmier.dart';

const _encre = Color(0xFF1B1035), _bordeaux = Color(0xFF7A0C25), _vif = Color(0xFFC20E3A);

enum _Mode { connexion, inscription, verification, oubli }

class PageConnexionInfirmier extends StatefulWidget {
  const PageConnexionInfirmier({super.key});
  @override
  State<PageConnexionInfirmier> createState() => _Etat();
}

class _Etat extends State<PageConnexionInfirmier> {
  final form = GlobalKey<FormState>();
  final champs = <String, TextEditingController>{};
  _Mode mode = _Mode.connexion;
  bool cache = true, charge = false, codeEnvoye = false;
  int etape = 0;
  int attente = 0; // secondes avant de pouvoir renvoyer un code
  Timer? minuteur;

  TextEditingController _c(String k) => champs.putIfAbsent(k, TextEditingController.new);
  String _v(String k) => _c(k).text.trim();

  @override
  void dispose() {
    minuteur?.cancel();
    for (final c in champs.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _changer(_Mode m) => setState(() {
        mode = m;
        codeEnvoye = false;
        etape = 0;
        _c('mdp').clear();
        _c('mdp2').clear();
        _c('code').clear();
      });

  void _decompter() {
    minuteur?.cancel();
    setState(() => attente = 60);
    minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || attente <= 1) t.cancel();
      if (mounted) setState(() => attente--);
    });
  }

  Future<void> _renvoyer(BuildContext c) async {
    try {
      if (mode == _Mode.oubli) {
        await supabase.auth.resetPasswordForEmail(_v('email'));
      } else {
        await supabase.auth.resend(type: OtpType.signup, email: _v('email'));
      }
      if (!mounted) return;
      _decompter();
      if (c.mounted) _dire(c, 'Un nouveau code a été envoyé.', TypeMessage.succes);
    } on AuthException catch (e) {
      if (c.mounted) _dire(c, _erreurAuth(e));
    } catch (_) {
      if (c.mounted) _dire(c, 'Opération impossible. Vérifiez votre réseau.');
    }
  }

  String _erreurAuth(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Email ou mot de passe incorrect.';
    if (m.contains('not confirmed')) return 'Confirmez d’abord votre email.';
    if (m.contains('expired') || m.contains('invalid') && m.contains('token')) return 'Code incorrect ou expiré.';
    if (m.contains('rate limit') || m.contains('security purposes') || m.contains('too many')) return 'Trop de tentatives. Patientez un instant.';
    if (m.contains('different from the old')) return 'Choisissez un mot de passe différent de l’ancien.';
    if (m.contains('already registered')) return 'Un compte existe déjà avec cet email.';
    return e.message;
  }

  /// La page est posée au-dessus de la racine, qui suit la session.
  void _fermer(BuildContext c) {
    if (c.mounted) Navigator.of(c).popUntil((r) => r.isFirst);
  }

  void _dire(BuildContext c, String t, [TypeMessage type = TypeMessage.erreur]) => MessageApp.afficher(c, t, type);

  Future<void> _valider(BuildContext c) async {
    if (!form.currentState!.validate()) return;
    if (mode == _Mode.inscription && etape < 1) {
      setState(() => etape++);
      return;
    }
    setState(() => charge = true);
    final auth = supabase.auth;
    final navigateur = Navigator.of(c);
    try {
      switch (mode) {
        case _Mode.connexion:
          final r = await auth.signInWithPassword(email: _v('email'), password: _c('mdp').text);
          final profil = await supabase.from('profiles').select('role').eq('id', r.user!.id).single();
          // Un compte client sans inscription infirmier en cours n'a rien à faire ici
          if (profil['role'] == 'client' && r.user!.userMetadata?['role_demande'] != 'infirmier' && c.mounted) {
            await auth.signOut();
            if (c.mounted) _dire(c, 'Ce compte n’est pas un compte infirmier. Utilisez l’espace client.');
          } else {
            _fermer(c);
          }
        case _Mode.inscription:
          // Le rôle reste « client » : il n'est attribué qu'après la vérification CIN / diplôme
          final r = await auth.signUp(email: _v('email'), password: _c('mdp').text, data: {
            'prenom': _v('prenom'),
            'nom': _v('nom'),
            'telephone': _v('tel'),
            'role_demande': 'infirmier',
            'langue': 'fr',
          });
          if (r.session != null) {
            // Confirmation e-mail désactivée dans Supabase : on passe directement à l'identité
            navigateur.popUntil((route) => route.isFirst);
          } else if (r.user?.identities?.isEmpty ?? false) {
            if (c.mounted) _dire(c, 'Un compte existe déjà avec cet email.');
          } else if (mounted) {
            _changer(_Mode.verification);
            _decompter();
          }
        case _Mode.verification:
          await auth.verifyOTP(type: OtpType.signup, email: _v('email'), token: _v('code'));
          navigateur.popUntil((route) => route.isFirst);
        case _Mode.oubli:
          if (!codeEnvoye) {
            await auth.resetPasswordForEmail(_v('email'));
            if (mounted) {
              setState(() => codeEnvoye = true);
              _decompter();
            }
          } else {
            // Le code n'est utilisable qu'une fois : après une erreur sur le mot de passe, la session reste ouverte
            if (auth.currentSession == null) await auth.verifyOTP(email: _v('email'), token: _v('code'), type: OtpType.recovery);
            await auth.updateUser(UserAttributes(password: _c('mdp').text));
            await auth.signOut();
            if (c.mounted) _dire(c, 'Mot de passe modifié. Connectez-vous.', TypeMessage.succes);
            if (mounted) _changer(_Mode.connexion);
          }
      }
    } on AuthException catch (e) {
      if (mode == _Mode.connexion && e.message.toLowerCase().contains('not confirmed') && mounted) {
        // Inscription interrompue avant le code : on reprend à cette étape
        _changer(_Mode.verification);
        if (c.mounted) await _renvoyer(c);
      } else if (c.mounted) {
        _dire(c, _erreurAuth(e));
      }
    } catch (_) {
      if (c.mounted) _dire(c, 'Opération impossible. Vérifiez votre réseau.');
    } finally {
      if (mounted) setState(() => charge = false);
    }
  }

  Widget _champ(BuildContext c, String cle, String aide, IconData icone, {bool secret = false, TextInputType? clavier, String? Function(String)? regle}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        key: ValueKey(cle),
        controller: _c(cle),
        obscureText: secret && cache,
        keyboardType: clavier,
        onFieldSubmitted: (_) => _valider(c),
        validator: (v) => (v ?? '').trim().isEmpty ? 'Champ obligatoire' : regle?.call(v!.trim()),
        decoration: InputDecoration(
          hintText: aide,
          prefixIcon: Icon(icone, color: _bordeaux),
          suffixIcon: secret ? IconButton(icon: Icon(cache ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => cache = !cache)) : null,
        ),
      ));

  Widget _formulaire(BuildContext c) {
    final (titre, sousTitre, action) = switch (mode) {
      _Mode.connexion => ('Connexion Infirmier', 'Accédez à votre espace professionnel', 'Se connecter'),
      _Mode.inscription => ('Inscription Infirmier', 'Rejoignez notre équipe de professionnels', 'Créer mon compte'),
      _Mode.verification => ('Vérifiez votre e-mail', 'Code envoyé à ${_v('email')}', 'Valider le code'),
      _Mode.oubli => ('Mot de passe oublié', codeEnvoye ? 'Saisissez le code reçu par email' : 'Nous vous enverrons un code par email', codeEnvoye ? 'Changer le mot de passe' : 'Envoyer le code'),
    };
    final inscription = mode == _Mode.inscription;
    return Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titre, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: _encre)),
          Text(sousTitre, style: const TextStyle(color: _encre, fontSize: 15)),
          const SizedBox(height: 24),
          if (inscription) etapesInscription(etape),
          if (mode == _Mode.verification) etapesInscription(2),
          if (inscription && etape == 0) ...[
            _champ(c, 'prenom', 'Prénom', Icons.person_outline),
            _champ(c, 'nom', 'Nom', Icons.badge_outlined),
            _champ(c, 'tel', 'Numéro de téléphone', Icons.phone_outlined, clavier: TextInputType.phone, regle: validerTelephone),
          ],
          if (mode == _Mode.connexion || (mode == _Mode.oubli && !codeEnvoye) || (inscription && etape == 1))
            _champ(c, 'email', 'Adresse e-mail', Icons.mail_outline, clavier: TextInputType.emailAddress, regle: validerEmail),
          if (mode == _Mode.verification || (mode == _Mode.oubli && codeEnvoye))
            _champ(c, 'code', 'Code reçu par e-mail', Icons.pin_outlined, clavier: TextInputType.number, regle: (v) => RegExp(r'^\d{6,8}$').hasMatch(v) ? null : 'Code à chiffres'),
          if (mode == _Mode.connexion) _champ(c, 'mdp', 'Mot de passe', Icons.lock_outline, secret: true),
          if ((inscription && etape == 1) || (mode == _Mode.oubli && codeEnvoye)) ...[
            _champ(c, 'mdp', inscription ? 'Mot de passe (8 caractères minimum)' : 'Nouveau mot de passe', Icons.lock_outline, secret: true, regle: (v) => v.length >= 8 ? null : '8 caractères minimum'),
            _champ(c, 'mdp2', 'Confirmer le mot de passe', Icons.lock_reset, secret: true, regle: (v) => v == _c('mdp').text.trim() ? null : 'Les mots de passe diffèrent'),
          ],
          if (mode == _Mode.verification || (mode == _Mode.oubli && codeEnvoye))
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: attente > 0 ? null : () => _renvoyer(c), child: Text(attente > 0 ? 'Renvoyer le code dans $attente s' : 'Renvoyer le code'))),
          if (mode == _Mode.connexion)
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _changer(_Mode.oubli), child: const Text('Mot de passe oublié ?'))),
          const SizedBox(height: 8),
          DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [_bordeaux, _vif]), boxShadow: const [BoxShadow(color: Color(0x55C20E3A), blurRadius: 16, offset: Offset(0, 7))]),
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.transparent, shadowColor: Colors.transparent, minimumSize: const Size.fromHeight(56)),
                  onPressed: charge ? null : () => _valider(c),
                  child: Text(charge ? 'Patientez…' : inscription && etape < 1 ? 'Suivant  →' : action, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)))),
          const SizedBox(height: 16),
          if (mode == _Mode.connexion) ...[
            const Row(children: [Expanded(child: Divider()), Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Text('Ou')), Expanded(child: Divider())]),
            const SizedBox(height: 16),
            OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), side: const BorderSide(color: _vif)),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Créer un compte Infirmier'),
                onPressed: () => _changer(_Mode.inscription)),
          ] else ...[
            if (inscription && etape > 0) TextButton(onPressed: () => setState(() => etape--), child: const Text('Étape précédente')),
            TextButton.icon(onPressed: () => _changer(_Mode.connexion), icon: const Icon(Icons.arrow_back), label: const Text('Retour à la connexion')),
          ],
        ]));
  }

  Widget _marque() => const Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          LogoSa7tik(taille: 76),
          SizedBox(width: 10),
          Text('Sa7tik\nbinydik', style: TextStyle(color: Colors.white, fontSize: 32, height: 1, fontWeight: FontWeight.w800)),
        ]),
        Text('صحتك بين يديك', textDirection: TextDirection.rtl, style: TextStyle(color: Colors.white, fontSize: 20)),
        SizedBox(height: 28),
        Text('Espace Infirmier', style: TextStyle(color: Colors.white, fontSize: 38, height: 1.1, fontWeight: FontWeight.w800)),
        SizedBox(height: 12),
        SizedBox(width: 64, height: 4, child: ColoredBox(color: Color(0xFFF48CA2))),
        SizedBox(height: 14),
        Text('Connectez-vous pour gérer\nvos interventions et aider\nnos patients', style: TextStyle(color: Color(0xFFFFE3E8), fontSize: 17, height: 1.5)),
      ]);

  Widget _cercle(double d) => Container(width: d, height: d, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF0F3), Color(0xFFF9C3CF)])));

  Widget _photo() => Image.asset('assets/infirmier/infirmiere_detouree.png', fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.high, errorBuilder: (_, _, _) => const SizedBox.shrink());

  static const _fondRouge = BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_bordeaux, _vif]));

  Widget _croix(double d, Color couleur) => Stack(alignment: Alignment.center, children: [
        Container(width: d, height: d / 3, decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(8))),
        Container(width: d / 3, height: d, decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(8))),
      ]);

  Widget _anneau(double d) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white24, width: 1.5)));

  Widget _atout(IconData icone, String texte) => Container(
      width: 118,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white24)),
      child: Column(children: [
        Icon(icone, color: Colors.white, size: 28),
        const SizedBox(height: 8),
        Text(texte, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
      ]));

  Widget _large(BuildContext c, double w, double h) {
    final gauche = w * .58;
    final cercle = (gauche * .54).clamp(0.0, h * .70);
    final centre = gauche * .66;
    return Stack(children: [
      Positioned(right: -120, bottom: -160, child: Opacity(opacity: .7, child: _cercle(380))),
      Positioned(right: -70, top: -90, child: Opacity(opacity: .5, child: _cercle(220))),
      Positioned(left: 0, top: 0, bottom: 0, width: gauche, child: ClipPath(clipper: const _Courbe(), child: DecoratedBox(decoration: _fondRouge, child: CustomPaint(painter: TraceCoeur())))),
      Positioned(left: centre - cercle * .66, bottom: h * .5 - cercle * .66, child: _anneau(cercle * 1.32)),
      Positioned(left: centre - cercle / 2, bottom: h * .5 - cercle / 2, child: _cercle(cercle)),
      Positioned(left: centre + cercle * .30, top: h * .5 - cercle * .34, child: _croix(cercle * .14, const Color(0xFFF48CA2))),
      // La photo est coupée en bas : elle reste posée sur le bord de l'écran.
      Positioned(left: centre - cercle * .58, bottom: 0, width: cercle * 1.12, height: cercle * 1.2, child: _photo()),
      Positioned(
          left: gauche * .07,
          width: gauche * .34,
          top: 0,
          bottom: 0,
          child: Center(
              child: FittedBox(
                  // le bloc grandit avec l'écran
                  fit: BoxFit.contain,
                  alignment: Alignment.centerLeft,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _marque(),
                    const SizedBox(height: 36),
                    Row(children: [
                      _atout(Icons.medical_services_outlined, 'Demandes\nde soins'),
                      const SizedBox(width: 10),
                      _atout(Icons.calendar_month_outlined, 'Mon\nplanning'),
                      const SizedBox(width: 10),
                      _atout(Icons.notifications_outlined, 'Alertes en\ndirect'),
                    ]),
                  ])))),
      Positioned(
          right: w * .05,
          top: 0,
          bottom: 0,
          width: w * .34,
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Container(
                      constraints: const BoxConstraints(maxWidth: 480),
                      padding: const EdgeInsets.all(30),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30), boxShadow: const [BoxShadow(color: Color(0x1F7A0C25), blurRadius: 40, offset: Offset(0, 16))]),
                      child: _formulaire(c))))),
    ]);
  }

  Widget _mobile(BuildContext c) => SingleChildScrollView(
          child: Column(children: [
        SizedBox(
            height: 390,
            child: Stack(children: [
              const Positioned.fill(child: DecoratedBox(decoration: _fondRouge)),
              // Texte à gauche, photo à droite : l'un ne recouvre jamais l'autre.
              Positioned(right: -46, bottom: -34, child: _cercle(226)),
              Positioned(right: -14, bottom: 0, width: 190, height: 214, child: _photo()),
              const Positioned(
                  left: 22,
                  top: 72,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      LogoSa7tik(taille: 60),
                      SizedBox(width: 10),
                      Text('Sa7tik binydik', style: TextStyle(color: Colors.white, fontSize: 26, height: 1, fontWeight: FontWeight.w800)),
                    ]),
                    Text('صحتك بين يديك', textDirection: TextDirection.rtl, style: TextStyle(color: Colors.white, fontSize: 18)),
                    SizedBox(height: 22),
                    Text('Espace\nInfirmier', style: TextStyle(color: Colors.white, fontSize: 32, height: 1.1, fontWeight: FontWeight.w800)),
                    SizedBox(height: 10),
                    SizedBox(width: 56, height: 4, child: ColoredBox(color: Color(0xFFF48CA2))),
                    SizedBox(height: 12),
                    SizedBox(
                        width: 156,
                        child: Text('Gérez vos interventions et aidez vos patients.', style: TextStyle(color: Color(0xFFFFE3E8), fontSize: 15, height: 1.4))),
                  ])),
            ])),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Padding(padding: const EdgeInsets.all(24), child: _formulaire(c)))),
      ]));

  @override
  Widget build(BuildContext context) {
    final base = themeInfirmier();
    return Theme(
        data: base.copyWith(
          textTheme: base.textTheme.apply(bodyColor: _encre, displayColor: _encre),
          textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: _vif)),
        ),
        child: Scaffold(
            backgroundColor: Colors.white,
            body: LayoutBuilder(builder: (c, t) {
              final large = t.maxWidth >= 900;
              // Retour : d'abord vers la connexion, puis vers la page précédente.
              final interne = mode != _Mode.connexion;
              return PopScope(
                  canPop: !interne,
                  onPopInvokedWithResult: (parti, _) {
                    if (!parti) _changer(_Mode.connexion);
                  },
                  child: Stack(fit: StackFit.expand, children: [
                    Positioned.fill(child: large ? _large(c, t.maxWidth, t.maxHeight) : _mobile(c)),
                    if (interne || Navigator.of(c).canPop())
                      Positioned(
                          top: 0,
                          left: 0,
                          child: SafeArea(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: IconButton.filled(
                                  tooltip: 'Retour',
                                  style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _bordeaux),
                                  onPressed: () => interne ? _changer(_Mode.connexion) : Navigator.of(c).pop(),
                                  icon: const Icon(Icons.arrow_back))))),
                  ]));
            })));
  }
}

/// Bord droit arrondi du panneau rouge.
class _Courbe extends CustomClipper<Path> {
  const _Courbe();
  @override
  Path getClip(Size s) => Path()
    ..lineTo(s.width, 0)
    ..cubicTo(s.width * .68, s.height * .3, s.width * .68, s.height * .7, s.width * .92, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}