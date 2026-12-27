import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../compte/pages_profil.dart' show PageActivites;
import '../pharmacies/explorer_modeles.dart';
import 'cadre.dart';
import 'choix_jour.dart';
import 'depot_sante.dart';

/// Demande de soins à domicile ouverte depuis une fiche, l'assistant ou une ancienne demande.
class PageDemandeSoin extends StatelessWidget {
  const PageDemandeSoin({super.key, this.typeSoin, this.infirmierId, this.origineId, this.depot = const DepotSante()});

  /// Nom d'un soin du référentiel.
  final String? typeSoin;
  final String? infirmierId;

  /// Demande refusée, expirée ou abandonnée par l'infirmier, à relancer.
  final String? origineId;
  final DepotSante depot;

  @override
  Widget build(BuildContext context) => CadreClient(
        titre: origineId == null ? 'Demander un soin à domicile' : 'Relancer ma demande',
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: FormulaireSoin(typeSoin: typeSoin, infirmierId: infirmierId, origineId: origineId, depot: depot),
            ),
          ),
        ),
      );
}

/// Formulaire du cahier §8 : soins, lieu, moment, infirmier(s), envoi.
class FormulaireSoin extends StatefulWidget {
  const FormulaireSoin({super.key, this.typeSoin, this.infirmierId, this.origineId, this.depot = const DepotSante()});
  final String? typeSoin, infirmierId, origineId;
  final DepotSante depot;

  @override
  State<FormulaireSoin> createState() => _FormulaireSoinState();
}

class _FormulaireSoinState extends State<FormulaireSoin> {
  static const _semaines = 9;

  final _description = TextEditingController(), _adresse = TextEditingController(), _acces = TextEditingController(), _notes = TextEditingController();
  final _defilement = ScrollController();

  List<TypeSoin>? _types;
  List<AdresseClient> _adresses = const [];
  List<Etablissement> _infirmiers = const [];
  bool _panne = false, _panneInfirmiers = false, _localisation = false, _envoi = false;

  final _soins = <TypeSoin>[];
  Position2? _lieu;

  /// D'où vient la position, montré au client pour qu'il la vérifie.
  String? _origineLieu;
  bool _garder = false, _adresseEnregistree = false;
  bool _datePrecise = false;
  int _semaine = 0;
  DateTime? _jour;
  int? _minutes;
  String _recurrence = 'aucune';
  int _occurrences = 2;
  bool _direct = false;
  String? _infirmierId, _origineId;
  bool _ordonnanceVue = false;
  String? _erreur;
  DateTime? _expire;
  int _lectureInfirmiers = 0;

  @override
  void initState() {
    super.initState();
    _infirmierId = widget.infirmierId;
    _direct = _infirmierId != null;
    _origineId = widget.origineId;
    _charger();
  }

  @override
  void dispose() {
    for (final c in [_description, _adresse, _acces, _notes]) {
      c.dispose();
    }
    _defilement.dispose();
    super.dispose();
  }

  Future<T?> _sansBloquer<T>(String quoi, Future<T> f) async {
    try {
      return await f;
    } catch (e) {
      debugPrint('$quoi : $e');
      return null;
    }
  }

  Future<void> _charger() async {
    if (_panne) setState(() => _panne = false);
    try {
      final (types, adresses, ancienne) = await (
        widget.depot.typesSoin(),
        _sansBloquer('Adresses', widget.depot.adresses()),
        _origineId == null ? Future<Map<String, dynamic>?>.value() : _sansBloquer('Ancienne demande', widget.depot.lireDemande(_origineId!)),
      ).wait;
      if (!mounted) return;
      setState(() {
        _types = types;
        _adresses = adresses ?? const [];
        final voulu = widget.typeSoin == null ? null : sansAccents(widget.typeSoin!);
        _soins.addAll(types.where((t) => sansAccents(t.nom) == voulu));
        if (ancienne != null) _reprendre(ancienne, types);
        if (_lieu == null && _adresses.isNotEmpty) _prendre(_adresses.first);
      });
    } catch (e) {
      debugPrint('Soins : $e');
      if (mounted) setState(() => _panne = true);
    }
    if (mounted) await _chargerInfirmiers();
  }

