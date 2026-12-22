import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import 'animations.dart';
import 'ecran_code_email.dart';
import 'palette.dart';
import 'session_role.dart';
import 'ui_auth.dart';

/// Le cahier impose l'inscription sur mobile uniquement (§2.1).
/// true = autorisée aussi sur le Web, pour tester dans Chrome. Mettre false à la fin.
const _autoriserInscriptionWeb = true;

/// true = on peut passer l'étape « pièces d'identité » sans scan (le scan OCR
/// n'est pas encore branché). Mettre false quand l'OCR fonctionne.
const _apercuEtapes = true;

const _specialitesDefaut = [
  'Médecine générale', 'Cardiologie', 'Dermatologie', 'Pédiatrie',
  'Gynécologie-obstétrique', 'Ophtalmologie', 'ORL', 'Pneumologie',
  'Gastro-entérologie', 'Endocrinologie', 'Neurologie', 'Rhumatologie',
  'Urologie', 'Psychiatrie', 'Orthopédie',
];

/// Inscription du médecin, dans l'ordre du cahier (§2.1) :
/// 1. informations  2. scan CIN + diplôme  3. code e-mail (OTP)  4. profil professionnel.
class InscriptionMedecin extends StatefulWidget {
  const InscriptionMedecin({super.key});

  @override
  State<InscriptionMedecin> createState() => _EtatInscription();
}

class _EtatInscription extends State<InscriptionMedecin> {
  final _cleInfos = GlobalKey<FormState>();
  final _cleVerif = GlobalKey<FormState>();
  final _cleProfil = GlobalKey<FormState>();

  // Étape 1
  final _prenom = TextEditingController();
  final _nom = TextEditingController();
  final _tel = TextEditingController();
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  final _mdp2 = TextEditingController();
  // Étape 2 (vérification des champs extraits)
  final _cin = TextEditingController();
  final _prenomLat = TextEditingController();
  final _nomLat = TextEditingController();
  final _diplome = TextEditingController();
  // Champs exigés par le contrôle serveur (lus par l'OCR plus tard)
  final _nomAr = TextEditingController(); // nom sur la CIN, en arabe
  final _prenomAr = TextEditingController(); // prénom sur la CIN, en arabe
  final _nomDip = TextEditingController(); // nom sur le diplôme
  final _prenomDip = TextEditingController(); // prénom sur le diplôme
  String _langueDip = 'fr';
  bool _compteCree = false; // true dès que le compte Supabase existe et est connecté
  // Étape 4
  final _wa = TextEditingController();
  final _adresse = TextEditingController();

  int _etape = 0;
  bool _chargement = false;
  bool _voir = false;
  int _force = 0;
  int _attente = 0;
  String? _erreur;
  Timer? _minuteur;

  bool _cinScannee = false;
  bool _diplomeScanne = false;

  List<String> _specialites = _specialitesDefaut;
  String? _specialite;
  bool _waIdentique = true;
  bool _recoit = true;
  bool _cnam = false;
  bool _tpe = false;
  bool _pmr = false;

  @override
  void dispose() {
    for (final c in [
      _prenom, _nom, _tel, _email, _mdp, _mdp2, _cin, _prenomLat, _nomLat,
      _diplome, _nomAr, _prenomAr, _nomDip, _prenomDip, _wa, _adresse,
    ]) {
      c.dispose();
    }
    _minuteur?.cancel();
    super.dispose();
  }

  static final _reEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _reTel = RegExp(r'^(\+216)?\d{8}$');

  String? _validerArabe(String? v) =>
      (v != null && RegExp(r'[\u0621-\u064A]').hasMatch(v))
          ? null
          : 'Saisissez en lettres arabes (comme sur la CIN)';

  String? _obligatoire(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  String _telNormalise() {
    final t = _tel.text.replaceAll(RegExp(r'\s'), '');
    return t.startsWith('+216') ? t : '+216$t';
  }

  int _calculerForce(String m) {
    var s = 0;
    if (m.length >= 8) s++;
    if (RegExp(r'[a-z]').hasMatch(m) && RegExp(r'[A-Z]').hasMatch(m)) s++;
    if (RegExp(r'\d').hasMatch(m)) s++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(m)) s++;
    return s;
  }

