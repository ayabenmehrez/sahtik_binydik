import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'composants_auth.dart';

class PageInscriptionClient extends StatefulWidget {
  const PageInscriptionClient({super.key, this.surConnexion});

  /// Ouvre la connexion quand elle n'est pas déjà sous cette page
  /// (inscription ouverte directement depuis l'accueil).
  final VoidCallback? surConnexion;

  @override
  State<PageInscriptionClient> createState() => _PageInscriptionClientState();
}

class _PageInscriptionClientState extends State<PageInscriptionClient> {
  final _formKey = GlobalKey<FormState>();
  final _prenomCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _mdpCtrl = TextEditingController();
  final _mdp2Ctrl = TextEditingController();

  bool _cache = true;
  bool _chargement = false;

  @override
  void dispose() {
    for (final c in [
      _prenomCtrl, _nomCtrl, _telCtrl, _emailCtrl, _mdpCtrl, _mdp2Ctrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _telephoneInternational(String saisie) {
    final c = saisie.replaceAll(RegExp(r'[^0-9+]'), '');
    if (c.startsWith('+')) return c;
    if (c.startsWith('216')) return '+$c';
    return '+216$c';
  }

  Future<void> _inscrire() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _chargement = true);
    try {
      // Clés de métadonnées reprises de l'ancien connexion.dart (guide 9.2).
      // À valider avec la fonction du trigger de création de profil.
      final res = await Supabase.instance.client.auth.signUp(
        email: _emailCtrl.text.trim(),
        password: _mdpCtrl.text,
        data: {
          'prenom': _prenomCtrl.text.trim(),
          'nom': _nomCtrl.text.trim(),
          'telephone': _telephoneInternational(_telCtrl.text),
          'langue': 'fr',
        },
      );
      if (!mounted) return;
      if (res.session == null) {
        // Confirmation par email activée : pas de session tout de suite.
        afficherMessage(context,
            'Compte créé. Vérifiez votre email pour confirmer votre inscription.');
        _versConnexion();
      } else {
        // Session ouverte : on retire les pages empilées pour laisser
        // apparaître l'espace affiché par la porte des rôles.
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      final m = e.message.toLowerCase();
      afficherMessage(
          context,
          m.contains('already')
              ? 'Un compte existe déjà avec cet email.'
              : m.contains('password')
                  ? 'Mot de passe trop faible.'
                  : 'Inscription impossible : ${e.message}');
    } catch (_) {
      if (mounted) {
        afficherMessage(context, 'Inscription impossible. Vérifiez votre réseau.');
      }
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  void _versConnexion() {
    final ouvrir = widget.surConnexion;
    if (ouvrir != null) {
      ouvrir();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  String? _obligatoire(String? v, String msg) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  @override
  Widget build(BuildContext context) {
    return CadreAuth(
      ligne1: 'Créez votre',
      ligne2: 'compte patient !',
      description:
          'Rejoignez la plateforme pour gérer\nvotre santé en toute simplicité.',
      connexionActif: false,
      onConnexion: _versConnexion,
      enfant: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _prenomCtrl,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: champAuth('Prénom', Icons.person_outline),
              validator: (v) => _obligatoire(v, 'Saisissez votre prénom'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nomCtrl,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              decoration: champAuth('Nom', Icons.badge_outlined),
              validator: (v) => _obligatoire(v, 'Saisissez votre nom'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _telCtrl,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: champAuth('Téléphone (ex. 20 123 456)', Icons.phone_outlined),
              validator: (v) {
                final c = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                if (c.isEmpty) return 'Saisissez votre téléphone';
                final ok = c.length == 8 || (c.length == 11 && c.startsWith('216'));
                return ok ? null : 'Numéro tunisien invalide (8 chiffres)';
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: champAuth('Email', Icons.mail_outline),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Saisissez votre email';
                return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                    ? null
                    : 'Email invalide';
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _mdpCtrl,
              obscureText: _cache,
              textInputAction: TextInputAction.next,
              decoration: champAuth(
                'Mot de passe (8 caractères min.)',
                Icons.lock_outline,
                suffixe: IconButton(
                  icon: Icon(
                      _cache
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: authBleu),
                  onPressed: () => setState(() => _cache = !_cache),
                ),
              ),
              validator: (v) => (v == null || v.length < 8)
                  ? 'Au moins 8 caractères'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _mdp2Ctrl,
              obscureText: _cache,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _inscrire(),
              decoration: champAuth('Confirmer le mot de passe', Icons.lock_reset),
              validator: (v) =>
                  v != _mdpCtrl.text ? 'Les mots de passe diffèrent' : null,
            ),
            const SizedBox(height: 22),
            BoutonPrincipal(
                texte: 'Créer mon compte',
                chargement: _chargement,
                onPressed: _inscrire),
          ],
        ),
      ),
    );
  }
}