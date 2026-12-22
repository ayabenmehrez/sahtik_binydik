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
      couleur: Palette.bleu,
      action: 'Réserver',
      onAction: widget.onReserver ??
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageMedicaments(pharmacie: e))),
      identite: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: ombre(0.14, 24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PhotoEtab(e, largeur: double.infinity, hauteur: 230, rayon: 0),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.nom, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Palette.texte)),
              const SizedBox(height: 6),
              BadgeVerifie(e.type),
              const SizedBox(height: 6),
              Text([if (e.distanceKm != null) formatDistance(e.distanceKm), e.adresse ?? 'Adresse non renseignée'].join(', '), style: const TextStyle(color: Palette.doux, height: 1.4)),
              const SizedBox(height: 12),
              ChipEtat(ouvert: etat.ouvert, jusqua: etat.jusqua, grand: true),
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                BadgeService('CNAM', Icons.verified_user_outlined, e.cnam),
                BadgeService('TPE', Icons.credit_card, e.tpe),
                BadgeService('PMR', Icons.accessible, e.pmr),
                BadgeService('Garde', Icons.nightlight_round, _deGarde),
              ]),
            ]),
          ),
        ]),
      ),
      blocs: [
        Bloc('Horaires de la semaine', SemaineRythme(_horaires, Palette.vert)),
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
          Column(children: [
            for (final (i, t) in const [(1, 'Choisissez vos médicaments'), (2, 'La pharmacie confirme la réservation'), (3, 'Retirez-les avant l’heure limite, avec l’ordonnance si elle est exigée')])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(backgroundColor: const Color(0xFFE6EDFF), child: Text('$i', style: const TextStyle(color: Palette.bleu, fontWeight: FontWeight.w900))),
                title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, color: Palette.texte)),
              ),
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
