import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/cadre_pharmacie.dart';
import 'ecran_verification_otp.dart';
import 'validateurs.dart';
import '../../widgets/message_pharmacie.dart';

/// Écran 2 : création du compte.
/// Champs du cahier Pharmacie (EF1.1) : nom, prénom, e-mail, téléphone, mot de passe
/// (+ confirmation) et consentement au traitement des données de santé.
class EcranInscription extends StatefulWidget {
  const EcranInscription({super.key});

  @override
  State<EcranInscription> createState() => _EcranInscriptionState();
}

class _EcranInscriptionState extends State<EcranInscription> {
  final _cle = GlobalKey<FormState>();
  final _prenom = TextEditingController();
  final _nom = TextEditingController();
  final _telephone = TextEditingController();
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  final _confirmation = TextEditingController();
  bool _consentement = false;
  bool _erreurConsentement = false;
  bool _enCours = false;

  @override
  void dispose() {
    for (final c in [_prenom, _nom, _telephone, _email, _mdp, _confirmation]) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(messagePharmacie(texte));
  }

  Future<void> _envoyer() async {
    final formulaireOk = _cle.currentState!.validate();
    setState(() => _erreurConsentement = !_consentement);
    if (!formulaireOk || !_consentement) return;

    setState(() => _enCours = true);
    try {
      final email = _email.text.trim();

      // Le compte créé est toujours "client". Le rôle pharmacien sera attribué plus
      // tard par l'Edge Function inscrire-professionnel (après OTP, CIN et diplôme).
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: _mdp.text,
        data: {
          'nom': _nom.text.trim(),
          'prenom': _prenom.text.trim(),
          'telephone': _telephone.text.trim(),
          'langue': 'fr',
        },
      );
      if (!mounted) return;

      // Une session immédiate = la confirmation e-mail est désactivée dans Supabase.
      if (res.session != null) {
        _message('Supabase n\'exige pas la confirmation e-mail : aucun code envoyé.');
        return;
      }
      // Adresse déjà inscrite : Supabase ne renvoie pas d'erreur et n'envoie rien.
      if (res.user?.identities?.isEmpty ?? false) {
        _message('Cette adresse e-mail est déjà utilisée.');
        return;
      }

      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => EcranVerificationOtp(email: email)));
    } on AuthException catch (e) {
      _message('Erreur : ${e.message}');
    } catch (e) {
      _message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: themePharmacie(), // champs arrondis et couleurs Pharmacie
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
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                            colors: [Color(0xFFBDEBD7), Color(0xFFDFD6FF)])),
                    child: const Icon(Icons.person_add_alt_1_rounded,
                        size: 38, color: CouleursPharmacie.vertFonce),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Rejoignez-nous !',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: CouleursPharmacie.vertFonce)),
                const SizedBox(height: 6),
                const Text('Créez votre compte pharmacien.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: CouleursPharmacie.texteDoux)),
                const SizedBox(height: 22),
                ChampPharmacie(
                  hint: 'Prénom',
                  icone: Icons.person_outline_rounded,
                  controller: _prenom,
                  validator: (v) => validerObligatoire(v, 'Saisissez votre prénom'),
                ),
                const SizedBox(height: 12),
                ChampPharmacie(
                  hint: 'Nom',
                  icone: Icons.person_outline_rounded,
                  controller: _nom,
                  validator: (v) => validerObligatoire(v, 'Saisissez votre nom'),
                ),
                const SizedBox(height: 12),
                ChampPharmacie(
                  hint: 'Adresse e-mail',
                  icone: Icons.mail_outline_rounded,
                  controller: _email,
                  type: TextInputType.emailAddress,
                  validator: validerEmail,
                ),
                const SizedBox(height: 12),
                ChampPharmacie(
                  hint: 'Téléphone',
                  icone: Icons.phone_outlined,
                  controller: _telephone,
                  type: TextInputType.phone,
                  validator: validerTelephone,
                ),
                const SizedBox(height: 12),
                ChampPharmacie(
                  hint: 'Mot de passe (8 caractères minimum)',
                  icone: Icons.lock_outline_rounded,
                  controller: _mdp,
                  motDePasse: true,
                  validator: (v) =>
                      (v == null || v.length < 8) ? 'Au moins 8 caractères' : null,
                ),
                const SizedBox(height: 12),
                ChampPharmacie(
                  hint: 'Confirmer le mot de passe',
                  icone: Icons.lock_outline_rounded,
                  controller: _confirmation,
                  motDePasse: true,
                  action: TextInputAction.done,
                  validator: (v) =>
                      v != _mdp.text ? 'Les mots de passe ne correspondent pas' : null,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _consentement,
                      activeColor: CouleursPharmacie.vert,
                      onChanged: (v) => setState(() {
                        _consentement = v ?? false;
                        _erreurConsentement = false;
                      }),
                    ),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'J\'accepte le traitement de mes données, y compris de santé '
                          '(loi n° 2004-63), et les conditions d\'utilisation.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_erreurConsentement)
                  const Padding(
                    padding: EdgeInsets.only(left: 12, bottom: 4),
                    child: Text('Vous devez accepter pour continuer',
                        style: TextStyle(color: CouleursPharmacie.erreur, fontSize: 12)),
                  ),
                const SizedBox(height: 10),
                BoutonPharmacie(
                    texte: 'S\'inscrire',
                    icone: Icons.arrow_forward_rounded,
                    enCours: _enCours,
                    onPressed: _envoyer),
                const SizedBox(height: 18),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Déjà un compte ?'),
                    TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Se connecter',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline_rounded,
                        size: 14, color: CouleursPharmacie.texteDoux),
                    SizedBox(width: 6),
                    Text('Données de santé protégées',
                        style: TextStyle(
                            fontSize: 12, color: CouleursPharmacie.texteDoux)),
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