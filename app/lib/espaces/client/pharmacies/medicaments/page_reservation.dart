import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../../compte/pages_profil.dart' show PageActivites;
import '../../sante_rendez_vous/cadre.dart';
import '../../sante_rendez_vous/depot_sante.dart' show aTunis, heureTunis, jourLong;
import '../explorer_style.dart' show chiffres, lancer;
import 'depot_medicaments.dart';
import 'page_medicaments.dart';

const avertissementOrdonnance =
    'Ce médicament est délivré sur ordonnance. Vous devrez présenter l’ordonnance originale au retrait, sinon il ne pourra pas vous être remis.';

/// Panier d'une pharmacie et envoi de la réservation (cahier §5.3).
class PageReservation extends StatefulWidget {
  const PageReservation({super.key, required this.pharmacieId, required this.nom, required this.lat, required this.lng, required this.medicaments, this.depot = const DepotMedicaments()});
  final String pharmacieId, nom;
  final double lat, lng;
  final List<Medicament> medicaments;
  final DepotMedicaments depot;

  @override
  State<PageReservation> createState() => _PageReservationState();
}

class _PageReservationState extends State<PageReservation> {
  PharmacieOffres? _pharmacie;
  bool _chargement = true, _panne = false, _envoi = false, _ordonnanceVue = false;
  final _quantites = <Medicament, int>{};

