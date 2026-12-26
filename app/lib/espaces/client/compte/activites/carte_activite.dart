import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_style.dart' show lancer;
import 'activites_modeles.dart';

const _icones = {
  GenreActivite.rendezVous: Icons.calendar_month_outlined,
  GenreActivite.reservation: Icons.medication_outlined,
  GenreActivite.soin: Icons.medical_services_outlined,
  GenreActivite.alerte: Icons.notifications_active_outlined,
};

IconData iconeGenre(GenreActivite g) => _icones[g]!;

/// Appeler et itinéraire : seulement si la base donne le numéro ou la position.
List<Widget> boutonsContact(BuildContext context, {String? telephone, (double, double)? position}) => [
      if (telephone != null)
        IconButton(
          tooltip: 'Appeler',
          onPressed: () => lancer(context, 'tel:${telephone.replaceAll(' ', '')}'),
          icon: const Icon(Icons.call_outlined, size: 21, color: Teintes.cobalt),
        ),
      if (position != null)
        IconButton(
          tooltip: 'Itinéraire',
          onPressed: () => lancer(context, 'https://www.google.com/maps/dir/?api=1&destination=${position.$1},${position.$2}'),
          icon: const Icon(Icons.directions_outlined, size: 21, color: Teintes.cobalt),
        ),
    ];

class CarteActivite extends StatelessWidget {
  const CarteActivite({super.key, required this.activite, required this.onAction, this.occupee = false});

  final Activite activite;
  final ValueChanged<ActionActivite> onAction;

  /// Une action est en cours sur cette fiche.
  final bool occupee;

  @override
  Widget build(BuildContext context) {
    final a = activite;
    final contact = boutonsContact(context, telephone: a.telephone, position: a.position);
    // La couleur du statut habille la fiche ; les fiches passées restent sobres.
    final teinte = a.enCours ? Teintes.cobalt : Teintes.encreDouce;
    return Verre(
      rayon: 22,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: a.ton, width: 5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: teinte.withValues(alpha: .10), borderRadius: BorderRadius.circular(15)),
              child: Icon(iconeGenre(a.genre), size: 23, color: teinte),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.titre, style: const TextStyle(fontSize: 16.5, height: 1.25, fontWeight: FontWeight.w800, color: Teintes.encre)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: a.ton.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: a.ton, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(child: Text(a.statut, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: a.ton))),
                  ]),
                ),
                if (a.quand != null) ...[
                  const SizedBox(height: 10),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.schedule_rounded, size: 15, color: Teintes.cobalt)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(a.quand!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Teintes.encre))),
                  ]),
                ],
                for (final l in a.lignes) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l, style: const TextStyle(fontSize: 13.5, height: 1.35, color: Teintes.encreDouce))),
              ]),
            ),
            if (contact.isNotEmpty) Column(children: contact),
          ]),
          if (a.note != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: Teintes.glace, borderRadius: BorderRadius.circular(14)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.info_outline_rounded, size: 17, color: Teintes.cobalt),
                const SizedBox(width: 8),
                Expanded(child: Text(a.note!, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encre))),
              ]),
            ),
          if (a.actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final x in a.actions)
                  if (x == ActionActivite.accepterCreneau || x == ActionActivite.voirHoraires || x == ActionActivite.reserverDisponibles)
                    FilledButton(onPressed: occupee ? null : () => onAction(x), child: Text(x.libelle))
                  else if (x == ActionActivite.annuler || x == ActionActivite.refuserCreneau)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: Teintes.urgence, minimumSize: const Size(0, 44), padding: EdgeInsets.only(left: x == a.actions.first ? 0 : 10, right: 10)),
                      onPressed: occupee ? null : () => onAction(x),
                      child: Text(a.genre == GenreActivite.alerte ? 'Arrêter l’alerte' : x.libelle),
                    )
                  else
                    OutlinedButton(onPressed: occupee ? null : () => onAction(x), child: Text(x.libelle)),
              ]),
            ),
        ]),
      ),
    );
  }
}
