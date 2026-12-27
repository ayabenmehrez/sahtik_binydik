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

const _joursLongs = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _moisCourts = ['JANV.', 'FÉVR.', 'MARS', 'AVR.', 'MAI', 'JUIN', 'JUIL.', 'AOÛT', 'SEPT.', 'OCT.', 'NOV.', 'DÉC.'];

/// Heure de Tunis, comme dans le reste de l'application.
DateTime _heureTunis(DateTime d) => d.toUtc().add(const Duration(hours: 1));

/// La vignette donne déjà le jour et le mois : la ligne ne répète que le jour
/// de la semaine et l'heure.
String _moment(Activite a) {
  final d = a.date;
  if (d == null) return a.quand!;
  final t = _heureTunis(d);
  String z(int n) => n.toString().padLeft(2, '0');
  final jour = _joursLongs[t.weekday - 1];
  final heure = '${z(t.hour)}:${z(t.minute)}';
  return switch (a.genre) {
    GenreActivite.reservation => 'Demandée ${jour.toLowerCase()} à $heure',
    GenreActivite.alerte => '${a.statut == 'Médicament revenu' ? 'Revenu' : 'Créée'} ${jour.toLowerCase()} à $heure',
    _ => '$jour à $heure',
  };
}

/// Feuille de calendrier : mois en bandeau, grand numéro du jour, année.
class _VignetteDate extends StatelessWidget {
  const _VignetteDate({required this.date, required this.enCours});

  final DateTime date;
  final bool enCours;

  @override
  Widget build(BuildContext context) {
    final t = _heureTunis(date);
    final teinte = enCours ? Teintes.cobalt : Teintes.encreDouce;
    return Semantics(
      label: '${t.day} ${_moisCourts[t.month - 1].toLowerCase()} ${t.year}',
      excludeSemantics: true,
      child: Container(
        width: 62,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Teintes.filet),
          boxShadow: [BoxShadow(color: teinte.withValues(alpha: .14), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: enCours ? const [Teintes.cobaltFonce, Teintes.cobalt] : [teinte, teinte]),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_moisCourts[t.month - 1], style: const TextStyle(fontSize: 11, height: 1.2, letterSpacing: .8, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Column(children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${t.day}', style: TextStyle(fontSize: 25, height: 1, fontWeight: FontWeight.w800, color: enCours ? Teintes.encre : Teintes.encreDouce)),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${t.year}', style: const TextStyle(fontSize: 10.5, height: 1.1, fontWeight: FontWeight.w600, color: Teintes.encreDouce)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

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
    // La couleur du statut habille la fiche ; les fiches passées restent sobres.
    final teinte = a.enCours ? Teintes.cobalt : Teintes.encreDouce;
    return Verre(
      rayon: 22,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: a.ton, width: 5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.date case final date?)
              _VignetteDate(date: date, enCours: a.enCours)
            else
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(color: teinte.withValues(alpha: .10), borderRadius: BorderRadius.circular(16)),
                child: Icon(iconeGenre(a.genre), size: 27, color: teinte),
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
                    Expanded(child: Text(_moment(a), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Teintes.encre))),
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
