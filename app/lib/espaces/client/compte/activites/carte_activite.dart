import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_style.dart' show chiffres, lancer;
import 'activites_modeles.dart';

const _icones = {
  GenreActivite.rendezVous: Icons.calendar_month_outlined,
  GenreActivite.reservation: Icons.medication_outlined,
  GenreActivite.soin: Icons.medical_services_outlined,
  GenreActivite.alerte: Icons.notifications_active_outlined,
};

IconData iconeGenre(GenreActivite g) => _icones[g]!;

/// Appeler, WhatsApp et itinéraire : seulement si la base donne le numéro ou la position.
List<Widget> boutonsContact(BuildContext context, {String? telephone, String? whatsapp, (double, double)? position}) => [
      if (telephone != null)
        IconButton(
          tooltip: 'Appeler',
          onPressed: () => lancer(context, 'tel:${telephone.replaceAll(' ', '')}'),
          icon: const Icon(Icons.call_outlined, size: 21, color: Teintes.cobalt),
        ),
      if (chiffres(whatsapp) case final n when n.isNotEmpty)
        IconButton(
          tooltip: 'WhatsApp',
          onPressed: () => lancer(context, 'https://wa.me/${n.length == 8 ? '216$n' : n}'),
          icon: const Icon(Icons.chat_outlined, size: 21, color: Teintes.cobalt),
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
    final contact = boutonsContact(context, telephone: a.telephone, whatsapp: a.whatsapp, position: a.position);
    return Verre(
      rayon: 20,
      marge: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(iconeGenre(a.genre), size: 22, color: a.enCours ? Teintes.cobalt : Teintes.encreDouce)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.titre, style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Teintes.encre)),
              const SizedBox(height: 3),
              Text(a.statut, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: a.ton)),
              if (a.quand != null) ...[
                const SizedBox(height: 6),
                Text(a.quand!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Teintes.encre)),
              ],
              for (final l in a.lignes) Padding(padding: const EdgeInsets.only(top: 3), child: Text(l, style: const TextStyle(fontSize: 13.5, height: 1.35, color: Teintes.encreDouce))),
              if (a.note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(a.note!, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encre))),
            ]),
          ),
          if (contact.isNotEmpty) Column(children: contact),
        ]),
        if (a.actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 36, top: 12, right: 6),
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
    );
  }
}