  String _traduire(String m) {
    if (m.contains('already registered')) {
      return 'Cette adresse e-mail est déjà utilisée.';
    }
    if (m.contains('expired') || m.contains('invalid')) {
      return 'Code invalide ou expiré.';
    }
    if (m.contains('For security purposes') || m.contains('rate limit')) {
      return 'Trop de tentatives. Patientez un instant puis réessayez.';
    }
    if (m.toLowerCase().contains('password')) {
      return 'Mot de passe refusé : choisissez-en un plus solide.';
    }
    return m;
  }

  void _aller(int e) {
    setState(() {
      _etape = e;
      _erreur = null;
    });
    if (e == 3) _chargerSpecialites();
  }

  Future<void> _chargerSpecialites() async {
    try {
      final l = await supabase.from('specialite').select('nom').order('nom');
      final noms = [for (final e in l) e['nom'] as String];
      if (noms.isNotEmpty && mounted) setState(() => _specialites = noms);
    } catch (_) {
      // On garde la liste par défaut.
    }
  }

  void _lancerAttente() {
    _minuteur?.cancel();
    setState(() => _attente = 60);
    _minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_attente <= 1) {
        t.cancel();
        setState(() => _attente = 0);
      } else {
        setState(() => _attente--);
      }
    });
  }

  // ---------- Actions ----------

  void _validerInfos() {
    if (!_cleInfos.currentState!.validate()) return;
    if (_prenomLat.text.isEmpty) _prenomLat.text = _prenom.text.trim();
    if (_nomLat.text.isEmpty) _nomLat.text = _nom.text.trim();
    if (_prenomDip.text.isEmpty) _prenomDip.text = _prenom.text.trim();
    if (_nomDip.text.isEmpty) _nomDip.text = _nom.text.trim();
    _aller(1);
  }

  bool get _piecesPretes => _apercuEtapes || (_cinScannee && _diplomeScanne);

  void _scanner() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(kIsWeb
          ? "Le scan est disponible uniquement sur l'application mobile."
          : 'Scan OCR : à brancher (prochaine étape du développement).'),
    ));
  }

  /// Étape 2 : création du compte (il naît « client », cahier §3.2), puis,
  /// dès que le compte est connecté, contrôle serveur CIN / diplôme.
  Future<void> _validerPieces() async {
    if (!_piecesPretes) return;
    if (!_cleVerif.currentState!.validate()) return;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      if (!_compteCree) {
        final r = await supabase.auth.signUp(
          email: _email.text.trim(),
          password: _mdp.text,
          data: {
            'nom': _nom.text.trim(),
            'prenom': _prenom.text.trim(),
            'telephone': _telNormalise(),
            'langue': 'fr',
          },
        );
        if (!mounted) return;
        if (r.user != null && (r.user!.identities?.isEmpty ?? false)) {
          setState(() => _erreur =
              'Cette adresse e-mail est déjà utilisée. Connectez-vous ou utilisez une autre adresse.');
          return;
        }
        if (r.session == null) {
          _aller(2); // il faut d'abord saisir le code reçu par e-mail
          _lancerAttente();
          return;
        }
        _compteCree = true; // confirmation e-mail non exigée par le projet
      }
      await _inscrireProfessionnel();
    } on AuthException catch (e) {
      if (mounted) setState(() => _erreur = _traduire(e.message));
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Erreur réseau, réessayez.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  /// Étape 3 : vérification du code reçu par e-mail, puis contrôle serveur.
  Future<void> _verifierCode(String code) async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      await supabase.auth.verifyOTP(
          type: OtpType.signup, email: _email.text.trim(), token: code);
      _compteCree = true;
      await _inscrireProfessionnel();
    } on AuthException catch (e) {
      if (mounted) setState(() => _erreur = _traduire(e.message));
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Erreur réseau, réessayez.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  /// Appelle l'Edge Function `inscrire-professionnel` : elle contrôle la
  /// cohérence CIN / diplôme et attribue le rôle « médecin » au compte.
  Future<void> _inscrireProfessionnel() async {
    try {
      await supabase.functions.invoke('inscrire-professionnel', body: {
        'role': 'medecin',
        'cin': _cin.text.trim(),
        'nomCinAr': _nomAr.text.trim(),
        'prenomCinAr': _prenomAr.text.trim(),
        'nom': _nomLat.text.trim(),
        'prenom': _prenomLat.text.trim(),
        'diplome': {
          'langue': _langueDip,
          'intitule': _diplome.text.trim(),
          'nom': _nomDip.text.trim(),
          'prenom': _prenomDip.text.trim(),
        },
      });
      if (mounted) _aller(3); // rôle attribué : profil professionnel
    } on FunctionException catch (e) {
      final d = e.details;
      final code = d is Map ? '${d['code']}' : '';
      if (!mounted) return;
      _aller(1); // retour à la vérification des pièces
      setState(() => _erreur = _messageInscription(code));
    }
  }

  String _messageInscription(String code) => switch (code) {
        'cin_invalide' => 'Numéro de CIN invalide (8 chiffres).',
        'noms_differents' =>
          'Le nom et le prénom ne correspondent pas entre la CIN et le diplôme.',
        'diplome_invalide' => "Le diplôme n'est pas un diplôme de médecine.",
        'cin_deja_utilisee' =>
          'Ce numéro de CIN est déjà utilisé par un autre compte.',
        'compte_non_vide' =>
          'Ce compte contient déjà des données : utilisez une autre adresse e-mail.',
        _ => "L'inscription a échoué. Réessayez dans un instant.",
      };

  Future<void> _renvoyer() async {
    if (_attente > 0) return;
    try {
      await supabase.auth.resend(type: OtpType.signup, email: _email.text.trim());
      if (mounted) {
        _lancerAttente();
        setState(() => _erreur = null);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _erreur = _traduire(e.message));
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Erreur réseau, réessayez.');
    }
  }

  void _terminer() {
    if (!_cleProfil.currentState!.validate()) return;
    // À brancher : enregistrement dans la table medecin (spécialité, adresse,
    // GPS, CNAM, TPE, PMR) une fois le rôle médecin attribué.
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Profil complété (aperçu : enregistrement à brancher).')));
    // Le rôle est désormais « médecin » : on force la relecture du rôle, puis on
    // revient à la racine, qui affiche alors l'accueil du médecin (et non client).
    rafraichirRole.value++;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // ---------- Écran ----------

  @override
  Widget build(BuildContext context) {
    if (kIsWeb && !_autoriserInscriptionWeb) {
      return Scaffold(
        backgroundColor: Pal.fond,
        body: Column(children: [
          const EnteteAuth(
              titre: 'Créer un compte', sousTitre: 'Application mobile requise'),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Bandeau(
                    "Le médecin crée son compte uniquement sur l'application mobile (Android ou iOS).",
                    alerte: true),
              ),
            ),
          ),
        ]),
      );
    }

    if (_etape == 2) {
      return PageCodeEmail(
        email: _email.text.trim(),
        attente: _attente,
        chargement: _chargement,
        erreur: _erreur,
        onVerifier: _verifierCode,
        onRenvoyer: _renvoyer,
        onRetour: () => _aller(1),
      );
    }

    const titres = [
      'Vos informations',
      "Vos pièces d'identité",
      'Vérifiez votre e-mail',
      'Profil professionnel',
    ];
    final contenu = switch (_etape) {
      0 => _etapeInfos(),
      1 => _etapePieces(),
      2 => const SizedBox.shrink(), // l'étape 3 a sa propre page (PageCodeEmail)
      _ => _etapeProfil(),
    };

    return Scaffold(
      backgroundColor: Pal.fond,
      body: Column(children: [
        EnteteAuth(
          titre: 'Créer un compte médecin',
          sousTitre: 'Étape ${_etape + 1} sur 4 · ${titres[_etape]}',
          bas: _stepper(),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    layoutBuilder: (c, p) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...p, if (c != null) c]),
                    child: KeyedSubtree(key: ValueKey(_etape), child: contenu),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _stepper() {
    const noms = ['Informations', 'Pièces', 'E-mail', 'Profil'];
    return Row(children: [
      for (var i = 0; i < 4; i++) ...[
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i == _etape
                ? Colors.white
                : (i < _etape ? Pal.b2 : Colors.white.withValues(alpha: 0.2)),
          ),
          child: i < _etape
              ? const Icon(Icons.check, size: 16, color: Pal.b8)
              : Text('${i + 1}',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: i == _etape ? Pal.b6 : Colors.white70)),
        ),
        if (i == _etape) ...[
          const SizedBox(width: 6),
          Text(noms[i],
              style: const TextStyle(
                  fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700)),
        ],
        if (i < 3)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: i < _etape ? Pal.b2 : Colors.white.withValues(alpha: 0.25),
            ),
          ),
      ],
    ]);
  }

  // ---------- Étape 1 : informations ----------
  Widget _etapeInfos() {
    final couleurs = [Pal.rouge, Pal.orange, Pal.b3, Pal.b4];
    final libelles = ['Très faible', 'Faible', 'Moyen', 'Bon', 'Excellent'];
    return Form(
      key: _cleInfos,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Bandeau(
            "Saisissez votre nom et prénom tels qu'ils figurent sur votre carte d'identité : ils seront vérifiés, puis non modifiables.",
            alerte: true),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: ChampPro(
                controleur: _prenom,
                libelle: 'Prénom',
                icone: Icons.person_outline,
                validateur: _obligatoire),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChampPro(
                controleur: _nom,
                libelle: 'Nom',
                icone: Icons.badge_outlined,
                validateur: _obligatoire),
          ),
        ]),
        ChampPro(
          controleur: _tel,
          libelle: 'Numéro de téléphone',
          icone: Icons.phone_outlined,
          type: TextInputType.phone,
          aide: '8 chiffres, avec ou sans +216',
          validateur: (v) => _reTel.hasMatch((v ?? '').replaceAll(RegExp(r'\s'), ''))
              ? null
              : 'Numéro tunisien invalide',
        ),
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
          onChange: (v) => setState(() => _force = _calculerForce(v)),
          validateur: (v) =>
              (v == null || v.length < 8) ? 'Au moins 8 caractères' : null,
          suffixe: IconButton(
            icon: Icon(
                _voir ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: Pal.gris),
            onPressed: () => setState(() => _voir = !_voir),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14, left: 2, right: 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 5,
                    margin: EdgeInsets.only(right: i < 3 ? 5 : 0),
                    decoration: BoxDecoration(
                      color: i < _force ? couleurs[_force.clamp(1, 4) - 1] : Pal.b0,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            Text(
                _mdp.text.isEmpty
                    ? 'Choisissez un mot de passe solide'
                    : libelles[_force],
                style: const TextStyle(fontSize: 12, color: Pal.gris)),
          ]),
        ),
        ChampPro(
          controleur: _mdp2,
          libelle: 'Confirmer le mot de passe',
          icone: Icons.lock_reset,
          cache: !_voir,
          validateur: (v) => v == _mdp.text ? null : 'Les mots de passe diffèrent',
        ),
        const SizedBox(height: 4),
        BoutonPlein(texte: 'Continuer', onTap: _validerInfos),
      ]),
    );
  }

  // ---------- Étape 2 : scan CIN + diplôme ----------
  Widget _etapePieces() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Bandeau(
          "La lecture se fait sur votre appareil par OCR. Aucune image de CIN ni de diplôme n'est envoyée ni conservée."),
      if (kIsWeb)
        const Bandeau(
            "Le scan est disponible uniquement sur l'application mobile (Android ou iOS).",
            alerte: true),
      if (_erreur != null) Bandeau(_erreur!, erreur: true),
      _carteScan(Icons.school_outlined, 'Diplôme', 'Docteur en médecine',
          _diplomeScanne),
      _carteScan(Icons.badge_outlined, "Carte d'identité (CIN)",
          'Lecture en arabe', _cinScannee),
      const SizedBox(height: 6),
      const Text('Vérifiez les informations',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Pal.b8)),
      const SizedBox(height: 4),
      const Text(
          'Corrigez les champs extraits si nécessaire. Le serveur contrôlera leur cohérence.',
          style: TextStyle(color: Pal.gris)),
      const SizedBox(height: 14),
      Form(
        key: _cleVerif,
        child: Column(children: [
          ChampPro(
            controleur: _cin,
            libelle: 'Numéro de CIN',
            icone: Icons.credit_card_outlined,
            type: TextInputType.number,
            maxLongueur: 8,
            formats: [FilteringTextInputFormatter.digitsOnly],
            aide: '8 chiffres',
            validateur: (v) =>
                RegExp(r'^\d{8}$').hasMatch(v ?? '') ? null : 'La CIN comporte 8 chiffres',
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: ChampPro(
                  controleur: _prenomLat,
                  libelle: 'Prénom (lettres latines)',
                  icone: Icons.person_outline,
                  validateur: _obligatoire),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChampPro(
                  controleur: _nomLat,
                  libelle: 'Nom (lettres latines)',
                  icone: Icons.badge_outlined,
                  validateur: _obligatoire),
            ),
          ]),
          ChampPro(
            controleur: _prenomAr,
            libelle: 'Prénom sur la CIN (en arabe)',
            icone: Icons.person_outline,
            validateur: _validerArabe,
          ),
          ChampPro(
            controleur: _nomAr,
            libelle: 'Nom sur la CIN (en arabe)',
            icone: Icons.badge_outlined,
            validateur: _validerArabe,
          ),
          ChampPro(
              controleur: _diplome,
              libelle: 'Intitulé du diplôme',
              icone: Icons.school_outlined,
              validateur: _obligatoire),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _langueDip,
              decoration: decorationPro('Langue du diplôme', Icons.translate),
              items: const [
                DropdownMenuItem(value: 'fr', child: Text('Français')),
                DropdownMenuItem(value: 'ar', child: Text('Arabe')),
              ],
              onChanged: (v) => setState(() => _langueDip = v ?? 'fr'),
            ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: ChampPro(
                  controleur: _prenomDip,
                  libelle: 'Prénom sur le diplôme',
                  icone: Icons.person_outline,
                  validateur: _obligatoire),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChampPro(
                  controleur: _nomDip,
                  libelle: 'Nom sur le diplôme',
                  icone: Icons.badge_outlined,
                  validateur: _obligatoire),
            ),
          ]),
        ]),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Pal.b0)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Contrôles effectués par le serveur',
              style: TextStyle(fontWeight: FontWeight.w700, color: Pal.b8)),
          const SizedBox(height: 10),
          for (final t in const [
            'Nom et prénom identiques sur la CIN et le diplôme',
            'Diplôme de médecine (les diplômes vétérinaires ou dentaires sont refusés)',
            'Numéro de CIN jamais utilisé par un autre compte',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.check_circle_outline, size: 18, color: Pal.b3),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(t,
                        style: const TextStyle(color: Pal.b7, fontSize: 13))),
              ]),
            ),
        ]),
      ),
      if (!_piecesPretes)
        const Bandeau('Scannez votre diplôme et votre CIN pour continuer.',
            alerte: true),
      BoutonPlein(
        texte: _apercuEtapes && !(_cinScannee && _diplomeScanne)
            ? 'Continuer (aperçu, sans scan)'
            : 'Continuer',
        chargement: _chargement,
        onTap: _validerPieces,
      ),
    ]);
  }

  Widget _carteScan(IconData icone, String titre, String sous, bool fait) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: fait ? Pal.b3 : Pal.b0)),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(color: Pal.b0, shape: BoxShape.circle),
          child: Icon(icone, color: Pal.b5),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.b8)),
            Text(sous, style: const TextStyle(color: Pal.gris, fontSize: 12)),
          ]),
        ),
        fait
            ? const Icon(Icons.check_circle, color: Pal.b3)
            : Presse(
                onTap: _scanner,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                      color: Pal.b4, borderRadius: BorderRadius.circular(12)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.document_scanner_outlined,
                        size: 18, color: Colors.white),
                    SizedBox(width: 6),
                    Text('Scanner',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
      ]),
    );
  }

  // ---------- Étape 4 : profil professionnel (cahier §3.1) ----------
  Widget _titreBloc(String t, IconData i) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Row(children: [
          Icon(i, color: Pal.b4, size: 20),
          const SizedBox(width: 8),
          Text(t,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: Pal.b8)),
        ]),
      );

  Widget _interrupteur(
      String titre, String? sous, bool v, ValueChanged<bool> f, IconData ic) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Pal.b0)),
      child: SwitchListTile(
        value: v,
        onChanged: f,
        activeTrackColor: Pal.b4,
        activeThumbColor: Colors.white,
        secondary: Icon(ic, color: Pal.b4),
        title: Text(titre,
            style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.b8)),
        subtitle: sous == null
            ? null
            : Text(sous, style: const TextStyle(color: Pal.gris, fontSize: 12)),
      ),
    );
  }

  Widget _etapeProfil() {
    final nomVerifie = '${_prenomLat.text} ${_nomLat.text}'.trim();
    return Form(
      key: _cleProfil,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Bandeau(
            "Complétez votre profil professionnel. Vous n'apparaîtrez aux patients qu'après la réussite des contrôles."),
        _titreBloc('Informations personnelles et professionnelles', Icons.person_outline),
        Center(
          child: Column(children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: Pal.b0,
              child: Icon(Icons.person, size: 44, color: Pal.b5),
            ),
            TextButton.icon(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ajout de photo : bientôt disponible.'))),
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text('Ajouter une photo (facultatif)'),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pal.b1)),
          child: Row(children: [
            const Icon(Icons.lock_outline, color: Pal.gris),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Nom et prénom (vérifiés)',
                    style: TextStyle(fontSize: 12, color: Pal.gris)),
                Text('Dr $nomVerifie',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Pal.b8)),
                const Text('Non modifiables : changement par l\'équipe, sur justificatif.',
                    style: TextStyle(fontSize: 11, color: Pal.gris)),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: DropdownButtonFormField<String>(
            initialValue: _specialite,
            isExpanded: true,
            decoration:
                decorationPro('Spécialité médicale', Icons.medical_services_outlined),
            items: [
              for (final s in _specialites)
                DropdownMenuItem(value: s, child: Text(s)),
            ],
            onChanged: (v) => setState(() => _specialite = v),
            validator: (v) => v == null ? 'Choisissez une spécialité' : null,
          ),
        ),
        ChampPro(
          controleur: _tel,
          libelle: 'Numéro de téléphone',
          icone: Icons.phone_outlined,
          type: TextInputType.phone,
          validateur: (v) => _reTel.hasMatch((v ?? '').replaceAll(RegExp(r'\s'), ''))
              ? null
              : 'Numéro tunisien invalide',
        ),
        _interrupteur(
            'WhatsApp identique au téléphone',
            null,
            _waIdentique,
            (v) => setState(() => _waIdentique = v),
            Icons.chat_outlined),
        if (!_waIdentique)
          ChampPro(
            controleur: _wa,
            libelle: 'Numéro WhatsApp',
            icone: Icons.chat_outlined,
            type: TextInputType.phone,
            validateur: (v) => _reTel.hasMatch((v ?? '').replaceAll(RegExp(r'\s'), ''))
                ? null
                : 'Numéro tunisien invalide',
          ),
        _titreBloc('Cabinet', Icons.local_hospital_outlined),
        _interrupteur('Je reçois des patients au cabinet', null, _recoit,
            (v) => setState(() => _recoit = v), Icons.meeting_room_outlined),
        if (_recoit) ...[
          ChampPro(
            controleur: _adresse,
            libelle: 'Adresse du cabinet',
            icone: Icons.place_outlined,
            validateur: _obligatoire,
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Presse(
              onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Localisation GPS : bientôt disponible.'))),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                    color: Pal.b0, borderRadius: BorderRadius.circular(14)),
                child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.my_location, size: 20, color: Pal.b5),
                  SizedBox(width: 8),
                  Text('Utiliser ma position GPS',
                      style: TextStyle(color: Pal.b5, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ],
        _titreBloc('Informations complémentaires', Icons.tune),
        _interrupteur('Accepte la CNAM', null, _cnam,
            (v) => setState(() => _cnam = v), Icons.verified_user_outlined),
        _interrupteur('Dispose d\'un TPE', 'Paiement par carte', _tpe,
            (v) => setState(() => _tpe = v), Icons.credit_card),
        _interrupteur('Cabinet accessible PMR', 'Personnes à mobilité réduite', _pmr,
            (v) => setState(() => _pmr = v), Icons.accessible),
        const Bandeau(
            "L'acceptation des patients sans rendez-vous est déduite de vos horaires de travail (plages « sans rendez-vous »). Vous les renseignerez dans l'onglet Horaires."),
        const SizedBox(height: 4),
        BoutonPlein(texte: 'Terminer', onTap: _terminer),
      ]),
    );
  }
}