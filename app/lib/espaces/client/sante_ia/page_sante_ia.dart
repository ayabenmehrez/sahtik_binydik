import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../authentification/composants_auth.dart' show authBleu, authBleuFonce, authBleuVif;
import '../pharmacies/explorer_modeles.dart' show gouvernorats;
import '../accueil/mascotte.dart';
import '../accueil/style_accueil.dart' show dialogueClient;
import 'agent_service.dart';
import 'page_scanner.dart';
import 'scan_ordonnance_service.dart';
import 'langue.dart';
import 'urgence.dart';
import 'widgets_resultats_agent.dart';

const _gris = Color(0xFF5B6F94);

/// Onglet « IA Santé » : discussion avec l'IA Agent (cahier client §9).
///
/// Les actions importantes (rendez-vous, demande de soin, réservation) ne sont jamais faites par
/// l'agent : les boutons des fiches appellent les callbacks ci-dessous, qui ouvrent les écrans
/// existants de l'application (où le client confirme). Tant qu'un écran n'existe pas, un message
/// « bientôt disponible » s'affiche.
class PageSanteIa extends StatefulWidget {
  const PageSanteIa({
    super.key,
    this.service,
    this.onPrendreRendezVous,
    this.onDemanderSoin,
    this.onReserver,
    this.onRechercheDirecte,
    this.prenom,
    this.actionEntete,
    this.onSaisie,
    this.mascotteDehors = false,
  });

  /// Remplacé dans les tests.
  final AgentService? service;

  /// Profil du médecin et prise de rendez-vous (§7). Reçoit la fiche renvoyée par l'agent.
  final void Function(Map<String, dynamic> medecin)? onPrendreRendezVous;

  /// Demande de soin à domicile (§8) : `infirmier` null = mode diffusion (Broadcast).
  final void Function({String? typeSoin, Map<String, dynamic>? infirmier})? onDemanderSoin;

  /// Réservation (§5.3) préremplie avec les médicaments disponibles dans cette pharmacie.
  final void Function(Map<String, dynamic> pharmacie, List<MedicamentChoisi> medicaments)? onReserver;

  /// Ouvre la recherche de l'application (onglet Explorer) quand l'assistant est saturé.
  final VoidCallback? onRechercheDirecte;

  /// Prénom affiché dans l'accueil de l'assistant (jamais envoyé au modèle).
  final String? prenom;

  /// Bouton ajouté à l'en-tête par l'écran qui contient l'assistant (plein écran).
  final Widget Function(double largeur)? actionEntete;

  /// Le client touche le champ ou écrit : l'accueil agrandit l'assistant.
  final VoidCallback? onSaisie;

  /// true : l'accueil dessine la mascotte par-dessus le bord du panneau, l'en-tête lui garde sa place.
  final bool mascotteDehors;

  @override
  State<PageSanteIa> createState() => PageSanteIaState();
}

/// Publique : l'accueil y dépose l'ordonnance lue avec le bouton central « Scanner ».
class PageSanteIaState extends State<PageSanteIa> {
  late final _service = widget.service ?? AgentService();
  final _memoire = MemoireAgent();
  final _saisie = TextEditingController();
  final _defilement = ScrollController();
  final _focusSaisie = FocusNode();
  final List<MessageChat> _messages = [];

  bool _enCours = false;

  /// Réponse en train d'arriver : texte déjà contrôlé par le serveur, puis recherche dans la base.
  String _partiel = '';
  bool _recherche = false;

  void _effacerPartiel() {
    _partiel = '';
    _recherche = false;
  }

  /// Change à chaque nouvelle demande, urgence ou conversation : une réponse devenue inutile est ignorée.
  int _demande = 0;
  int? _restant;
  List<String> _motsCles = const [];

  @override
  void initState() {
    super.initState();
    _service.preparer();
    _memoire.motsCles().then((m) {
      if (mounted) setState(() => _motsCles = m);
    });
  }

  @override
  void dispose() {
    _saisie.dispose();
    _defilement.dispose();
    _focusSaisie.dispose();
    super.dispose();
  }

