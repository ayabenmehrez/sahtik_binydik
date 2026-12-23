// Sous-pages ouvertes depuis le profil.
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_service.dart';
import '../accueil/style_accueil.dart';
import 'activites/activites_depot.dart';
import 'page_adresses.dart';
import 'dossier/dossier_modeles.dart' show erreurTelephone, texteOuNull;
import 'activites/page_activites.dart' show PageActivites;
import 'theme_profil.dart';

export 'activites/activites_depot.dart' show lireListe;
export 'activites/page_activites.dart' show PageActivites, PageAlertes, PageContacts, PageHistorique;

bool alerteActive(dynamic a) =>
    a is! Map || !['notifiee', 'expiree', 'annulee'].contains(a['statut']);

/// Consultations et soins terminés.
Future<List<dynamic>> lireHistorique() async {
  final (rdv, soins) = await (lireListe('lire_mes_rendez_vous'), lireListe('lire_mes_demandes_soin')).wait;
  return [...rdv, ...soins]
      .where((e) => e is Map && ['termine', 'terminee'].contains(e['statut']))
      .toList();
}

// ---------------------------------------------------------------- Mon profil

class PageModifierProfil extends StatefulWidget {
  const PageModifierProfil({super.key});

  @override
  State<PageModifierProfil> createState() => _PageModifierProfilState();
}

class _PageModifierProfilState extends State<PageModifierProfil> {
  final _formulaire = GlobalKey<FormState>();
  final _prenom = TextEditingController();
  final _nom = TextEditingController();
  final _telephone = TextEditingController();
  final _whatsapp = TextEditingController();
  String _langue = 'fr';
  bool _pret = false;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final p = await db
          .from('profiles')
          .select('nom, prenom, telephone, whatsapp, langue')
          .eq('id', db.auth.currentUser!.id)
          .single();
      if (!mounted) return;
      _prenom.text = p['prenom'] ?? '';
      _nom.text = p['nom'] ?? '';
      _telephone.text = p['telephone'] ?? '';
      _whatsapp.text = p['whatsapp'] ?? '';
      _langue = p['langue'] == 'ar' ? 'ar' : 'fr';
      setState(() => _pret = true);
    } catch (e) {
      debugPrint('Lecture du profil : $e');
      if (mounted) message(context, 'Chargement impossible. Revenez en arrière.');
    }
  }

  @override
  void dispose() {
    _prenom.dispose();
    _nom.dispose();
    _telephone.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() => _envoi = true);
    try {
      await db.from('profiles').update({
        'prenom': _prenom.text.trim(),
        'nom': _nom.text.trim(),
        'telephone': _telephone.text.trim(),
        'whatsapp': texteOuNull(_whatsapp.text),
        'langue': _langue,
      }).eq('id', db.auth.currentUser!.id);
      if (!mounted) return;
      message(context, 'Profil mis à jour');
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Mise à jour du profil : $e');
      if (!mounted) return;
      setState(() => _envoi = false);
      message(context, 'Enregistrement impossible. Réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    String? obligatoire(String? v) => texteOuNull(v) == null ? 'Ce champ est obligatoire.' : null;
    final email = db.auth.currentUser?.email;
    final prenom = TextFormField(controller: _prenom, textCapitalization: TextCapitalization.words, autofillHints: const [AutofillHints.givenName], decoration: const InputDecoration(labelText: 'Prénom'), validator: obligatoire);
    final nom = TextFormField(controller: _nom, textCapitalization: TextCapitalization.words, autofillHints: const [AutofillHints.familyName], decoration: const InputDecoration(labelText: 'Nom'), validator: obligatoire);
    final telephone = TextFormField(controller: _telephone, keyboardType: TextInputType.phone, autofillHints: const [AutofillHints.telephoneNumber], decoration: const InputDecoration(labelText: 'Téléphone'), validator: (v) => obligatoire(v) ?? erreurTelephone(v));
    final whatsapp = TextFormField(controller: _whatsapp, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'WhatsApp (facultatif)'), validator: erreurTelephone);
    return PageElegante(
      largeur: 680,
      titre: 'Mes informations',
      child: !_pret
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formulaire,
              child: LayoutBuilder(builder: (context, c) {
                Widget paire(Widget a, Widget b) => c.maxWidth >= 560
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)])
                    : Column(children: [a, const SizedBox(height: 14), b]);
                return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                  Verre(
                    marge: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      paire(prenom, nom),
                      const SizedBox(height: 14),
                      paire(telephone, whatsapp),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _langue,
                        decoration: const InputDecoration(labelText: 'Langue des notifications'),
                        items: const [
                          DropdownMenuItem(value: 'fr', child: Text('Français')),
                          DropdownMenuItem(value: 'ar', child: Text('العربية')),
                        ],
                        onChanged: (v) => _langue = v ?? 'fr',
                      ),
                      if (email != null) ...[
                        const SizedBox(height: 18),
                        const Text('E-mail de connexion', style: TextStyle(fontSize: 13, color: Teintes.encreDouce)),
                        Text(email, style: const TextStyle(fontSize: 15, color: Teintes.encre)),
                      ],
                      const SizedBox(height: 22),
                      FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                        onPressed: _envoi ? null : _enregistrer,
                        child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer'),
                      ),
                    ]),
                  ),
                ]);
              }),
            ),
    );
  }
}

