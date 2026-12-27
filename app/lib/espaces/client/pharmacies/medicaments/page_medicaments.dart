import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../pharmacie/widgets/scanner_camera.dart' show scannerAvecCamera;
import '../../accueil/style_accueil.dart';
import '../../sante_ia/agent_service.dart' show MedicamentChoisi;
import '../../sante_ia/page_scanner.dart' show appareilMobile;
import '../../sante_rendez_vous/cadre.dart';
import '../../sante_rendez_vous/depot_sante.dart' show Position2, lirePosition;
import '../explorer_modeles.dart';
import '../explorer_style.dart' show chiffres, lancer;
import 'depot_medicaments.dart';
import 'page_reservation.dart';

/// Recherche directe de médicaments (cahier §5.1 et §5.2), puis pharmacies et réservation.
/// [pharmacie] : la recherche ne concerne que cette pharmacie.
class PageMedicaments extends StatefulWidget {
  const PageMedicaments({super.key, this.medicaments = const [], this.pharmacie, this.depot = const DepotMedicaments(), this.position = lirePosition});
  final List<MedicamentChoisi> medicaments;
  final Etablissement? pharmacie;
  final DepotMedicaments depot;
  final Future<Position2?> Function() position;

  @override
  State<PageMedicaments> createState() => _PageMedicamentsState();
}

class _PageMedicamentsState extends State<PageMedicaments> {
  final _champ = TextEditingController();
  Timer? _attente;
  int _recherche = 0, _demande = 0;
  bool _enRecherche = false, _panneRecherche = false;
  List<Medicament>? _trouves;

  late final List<Medicament> _choisis = [for (final m in widget.medicaments.take(10)) Medicament.choisi(m)];

  Position2? _lieu;
  String? _nomLieu;
  int _rayon = 10;
  bool _enPharmacies = false;
  List<PharmacieOffres>? _pharmacies;
  String? _erreur;

  @override
  void dispose() {
    _attente?.cancel();
    _champ.dispose();
    super.dispose();
  }

  // ---------- Médicaments ----------

  void _saisie(String t) {
    _attente?.cancel();
    if (t.trim().length < 2) {
      _recherche++;
      setState(() {
        _trouves = null;
        _enRecherche = false;
        _panneRecherche = false;
      });
      return;
    }
    _attente = Timer(const Duration(milliseconds: 350), () => _chercher(t));
  }

  Future<void> _chercher(String t) async {
    final n = ++_recherche;
    setState(() {
      _enRecherche = true;
      _panneRecherche = false;
    });
    try {
      final l = await widget.depot.chercher(t);
      if (!mounted || n != _recherche) return;
      setState(() {
        _trouves = l;
        _enRecherche = false;
      });
    } catch (e) {
      debugPrint('Médicaments : $e');
      if (!mounted || n != _recherche) return;
      setState(() {
        _enRecherche = false;
        _panneRecherche = true;
      });
    }
  }