  /// Même clé tant que le panier ne change pas.
  String _cle = nouvelleCle();
  String? _erreur;
  Map<String, Map<String, dynamic>> _refus = const {};
  Map<String, dynamic>? _reussite;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _panne = false;
    });
    try {
      final p = await widget.depot.offresDe(widget.pharmacieId, [for (final m in widget.medicaments.take(10)) m.id], widget.lat, widget.lng);
      if (!mounted) return;
      setState(() {
        _pharmacie = p;
        for (final m in widget.medicaments.take(10)) {
          if (p?.offres[m.id]?.reservable ?? false) {
            _quantites.putIfAbsent(m, () => 1);
          } else {
            _quantites.remove(m);
          }
        }
        _chargement = false;
      });
    } catch (e) {
      debugPrint('Disponibilités : $e');
      if (mounted) {
        setState(() {
          _chargement = false;
          _panne = true;
        });
      }
    }
  }

  void _changer(VoidCallback f) => setState(() {
        f();
        _cle = nouvelleCle();
        _erreur = null;
        _refus = const {};
      });

  bool get _ordonnance => _quantites.keys.any((m) => m.surOrdonnance);
  double get _total => _quantites.entries.fold(0, (t, e) => t + e.value * (_pharmacie?.offres[e.key.id]?.prix ?? 0));
  List<Medicament> get _manquants => [
        for (final m in widget.medicaments.take(10))
          if (!_quantites.containsKey(m) && !(_pharmacie?.offres[m.id]?.reservable ?? false) || (_refus[m.id]?['statut'] == 'stock_indisponible')) m,
      ];
  bool get _resteDuPossible => _refus.values.any((l) => (l['quantite_possible'] as num? ?? 0) > 0);

  Future<void> _envoyer() async {
    if (_envoi || _quantites.isEmpty) return;
    if (_ordonnance && !_ordonnanceVue) {
      setState(() => _erreur = 'Cochez l’information sur l’ordonnance avant de réserver.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final r = await widget.depot.reserver(widget.pharmacieId, {..._quantites}, ordonnanceVue: _ordonnanceVue, cle: _cle);
      if (!mounted) return;
      setState(() {
        _envoi = false;
        if (r['code'] == 'ok') {
          _reussite = r;
        } else {
          _erreur = messageReservation(r['code']);
          _refus = {for (final l in r['lignes'] as List? ?? const []) '${(l as Map)['medicament_id']}': Map<String, dynamic>.from(l)};
        }
      });
    } catch (e) {
      debugPrint('Réservation : $e');
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = 'La réponse du serveur n’est pas arrivée. Vous pouvez réessayer : la réservation ne sera jamais créée deux fois.';
        });
      }
    }
  }

  /// « Réserver les médicaments possibles » : panier refait avec les quantités acceptées.
  void _garderPossibles() {
    final refus = _refus;
    _changer(() {
      _quantites.removeWhere((m, _) => (refus[m.id]?['quantite_possible'] as num? ?? 1) < 1);
      _quantites.updateAll((m, q) => (refus[m.id]?['quantite_possible'] as num?)?.toInt() ?? q);
    });
  }

  Future<void> _alerter(Medicament m) async {
    String? code;
    try {
      code = await widget.depot.alerter(m.id, pharmacieId: widget.pharmacieId);
    } catch (e) {
      debugPrint('Alerte : $e');
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(messageAlerte(code))));
  }

  @override
  Widget build(BuildContext context) {
    final pret = !_chargement && !_panne && _pharmacie != null && _reussite == null && _quantites.isNotEmpty;
    return CadreClient(
      titre: 'Réserver',
      pied: !pret
          ? null
          : Row(children: [
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Total indicatif', style: TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
                  Text(prixDinars(_total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Teintes.encre)),
                ]),
              ),
              const SizedBox(width: 12),
              FilledButton(onPressed: _envoi ? null : _envoyer, style: FilledButton.styleFrom(minimumSize: const Size(0, 52)), child: Text(_envoi ? 'Envoi…' : 'Réserver')),
            ]),
      child: Builder(builder: (context) {
        if (_chargement) return const Center(child: CircularProgressIndicator());
        if (_panne) return EtatVide(icone: Icons.cloud_off_outlined, texte: 'Les disponibilités n’ont pas pu être chargées.', action: 'Réessayer', onAction: _charger);
        if (_pharmacie == null) return const EtatVide(icone: Icons.storefront_outlined, texte: 'Cette pharmacie n’accepte pas de réservation dans l’application pour le moment.');
        if (_reussite != null) return _reserve(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: _panier(context))),
        );
      }),
    );
  }

  Widget _reserve(BuildContext context) {
    final expire = DateTime.tryParse('${_reussite!['expire_le']}'), debut = DateTime.tryParse('${_reussite!['debut_decompte_le']}');
    final attente = debut != null && debut.isAfter(DateTime.now().add(const Duration(minutes: 1)));
    String quand(DateTime d) => '${jourLong(aTunis(d)).toLowerCase()} à ${heureTunis(d)}';
    return Envoye(
      titre: 'Réservation envoyée à ${widget.nom}',
      lignes: [
        if (attente) 'La pharmacie est fermée ou va fermer. Elle traitera votre demande à partir du ${quand(debut)}.',
        if (expire != null) 'Réponse attendue avant le ${quand(expire)}. Sans réponse, la réservation expire.',
        'Attendez la confirmation avant de vous déplacer : l’heure limite de retrait vous sera alors indiquée.',
        if (_ordonnance) 'Pensez à apporter l’ordonnance originale.',
      ],
      actions: [
        FilledButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageActivites(onglet: 1))), child: const Text('Voir mes demandes')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
      ],
    );
  }

  Widget _panier(BuildContext context) {
    final p = _pharmacie!;
    final tel = chiffres(p.telephone).isEmpty ? null : p.telephone!.replaceAll(' ', '');
    final manquants = _manquants;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BlocClient(
        titre: p.nom,
        aide: [if (p.adresse != null) p.adresse!, p.ouverte ? 'ouverte maintenant' : 'fermée maintenant, réservation possible'].join(', '),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          if (tel != null) OutlinedButton.icon(onPressed: () => lancer(context, 'tel:$tel'), icon: const Icon(Icons.call_outlined, size: 18), label: const Text('Appeler')),
          OutlinedButton.icon(onPressed: () => lancer(context, 'https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}'), icon: const Icon(Icons.directions_outlined, size: 18), label: const Text('Itinéraire')),
        ]),
      ),
      if (_quantites.isNotEmpty)
        BlocClient(
          titre: 'Votre panier',
          aide: 'Au plus 5 boîtes par médicament sur 90 jours, 9 sur ordonnance.',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, m) in _quantites.keys.indexed) ...[if (i > 0) const Divider(height: 26), _ligne(m)],
          ]),
        ),
      if (_quantites.isEmpty) const Padding(padding: EdgeInsets.only(bottom: 14), child: Avis.attention('Aucun de ces médicaments n’est disponible ici.')),
      if (_ordonnance)
        BlocClient(
          titre: 'Ordonnance obligatoire',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Avis.attention(avertissementOrdonnance),
            CaseConfirmation(
              texte: 'J’ai pris connaissance que l’ordonnance sera exigée au retrait',
              coche: _ordonnanceVue,
              onChange: (v) => setState(() {
                _ordonnanceVue = v;
                _erreur = null;
              }),
            ),
          ]),
        ),
      if (_erreur != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _refus.isNotEmpty && _resteDuPossible ? Avis.erreur(_erreur!, action: 'Réserver les médicaments possibles', onAction: _garderPossibles) : Avis.erreur(_erreur!),
        ),
      if (manquants.isNotEmpty)
        BlocClient(
          titre: 'Indisponible ici',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final m in manquants)
              Row(children: [
                Expanded(child: Text(m.nom, style: const TextStyle(fontWeight: FontWeight.w600, color: Teintes.encre))),
                TextButton(onPressed: () => _alerter(m), child: const Text('Me prévenir')),
              ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageMedicaments(medicaments: [for (final m in manquants) m.choisi], depot: widget.depot))),
              icon: const Icon(Icons.search, size: 18),
              label: const Text('Chercher dans d’autres pharmacies'),
            ),
          ]),
        ),
    ]);
  }

  Widget _ligne(Medicament m) {
    final o = _pharmacie!.offres[m.id]!, q = _quantites[m]!, refus = _refus[m.id];
    final reste = (refus?['reste_autorise'] as num?)?.toInt() ?? 0;
    final probleme = switch (refus?['statut']) {
      'stock_indisponible' => (refus?['quantite_possible'] as num? ?? 0) > 0 ? 'Pas assez de boîtes disponibles : ${refus!['quantite_possible']} possible.' : 'Indisponible',
      'limite_depassee' => reste == 0 ? 'Limite atteinte sur 90 jours dans cette pharmacie.' : 'Limite atteinte : il vous reste $reste boîte${reste > 1 ? 's' : ''}.',
      'possible' => 'Possible',
      _ => null,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.nom, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Teintes.encre)),
            if (m.detail.isNotEmpty) Text(m.detail, style: const TextStyle(fontSize: 13, color: Teintes.encreDouce)),
            const SizedBox(height: 4),
            Text([o.libelle, if (o.prix != null) '${prixDinars(o.prix!)} la boîte'].join(', '), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleurOffre(o))),
          ]),
        ),
        IconButton(tooltip: 'Retirer ${m.nom}', onPressed: _envoi ? null : () => _changer(() => _quantites.remove(m)), icon: const Icon(Icons.delete_outline, color: Teintes.encreDouce)),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const Expanded(child: Text('Nombre de boîtes', style: TextStyle(fontSize: 13.5, color: Teintes.encreDouce))),
        IconButton.outlined(tooltip: 'Une boîte de moins', onPressed: _envoi || q <= 1 ? null : () => _changer(() => _quantites[m] = q - 1), icon: const Icon(Icons.remove, size: 18)),
        SizedBox(width: 40, child: Text('$q', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Teintes.encre))),
        IconButton.outlined(tooltip: 'Une boîte de plus', onPressed: _envoi || q >= (m.surOrdonnance ? 9 : 5) ? null : () => _changer(() => _quantites[m] = q + 1), icon: const Icon(Icons.add, size: 18)),
      ]),
      if (probleme != null)
        Text(probleme, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: refus?['statut'] == 'possible' ? const Color(0xFF12794A) : Teintes.urgence)),
    ]);
  }
}

Color couleurOffre(Offre o) => switch (o.disponibilite) {
      'disponible' => const Color(0xFF12794A),
      'indisponible' => Teintes.urgence,
      _ => Teintes.ambre,
    };