// ---------------------------------------------------------------- Paramètres

class PageParametres extends StatelessWidget {
  const PageParametres({super.key});

  Future<void> _consentement(BuildContext context) async {
    try {
      final p = await db
          .from('profiles')
          .select('consentement_sante_le')
          .eq('id', db.auth.currentUser!.id)
          .single();
      if (!context.mounted) return;
      if (p['consentement_sante_le'] != null) {
        message(context, 'Consentement déjà enregistré.');
        return;
      }
      final accepte = await dialogueClient<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Données de santé'),
          content: const Text(
            "J'accepte le traitement de mes données de santé "
            '(loi tunisienne n° 2004-63).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text("J'accepte"),
            ),
          ],
        ),
      );
      if (accepte != true) return;
      await db.rpc('donner_consentement_sante');
      if (context.mounted) message(context, 'Consentement enregistré.');
    } catch (e) {
      debugPrint('Consentement : $e');
      if (context.mounted) message(context, 'Action impossible. Réessayez.');
    }
  }

  Future<void> _deconnecter(BuildContext context) async {
    Navigator.of(context).popUntil((route) => route.isFirst);
    await ServicePush.instance.avantDeconnexion(); // cet appareil ne reçoit plus les messages de ce compte
    await db.auth.signOut();
  }

  Future<void> _supprimerCompte(BuildContext context) async {
    final confirme = await dialogueClient<bool>(
      context: context,
      builder: (_) => const _DialogueSaisie(
        titre: 'Supprimer mon compte ?',
        aide: 'Action définitive. Tapez SUPPRIMER.',
        attendu: 'SUPPRIMER',
      ),
    );
    if (confirme != true || !context.mounted) return;
    final navigateur = Navigator.of(context);
    try {
      await db.functions.invoke(
        'supprimer-compte',
        body: {'confirmation': 'SUPPRIMER'},
      );
    } catch (e) {
      debugPrint('Suppression du compte : $e');
      final bloque = e is FunctionException && e.details is Map && (e.details as Map)['code'] == 'obligations_en_cours';
      if (!context.mounted) return;
      if (!bloque) {
        message(context, 'Suppression impossible. Vérifiez votre connexion puis réessayez.');
        return;
      }
      await dialogueClient<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Compte pas encore supprimé'),
          content: const Text('Un rendez-vous, une réservation ou un soin est encore en cours. Terminez-le ou annulez-le dans « Mes activités », puis recommencez.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer')),
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageActivites()));
              },
              child: const Text('Mes activités'),
            ),
          ],
        ),
      );
      return;
    }
    navigateur.popUntil((route) => route.isFirst);
    await db.auth.signOut(scope: SignOutScope.local);
  }

  @override
  Widget build(BuildContext context) {
    return PageElegante(
      largeur: 680,
      titre: 'Paramètres',
      // Contexte sous le thème de la page, pour que les fenêtres aient le même style
      child: Builder(builder: (context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          GroupeMenu(titre: 'Compte', lignes: [
            LigneMenu(
              icone: Icons.person_outline,
              titre: 'Mes informations',
              detail: 'Nom, téléphone, WhatsApp, langue',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageModifierProfil())),
            ),
            LigneMenu(
              icone: Icons.home_outlined,
              titre: 'Mes adresses',
              detail: 'Pour les soins à domicile',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageAdresses())),
            ),
            LigneMenu(icone: Icons.lock_outline, titre: 'Changer le mot de passe', onTap: () => choisirMotDePasse(context)),
          ]),
          const _ReglagePush(),
          const SizedBox(height: 22),
          GroupeMenu(titre: 'Confidentialité', lignes: [
            LigneMenu(
              icone: Icons.health_and_safety_outlined,
              titre: 'Accord sur mes données de santé',
              detail: 'Nécessaire pour le dossier médical et l’assistant',
              onTap: () => _consentement(context),
            ),
          ]),
          const SizedBox(height: 22),
          GroupeMenu(lignes: [
            LigneMenu(icone: Icons.logout, titre: 'Se déconnecter', onTap: () => _deconnecter(context)),
            LigneMenu(icone: Icons.delete_outline, titre: 'Supprimer mon compte', couleur: Teintes.urgence, onTap: () => _supprimerCompte(context)),
          ]),
        ],
      )),
    );
  }
}

