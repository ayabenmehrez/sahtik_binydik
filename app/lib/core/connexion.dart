import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'marque.dart';
import 'role.dart';
import 'supabase.dart';
import 'theme.dart';

class EcranConnexion extends StatefulWidget {
  const EcranConnexion({
    super.key,
    this.inscriptionInitiale = false,
    this.roleInitial,
  });

  /// Ouvre directement le formulaire de création de compte.
  final bool inscriptionInitiale;

  /// Espace choisi depuis la page d'accueil (affiché en haut du formulaire).
  final RoleUtilisateur? roleInitial;

  @override
  State<EcranConnexion> createState() => _EcranConnexionState();
}

/// Ce qui change d'un espace à l'autre sur l'écran de connexion.
class _Espace {
  const _Espace(this.nom, this.titre, this.texte, this.icone, this.points);
  final String nom;
  final String titre;
  final String texte;
  final IconData icone;
  final List<(IconData, String)> points;

  static _Espace pour(RoleUtilisateur r) => switch (r) {
    RoleUtilisateur.client => const _Espace(
      'Espace Patient',
      'Connexion patient',
      'Retrouvez vos réservations, vos rendez-vous et votre dossier de santé.',
      Icons.person_rounded,
      [
        (
          Icons.local_pharmacy_rounded,
          'Médicaments réservés près de chez vous',
        ),
        (Icons.event_available_rounded, 'Rendez-vous et rappels'),
        (Icons.folder_shared_rounded, 'Dossier médical partagé'),
      ],
    ),
    RoleUtilisateur.pharmacien => const _Espace(
      'Espace Pharmacie',
      'Connexion officine',
      'Gérez votre stock par lots, votre caisse et les réservations de vos patients.',
      Icons.local_pharmacy_rounded,
      [
        (Icons.inventory_2_rounded, 'Stock par lots (FEFO)'),
        (Icons.point_of_sale_rounded, 'Caisse et import connectés'),
        (Icons.schedule_rounded, 'Réservations à traiter'),
      ],
    ),
    RoleUtilisateur.medecin => const _Espace(
      'Espace Médecin',
      'Connexion Médecin',
      'Bienvenue dans votre espace professionnel. Gérez votre cabinet, vos consultations et le suivi de vos patients en toute simplicité.',
      Icons.medical_services_rounded,
      [
        (Icons.calendar_month_rounded, 'Gestion de votre agenda'),
        (Icons.event_available_rounded, 'Demandes de rendez-vous'),
        (Icons.folder_shared_rounded, 'Dossiers médicaux des patients'),
      ],
    ),
    RoleUtilisateur.infirmier => const _Espace(
      'Espace Infirmier',
      'Connexion infirmier',
      'Retrouvez votre tournée, vos soins du jour et les ordonnances vérifiées.',
      Icons.vaccines_rounded,
      [
        (Icons.map_rounded, 'Tournée du jour'),
        (Icons.bloodtype_rounded, 'Soins à domicile'),
        (Icons.verified_rounded, 'Ordonnances vérifiées'),
      ],
    ),
  };
}

class _EcranConnexionState extends State<EcranConnexion> {
  RoleUtilisateur? get _role => widget.roleInitial;
  _Espace? get _espace => _role == null ? null : _Espace.pour(_role!);

  /// Les professionnels s'inscrivent depuis l'application mobile.
  bool get _pro => _role != null && _role != RoleUtilisateur.client;
  Color get _couleur =>
      _role == null ? Couleurs.primaire : Couleurs.pourRole(_role!);

