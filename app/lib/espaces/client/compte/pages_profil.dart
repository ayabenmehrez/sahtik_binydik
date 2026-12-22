// Sous-pages ouvertes depuis le profil.
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme_profil.dart';

// ------------------------------------------------------------------ Données

/// Lit la liste renvoyée par une fonction Supabase.
Future<List<dynamic>> lireListe(String fonction) async {
  dynamic reponse = await db.rpc(fonction);
  if (reponse is Map) {
    final listes = reponse.values.whereType<List>();
    reponse = listes.isEmpty ? null : listes.first;
  }
  if (reponse is! List) throw FormatException('$fonction : format non reconnu');
  return reponse;
}

Future<List<dynamic>> lireReservations() async =>
    await db.from('reservation').select();

bool alerteActive(dynamic a) =>
    a is! Map || !['notifiee', 'expiree', 'annulee'].contains(a['statut']);

Future<List<dynamic>> lireHistorique() async {
  final resultats = await Future.wait([
    lireListe('lire_mes_rendez_vous'),
    lireListe('lire_mes_demandes_soin'),
  ]);
  return [...resultats[0], ...resultats[1]]
      .where((e) => e is Map && ['termine', 'terminee'].contains(e['statut']))
      .toList();
}

// Le format exact des réponses n'est pas documenté : on cherche les
// informations utiles d'après le nom des clés, sans en imposer une.
Iterable<MapEntry<String, dynamic>> _entrees(dynamic valeur) sync* {
  if (valeur is Map) {
    for (final e in valeur.entries) {
      if (e.value is Map || e.value is List) {
        yield* _entrees(e.value);
      } else {
        yield MapEntry('${e.key}', e.value);
      }
    }
  } else if (valeur is List) {
    for (final v in valeur) {
      yield* _entrees(v);
    }
  }
}

String? _titre(dynamic element) {
  const motifs = ['medicament', 'pharmacie', 'medecin', 'infirmier', 'soin', 'nom'];
  for (final motif in motifs) {
    final valeurs = _entrees(element)
        .where((e) =>
            e.key.contains(motif) &&
            !e.key.endsWith('id') &&
            e.value is String &&
            (e.value as String).isNotEmpty &&
            DateTime.tryParse(e.value as String) == null)
        .map((e) => e.value as String)
        .toSet();
    if (valeurs.isNotEmpty) return valeurs.take(3).join(' · ');
  }
  return null;
}

String? _date(dynamic element) {
  for (final motif in ['debut', 'prevu', 'date', '']) {
    for (final e in _entrees(element)) {
      if (!e.key.contains(motif) || e.value is! String) continue;
      final d = DateTime.tryParse(e.value as String)?.toLocal();
      if (d == null) continue;
      String n(int v) => v.toString().padLeft(2, '0');
      return '${n(d.day)}/${n(d.month)}/${d.year} à ${n(d.hour)}:${n(d.minute)}';
    }
  }
  return null;
}

// ------------------------------------------------------------ Liste commune

class ListeCartes extends StatefulWidget {
  const ListeCartes({
    super.key,
    required this.charger,
    required this.icone,
    required this.libelle,
    required this.vide,
  });

  final Future<List<dynamic>> Function() charger;
  final IconData icone;
  final String libelle;
  final String vide;

  @override
  State<ListeCartes> createState() => _ListeCartesState();
}

class _ListeCartesState extends State<ListeCartes> {
  late Future<List<dynamic>> _futur = widget.charger();