/// Notifications push de cet appareil. Caché là où elles n'existent pas (iPhone, ou Firebase non configuré).
class _ReglagePush extends StatelessWidget {
  const _ReglagePush();

  Future<void> _changer(BuildContext context, ServicePush push) async {
    if (push.etat == EtatPush.active) {
      await push.desactiver();
    } else if (!await push.activer() && context.mounted) {
      message(context, 'Notifications non activées. Autorisez-les dans les réglages de votre appareil, puis réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final push = ServicePush.instance;
    return ListenableBuilder(
      listenable: push,
      builder: (context, _) => push.etat == EtatPush.indisponible
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 22),
              child: GroupeMenu(titre: 'Notifications', lignes: [
                LigneMenu(
                  icone: push.etat == EtatPush.active ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                  titre: push.etat == EtatPush.active ? 'Activées sur cet appareil' : 'Désactivées sur cet appareil',
                  detail: push.etat == EtatPush.active ? 'Touchez pour les couper' : 'Touchez pour être prévenu même si l’application est fermée',
                  onTap: () => _changer(context, push),
                ),
              ]),
            ),
    );
  }
}

/// Nouveau mot de passe du compte connecté.
Future<void> choisirMotDePasse(BuildContext context) => dialogueClient<void>(context: context, builder: (_) => const _DialogueMotDePasse());

class _DialogueSaisie extends StatefulWidget {
  const _DialogueSaisie({
    required this.titre,
    required this.aide,
    required this.attendu,
  });

  final String titre;
  final String aide;
  final String attendu;

  @override
  State<_DialogueSaisie> createState() => _DialogueSaisieState();
}

class _DialogueSaisieState extends State<_DialogueSaisie> {
  final _saisie = TextEditingController();

  @override
  void dispose() {
    _saisie.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titre),
      content: TextField(
        controller: _saisie,
        decoration: InputDecoration(helperText: widget.aide),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _saisie.text == widget.attendu
              ? () => Navigator.of(context).pop(true)
              : null,
          child: const Text('Confirmer'),
        ),
      ],
    );
  }
}

class _DialogueMotDePasse extends StatefulWidget {
  const _DialogueMotDePasse();

  @override
  State<_DialogueMotDePasse> createState() => _DialogueMotDePasseState();
}

class _DialogueMotDePasseState extends State<_DialogueMotDePasse> {
  final _motDePasse = TextEditingController();
  bool _visible = false;
  bool _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (_motDePasse.text.length < 8) {
      setState(() => _erreur = '8 caractères minimum');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await db.auth.updateUser(UserAttributes(password: _motDePasse.text));
      if (!mounted) return;
      message(context, 'Mot de passe modifié');
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Mot de passe : $e');
      if (!mounted) return;
      setState(() {
        _envoi = false;
        _erreur = 'Modification refusée';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouveau mot de passe'),
      content: TextField(
        controller: _motDePasse,
        obscureText: !_visible,
        autofocus: true,
        autofillHints: const [AutofillHints.newPassword],
        onSubmitted: (_) => _valider(),
        decoration: InputDecoration(
          labelText: '8 caractères minimum',
          errorText: _erreur,
          suffixIcon: IconButton(
            tooltip: _visible ? 'Masquer' : 'Afficher',
            onPressed: () => setState(() => _visible = !_visible),
            icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _envoi ? null : _valider,
          child: const Text('Valider'),
        ),
      ],
    );
  }
}