  void _reprendre(Map<String, dynamic> d, List<TypeSoin> types) {
    for (final s in d['soins'] as List? ?? const []) {
      final t = types.where((t) => t.id == '${(s as Map)['type_soin_id']}').firstOrNull;
      if (t == null || _soins.contains(t)) continue;
      _soins.add(t);
      if (t.autre) _description.text = '${s['description_libre'] ?? ''}';
    }
    final a = d['adresse'];
    if (a is Map && a['latitude'] is num && a['longitude'] is num) {
      _adresse.text = '${a['texte'] ?? ''}';
      _acces.text = '${a['instructions_acces'] ?? ''}';
      _lieu = (lat: (a['latitude'] as num).toDouble(), lng: (a['longitude'] as num).toDouble());
      _origineLieu = 'Adresse de l’ancienne demande';
      _adresseEnregistree = true;
    }
    _notes.text = '${d['notes'] ?? ''}';
  }

  void _prendre(AdresseClient a) {
    _adresse.text = a.adresse;
    _acces.text = a.acces ?? '';
    _lieu = a.position;
    _origineLieu = 'Adresse enregistrée';
    _adresseEnregistree = true;
    _garder = false;
  }

  Future<void> _chargerInfirmiers() async {
    final n = ++_lectureInfirmiers;
    try {
      final l = await widget.depot.infirmiers(_lieu);
      if (!mounted || n != _lectureInfirmiers) return;
      setState(() {
        _infirmiers = l;
        _panneInfirmiers = false;
      });
    } catch (e) {
      debugPrint('Infirmiers : $e');
      if (mounted && n == _lectureInfirmiers) setState(() => _panneInfirmiers = true);
    }
  }

  Future<void> _situer(Future<Position2?> Function() f, String origine, String echec) async {
    if (_localisation) return;
    setState(() {
      _localisation = true;
      _erreur = null;
    });
    Position2? p;
    try {
      p = await f();
    } catch (e) {
      debugPrint('Localisation : $e');
    }
    if (!mounted) return;
    setState(() {
      _localisation = false;
      if (p == null) {
        _erreur = echec;
      } else {
        _lieu = p;
        _origineLieu = origine;
        _adresseEnregistree = false;
      }
    });
    if (p != null) await _chargerInfirmiers();
  }

