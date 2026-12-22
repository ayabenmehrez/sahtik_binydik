import 'package:material_ui/material_ui.dart';

import '../sante_rendez_vous/page_demande_soin.dart';
import '../sante_rendez_vous/page_prise_rdv.dart';
import 'explorer_depot.dart';
import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'fiche_cadre.dart';

/// Fiche d'un médecin ou d'un infirmier (portrait, présentation, horaires, qualifications / soins).
/// [onAction] : prise de rendez-vous (médecin) ou demande de soin (infirmier) ; remplaçable.
class PageDetailProfessionnel extends StatefulWidget {
  const PageDetailProfessionnel({super.key, required this.etab, this.onAction, this.depot});
  final Etablissement etab;
  final VoidCallback? onAction;

  /// Remplacé dans les tests.
  final ExplorerDepot? depot;

  @override
  State<PageDetailProfessionnel> createState() => _PageDetailProfessionnelState();
}

class _PageDetailProfessionnelState extends State<PageDetailProfessionnel> {
  late final _depot = widget.depot ?? ExplorerDepot();
  List<Qualification> _quals = [];
  List<HoraireJour> _horaires = [];

  Etablissement get e => widget.etab;
  bool get _medecin => e.type == TypeEtab.medecin;
  Color get _c => couleurType(e.type);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (!_medecin) return;
    final (q, h) = await (_depot.qualifications(e.id), _depot.horairesMedecin(e.id)).wait;
    if (mounted) {
      setState(() {
        _quals = q;
        _horaires = h;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fonce = _medecin ? const Color(0xFF26337A) : const Color(0xFF0E7C8C);
    final d = e.distanceKm, r = e.zoneRayonKm;
    return FicheCadre(
      etab: e,
      couleur: fonce,
      action: _medecin ? 'Prendre rendez-vous' : 'Demander une visite',
      onAction: widget.onAction ??
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _medecin ? PagePriseRdv(medecin: e) : PageDemandeSoin(infirmierId: e.id))),
      identite: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [fonce, _c]),
          borderRadius: BorderRadius.circular(_medecin ? 24 : 40),
          boxShadow: ombre(0.25, 24),
        ),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: PhotoEtab(e, largeur: 140, hauteur: 140, rayon: 70),
          ),
          const SizedBox(height: 14),
          Text(e.nom, textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: Colors.white)),
          Text(_medecin ? (e.sousTitre ?? 'Médecin') : 'Soins infirmiers à domicile', style: const TextStyle(color: Colors.white70, fontSize: 15)),
          const SizedBox(height: 8),
          BadgeVerifie(e.type, couleur: Colors.white),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final t in [
              e.libelleDispo,
              if (e.cnam) 'CNAM',
              if (e.tpe) 'TPE',
              if (_medecin && e.pmr) 'Accès PMR',
              if (_medecin && e.sansRdv) 'Sans RDV',
              if (_medecin && e.dureeConsultationMin != null) '${e.dureeConsultationMin} min par consultation',
            ])
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.16), borderRadius: BorderRadius.circular(20)),
                child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
          ]),
        ]),
      ),
      blocs: [
        if (e.presentation != null && e.presentation!.isNotEmpty) Bloc('À propos', Text(e.presentation!, style: const TextStyle(height: 1.6, color: Palette.texte))),
        if (!_medecin && e.soins.isNotEmpty)
          Bloc(
            'Soins et tarifs',
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in e.soins)
                Container(
                  width: 190,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFF0FAFB), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFBFE6E9))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.nom, style: const TextStyle(fontWeight: FontWeight.w800, color: Palette.texte)),
                    const SizedBox(height: 10),
                    Text(s.tarif == null ? 'Tarif sur demande' : '${s.tarif!.toStringAsFixed(s.tarif! % 1 == 0 ? 0 : 3)} DT', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: fonce)),
                    if (s.dureeMin != null) Text('${s.dureeMin} min', style: const TextStyle(color: Palette.doux, fontSize: 12)),
                  ]),
                ),
            ]),
          ),
        Bloc(
          _medecin ? 'Cabinet' : 'Zone d’intervention',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_medecin) Text(e.adresse ?? 'Adresse non renseignée', style: const TextStyle(color: Palette.texte, fontWeight: FontWeight.w600)),
            if (d != null) Text('À ${formatDistance(d)} de la position choisie', style: const TextStyle(color: Palette.doux)),
            if (!_medecin && r != null) ...[
              Text(d == null ? 'Rayon de $r km' : (d <= r ? 'Dans sa zone de $r km' : 'Hors de sa zone de $r km'), style: TextStyle(color: fonce, fontWeight: FontWeight.w800)),
              if (d != null && r > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: (d / r).clamp(0.0, 1.0).toDouble(), minHeight: 10, color: d <= r ? fonce : Palette.ambre, backgroundColor: const Color(0xFFD9EFF1), borderRadius: BorderRadius.circular(5)),
              ],
            ],
            if (!_medecin && e.modeDeplacement != null) Text('Déplacement : ${e.modeDeplacement}', style: const TextStyle(color: Palette.doux)),
          ]),
        ),
        if (_horaires.isNotEmpty) Bloc('Horaires de la semaine', SemaineRythme(_horaires, fonce)),
        Bloc(
          'Disponibilités',
          Text(
            _medecin ? 'Les créneaux libres s’affichent dans « Prendre rendez-vous ».' : 'Indiquez votre créneau dans la demande : l’infirmier accepte ou propose un autre horaire.',
            style: const TextStyle(height: 1.5, color: Palette.texte),
          ),
        ),
        if (_quals.isNotEmpty)
          Bloc(
            'Parcours',
            Column(children: [
              for (final q in _quals)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.school_outlined, color: fonce),
                  title: Text(q.intitule, style: const TextStyle(fontWeight: FontWeight.w800, color: Palette.texte)),
                  subtitle: Text([if (q.etablissement != null) q.etablissement!, if (q.annee != null) '${q.annee}'].join(', ')),
                ),
            ]),
          ),
      ],
    );
  }
}
