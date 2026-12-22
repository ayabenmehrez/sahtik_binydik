import 'package:material_ui/material_ui.dart';

import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'explorer_trajet.dart';

/// Une carte par métier : vitrine (pharmacie), carte de cabinet (médecin), visite à domicile (infirmier).
class CarteEtab extends StatelessWidget {
  const CarteEtab(this.e, {super.key, this.onTap, this.detaillee = false, this.fleche = true});
  final Etablissement e;
  final VoidCallback? onTap;
  final bool detaillee, fleche;

  static const _indigo = Color(0xFF26337A);
  static const _sarcelle = Color(0xFF0E7C8C);

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: e.type == TypeEtab.infirmier ? const Color(0xFFF2FBFB) : Colors.white,
            borderRadius: BorderRadius.circular(e.type == TypeEtab.medecin ? 18 : 26),
            border: Border.all(color: e.type == TypeEtab.infirmier ? const Color(0xFFBFE6E9) : const Color(0xFFE3E9F8)),
            boxShadow: ombre(0.18, 22),
          ),
          child: switch (e.type) {
            TypeEtab.pharmacie => _pharmacie(context),
            TypeEtab.medecin => _medecin(context),
            TypeEtab.infirmier => _infirmier(context),
          },
        ),
      );

  Widget _texte(String t, {double taille = 13, Color couleur = Palette.doux, FontWeight poids = FontWeight.w600}) =>
      Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: taille, color: couleur, fontWeight: poids));

  Widget _rond(IconData i, String aide, Color c, VoidCallback tap) => IconButton.outlined(
        tooltip: aide,
        onPressed: tap,
        icon: Icon(i, size: 20, color: c),
        style: IconButton.styleFrom(side: BorderSide(color: c.withOpacity(0.25))),
      );

  Widget _actions(BuildContext context, String principal, Color c) => Row(children: [
        if (chiffres(e.telephone).isNotEmpty) ...[
          _rond(Icons.call_outlined, 'Appeler', c, () => lancer(context, 'tel:${e.telephone!.replaceAll(' ', '')}')),
          const SizedBox(width: 6),
        ],
        if (e.surCarte) _rond(Icons.directions_outlined, 'Itinéraire', c, () => lancer(context, 'https://www.google.com/maps/dir/?api=1&destination=${e.lat},${e.lng}')),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            child: Text(principal, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ]);

  Widget _pharmacie(BuildContext context) {
    final services = [
      if (e.deGarde) (Icons.nightlight_round, 'Garde'),
      if (e.cnam) (Icons.verified_user_outlined, 'CNAM'),
      if (e.tpe) (Icons.credit_card, 'TPE'),
      if (e.pmr) (Icons.accessible, 'PMR'),
    ];
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          PhotoEtab(e, largeur: 84, hauteur: 84, rayon: 18),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _texte(e.nom, taille: 18, couleur: Palette.texte, poids: FontWeight.w800),
              _texte([if (e.distanceKm != null) formatDistance(e.distanceKm), e.adresse ?? 'Pharmacie'].join(', ')),
              const SizedBox(height: 8),
              ChipEtat(ouvert: e.ouvert, jusqua: e.ouvertJusqua),
            ]),
          ),
        ]),
        if (services.isNotEmpty) ...[
          const Divider(height: 20, color: Color(0xFFE8EDF9)),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            for (final s in services)
              Row(children: [Icon(s.$1, size: 17, color: Palette.bleu), const SizedBox(width: 5), _texte(s.$2, couleur: Palette.texte)]),
          ]),
        ],
        const SizedBox(height: 10),
        _actions(context, 'Réserver / voir les stocks', Palette.bleu),
      ]),
    );
  }

  Widget _medecin(BuildContext context) {
    Widget info(String valeur, String label) => Expanded(
          child: Column(children: [_texte(valeur, taille: 15, couleur: _indigo, poids: FontWeight.w800), _texte(label, taille: 11)]),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [_indigo, Color(0xFF4F6DF5)])),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: PhotoEtab(e, largeur: 62, hauteur: 62, rayon: 31),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _texte(e.nom, taille: 18, couleur: Colors.white, poids: FontWeight.w800),
              _texte(e.sousTitre ?? 'Médecin', couleur: Colors.white70),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.circle, size: 9, color: e.dispoMaintenant ? const Color(0xFF5CF2A6) : Colors.white38),
                const SizedBox(width: 6),
                _texte(e.libelleDispo, taille: 12, couleur: Colors.white),
              ]),
            ]),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            info(e.distanceKm == null ? '–' : formatDistance(e.distanceKm), 'Distance'),
            info(e.dureeConsultationMin == null ? '–' : '${e.dureeConsultationMin} min', 'Consultation'),
            info(e.sansRdv ? 'Sans RDV' : 'Sur RDV', 'Accueil'),
          ]),
          const SizedBox(height: 10),
          _actions(context, 'Prendre rendez-vous', _indigo),
        ]),
      ),
    ]);
  }

  Widget _infirmier(BuildContext context) {
    final d = e.distanceKm, r = e.zoneRayonKm;
    final couvert = d != null && r != null && d <= r;
    final c = couvert ? _sarcelle : const Color(0xFFB26A00);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PhotoEtab(e, largeur: 60, hauteur: 60, rayon: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _texte(e.nom, taille: 17, couleur: Palette.texte, poids: FontWeight.w800),
              _texte('Soins à domicile', couleur: _sarcelle),
              _texte(e.libelleDispo, taille: 12),
            ]),
          ),
          const Icon(Icons.home_work_outlined, color: _sarcelle, size: 28),
        ]),
        if (d != null && r != null && r > 0) ...[
          const SizedBox(height: 12),
          _texte(couvert ? 'Cette adresse est dans sa zone (${formatDistance(d)} sur $r km)' : 'Hors de sa zone de $r km (${formatDistance(d)})', taille: 12, couleur: c),
          const SizedBox(height: 5),
          LinearProgressIndicator(value: (d / r).clamp(0.0, 1.0).toDouble(), minHeight: 6, color: c, backgroundColor: const Color(0xFFD9EFF1), borderRadius: BorderRadius.circular(4)),
        ],
        if (e.soins.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final s in e.soins.take(detaillee ? 4 : 2))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFBFE6E9))),
                child: _texte(s.tarif == null ? s.nom : '${s.nom}, ${s.tarif!.toStringAsFixed(0)} DT', taille: 12, couleur: Palette.texte),
              ),
          ]),
        ],
        const SizedBox(height: 10),
        _actions(context, 'Demander une visite', _sarcelle),
      ]),
    );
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
    final c = couleurType(e.type);
    final etat = e.type == TypeEtab.pharmacie
        ? (e.ouvert ? (e.ouvertJusqua != null ? 'Ouverte jusqu’à ${e.ouvertJusqua}' : 'Ouverte') : 'Fermée')
        : e.libelleDispo;
    final positif = e.type == TypeEtab.pharmacie ? e.ouvert : e.dispoMaintenant;
    return Material(
      color: Colors.white.withValues(alpha: .97),
      elevation: 6,
      shadowColor: const Color(0x400A2A66),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
              child: Icon(iconeType(e.type), color: c, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.texte)),
                Text(
                  [if (e.deGarde) 'De garde', if (e.type == TypeEtab.medecin && e.sousTitre != null) e.sousTitre!, etat].join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: positif ? const Color(0xFF12794A) : Palette.doux),
                ),
                Text(
                  trajet != null
                      ? '${formatDistance(trajet!.km)}, environ ${trajet!.minutes} min en voiture'
                      : [if (e.distanceKm != null) 'à ${formatDistance(e.distanceKm)}', if (e.adresse != null) e.adresse!].join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Palette.doux),
                ),
              ]),
            ),
            IconButton(tooltip: 'Fermer', visualDensity: VisualDensity.compact, onPressed: onFermer, icon: const Icon(Icons.close, size: 18, color: Palette.doux)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            FilledButton.icon(
              onPressed: calcul ? null : onItineraire,
              style: FilledButton.styleFrom(backgroundColor: Palette.bleu, foregroundColor: Colors.white, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              icon: calcul
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.directions_outlined, size: 18),
              label: const Text('Itinéraire'),
            ),
            OutlinedButton(
              onPressed: onOuvrir,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              child: const Text('Fiche'),
            ),
            if (chiffres(e.telephone).isNotEmpty)
              IconButton.outlined(
                tooltip: 'Appeler',
                onPressed: () => lancer(context, 'tel:${e.telephone!.replaceAll(' ', '')}'),
                icon: const Icon(Icons.call_outlined, size: 18, color: Palette.bleu),
              ),
          ]),
        ]),
      ),
    );
  }
}