  Future<void> _actualiser() async {
    final nouveau = widget.charger();
    setState(() {
      _futur = nouveau;
    });
    try {
      await nouveau;
    } catch (_) {
      // L'erreur est affichée par le FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: _futur,
      builder: (context, etat) {
        if (etat.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (etat.hasError) {
          debugPrint('${widget.libelle} : ${etat.error}');
          return _info(Icons.cloud_off, 'Chargement impossible.', true);
        }
        final elements = etat.data!;
        if (elements.isEmpty) return _info(widget.icone, widget.vide, false);
        return RefreshIndicator(
          onRefresh: _actualiser,
          child: LayoutBuilder(builder: (context, c) {
            final colonnes = c.maxWidth >= 960 ? 3 : (c.maxWidth >= 620 ? 2 : 1);
            final large = (c.maxWidth - 40 - 14 * (colonnes - 1)) / colonnes;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                Wrap(spacing: 14, runSpacing: 14, children: [
                  for (final e in elements) SizedBox(width: large, child: _carteElement(e)),
                ]),
              ],
            );
          }),
        );
      },
    );
  }

  Widget _info(IconData icone, String texte, bool erreur) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: carte(rayon: 40),
            child: Icon(icone, size: 40, color: bleu),
          ),
          const SizedBox(height: 14),
          Text(texte, style: const TextStyle(color: gris)),
          TextButton.icon(
            onPressed: _actualiser,
            icon: const Icon(Icons.refresh),
            label: Text(erreur ? 'Réessayer' : 'Actualiser'),
          ),
        ],
      ),
    );
  }

  Widget _carteElement(dynamic element) {
    final statut = element is Map ? '${element['statut'] ?? ''}' : '';
    final date = _date(element);
    final couleur = statut.startsWith('confirm') || statut.startsWith('accept') || statut.startsWith('pret')
        ? const Color(0xFF12875A)
        : statut.startsWith('annul') || statut.startsWith('refus') || statut.startsWith('expir')
            ? const Color(0xFFC23B45)
            : statut.startsWith('en_') ? const Color(0xFFB26A00) : bleu;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: carte(rayon: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 6, color: couleur),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(backgroundColor: couleur.withValues(alpha: .12), child: Icon(widget.icone, color: couleur)),
              const Spacer(),
              if (statut.isNotEmpty) Text(statut.replaceAll('_', ' '), style: TextStyle(color: couleur, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 16),
            Text(_titre(element) ?? widget.libelle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: bleuNuit)),
            const SizedBox(height: 4),
            Text(date ?? 'Date non renseignée', style: const TextStyle(color: gris)),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------- Activités / Alertes

class PageActivites extends StatelessWidget {
  const PageActivites({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageElegante(
      titre: 'Mes activités',
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            TabBar(
              labelColor: bleu,
              unselectedLabelColor: gris,
              indicatorColor: bleu,
              tabs: [
                Tab(text: 'Rendez-vous'),
                Tab(text: 'Réservations'),
                Tab(text: 'Soins'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ListeCartes(
                    charger: _rendezVous,
                    icone: Icons.calendar_month,
                    libelle: 'Rendez-vous',
                    vide: 'Aucun rendez-vous pour le moment.',
                  ),
                  ListeCartes(
                    charger: lireReservations,
                    icone: Icons.medication,
                    libelle: 'Réservation',
                    vide: 'Aucune réservation pour le moment.',
                  ),
                  ListeCartes(
                    charger: _soins,
                    icone: Icons.medical_services,
                    libelle: 'Demande de soin',
                    vide: 'Aucune demande de soin pour le moment.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<List<dynamic>> _rendezVous() => lireListe('lire_mes_rendez_vous');
Future<List<dynamic>> _soins() => lireListe('lire_mes_demandes_soin');
Future<List<dynamic>> _alertes() async =>
    (await lireListe('lire_mes_alertes_retour_stock'))
        .where(alerteActive)
        .toList();

class PageAlertes extends StatelessWidget {
  const PageAlertes({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageElegante(
      titre: 'Mes alertes stock',
      child: ListeCartes(
        charger: _alertes,
        icone: Icons.notifications_active,
        libelle: 'Alerte de retour en stock',
        vide: 'Aucune alerte active.',
      ),
    );
  }
}

class PageHistorique extends StatelessWidget {
  const PageHistorique({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageElegante(
      titre: 'Historique des visites',
      child: ListeCartes(
        charger: lireHistorique,
        icone: Icons.history,
        libelle: 'Visite',
        vide: 'Aucune visite terminée.',
      ),
    );
  }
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
          .select('nom, prenom, telephone')
          .eq('id', db.auth.currentUser!.id)
          .single();
      if (!mounted) return;
      _prenom.text = p['prenom'] ?? '';
      _nom.text = p['nom'] ?? '';
      _telephone.text = p['telephone'] ?? '';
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

  Widget _saisie(TextEditingController c, String libelle, IconData icone) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        decoration: champ(libelle, icone),
        validator: (v) =>
            (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageElegante(
      largeur: 680,
      titre: 'Mon profil',
      child: !_pret
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formulaire,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  _saisie(_prenom, 'Prénom', Icons.person),
                  _saisie(_nom, 'Nom', Icons.badge),
                  _saisie(_telephone, 'Téléphone', Icons.phone),
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: bleu,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _envoi ? null : _enregistrer,
                    child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer'),
                  ),
                ],
              ),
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
      final accepte = await showDialog<bool>(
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
    // TODO : appeler supprimer_appareil ici quand le push sera en place.
    await db.auth.signOut();
  }

  Future<void> _supprimerCompte(BuildContext context) async {
    final confirme = await showDialog<bool>(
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
      if (context.mounted) message(context, 'Suppression impossible.');
      return;
    }
    navigateur.popUntil((route) => route.isFirst);
    await db.auth.signOut(scope: SignOutScope.local);
  }

  void _motDePasse(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => const _DialogueMotDePasse(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageElegante(
      largeur: 680,
      titre: 'Paramètres',
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          LigneMenu(
            icone: Icons.person,
            titre: 'Modifier mes informations',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PageModifierProfil()),
            ),
          ),
          LigneMenu(
            icone: Icons.lock,
            titre: 'Changer le mot de passe',
            onTap: () => _motDePasse(context),
          ),
          LigneMenu(
            icone: Icons.health_and_safety,
            titre: 'Consentement santé',
            onTap: () => _consentement(context),
          ),
          const SizedBox(height: 18),
          LigneMenu(
            icone: Icons.logout,
            titre: 'Se déconnecter',
            onTap: () => _deconnecter(context),
          ),
          LigneMenu(
            icone: Icons.delete_forever,
            titre: 'Supprimer mon compte',
            couleur: Colors.red,
            onTap: () => _supprimerCompte(context),
          ),
        ],
      ),
    );
  }
}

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
        obscureText: true,
        decoration: InputDecoration(errorText: _erreur),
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