  /// Vérifie que le compte appartient bien à l'espace choisi sur l'accueil.
  /// Sinon, on le déconnecte et on explique quel espace utiliser.
  Future<bool> _bonEspace() async {
    if (_role == null) return true;
    final id = supabase.auth.currentUser?.id;
    if (id == null) return true;
    final ligne = await supabase
        .from('profiles')
        .select(colonneRole)
        .eq('id', id)
        .maybeSingle();
    final reel = RoleUtilisateur.depuis(ligne?[colonneRole] as String?);
    if (reel == null || reel == _role) return true;
    await supabase.auth.signOut();
    if (mounted) {
      setState(() {
        _messageSucces = false;
        _message =
            'Ce compte appartient à l\'${_Espace.pour(reel).nom}. '
            'Revenez à l\'accueil et choisissez cet espace.';
      });
    }
    return false;
  }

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
            _message = 'Compte créé. Vérifiez votre boîte e-mail pour confirmer votre adresse.';
          });
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _motDePasse.text,
        );
        if (!await _bonEspace()) return;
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

  /// Envoie un lien de réinitialisation du mot de passe via Supabase.
  Future<void> _motDePasseOublie() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _messageSucces = false;
        _message = 'Saisissez votre adresse e-mail pour recevoir le lien de réinitialisation.';
      });
      return;
    }

    setState(() {
      _chargement = true;
      _message = null;
    });
    try {
      await supabase.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      setState(() {
        _messageSucces = true;
        _message = 'Si cette adresse possède un compte, un lien de réinitialisation vient de lui être envoyé.';
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _messageSucces = false;
        _message = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messageSucces = false;
        _message = 'Impossible d’envoyer le lien. Vérifiez votre connexion puis réessayez.';
      });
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
      body: LayoutBuilder(
        builder: (context, c) {
          final large = c.maxWidth >= 900;
          final formulaire = _formulaire(context);
          if (!large) {
            return SafeArea(
              child: Column(
                children: [
                  _barreRetour(context),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                      child: Column(
                        children: [
                          // Sur mobile, le panneau médecin devient une bannière
                          // au-dessus du formulaire. Les autres espaces gardent
                          // leur présentation actuelle.
                          if (_role == RoleUtilisateur.medecin) ...[
                            _PanneauMarque(
                              espace: _espace,
                              couleur: _couleur,
                              compact: true,
                            ),
                            const SizedBox(height: 24),
                          ],
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: formulaire,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: _PanneauMarque(espace: _espace, couleur: _couleur),
                  ),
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
              ),

              // Photo du médecin au premier plan, centrée sur la séparation
              // entre les deux panneaux. La position dépend de la largeur réelle.
              if (_role == RoleUtilisateur.medecin)
                Positioned(
                  left: (c.maxWidth * 5 / 11) - 250,
                  top: c.maxHeight * 0.12,
                  width: 500,
                  height: c.maxHeight * 0.76,
                  child: IgnorePointer(
                    child: Image.asset(
                      'medecin_auth.png',
                      key: const ValueKey('photo-medecin-separation'),
                      width: 500,
                      height: c.maxHeight * 0.76,
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      errorBuilder: (context, error, stackTrace) {
                        debugPrint('Erreur chargement medecin_auth.png: $error');
                        return const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: Colors.red,
                            size: 56,
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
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
          Align(
            alignment: Alignment.centerLeft,
            child: _role == RoleUtilisateur.medecin
                ? const _LogoSa7tikAuth(taille: 54)
                : _espace == null
                    ? const PictogrammeLogo(taille: 48)
                    : Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _couleur,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: _couleur.withValues(alpha: 0.35),
                          blurRadius: 18,
                          spreadRadius: -4,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(_espace!.icone, color: Colors.white, size: 24),
                  ),
          ),
          const SizedBox(height: 20),
          if (widget.roleInitial != null) ...[
            _BadgeRole(widget.roleInitial!),
            const SizedBox(height: 16),
          ],
          Text(
            _inscription
                ? 'Créer votre compte'
                : (_espace?.titre ?? 'Bon retour parmi nous'),
            style: t.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            _inscription
                ? 'Quelques informations suffisent pour accéder à vos services de santé.'
                : (_espace?.texte ??
                      'Connectez-vous pour retrouver votre espace HealthConnect.'),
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
              _inscription ? AutofillHints.newPassword : AutofillHints.password,
            ],
            onFieldSubmitted: (_) => _chargement ? null : _valider(),
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _masquer ? 'Afficher' : 'Masquer',
                icon: Icon(
                  _masquer
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _masquer = !_masquer),
              ),
            ),
            validator: (v) =>
                (v == null || v.length < 8) ? '8 caractères minimum' : null,
          ),
          if (!_inscription)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _chargement ? null : _motDePasseOublie,
                style: TextButton.styleFrom(foregroundColor: _couleur),
                child: const Text('Mot de passe oublié ?'),
              ),
            ),
          const SizedBox(height: 12),
          if (_message != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _messageSucces
                    ? Couleurs.primaireClair
                    : const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(Rayons.petit),
              ),
              child: Row(
                children: [
                  Icon(
                    _messageSucces
                        ? Icons.mark_email_read_outlined
                        : Icons.error_outline_rounded,
                    color: _messageSucces
                        ? Couleurs.primaireFonce
                        : Couleurs.urgence,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _message!,
                      style: t.bodyMedium?.copyWith(
                        color: _messageSucces
                            ? Couleurs.primaireFonce
                            : const Color(0xFF8A1C1C),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _couleur),
            onPressed: _chargement ? null : _valider,
            child: _chargement
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_inscription ? 'Créer mon compte' : 'Se connecter'),
          ),
          const SizedBox(height: 12),
          if (_pro)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _couleur.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(Rayons.petit),
                border: Border.all(color: _couleur.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.phone_iphone_rounded, size: 20, color: _couleur),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pas encore de compte professionnel ? L\'inscription se fait depuis '
                      'l\'application mobile, avec vérification de votre identité et de votre diplôme.',
                      style: t.bodySmall?.copyWith(color: Couleurs.encre),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _inscription ? 'Déjà inscrit ?' : 'Pas encore de compte ?',
                  style: t.bodyMedium,
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: _couleur),
                  onPressed: _chargement
                      ? null
                      : () => setState(() {
                          _inscription = !_inscription;
                          _message = null;
                        }),
                  child: Text(
                    _inscription ? 'Se connecter' : 'Créer un compte patient',
                  ),
                ),
              ],
            ),
          if (_inscription && _role == null) ...[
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

/// Panneau de gauche : même forme courbe pour les espaces professionnels.
class _PanneauMarque extends StatelessWidget {
  const _PanneauMarque({
    required this.espace,
    required this.couleur,
    this.compact = false,
  });

  final _Espace? espace;
  final Color couleur;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final e = espace;
    final estMedecin = e?.nom == 'Espace Médecin';
    final fonce = Color.lerp(couleur, Colors.black, 0.35)!;
    final nuit = Color.lerp(couleur, const Color(0xFF020617), 0.72)!;

    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: e == null
            ? const [
                Color(0xFF13A892),
                Couleurs.primaireFonce,
                Color(0xFF07473F),
              ]
            : [couleur, fonce, nuit],
      ),
      borderRadius: compact ? BorderRadius.circular(26) : BorderRadius.zero,
    );

    Widget contenu(double hauteurPhoto, double tailleCercle, {bool afficherPhoto = true}) {
      final t = Theme.of(context).textTheme;
      final points = e?.points ??
          const [
            (Icons.verified_user_rounded, 'Identité des professionnels vérifiée'),
            (Icons.lock_rounded, 'Vos documents restent privés'),
            (Icons.notifications_active_rounded, 'Rappels et alertes en temps utile'),
          ];

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          estMedecin
              ? const _LogoSa7tikAuth(clair: true)
              : const Logo(clair: true),
          const SizedBox(height: 18),
          if (e != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(e.icone, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    e.nom.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            e == null ? 'Votre santé,\nà portée de main.' : e.nom,
            style: (compact ? t.headlineMedium : t.displaySmall)
                ?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 10),
          Text(
            e?.texte ??
                'Pharmacies, médecins et infirmiers vérifiés, réunis dans une seule application.',
            style: t.bodyLarge?.copyWith(
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          if (estMedecin && afficherPhoto) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: hauteurPhoto,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Le cercle clair est derrière la personne, pas le bord bleu.
                  SizedBox(
                    width: tailleCercle,
                    height: tailleCercle,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xFFE5F3FF),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Image.asset(
                      'medecin_auth.png',
                      height: hauteurPhoto,
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomCenter,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(
                        Icons.medical_services_rounded,
                        color: Colors.white,
                        size: 76,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          for (final (icone, texte) in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                  Expanded(
                    child: Text(
                      texte,
                      style: t.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!compact) ...[
            const SizedBox(height: 6),
            Text(
              'Urgence : 190 (SAMU) · 198 (Protection civile)',
              style: t.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
        ],
      );
    }

    // Sur mobile, le panneau reste une carte arrondie et prend sa hauteur naturelle.
    if (compact) {
      return Container(
        width: double.infinity,
        decoration: decoration,
        padding: const EdgeInsets.all(22),
        child: contenu(205, 190, afficherPhoto: true),
      );
    }

    // Sur ordinateur, le panneau remplit la hauteur disponible.
    // Le scroll interne évite tout débordement jaune/noir en bas.
    return ClipPath(
      clipper: e != null ? _DemiCercleDroiteClipper() : null,
      child: SizedBox.expand(
        child: DecoratedBox(
          decoration: decoration,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final hauteur = constraints.maxHeight;
              final hauteurPhoto = hauteur < 780 ? 175.0 : 215.0;
              final tailleCercle = hauteur < 780 ? 185.0 : 225.0;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(32, 28, 58, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (hauteur - 52).clamp(0.0, double.infinity).toDouble(),
                  ),
                  child: contenu(hauteurPhoto, tailleCercle, afficherPhoto: false),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Logo Sa7tik binydik utilisé sur l'écran de connexion du médecin.
class _LogoSa7tikAuth extends StatelessWidget {
  const _LogoSa7tikAuth({this.taille = 54, this.clair = false});

  final double taille;
  final bool clair;

  @override
  Widget build(BuildContext context) {
    final couleur = clair ? Colors.white : Couleurs.encre;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'logo_healthconnect.webp',
          width: taille,
          height: taille,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
        SizedBox(width: taille * 0.18),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sa7tik binydik',
              style: TextStyle(
                color: couleur,
                fontSize: taille * 0.34,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'صحتك بين يديك',
              textDirection: TextDirection.rtl,
              style: TextStyle(
                color: couleur.withValues(alpha: 0.85),
                fontSize: taille * 0.22,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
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
            Text(
              _libelle,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
class _DemiCercleDroiteClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    const departX = 0.82;
    final rayonX = size.width * (1 - departX);
    final controleX = size.width * departX + rayonX * (4 / 3);

    // Bord supérieur droit, puis une demi-ellipse bleue convexe vers la droite.
    path
      ..moveTo(0, 0)
      ..lineTo(size.width * departX, 0)
      ..cubicTo(
        controleX,
        0,
        controleX,
        size.height,
        size.width * departX,
        size.height,
      )
      ..lineTo(0, size.height)
      ..close();

    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