  Future<void> _scannerBoite() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final code = await scannerAvecCamera(context);
    if (code == null || !mounted) return;
    _champ.text = code;
    await _chercher(code);
  }

  void _ajouter(Medicament m) {
    if (_choisis.length >= 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('10 médicaments au plus par recherche.')));
      return;
    }
    _recherche++;
    _champ.clear();
    setState(() {
      if (!_choisis.any((x) => x.id == m.id)) _choisis.add(m);
      _trouves = null;
      _pharmacies = null;
      _demande++;
      _enPharmacies = false;
      _erreur = null;
    });
  }

  void _retirer(Medicament m) => setState(() {
        _choisis.remove(m);
        _pharmacies = null;
        _demande++;
        _enPharmacies = false;
        _erreur = null;
      });

  // ---------- Pharmacies ----------

  Future<void> _chercherPharmacies() async {
    final n = ++_demande;
    setState(() {
      _enPharmacies = true;
      _erreur = null;
    });
    final lieu = _lieu ?? await widget.position();
    if (!mounted || n != _demande) return;
    if (lieu == null) {
      setState(() {
        _enPharmacies = false;
        _erreur = 'Position introuvable. Autorisez la localisation ou choisissez une ville.';
      });
      return;
    }
    _lieu = lieu;
    try {
      final l = await widget.depot.pharmacies([for (final m in _choisis) m.id], lieu.lat, lieu.lng, rayonKm: _rayon.toDouble());
      if (!mounted || n != _demande) return;
      setState(() {
        _pharmacies = l;
        _enPharmacies = false;
      });
    } catch (e) {
      debugPrint('Pharmacies : $e');
      if (!mounted || n != _demande) return;
      setState(() {
        _enPharmacies = false;
        _erreur = 'Les pharmacies n’ont pas pu être chargées. Réessayez.';
      });
    }
  }

  Future<void> _choisirVille() async {
    const moi = 'Ma position';
    FocusManager.instance.primaryFocus?.unfocus(); // sinon le clavier revient à la fermeture et cache la suite
    final nom = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: .7,
        child: ListView(children: [
          for (final n in [moi, ...gouvernorats.keys]) ListTile(leading: Icon(n == moi ? Icons.my_location : Icons.location_city, color: Teintes.cobalt), title: Text(n), onTap: () => Navigator.pop(ctx, n)),
        ]),
      ),
    );
    if (nom == null || !mounted) return;
    final g = gouvernorats[nom];
    setState(() {
      _lieu = g == null ? null : (lat: g[0], lng: g[1]);
      _nomLieu = g == null ? null : nom;
      _pharmacies = null;
    });
    if (_choisis.isNotEmpty) await _chercherPharmacies();
  }

  void _reserver(String id, String nom, double lat, double lng, List<Medicament> medicaments) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PageReservation(pharmacieId: id, nom: nom, lat: lat, lng: lng, medicaments: medicaments, depot: widget.depot)));

  Future<void> _alerter(Medicament m) async {
    final lieu = _lieu;
    if (lieu == null) return;
    String? code;
    try {
      code = await widget.depot.alerter(m.id, lat: lieu.lat, lng: lieu.lng, rayonKm: _rayon);
    } catch (e) {
      debugPrint('Alerte : $e');
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(messageAlerte(code))));
  }

  // ---------- Affichage ----------

  @override
  Widget build(BuildContext context) => CadreClient(
        titre: widget.pharmacie == null ? 'Trouver un médicament' : 'Réserver un médicament',
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_blocRecherche(), if (_choisis.isNotEmpty) _blocChoisis(), ..._resultats()]),
            ),
          ),
        ),
      );

  Widget _blocRecherche() {
    final l = _trouves;
    return BlocClient(
      titre: widget.pharmacie == null ? 'Quel médicament cherchez-vous ?' : 'Quel médicament voulez-vous à ${widget.pharmacie!.nom} ?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _champ,
          onChanged: _saisie,
          onSubmitted: (t) {
            _attente?.cancel();
            if (t.trim().length >= 2) _chercher(t);
          },
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Nom, substance ou code-barres',
            prefixIcon: const Icon(Icons.search, color: Teintes.cobalt),
            // Sur ordinateur, pas de caméra : le code se tape
            suffixIcon: appareilMobile ? IconButton(tooltip: 'Scanner le code-barres d’une boîte', onPressed: _scannerBoite, icon: const Icon(Icons.qr_code_scanner, color: Teintes.cobalt)) : null,
          ),
        ),
        if (_enRecherche) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        if (_panneRecherche) Padding(padding: const EdgeInsets.only(top: 12), child: Avis.erreur('La recherche n’a pas abouti.', action: 'Réessayer', onAction: () => _chercher(_champ.text))),
        if (l != null && l.isEmpty && !_enRecherche) const Padding(padding: EdgeInsets.only(top: 12), child: Avis('Aucun médicament du catalogue ne correspond. Vérifiez l’orthographe ou essayez le nom de la substance.')),
        for (final m in l ?? const <Medicament>[])
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            title: Text(m.nom, style: const TextStyle(fontWeight: FontWeight.w700, color: Teintes.encre)),
            subtitle: Text([m.detail, if (m.surOrdonnance) 'sur ordonnance'].where((t) => t.isNotEmpty).join(', ')),
            trailing: const Icon(Icons.add_circle_outline, color: Teintes.cobalt),
            onTap: () => _ajouter(m),
          ),
      ]),
    );
  }

  Widget _blocChoisis() {
    final p = widget.pharmacie;
    return BlocClient(
      titre: 'Votre liste',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in _choisis)
            InputChip(
              label: Text(m.nom),
              onDeleted: () => _retirer(m),
              deleteButtonTooltipMessage: 'Retirer ${m.nom}',
              backgroundColor: Teintes.glace,
              side: BorderSide.none,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, color: Teintes.cobaltFonce),
            ),
        ]),
        if (_choisis.any((m) => m.surOrdonnance)) const Padding(padding: EdgeInsets.only(top: 12), child: Avis.attention(avertissementOrdonnance)),
        const SizedBox(height: 14),
        if (p == null) ...[
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            PastilleChoix(texte: _nomLieu ?? 'Autour de moi', icone: Icons.place_outlined, actif: false, onTap: _choisirVille),
            for (final r in const [5, 10, 20])
              PastilleChoix(
                texte: '$r km',
                actif: r == _rayon,
                onTap: () {
                  setState(() => _rayon = r);
                  if (_pharmacies != null) _chercherPharmacies();
                },
              ),
          ]),
          const SizedBox(height: 14),
        ],
        FilledButton(
          onPressed: _enPharmacies ? null : (p == null ? _chercherPharmacies : () => _reserver(p.id, p.nom, p.lat, p.lng, [..._choisis])),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
          child: Text(_enPharmacies ? 'Recherche…' : (p == null ? 'Chercher les pharmacies' : 'Voir la disponibilité')),
        ),
        if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 12), child: Avis.erreur(_erreur!)),
      ]),
    );
  }

  List<Widget> _resultats() {
    final l = _pharmacies;
    if (l == null) return const [];
    final avec = l.where((p) => p.nbReservables > 0).toList();
    final introuvables = _choisis.where((m) => !l.any((p) => p.offres[m.id]?.reservable ?? false)).toList();
    final complete = avec.any((p) => p.nbReservables == _choisis.length);
    return [
      if (l.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Avis('Aucune pharmacie inscrite à moins de $_rayon km. Agrandissez la zone ou choisissez une autre ville.', icone: Icons.storefront_outlined)),
      if (avec.isNotEmpty && !complete)
        const Padding(padding: EdgeInsets.only(bottom: 14), child: Avis('Aucune pharmacie n’a toute la liste. Vous pouvez faire une réservation par pharmacie, 3 par jour au plus.')),
      for (final p in avec) _pharmacie(p),
      for (final m in introuvables)
        BlocClient(
          titre: '${m.nom} : indisponible dans cette zone',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final p in l.take(3))
              if (chiffres(p.telephone).isNotEmpty)
                Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => lancer(context, 'tel:${p.telephone!.replaceAll(' ', '')}'), icon: const Icon(Icons.call_outlined, size: 18), label: Text('Appeler ${p.nom}'))),
            OutlinedButton.icon(onPressed: () => _alerter(m), icon: const Icon(Icons.notifications_active_outlined, size: 18), label: Text('Me prévenir dans un rayon de $_rayon km')),
          ]),
        ),
    ];
  }

  Widget _pharmacie(PharmacieOffres p) {
    final ici = [for (final m in _choisis) if (p.offres[m.id]?.reservable ?? false) m];
    return BlocClient(
      titre: p.nom,
      aide: [if (p.distanceKm != null) 'à ${formatDistance(p.distanceKm)}', p.ouverte ? 'ouverte' : 'fermée, réservation possible', if (p.adresse != null) p.adresse!].join(', '),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final m in _choisis)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.nom, style: const TextStyle(fontWeight: FontWeight.w600, color: Teintes.encre)),
                  Text((p.offres[m.id] ?? const Offre('indisponible', null)).libelle, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleurOffre(p.offres[m.id] ?? const Offre('indisponible', null)))),
                ]),
              ),
              if (p.offres[m.id]?.prix != null) Text(prixDinars(p.offres[m.id]!.prix!), style: const TextStyle(color: Teintes.encreDouce)),
            ]),
          ),
        const SizedBox(height: 6),
        FilledButton(
          onPressed: () => _reserver(p.id, p.nom, p.lat, p.lng, ici),
          child: Text(ici.length == _choisis.length ? 'Réserver ici' : 'Réserver ${ici.length} médicament${ici.length > 1 ? 's' : ''} ici'),
        ),
      ]),
    );
  }
}
