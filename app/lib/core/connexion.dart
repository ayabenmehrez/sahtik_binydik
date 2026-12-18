import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'marque.dart';
import 'role.dart';
import 'supabase.dart';
import 'theme.dart';

class EcranConnexion extends StatefulWidget {
  const EcranConnexion({super.key, this.inscriptionInitiale = false, this.roleInitial});

  /// Ouvre directement le formulaire de création de compte.
  final bool inscriptionInitiale;

  /// Espace choisi depuis la page d'accueil (affiché en haut du formulaire).
  final RoleUtilisateur? roleInitial;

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
  late bool _inscription = widget.inscriptionInitiale;
  bool _chargement = false;
  bool _masquer = true;
  String? _message;
  bool _messageSucces = false;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _nom.dispose();
    _prenom.dispose();
    _telephone.dispose();
    super.dispose();
  }

  /// Une fois connecté, on revient à la racine : main.dart affiche l'espace du rôle.
  void _fermerSiConnecte() {
    if (supabase.auth.currentSession != null && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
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
          setState(() {
            _messageSucces = true;
            _message =
                'Compte créé. Vérifiez votre boîte e-mail pour confirmer votre adresse.';
          });
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _motDePasse.text,
        );
      }
      _fermerSiConnecte();
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _messageSucces = false;
          _message = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _messageSucces = false;
          _message = 'Erreur réseau, réessayez.';
        });
      }
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  String? _obligatoire(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 900;
        final formulaire = _formulaire(context);
        if (!large) {
          return SafeArea(
            child: Column(
              children: [
                _barreRetour(context),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: formulaire,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Row(
          children: [
            const Expanded(flex: 5, child: _PanneauMarque()),
            Expanded(
              flex: 6,
              child: SafeArea(
                child: Column(
                  children: [
                    _barreRetour(context),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(40),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: formulaire,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _barreRetour(BuildContext context) {
    final peutRevenir = Navigator.of(context).canPop();
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          const SizedBox(width: 12),
          if (peutRevenir)
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
              label: const Text('Accueil'),
              style: TextButton.styleFrom(foregroundColor: Couleurs.encreDouce),
            ),
        ],
      ),
    );
  }

  Widget _formulaire(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const espace = SizedBox(height: 14);
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: PictogrammeLogo(taille: 48)),
          const SizedBox(height: 20),
          if (widget.roleInitial != null) ...[
            _BadgeRole(widget.roleInitial!),
            const SizedBox(height: 16),
          ],
          Text(_inscription ? 'Créer votre compte' : 'Bon retour parmi nous',
              style: t.headlineMedium),
          const SizedBox(height: 8),
          Text(
            _inscription
                ? 'Quelques informations suffisent pour accéder à vos services de santé.'
                : 'Connectez-vous pour retrouver votre espace HealthConnect.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: 28),
          if (_inscription) ...[
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _prenom,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Prénom'),
                    validator: _obligatoire,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _nom,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Nom'),
                    validator: _obligatoire,
                  ),
                ),
              ],
            ),
            espace,
            TextFormField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Téléphone',
                hintText: '+216 …',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: _obligatoire,
            ),
            espace,
          ],
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'E-mail',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
            validator: (v) =>
                (v == null || !v.contains('@')) ? 'E-mail invalide' : null,
          ),
          espace,
          TextFormField(
            controller: _motDePasse,
            obscureText: _masquer,
            autofillHints: [
              _inscription ? AutofillHints.newPassword : AutofillHints.password
            ],
            onFieldSubmitted: (_) => _chargement ? null : _valider(),
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _masquer ? 'Afficher' : 'Masquer',
                icon: Icon(_masquer
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _masquer = !_masquer),
              ),
            ),
            validator: (v) =>
                (v == null || v.length < 8) ? '8 caractères minimum' : null,
          ),
          const SizedBox(height: 20),
          if (_message != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _messageSucces ? Couleurs.primaireClair : const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(Rayons.petit),
              ),
              child: Row(
                children: [
                  Icon(
                    _messageSucces
                        ? Icons.mark_email_read_outlined
                        : Icons.error_outline_rounded,
                    color: _messageSucces ? Couleurs.primaireFonce : Couleurs.urgence,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_message!,
                        style: t.bodyMedium?.copyWith(
                            color: _messageSucces
                                ? Couleurs.primaireFonce
                                : const Color(0xFF8A1C1C))),
                  ),
                ],
              ),
            ),
          FilledButton(
            onPressed: _chargement ? null : _valider,
            child: _chargement
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(_inscription ? 'Créer mon compte' : 'Se connecter'),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_inscription ? 'Déjà inscrit ?' : 'Pas encore de compte ?',
                  style: t.bodyMedium),
              TextButton(
                onPressed: _chargement
                    ? null
                    : () => setState(() {
                          _inscription = !_inscription;
                          _message = null;
                        }),
                child: Text(_inscription ? 'Se connecter' : 'Créer un compte patient'),
              ),
            ],
          ),
          if (_inscription) ...[
            const SizedBox(height: 8),
            Text(
              'Vous êtes pharmacien, médecin ou infirmier ? L\'inscription professionnelle '
              'se fait depuis l\'application mobile, avec vérification de votre identité.',
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Panneau de gauche (grand écran) : rappel de la marque et des engagements.
class _PanneauMarque extends StatelessWidget {
  const _PanneauMarque();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF13A892), Couleurs.primaireFonce, Color(0xFF07473F)],
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Logo(clair: true),
          const Spacer(),
          Text('Votre santé,\nà portée de main.',
              style: t.displaySmall?.copyWith(color: Colors.white)),
          const SizedBox(height: 20),
          Text(
            'Pharmacies, médecins et infirmiers vérifiés, réunis dans une seule application.',
            style: t.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 32),
          for (final (icone, texte) in const [
            (Icons.verified_user_rounded, 'Identité des professionnels vérifiée'),
            (Icons.lock_rounded, 'Vos documents restent privés'),
            (Icons.notifications_active_rounded, 'Rappels et alertes en temps utile'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(Rayons.petit),
                    ),
                    child: Icon(icone, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Text(texte,
                      style: t.titleSmall?.copyWith(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          const Spacer(),
          Text('Urgence : 190 (SAMU) · 198 (Protection civile)',
              style: t.bodySmall?.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

/// Rappel de l'espace choisi sur la page d'accueil (couleur de l'espace).
class _BadgeRole extends StatelessWidget {
  const _BadgeRole(this.role);
  final RoleUtilisateur role;

  String get _libelle => switch (role) {
        RoleUtilisateur.client => 'Espace Patient',
        RoleUtilisateur.pharmacien => 'Espace Pharmacie',
        RoleUtilisateur.medecin => 'Espace Médecin',
        RoleUtilisateur.infirmier => 'Espace Infirmier',
      };

  @override
  Widget build(BuildContext context) {
    final c = Couleurs.pourRole(role);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(_libelle,
                style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}