  Future<void> _choisirGouvernorat() async {
    FocusManager.instance.primaryFocus?.unfocus(); // sinon le clavier revient à la fermeture et cache la suite
    final nom = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: .7,
        child: ListView(children: [for (final n in gouvernorats.keys) ListTile(leading: const Icon(Icons.location_city, color: Teintes.cobalt), title: Text(n), onTap: () => Navigator.pop(ctx, n))]),
      ),
    );
    if (nom == null) return;
    final g = gouvernorats[nom]!;
    await _situer(() async => (lat: g[0], lng: g[1]), 'Centre de $nom (approximatif)', '');
  }

  // ---------- Règles ----------

  bool get _ordonnance => _soins.any((s) => s.surOrdonnance);
  int get _duree => _soins.fold(0, (n, s) => n + s.dureeMin);
  DateTime? get _date => _datePrecise && _jour != null && _minutes != null ? instantTunis(_jour!.year, _jour!.month, _jour!.day, _minutes! ~/ 60, _minutes! % 60) : null;

  /// Seuls les infirmiers qui proposent tous les soins choisis peuvent être sélectionnés (§8.4 B).
  bool _propose(Etablissement e) => _soins.where((s) => !s.autre).every((s) => e.soins.any((x) => sansAccents(x.nom) == sansAccents(s.nom)));
  List<Etablissement> get _possibles => _infirmiers.where(_propose).toList();

  /// Premier point manquant, ou null si la demande peut partir.
  String? get _manque {
    if (_soins.isEmpty) return 'Choisissez au moins un soin.';
    if (_soins.any((s) => s.autre) && _description.text.trim().isEmpty) return 'Décrivez le soin « Autre ».';
    if (_adresse.text.trim().isEmpty) return 'Indiquez l’adresse de la visite.';
    if (_lieu == null) return 'Situez l’adresse avec un des boutons sous le champ.';
    if (_datePrecise) {
      if (_date == null) return 'Choisissez le jour et l’heure de la visite.';
      if (_date!.isBefore(DateTime.now().add(delaiMinimum))) return 'La visite doit commencer au moins 2 heures après l’envoi.';
    }
    if (_direct && !_possibles.any((e) => e.id == _infirmierId)) return 'Choisissez un infirmier qui propose ce soin.';
    if (_ordonnance && !_ordonnanceVue) return 'Cochez l’information sur l’ordonnance.';
    return null;
  }

  String? _texte(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _envoyer() async {
    if (_envoi) return;
    final manque = _manque;
    if (manque != null) {
      setState(() => _erreur = manque);
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final adresse = _adresse.text.trim(), lieu = _lieu!, acces = _texte(_acces);
    try {
      final r = await widget.depot.envoyerDemande(DemandeSoin(
        soins: [..._soins],
        description: _texte(_description),
        adresse: adresse,
        position: lieu,
        acces: acces,
        date: _date,
        recurrence: _datePrecise ? _recurrence : 'aucune',
        occurrences: _datePrecise && _recurrence != 'aucune' ? _occurrences : 1,
        infirmierId: _direct ? _infirmierId : null,
        notes: _texte(_notes),
        ordonnanceVue: _ordonnanceVue,
        origineId: _origineId,
      ));
      if (!mounted) return;
      if (r['code'] != 'ok') {
        setState(() {
          _envoi = false;
          _erreur = messageCode(r['code']);
          // Une demande devenue impossible à relancer peut repartir comme une nouvelle
          if (r['code'] == 'demande_origine_invalide') _origineId = null;
        });
        return;
      }
      if (_garder && !_adresseEnregistree) await _sansBloquer('Adresse', widget.depot.garderAdresse(adresse, lieu, acces));
      if (!mounted) return;
      setState(() {
        _envoi = false;
        _expire = DateTime.tryParse('${r['expire_le']}') ?? DateTime.now();
      });
    } catch (e) {
      debugPrint('Demande de soin : $e');
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = 'La réponse du serveur n’est pas arrivée. Vérifiez « Mes demandes » avant de recommencer.';
        });
      }
    }
  }

  // ---------- Affichage ----------

  @override
  Widget build(BuildContext context) {
    if (_panne) return EtatVide(icone: Icons.cloud_off_outlined, texte: 'Les soins n’ont pas pu être chargés. Vérifiez votre connexion.', action: 'Réessayer', onAction: _charger);
    if (_types == null) return const Center(child: CircularProgressIndicator());
    if (_expire != null) return _envoye();
    return LayoutBuilder(builder: (context, c) {
      final large = c.maxWidth >= 900;
      final etapes = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_blocSoins(), _blocLieu(), _blocMoment(c.maxWidth), _blocInfirmier(), _blocNotes()]);
      if (!large) {
        return SingleChildScrollView(controller: _defilement, padding: const EdgeInsets.only(bottom: 24), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Column(children: [etapes, _resume()]))));
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: SingleChildScrollView(controller: _defilement, padding: const EdgeInsets.only(bottom: 24), child: etapes)),
        const SizedBox(width: 20),
        SizedBox(width: 370, child: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 24), child: _resume())),
      ]);
    });
  }

  Widget _envoye() => Envoye(
        titre: 'Demande envoyée',
        lignes: [
          _direct ? 'L’infirmier choisi a reçu votre demande. Il peut l’accepter, la refuser ou proposer un autre horaire.' : 'Les infirmiers dont la zone couvre votre adresse ont reçu votre demande. Le premier qui accepte est retenu.',
          'Sans réponse avant le ${jourLong(aTunis(_expire!)).toLowerCase()} à ${heureTunis(_expire!)}, elle expire et vous pourrez la relancer.',
          'Votre adresse exacte et votre téléphone ne sont visibles qu’après acceptation.',
        ],
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageActivites(onglet: 2))), child: const Text('Voir mes demandes')),
          if (Navigator.of(context).canPop()) TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
        ],
      );

  Widget _blocSoins() => BlocClient(
        titre: 'De quel soin avez-vous besoin ?',
        aide: 'Vous pouvez en choisir plusieurs.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _types!)
              PastilleChoix(
                texte: t.nom,
                actif: _soins.contains(t),
                onTap: () => setState(() {
                  if (!_soins.remove(t) && _soins.length < 10) _soins.add(t);
                  _erreur = null;
                }),
              ),
          ]),
          if (_soins.any((s) => s.autre))
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextField(controller: _description, maxLength: 500, maxLines: 3, minLines: 2, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Décrivez le soin')),
            ),
        ]),
      );

  Widget _blocLieu() => BlocClient(
        titre: 'Où doit venir l’infirmier ?',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_adresses.isNotEmpty) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in _adresses.take(4))
                PastilleChoix(
                  texte: a.libelle ?? a.adresse,
                  icone: Icons.home_outlined,
                  actif: _adresseEnregistree && _adresse.text == a.adresse,
                  onTap: () {
                    setState(() => _prendre(a));
                    _chargerInfirmiers();
                  },
                ),
            ]),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _adresse,
            decoration: const InputDecoration(labelText: 'Adresse complète', prefixIcon: Icon(Icons.place_outlined, color: Teintes.cobalt)),
            onChanged: (_) => setState(() {
              // Une adresse enregistrée puis modifiée n'est plus au même endroit
              if (_adresseEnregistree) {
                _adresseEnregistree = false;
                _lieu = null;
                _origineLieu = null;
              }
            }),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _localisation ? null : () => _situer(lirePosition, 'Position de votre appareil', 'Position introuvable. Autorisez la localisation, ou cherchez l’adresse.'),
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Je suis à cette adresse'),
            ),
            OutlinedButton.icon(
              onPressed: _localisation || _adresse.text.trim().length < 4
                  ? null
                  : () => _situer(() => widget.depot.localiser(_adresse.text.trim()), 'Adresse trouvée sur la carte', 'Adresse introuvable. Ajoutez la ville, ou choisissez le gouvernorat.'),
              icon: const Icon(Icons.travel_explore, size: 18),
              label: const Text('Trouver l’adresse'),
            ),
            TextButton(onPressed: _localisation ? null : _choisirGouvernorat, child: const Text('Choisir le gouvernorat')),
          ]),
          const SizedBox(height: 10),
          if (_localisation)
            const LinearProgressIndicator()
          else if (_lieu != null)
            Avis('$_origineLieu.', icone: Icons.check_circle_outline, couleur: const Color(0xFF12794A))
          else
            const Avis('La position sert à trouver les infirmiers proches.'),
          const SizedBox(height: 14),
          TextField(controller: _acces, decoration: const InputDecoration(labelText: 'Repères d’accès (facultatif)', hintText: 'Étage, code, couleur de la porte…')),
          if (!_adresseEnregistree && _lieu != null) CaseConfirmation(texte: 'Garder cette adresse pour la prochaine fois', coche: _garder, onChange: (v) => setState(() => _garder = v)),
        ]),
      );

  Widget _blocMoment(double largeur) {
    final auj = aujourdhuiTunis();
    final limite = DateTime.now().add(delaiMinimum);
    final heures = _jour == null
        ? const <int>[]
        : [for (var m = 6 * 60; m <= 22 * 60; m += 15) if (!instantTunis(_jour!.year, _jour!.month, _jour!.day, m ~/ 60, m % 60).isBefore(limite)) m];
    String h(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return BlocClient(
      titre: 'Quand ?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          PastilleChoix(texte: 'Dès que possible', icone: Icons.bolt_outlined, actif: !_datePrecise, onTap: () => setState(() => _datePrecise = false)),
          PastilleChoix(texte: 'À une date précise', icone: Icons.event_outlined, actif: _datePrecise, onTap: () => setState(() => _datePrecise = true)),
        ]),
        const SizedBox(height: 14),
        if (!_datePrecise)
          const Avis('L’infirmier annonce son heure d’arrivée quand il accepte. En cas d’urgence, appelez le 190.')
        else ...[
          ChoixJour(
            semaine: _semaine,
            semaines: _semaines,
            jour: _jour,
            onSemaine: (s) => setState(() => _semaine = s),
            onJour: (j) => setState(() {
              _jour = j;
              if (_minutes != null && instantTunis(j.year, j.month, j.day, _minutes! ~/ 60, _minutes! % 60).isBefore(limite)) _minutes = null;
            }),
            libre: (j) => j != auj || instantTunis(j.year, j.month, j.day, 22).isAfter(limite),
          ),
          if (_jour != null) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              key: ValueKey(_jour),
              initialValue: heures.contains(_minutes) ? _minutes : null,
              isExpanded: true,
              menuMaxHeight: 320,
              decoration: const InputDecoration(labelText: 'Heure de la visite', prefixIcon: Icon(Icons.schedule, color: Teintes.cobalt)),
              items: [for (final m in heures) DropdownMenuItem(value: m, child: Text(h(m)))],
              onChanged: (m) => setState(() => _minutes = m),
            ),
          ],
          const SizedBox(height: 16),
          const Text('Répéter la visite', style: TextStyle(fontWeight: FontWeight.w700, color: Teintes.encre)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (v, t) in const [('aucune', 'Une seule fois'), ('quotidienne', 'Chaque jour'), ('hebdomadaire', 'Chaque semaine')])
              PastilleChoix(texte: t, actif: _recurrence == v, onTap: () => setState(() => _recurrence = v)),
          ]),
          if (_recurrence != 'aucune')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                const Expanded(child: Text('Nombre de visites', style: TextStyle(color: Teintes.encre))),
                IconButton.outlined(tooltip: 'Une visite de moins', onPressed: _occurrences <= 2 ? null : () => setState(() => _occurrences--), icon: const Icon(Icons.remove)),
                SizedBox(width: 44, child: Text('$_occurrences', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Teintes.encre))),
                IconButton.outlined(tooltip: 'Une visite de plus', onPressed: _occurrences >= 30 ? null : () => setState(() => _occurrences++), icon: const Icon(Icons.add)),
              ]),
            ),
        ],
      ]),
    );
  }

  Widget _blocInfirmier() {
    final couvrent = _infirmiers.where(dansSaZone).toList();
    final adaptes = couvrent.where(_propose).length;
    final possibles = _possibles;
    return BlocClient(
      titre: 'À qui envoyer la demande ?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          PastilleChoix(texte: 'Aux infirmiers proches', icone: Icons.campaign_outlined, actif: !_direct, onTap: () => setState(() => _direct = false)),
          PastilleChoix(texte: 'À un infirmier précis', icone: Icons.person_search_outlined, actif: _direct, onTap: () => setState(() => _direct = true)),
        ]),
        const SizedBox(height: 14),
        if (_panneInfirmiers)
          Avis.erreur('Les infirmiers n’ont pas pu être chargés.', action: 'Réessayer', onAction: _chargerInfirmiers)
        else if (!_direct)
          _lieu == null
              ? const Avis('Situez d’abord l’adresse pour savoir combien d’infirmiers la couvrent.')
              : couvrent.isEmpty
                  ? const Avis.attention('Aucun infirmier inscrit ne couvre cette adresse. Essayez « À un infirmier précis ».')
                  : _soins.isNotEmpty && adaptes == 0
                      ? Avis.attention('${couvrent.length} infirmier${couvrent.length > 1 ? 's couvrent' : ' couvre'} cette adresse, mais sans déclarer ${_soins.length > 1 ? 'tous ces soins' : 'ce soin'}. La réponse peut être négative.')
                      : Avis('${couvrent.length} infirmier${couvrent.length > 1 ? 's couvrent' : ' couvre'} cette adresse. Le premier qui accepte est retenu.', icone: Icons.group_outlined)
        else if (possibles.isEmpty)
          Avis.attention(_infirmiers.isEmpty ? 'Aucun infirmier n’est encore inscrit dans l’application.' : 'Aucun infirmier inscrit ne propose ${_soins.length > 1 ? 'tous ces soins' : 'ce soin'}.')
        else
          for (final e in possibles.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LigneSoignant(
                e,
                actif: e.id == _infirmierId,
                detail: e.distanceKm == null
                    ? 'Soins à domicile'
                    : dansSaZone(e)
                        ? 'À ${formatDistance(e.distanceKm)}, votre adresse est dans sa zone'
                        : 'À ${formatDistance(e.distanceKm)}, hors de sa zone : à lui d’accepter',
                etiquettes: [
                  for (final s in _soins)
                    for (final x in e.soins)
                      if (sansAccents(x.nom) == sansAccents(s.nom) && x.tarif != null) '${x.nom} : ${x.tarif!.toStringAsFixed(x.tarif! % 1 == 0 ? 0 : 3)} DT',
                  if (e.cnam) 'CNAM',
                ],
                onTap: () => setState(() => _infirmierId = e.id),
              ),
            ),
      ]),
    );
  }

  Widget _blocNotes() => BlocClient(
        titre: 'Consignes pour l’infirmier (facultatif)',
        child: TextField(controller: _notes, maxLines: 4, minLines: 2, maxLength: 500, decoration: const InputDecoration(hintText: 'Ce qu’il doit savoir avant de venir')),
      );

  Widget _resume() {
    final d = _date;
    final inf = _infirmiers.where((e) => e.id == _infirmierId).firstOrNull;
    Widget ligne(IconData i, String t, {bool vide = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 19, color: Teintes.cobalt),
            const SizedBox(width: 11),
            Expanded(child: Text(t, style: TextStyle(fontSize: 14, height: 1.35, fontWeight: vide ? FontWeight.w500 : FontWeight.w700, color: vide ? Teintes.encreDouce : Teintes.encre))),
          ]),
        );
    return BlocClient(
      titre: 'Votre demande',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ligne(Icons.healing_outlined, _soins.isEmpty ? 'Soin à choisir' : '${_soins.map((s) => s.nom).join(', ')} (environ $_duree min)', vide: _soins.isEmpty),
        ligne(Icons.place_outlined, _adresse.text.trim().isEmpty ? 'Adresse à indiquer' : _adresse.text.trim(), vide: _adresse.text.trim().isEmpty),
        ligne(
          Icons.schedule,
          !_datePrecise
              ? 'Dès que possible'
              : d == null
                  ? 'Date et heure à choisir'
                  : '${jourLong(aTunis(d))} à ${heureTunis(d)}${_recurrence == 'aucune' ? '' : ', $_occurrences visites, ${_recurrence == 'quotidienne' ? 'une par jour' : 'une par semaine'}'}',
          vide: _datePrecise && d == null,
        ),
        ligne(Icons.person_outline, !_direct ? 'Infirmiers proches' : (inf?.nom ?? 'Infirmier à choisir'), vide: _direct && inf == null),
        if (_ordonnance) ...[
          const Avis.attention('Ce soin demande une ordonnance. L’infirmier vérifie l’original avant de commencer.'),
          CaseConfirmation(
            texte: 'J’ai pris connaissance que l’infirmier peut exiger l’ordonnance papier avant d’intervenir',
            coche: _ordonnanceVue,
            onChange: (v) => setState(() {
              _ordonnanceVue = v;
              _erreur = null;
            }),
          ),
        ],
        if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 6, bottom: 10), child: Avis.erreur(_erreur!)),
        const SizedBox(height: 6),
        FilledButton(onPressed: _envoi ? null : _envoyer, style: FilledButton.styleFrom(minimumSize: const Size(0, 52)), child: Text(_envoi ? 'Envoi…' : 'Envoyer la demande')),
      ]),
    );
  }
}
