import 'package:material_ui/material_ui.dart';

import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'explorer_trajet.dart';

/// Carte d'un établissement : même structure pour les trois métiers, couleur et détails propres à chacun.
class CarteEtab extends StatefulWidget {
  const CarteEtab(this.e, {super.key, this.onTap, this.detaillee = false, this.fleche = true});
  final Etablissement e;
  final VoidCallback? onTap;
  final bool detaillee, fleche;

  @override
  State<CarteEtab> createState() => _CarteEtabState();
}

class _CarteEtabState extends State<CarteEtab> {
  bool _survol = false;

  Etablissement get e => widget.e;
  Color get _c => teinteForte(e.type);

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            clipBehavior: Clip.antiAlias,
            transform: Matrix4.translationValues(0, _survol ? -4 : 0, 0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _survol ? _c.withValues(alpha: .45) : const Color(0xFFE1E8F6)),
              boxShadow: [
                BoxShadow(color: _c.withValues(alpha: _survol ? .22 : .1), blurRadius: _survol ? 34 : 24, offset: const Offset(0, 12)),
              ],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _entete(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ...switch (e.type) {
                    TypeEtab.pharmacie => _pharmacie(),
                    TypeEtab.medecin => _medecin(),
                    TypeEtab.infirmier => _infirmier(),
                  },
                  const SizedBox(height: 14),
                  _actions(context),
                ]),
              ),
            ]),
          ),
        ),
      );

  Widget _texte(String t, {double taille = 13, Color couleur = Palette.doux, FontWeight poids = FontWeight.w600, int lignes = 1}) =>
      Text(t, maxLines: lignes, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: taille, color: couleur, fontWeight: poids));

  Widget _entete() {
    final positif = e.type == TypeEtab.pharmacie ? e.ouvert : e.dispoMaintenant;
    final etat = e.type == TypeEtab.pharmacie
        ? (e.ouvert ? (e.ouvertJusqua != null ? 'Ouverte jusqu’à ${e.ouvertJusqua}' : 'Ouverte') : 'Fermée')
        : e.libelleDispo;
    final metier = e.type == TypeEtab.medecin ? (e.sousTitre ?? 'Médecin') : libelleType(e.type);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 6, decoration: BoxDecoration(gradient: degradeType(e.type))),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(gradient: degradeType(e.type), borderRadius: BorderRadius.circular(22)),
              child: PhotoEtab(e, largeur: 68, hauteur: 68, rayon: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _texte(e.nom, taille: 17.5, couleur: Palette.texte, poids: FontWeight.w800, lignes: 2),
                const SizedBox(height: 3),
                _texte(metier, couleur: _c, poids: FontWeight.w700),
                const SizedBox(height: 5),
                Row(children: [
                  Icon(Icons.verified_rounded, size: 14, color: _c),
                  const SizedBox(width: 5),
                  Flexible(child: _texte(e.type == TypeEtab.pharmacie ? 'Pharmacien vérifié' : 'Identité vérifiée', taille: 11.5)),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            _pastille(Icons.circle, etat, positif ? const Color(0xFF12794A) : const Color(0xFF6B7A99), tailleIcone: 9),
            if (e.deGarde) _pastille(Icons.nightlight_round, 'De garde', const Color(0xFFA85F00)),
            if (e.distanceKm != null) _pastille(Icons.place_rounded, formatDistance(e.distanceKm), _c),
          ]),
        ]),
      ),
    ]);
  }

  Widget _pastille(IconData icone, String texte, Color c, {double tailleIcone = 13}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: tailleIcone, color: c),
          const SizedBox(width: 5),
          Flexible(child: _texte(texte, taille: 12, couleur: c, poids: FontWeight.w800)),
        ]),
      );

  /// Ligne « icône + information ».
  Widget _info(IconData icone, String texte, {int lignes = 2}) => Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: _c.withValues(alpha: .09), borderRadius: BorderRadius.circular(10)),
          child: Icon(icone, size: 17, color: _c),
        ),
        const SizedBox(width: 10),
        Expanded(child: _texte(texte, couleur: Palette.texte, lignes: lignes)),
      ]);

  Widget _etiquette(String texte, [IconData? icone]) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _c.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _c.withValues(alpha: .16)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icone != null) ...[Icon(icone, size: 14, color: _c), const SizedBox(width: 5)],
          Flexible(child: _texte(texte, taille: 12, couleur: _c, poids: FontWeight.w700)),
        ]),
      );

  List<Widget> _etiquettes(List<Widget> l) => l.isEmpty ? const [] : [const SizedBox(height: 12), Wrap(spacing: 6, runSpacing: 6, children: l)];

  List<Widget> _pharmacie() => [
        _info(Icons.location_on_outlined, e.adresse ?? 'Adresse non communiquée'),
        ..._etiquettes([
          if (e.cnam) _etiquette('CNAM', Icons.health_and_safety_outlined),
          if (e.tpe) _etiquette('Carte bancaire', Icons.credit_card_rounded),
          if (e.pmr) _etiquette('Accès PMR', Icons.accessible_rounded),
        ]),
      ];

  List<Widget> _medecin() => [
        _info(Icons.location_on_outlined, e.adresse ?? 'Adresse non communiquée'),
        ..._etiquettes([
          if (e.dureeConsultationMin != null) _etiquette('${e.dureeConsultationMin} min', Icons.schedule_rounded),
          _etiquette(e.sansRdv ? 'Sans rendez-vous' : 'Sur rendez-vous', Icons.event_available_rounded),
          if (e.cnam) _etiquette('CNAM', Icons.health_and_safety_outlined),
          if (e.tpe) _etiquette('Carte bancaire', Icons.credit_card_rounded),
        ]),
      ];

  List<Widget> _infirmier() {
    final d = e.distanceKm, r = e.zoneRayonKm;
    final zone = d != null && r != null && r > 0;
    final couvert = zone && d <= r;
    return [
      _info(
        couvert || !zone ? Icons.home_work_outlined : Icons.wrong_location_outlined,
        !zone ? 'Soins à domicile' : (couvert ? 'Se déplace chez vous (zone de $r km)' : 'Hors de sa zone de $r km'),
      ),
      ..._etiquettes([
        for (final s in e.soins.take(widget.detaillee ? 4 : 2))
          _etiquette(s.tarif == null ? s.nom : '${s.nom} · ${s.tarif!.toStringAsFixed(0)} DT', Icons.medical_information_outlined),
      ]),
    ];
  }

  Widget _rond(IconData i, String aide, VoidCallback tap) => IconButton(
        tooltip: aide,
        onPressed: tap,
        constraints: const BoxConstraints.tightFor(width: 46, height: 46),
        icon: Icon(i, size: 20, color: _c),
        style: IconButton.styleFrom(
          backgroundColor: _c.withValues(alpha: .09),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );

  Widget _actions(BuildContext context) {
    final (icone, libelle) = switch (e.type) {
      TypeEtab.pharmacie => (Icons.medication_outlined, 'Voir les stocks'),
      TypeEtab.medecin => (Icons.calendar_month_rounded, 'Prendre rendez-vous'),
      TypeEtab.infirmier => (Icons.home_rounded, 'Demander une visite'),
    };
    return Row(children: [
      Expanded(
        child: FilledButton.icon(
          onPressed: widget.onTap,
          icon: Icon(icone, size: 18),
          label: Text(libelle, maxLines: 1, overflow: TextOverflow.ellipsis),
          style: FilledButton.styleFrom(
            backgroundColor: _c,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
      ),
      if (chiffres(e.telephone).isNotEmpty) ...[
        const SizedBox(width: 8),
        _rond(Icons.call_outlined, 'Appeler', () => lancer(context, 'tel:${e.telephone!.replaceAll(' ', '')}')),
      ],
      if (e.surCarte) ...[
        const SizedBox(width: 8),
        _rond(Icons.directions_outlined, 'Itinéraire', () => lancer(context, 'https://www.google.com/maps/dir/?api=1&destination=${e.lat},${e.lng}')),
      ],
    ]);
  }
}

/// Fiche courte posée sur la carte : état, distance ou trajet, puis itinéraire, appel et fiche complète.
class CarteEtabCompacte extends StatelessWidget {
  const CarteEtabCompacte(
    this.e, {
    super.key,
    required this.onOuvrir,
    required this.onItineraire,
    required this.onFermer,
    this.trajet,
    this.calcul = false,
  });

  final Etablissement e;
  final Trajet? trajet;
  final bool calcul;
  final VoidCallback onOuvrir, onItineraire, onFermer;

  @override
  Widget build(BuildContext context) {
    final etat = e.type == TypeEtab.pharmacie
        ? (e.ouvert ? (e.ouvertJusqua != null ? 'Ouverte jusqu’à ${e.ouvertJusqua}' : 'Ouverte') : 'Fermée')
        : e.libelleDispo;
    final positif = e.type == TypeEtab.pharmacie ? e.ouvert : e.dispoMaintenant;
    final fort = teinteForte(e.type);
    final infos = [
      if (trajet != null) (Icons.directions_car_rounded, '${trajet!.minutes} min'),
      if (trajet != null || e.distanceKm != null) (Icons.place_rounded, formatDistance(trajet?.km ?? e.distanceKm)),
      if (e.type == TypeEtab.medecin && e.sousTitre != null) (Icons.medical_services_outlined, e.sousTitre!),
      if (e.deGarde) (Icons.nightlight_round, 'De garde'),
    ];
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: fort.withValues(alpha: .45),
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Ink(
          decoration: BoxDecoration(gradient: degradeType(e.type)),
          child: CustomPaint(
            painter: const TracePouls(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19)),
                  child: PhotoEtab(e, largeur: 54, hauteur: 54, rayon: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: Text(etat, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: positif ? const Color(0xFF12794A) : Palette.doux)),
                    ),
                  ]),
                ),
                IconButton(tooltip: 'Fermer', onPressed: onFermer, icon: const Icon(Icons.close_rounded, color: Colors.white)),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 14, runSpacing: 4, children: [
              for (final (icone, texte) in infos)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icone, size: 16, color: fort),
                  const SizedBox(width: 4),
                  Flexible(child: Text(texte, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Palette.texte))),
                ]),
            ]),
            if (e.adresse != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(e.adresse!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Palette.doux)),
              ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: onOuvrir,
                  style: FilledButton.styleFrom(backgroundColor: fort, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                  child: const Text('Voir la fiche'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Itinéraire',
                onPressed: calcul ? null : onItineraire,
                icon: calcul ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.directions_rounded, color: fort),
              ),
              if (chiffres(e.telephone).isNotEmpty)
                IconButton.filledTonal(tooltip: 'Appeler', onPressed: () => lancer(context, 'tel:${e.telephone!.replaceAll(' ', '')}'), icon: Icon(Icons.call_rounded, color: fort)),
            ]),
          ]),
        ),
      ]),
    );
  }
}