  /// Appelé par la barre « Demander à Sa7tik » de l'accueil.
  void focaliser() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusSaisie.requestFocus();
      });

  // ---------- Envoi ----------

  Future<void> _envoyer([String? texteImpose]) async {
    final texte = (texteImpose ?? _saisie.text).trim();
    if (texte.isEmpty) return;
    // Urgence par règles, sur l'appareil, AVANT tout appel au modèle (§9.11), même si une réponse est attendue
    final u = detecterUrgence(texte);
    if (_enCours && !u.urgence) return;
    _saisie.clear();
    final question = MessageChat.client(texte);
    setState(() => _messages.add(question));
    _defiler();

    if (u.urgence) {
      _demande++;
      _enCours = false;
      _effacerPartiel();
      final parler = parlerConversation(_messages.where((m) => m.deClient).map((m) => m.texte));
      setState(() => _messages.add(MessageChat.agent(ReponseAgent(
            code: 'ok',
            urgence: true,
            intention: 'urgence',
            message: messageUrgence(parler, u.categorie),
            parler: parler,
          ))));
      _defiler();
      return;
    }

    final demande = ++_demande;
    setState(() {
      _enCours = true;
      _effacerPartiel();
    });
    try {
      if (!await _verifierConsentement()) {
        if (!mounted || demande != _demande) return;
        setState(() {
          question.echec = true;
          _messages.add(_erreur(
              "L'assistant a besoin de ton accord pour traiter des informations de santé. Tu peux toujours utiliser la recherche directe."));
        });
        return;
      }
      if (demande != _demande) return;
      final r = await _service.envoyer(
        _messages.where((m) => !_horsHistorique(m)).toList(),
        surTexte: (t) {
          if (!mounted || demande != _demande) return;
          setState(() => _partiel = t);
          _defiler(suivre: true);
        },
        surRecherche: () {
          if (mounted && demande == _demande) setState(() => _recherche = true);
        },
      );
      if (!mounted || demande != _demande) return;
      setState(() {
        question.echec = r.modeDegrade;
        _messages.add(MessageChat.agent(r)..revele = _partiel.isNotEmpty || r.code != 'ok' || r.urgence || MediaQuery.disableAnimationsOf(context));
        if (r.restant != null) _restant = r.restant;
        _enCours = false;
        _effacerPartiel();
      });
      if (r.motsCles.isNotEmpty) {
        await _memoire.ajouterMotsCles(r.motsCles);
        final mots = await _memoire.motsCles();
        if (mounted) setState(() => _motsCles = mots);
      }
    } on AgentException catch (e) {
      if (mounted && demande == _demande) {
        setState(() {
          question.echec = true;
          _messages.add(_erreur(e.message));
        });
      }
    } finally {
      if (mounted && demande == _demande) {
        setState(() {
          _enCours = false;
          _effacerPartiel();
        });
        _defiler();
      }
    }
  }

  /// Renvoie la dernière question restée sans réponse, sans la dupliquer dans la conversation.
  void _reessayer() {
    final i = _messages.lastIndexWhere((m) => m.deClient);
    if (_enCours || i < 0) return;
    final texte = _messages[i].texte;
    setState(() => _messages.removeRange(i, _messages.length));
    _envoyer(texte);
  }

  void _nouvelleConversation() => setState(() {
        _demande++;
        _enCours = false;
        _effacerPartiel();
        _messages.clear();
      });

  MessageChat _erreur(String texte) => MessageChat.agent(ReponseAgent(code: 'erreur', message: texte));
  // Erreurs, mode dégradé et synthèses calculées sur l'appareil ne sont pas renvoyés au modèle
  bool _horsHistorique(MessageChat m) =>
      m.echec || m.reponse?.code == 'erreur' || m.reponse?.modeDegrade == true || m.reponse?.resultats?['type'] == 'pharmacies';

  /// [suivre] : texte en direct ; on ne ramène pas en bas un client remonté relire plus haut.
  void _defiler({bool suivre = false}) {
    if (suivre && _defilement.hasClients && _defilement.position.extentAfter > 160) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_defilement.hasClients) {
        _defilement.animateTo(_defilement.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<bool> _verifierConsentement() async {
    if (await _service.consentementDonne()) return true;
    if (!mounted) return false;
    final accepte = await dialogueClient<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Avant de commencer', style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          "Tes messages sont envoyés à un fournisseur d'intelligence artificielle pour être compris. "
          "Aucun nom, e-mail ni identifiant de ton compte ne lui est transmis, et Sa7tik binydik n'enregistre pas tes conversations. "
          "Avec l'offre gratuite utilisée pendant les essais, Google peut utiliser les messages pour améliorer ses produits : "
          "n'écris ni nom, ni adresse, ni numéro.\n\n"
          "L'assistant ne remplace pas un médecin et ne fait aucun diagnostic.\n\n"
          "J'accepte le traitement de mes données de santé (loi n° 2004-63).",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Refuser')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: authBleu),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("J'accepte"),
          ),
        ],
      ),
    );
    if (accepte != true) return false;
    try {
      await _service.donnerConsentement();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- Actions déclenchées par les fiches ----------

  Future<void> _chercherPharmacies(MessageChat source, List<MedicamentChoisi> liste) async {
    if (liste.isEmpty) return;
    final demande = ++_demande;
    setState(() {
      source.traite = true;
      _enCours = true;
    });
    try {
      final d = await _service.chercherPharmacies(liste);
      if (!mounted || demande != _demande) return;
      setState(() => _messages.add(MessageChat.agent(ReponseAgent(
            code: 'ok',
            intention: 'recherche_medicament',
            message: resumePharmacies(d, source.reponse?.parler ?? Parler.fr),
            parler: source.reponse?.parler ?? Parler.fr,
            resultats: d,
          ))));
    } on AgentException catch (e) {
      if (!mounted || demande != _demande) return;
      // Position inconnue : le client choisit une ville et la recherche repart
      if (e.code == 'position_requise' && _service.centreChoisi == null && await _choisirVille()) {
        if (mounted && demande == _demande) await _chercherPharmacies(source, liste);
        return;
      }
      if (mounted && demande == _demande) {
        setState(() {
          source.traite = false;
          _messages.add(_erreur(e.message));
        });
      }
    } finally {
      if (mounted && demande == _demande) {
        setState(() => _enCours = false);
        _defiler();
      }
    }
  }

  Future<bool> _choisirVille() async {
    final nom = await dialogueClient<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Autour de quelle ville ?'),
        children: [
          for (final v in gouvernorats.keys) SimpleDialogOption(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13), onPressed: () => Navigator.pop(ctx, v), child: Text(v)),
        ],
      ),
    );
    final c = gouvernorats[nom];
    if (c == null) return false;
    _service.centreChoisi = (lat: c[0], lon: c[1]);
    _info('Recherche à 10 km autour de $nom.');
    return true;
  }

  void _ouvrirScanner() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => PageScanner(onConfirmer: (lignes) {
        Navigator.of(ctx).pop();
        traiterOrdonnance(lignes);
      }),
    ));
  }

  /// Ordonnance vérifiée par le client dans le scanner : recherche dans les pharmacies.
  void traiterOrdonnance(List<LigneOrdonnance> lignes) {
    final liste = <MedicamentChoisi>[];
    final ignores = <String>[];
    for (final l in lignes) {
      final c = l.choix;
      if (c == null || c.id == null) {
        ignores.add(l.lu);
        continue;
      }
      if (liste.any((x) => x.id == c.id.toString())) continue;
      liste.add(MedicamentChoisi(id: c.id.toString(), nom: c.libelle, dci: c.dci, surOrdonnance: c.surOrdonnance));
    }
    if (liste.isEmpty) {
      _info("Aucun médicament de l'ordonnance n'a été reconnu dans le catalogue.");
      return;
    }
    if (liste.length > 10) ignores.addAll(liste.skip(10).map((m) => m.nom));
    if (ignores.isNotEmpty) _info('Non recherchés : ${ignores.join(', ')}. Demande conseil à ton pharmacien.');
    final source = MessageChat.client(
        "Ordonnance analysée : ${liste.take(10).map((m) => m.nom).join(', ')}");
    setState(() => _messages.add(source));
    _chercherPharmacies(source, liste.take(10).toList());
  }

  Future<void> _creerAlerte(String medicamentId, String nom) async {
    final ok = await dialogueClient<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Créer une alerte ?'),
        content: Text('Tu seras prévenu quand « $nom » sera de nouveau disponible dans une pharmacie à moins de 5 km (pendant 30 jours).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: authBleu),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Me prévenir')),
        ],
      ),
    );
    if (ok != true) return;
    final code = await _service.creerAlerte(medicamentId);
    _info(switch (code) {
      'ok' => 'Alerte créée. Tu la retrouves dans ton profil.',
      'deja_disponible' => 'Ce médicament est déjà disponible près de toi.',
      'limite_alertes_atteinte' => 'Tu as déjà 10 alertes actives.',
      'position_invalide' => 'Active ta localisation pour créer une alerte.',
      _ => "Impossible de créer l'alerte pour le moment.",
    });
  }

  void _info(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _bientot(String quoi) => _info('$quoi : bientôt disponible depuis l\'assistant.');

  Future<void> _garder(MessageChat m) async {
    await _memoire.garderReponse(m.reponse != null ? texteCompletReponse(m.reponse!) : m.texte);
    setState(() => m.sauvegarde = true);
    _info('Réponse gardée sur cet appareil.');
  }

  Future<void> _voirReponsesGardees() async {
    final liste = await _memoire.reponsesUtiles();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: liste.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Aucune réponse gardée. Appuie sur le signet d\'une réponse pour la garder sur cet appareil.'),
              )
            : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: liste.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, i) => ListTile(
                  title: Text(liste[i].texte, textDirection: estArabe(liste[i].texte) ? TextDirection.rtl : null),
                  subtitle: Text('${liste[i].le.day}/${liste[i].le.month}/${liste[i].le.year}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await _memoire.supprimerReponse(i);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ),
              ),
      ),
    );
  }

  // ---------- UI ----------

  static const _fond = Color(0xFFF4F7FD);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fond,
      body: Column(
        children: [
          _entete(),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _messages.isEmpty ? _accueil() : _liste(),
            ),
          ),
          _barreSaisie(),
        ],
      ),
    );
  }

  Widget _entete() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFFE6EEFC)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border(bottom: BorderSide(color: Color(0xFFD7E1F1))),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
            child: LayoutBuilder(builder: (context, c) => Column(children: [
              Row(children: [
                if (widget.mascotteDehors)
                  const SizedBox(width: PlaceMascotte.reserve - 16)
                else
                  const Padding(padding: EdgeInsets.only(right: 10), child: MascotteSa7tik(pose: PoseSa7tik.salut, hauteur: 72, ombre: true)),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('IA Santé', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: authBleuFonce, letterSpacing: -0.3)),
                    Text('Sa7tik, ton assistant', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: _gris)),
                  ]),
                ),
                if (_restant != null)
                  Tooltip(
                    message: 'Questions restantes aujourd\'hui',
                    child: Text('$_restant/30', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: authBleu)),
                  ),
                if (widget.actionEntete != null) ...[const SizedBox(width: 8), widget.actionEntete!(c.maxWidth)],
                PopupMenuButton<String>(
                  tooltip: 'Options de l\'assistant',
                  icon: const Icon(Icons.more_vert, color: authBleuFonce),
                  onSelected: (v) {
                    if (v == 'gardees') _voirReponsesGardees();
                    if (v == 'nouvelle') _nouvelleConversation();
                    if (v == 'scanner') _ouvrirScanner();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'nouvelle', child: ListTile(leading: Icon(Icons.add_comment_outlined), title: Text('Nouvelle conversation'))),
                    PopupMenuItem(value: 'scanner', child: ListTile(leading: Icon(Icons.document_scanner_outlined), title: Text('Scanner une ordonnance'))),
                    PopupMenuItem(value: 'gardees', child: ListTile(leading: Icon(Icons.bookmarks_outlined), title: Text('Réponses gardées'))),
                  ],
                ),
              ]),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(children: [
                  const Icon(Icons.verified_user_outlined, size: 15, color: authBleuVif),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text('Information générale, pas un diagnostic. Conversation non enregistrée.',
                        style: TextStyle(fontSize: 11.5, height: 1.3, color: _gris)),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: const Color(0xFFC92A2A),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => launchUrl(Uri.parse('tel:190')),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.call, size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text('190', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ])),
          ),
        ),
      );

  static const _capacites = [
    (Icons.monitor_heart_outlined, Color(0xFF2F6FED), 'Décrire un symptôme', "J'ai mal au ventre depuis hier"),
    (Icons.medical_services_outlined, Color(0xFF0E8F7E), 'Trouver un médecin', 'Je cherche un dermatologue près de moi'),
    (Icons.health_and_safety_outlined, Color(0xFF8B5CF6), 'Infirmier à domicile', "J'ai besoin d'un infirmier pour une injection à domicile"),
    (Icons.medication_outlined, Color(0xFF12A46B), 'Trouver un médicament', 'Je cherche du Doliprane'),
    (Icons.document_scanner_outlined, Color(0xFFF59300), 'Lire une ordonnance', ''),
    (Icons.help_outline_rounded, Color(0xFF546E7A), 'Comment ça marche ?', 'Comment réserver un médicament ?'),
  ];

  /// Panneau étroit : bulle, suggestions et scanner. Grand écran : fiches détaillées.
  Widget _accueil() => LayoutBuilder(key: const ValueKey('accueil'), builder: (context, c) => c.maxWidth < 560 ? _accueilPanneau() : _accueilLarge());

  String get _salut => widget.prenom == null || widget.prenom!.isEmpty ? 'Marhba ! Je suis Sa7tik.' : 'Marhba ${widget.prenom} ! Je suis Sa7tik.';

  Widget _accueilPanneau() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6)),
                  border: Border.all(color: const Color(0xFFDCE5F4)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_salut, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: authBleuFonce, height: 1.25)),
                  const SizedBox(height: 5),
                  const Text('Décris ce que tu ressens ou ce que tu cherches, en français, en arabe ou en darija.',
                      style: TextStyle(fontSize: 14, color: _gris, height: 1.4)),
                ]),
              ),
            ),
            const SizedBox(width: 4),
            const MascotteSa7tik(pose: PoseSa7tik.face, hauteur: 108, ombre: true),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (icone, _, titre, exemple) in _capacites)
              if (exemple.isNotEmpty)
                Tooltip(
                  message: exemple,
                  child: ActionChip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    avatar: Icon(icone, size: 17, color: authBleu),
                    label: Text(titre, overflow: TextOverflow.visible),
                    labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: authBleuFonce),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFD7E1F1)),
                    shape: const StadiumBorder(),
                    onPressed: () => _envoyer(exemple),
                  ),
                ),
          ]),
          const SizedBox(height: 16),
          _carteScanner(),
          ..._recentes(),
        ],
      );

  Widget _carteScanner() => Material(
        color: const Color(0xFFE6EEFC),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.document_scanner_outlined, color: authBleu),
              SizedBox(width: 10),
              Expanded(child: Text('Scanner une ordonnance', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: authBleuFonce))),
            ]),
            const SizedBox(height: 6),
            Text('${appareilMobile ? 'Photographie-la ou importe une image.' : 'Importe une image.'} Tu vérifies les médicaments lus, puis je cherche les pharmacies qui les ont.',
                style: const TextStyle(fontSize: 13.5, color: _gris, height: 1.4)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _ouvrirScanner,
                icon: Icon(appareilMobile ? Icons.photo_camera_outlined : Icons.upload_file_outlined, size: 19),
                label: Text(appareilMobile ? 'Ouvrir le scanner' : 'Importer une ordonnance'),
              ),
            ),
          ]),
        ),
      );

  Widget _accueilLarge() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 62,
                  backgroundColor: Color(0xFFE6EEFC),
                  child: MascotteSa7tik(pose: PoseSa7tik.face, hauteur: 108, ombre: true),
                ),
              ),
              const SizedBox(height: 16),
              Text(_salut, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: authBleuFonce, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              const Text(
                "Je t'oriente vers le bon professionnel, je trouve les pharmacies qui ont tes médicaments "
                "et je réponds à tes questions de santé, en français, en arabe ou en darija.",
                textAlign: TextAlign.center,
                style: TextStyle(color: _gris, height: 1.5),
              ),
              const SizedBox(height: 24),
              LayoutBuilder(builder: (context, c) {
                final colonnes = c.maxWidth > 600 ? 2 : 1;
                final largeur = (c.maxWidth - 12 * (colonnes - 1)) / colonnes;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final (icone, _, titre, exemple) in _capacites)
                    SizedBox(
                      width: largeur,
                      child: _CarteCapacite(
                        icone: icone,
                        couleur: authBleu,
                        titre: titre,
                        exemple: exemple.isEmpty ? (appareilMobile ? 'Photo ou import' : 'Import d’une image') : '« $exemple »',
                        onTap: () => exemple.isEmpty ? _ouvrirScanner() : _envoyer(exemple),
                      ),
                    ),
                ]);
              }),
              ..._recentes(),
            ],
          ),
        ),
      );

  List<Widget> _recentes() => [
          if (_motsCles.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Row(children: [
              Icon(Icons.history_rounded, size: 18, color: _gris),
              SizedBox(width: 6),
              Text('Tes recherches récentes', style: TextStyle(fontWeight: FontWeight.w700, color: authBleuFonce)),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in _motsCles.take(10))
                ActionChip(
                  label: Text(m),
                  onPressed: () => _envoyer(m),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFDCE5F4)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
            ]),
          ],
      ];

  Widget _liste() {
    // Les réponses rapides ne s'affichent que sous le dernier message de l'agent
    final dernier = _messages.isNotEmpty && !_messages.last.deClient ? _messages.last : null;
    return LayoutBuilder(key: const ValueKey('liste'), builder: (context, c) {
      // En plein écran, la conversation reste dans une colonne lisible
      final marge = c.maxWidth > 904 ? (c.maxWidth - 880) / 2 : 12.0;
      return ListView.builder(
      controller: _defilement,
      padding: EdgeInsets.symmetric(horizontal: marge, vertical: 12),
      itemCount: _messages.length + (_enCours ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == _messages.length) {
          return _partiel.isEmpty ? const IndicateurEcriture() : BulleEnDirect(texte: _partiel, recherche: _recherche);
        }
        final m = _messages[i];
        if (m.deClient) return BulleClient(texte: m.texte);
        final r = m.reponse!;
        if (r.urgence) return CarteUrgence(message: r.message, parler: r.parler);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BulleAgent(
            reponse: r,
            sauvegarde: m.sauvegarde,
            onRevele: m.revele
                ? null
                : () {
                    if (!mounted || m.revele) return;
                    setState(() => m.revele = true);
                    _defiler();
                  },
            onGarder: r.code == 'ok' ? () => _garder(m) : null,
            onReessayer: identical(m, dernier) && !_enCours && (r.modeDegrade || r.code == 'erreur') && _messages.any((x) => x.echec)
                ? _reessayer
                : null,
            onRechercheDirecte: r.modeDegrade ? (widget.onRechercheDirecte ?? () => _bientot('Recherche directe')) : null,
          ),
          if (m.revele && r.resultats != null)
            Padding(padding: const EdgeInsets.only(left: 38, top: 4), child: _resultats(m, r.resultats!)),
          if (m.revele && identical(m, dernier) && !_enCours && r.reponsesRapides.isNotEmpty)
            ReponsesRapides(choix: r.reponsesRapides, onChoisir: _envoyer),
        ]);
      },
    );
    });
  }

  Widget _resultats(MessageChat m, Map<String, dynamic> res) {
    switch (res['type']) {
      case 'medecins':
        return ResultatsMedecins(
          donnees: res,
          onRendezVous: (med) => widget.onPrendreRendezVous != null
              ? widget.onPrendreRendezVous!(med)
              : _bientot('Prise de rendez-vous'),
        );
      case 'infirmiers':
        return ResultatsInfirmiers(
          donnees: res,
          onDiffuser: () => widget.onDemanderSoin != null
              ? widget.onDemanderSoin!(typeSoin: res['type_soin']?.toString())
              : _bientot('Demande de soin (diffusion)'),
          onChoisir: (inf) => widget.onDemanderSoin != null
              ? widget.onDemanderSoin!(typeSoin: res['type_soin']?.toString(), infirmier: inf)
              : _bientot('Demande de soin à cet infirmier'),
        );
      case 'medicaments_a_confirmer':
        return ConfirmationMedicaments(
          donnees: res,
          desactive: m.traite || _enCours,
          onConfirmer: (liste) => _chercherPharmacies(m, liste),
        );
      case 'pharmacies':
        return ResultatsPharmacies(
          donnees: res,
          onReserver: (ph, meds) =>
              widget.onReserver != null ? widget.onReserver!(ph, meds) : _bientot('Réservation'),
          onAlerte: _creerAlerte,
        );
      case 'pharmacies_proches':
        return ResultatsPharmaciesProches(donnees: res);
      case 'suivi':
        return ResultatsSuivi(donnees: res);
      case 'ouvrir_scanner':
        return BoutonAction(icone: Icons.document_scanner_outlined, texte: 'Scanner une ordonnance', onTap: _ouvrirScanner);
      case 'position_requise':
        return BoutonAction(
          icone: Icons.my_location,
          texte: 'Activer ma localisation et réessayer',
          onTap: () async {
            _service.oublierPosition();
            final p = await _service.position();
            if (p == null) {
              _info('Localisation refusée ou désactivée.');
              return;
            }
            final dernier = _messages.lastWhere((x) => x.deClient, orElse: () => MessageChat.client(''));
            if (dernier.texte.isNotEmpty) _reessayer();
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _barreSaisie() => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [BoxShadow(color: Color(0x140B3A8C), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _BoutonRond(
            icone: Icons.document_scanner_outlined,
            couleur: authBleu,
            fond: const Color(0xFFEAF1FD),
            tooltip: 'Scanner une ordonnance',
            onTap: _enCours ? null : _ouvrirScanner,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _saisie,
              focusNode: _focusSaisie,
              minLines: 1,
              maxLines: 5,
              maxLength: 2000,
              textInputAction: TextInputAction.send,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _envoyer(),
              onTap: widget.onSaisie,
              onChanged: (_) {
                setState(() {});
                widget.onSaisie?.call();
              },
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Pose ta question à Sa7tik…',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                filled: true,
                fillColor: const Color(0xFFF1F5FB),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: authBleuVif, width: 1.2)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _BoutonRond(
            icone: Icons.arrow_upward_rounded,
            couleur: Colors.white,
            fond: _enCours || _saisie.text.trim().isEmpty ? const Color(0xFFB8C6E0) : authBleu,
            tooltip: 'Envoyer',
            onTap: _enCours ? null : _envoyer,
          ),
        ]),
      );
}

class _CarteCapacite extends StatelessWidget {
  const _CarteCapacite({required this.icone, required this.couleur, required this.titre, required this.exemple, required this.onTap});
  final IconData icone;
  final Color couleur;
  final String titre;
  final String exemple;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 76), // grandit avec la taille de texte du téléphone
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFDCE5F4))),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: couleur.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(13)),
                child: Icon(icone, color: couleur, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce, fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(exemple, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _gris, height: 1.3)),
                ]),
              ),
              const Icon(Icons.chevron_right, size: 20, color: Color(0xFF94A3B8)),
            ]),
          ),
        ),
      );
}

class _BoutonRond extends StatelessWidget {
  const _BoutonRond({required this.icone, required this.couleur, required this.fond, required this.tooltip, this.onTap});
  final IconData icone;
  final Color couleur;
  final Color fond;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: fond,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 46, height: 46, child: Icon(icone, color: couleur, size: 22)),
          ),
        ),
      );
}