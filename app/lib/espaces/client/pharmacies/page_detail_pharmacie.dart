import 'package:material_ui/material_ui.dart';

import 'explorer_depot.dart';
import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'fiche_cadre.dart';
import 'medicaments/page_medicaments.dart';

/// Fiche d'une pharmacie (maquette « Pharmacie Centrale »).
/// Pas de note ni d'affluence : exclues du cahier. [onReserver] remplace la recherche de médicaments dans cette pharmacie.
class PageDetailPharmacie extends StatefulWidget {
  const PageDetailPharmacie({super.key, required this.etab, this.onReserver, this.depot});
  final Etablissement etab;
  final VoidCallback? onReserver;

  /// Remplacé dans les tests.
  final ExplorerDepot? depot;

  @override
  State<PageDetailPharmacie> createState() => _PageDetailPharmacieState();
}

class _PageDetailPharmacieState extends State<PageDetailPharmacie> {
  late final _depot = widget.depot ?? ExplorerDepot();
  List<HoraireJour> _horaires = [];
  List<PeriodeGarde> _gardes = [];

  Etablissement get e => widget.etab;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final h = await _depot.horairesPharmacie(e.id);
    final g = await _depot.gardes(e.id);
    if (mounted) setState(() {
      _horaires = h;
      _gardes = g;
    });
  }

  ({bool ouvert, String? jusqua}) get _etat =>
      _horaires.isEmpty && _gardes.isEmpty ? (ouvert: e.ouvert, jusqua: e.ouvertJusqua) : etatOuverture(_horaires, _gardes);

  bool get _deGarde {
    final now = maintenantTunis();
    return e.deGarde ||
        _gardes.any((g) => !now.isBefore(g.debut.toUtc().add(const Duration(hours: 1))) && now.isBefore(g.fin.toUtc().add(const Duration(hours: 1))));
  }

  @override
  Widget build(BuildContext context) {
    final etat = _etat;
    return FicheCadre(
      etab: e,
      couleur: teinteForte(TypeEtab.pharmacie),
      action: 'Réserver',
      onAction: widget.onReserver ??
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageMedicaments(pharmacie: e))),
      identite: BanniereFiche(
        etab: e,
        metier: e.adresse ?? 'Adresse non renseignée',
        pastilles: [
          PastilleFiche(
            etat.ouvert ? (etat.jusqua != null ? 'Ouvert · ferme à ${etat.jusqua}' : 'Ouvert') : 'Fermé',
            etat.ouvert ? Icons.check_circle : Icons.cancel,
            etat.ouvert ? const Color(0xFF12794A) : const Color(0xFFC92A2A),
          ),
          if (_deGarde) const PastilleFiche('De garde', Icons.nightlight_round, Color(0xFFA85F00)),
        ],
      ),
      reperes: [
        if (e.distanceKm != null) (icone: Icons.place_outlined, valeur: formatDistance(e.distanceKm), libelle: 'Distance'),
        (icone: Icons.health_and_safety_outlined, valeur: e.cnam ? 'Conventionnée' : 'Non indiqué', libelle: 'CNAM'),
        (icone: Icons.credit_card_rounded, valeur: e.tpe ? 'Acceptée' : 'Non indiqué', libelle: 'Carte bancaire'),
        (icone: Icons.accessible_rounded, valeur: e.pmr ? 'Accessible' : 'Non indiqué', libelle: 'Accès PMR'),
      ],
      blocs: [
        Bloc('Horaires de la semaine', SemaineRythme(_horaires, Palette.vert), icone: Icons.schedule_rounded),
        if (_gardes.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Palette.bleuFonce, Color(0xFF263FA8)]), borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Icon(Icons.nightlight_round, color: Color(0xFFFFD54F)),
                SizedBox(width: 10),
                Text('Gardes à venir', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              for (final g in _gardes)
                Padding(padding: const EdgeInsets.only(top: 10), child: Text('Du ${_fmt(g.debut)} au ${_fmt(g.fin)}', style: const TextStyle(color: Colors.white))),
            ]),
          ),
        Bloc(
          'Comment réserver',
          icone: Icons.shopping_bag_outlined,
          const Etapes([
            'Choisissez vos médicaments',
            'La pharmacie confirme la réservation',
            'Retirez-les avant l’heure limite, avec l’ordonnance si elle est exigée',
          ]),
        ),
      ],
    );
  }

  String _fmt(DateTime d) {
    final t = d.toUtc().add(const Duration(hours: 1));
    String z(int n) => n.toString().padLeft(2, '0');
    return '${z(t.day)}/${z(t.month)} à ${z(t.hour)}:${z(t.minute)}';
  }
}
