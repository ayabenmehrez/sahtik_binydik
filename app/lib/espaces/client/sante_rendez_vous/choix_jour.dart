import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../pharmacies/explorer_modeles.dart' show joursLibelles, maintenantTunis;
import 'depot_sante.dart' show jourLong, moisLibelles;

/// Aujourd'hui à Tunis, sans heure.
DateTime aujourdhuiTunis() {
  final t = maintenantTunis();
  return DateTime.utc(t.year, t.month, t.day);
}

/// Sept jours côte à côte, avec semaine précédente et suivante. Tient sur un téléphone de 320 px.
class ChoixJour extends StatelessWidget {
  const ChoixJour({super.key, required this.semaine, required this.semaines, required this.jour, required this.onSemaine, required this.onJour, required this.libre});

  final int semaine, semaines;
  final DateTime? jour;
  final ValueChanged<int> onSemaine;
  final ValueChanged<DateTime> onJour;

  /// false : jour affiché mais non sélectionnable.
  final bool Function(DateTime) libre;

  static DateTime premier(int semaine) => aujourdhuiTunis().add(Duration(days: 7 * semaine));

  @override
  Widget build(BuildContext context) {
    final debut = premier(semaine), fin = debut.add(const Duration(days: 6));
    final titre = 'Du ${debut.day}${debut.month == fin.month ? '' : ' ${moisLibelles[debut.month - 1]}'} au ${fin.day} ${moisLibelles[fin.month - 1]}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(titre, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Teintes.encre))),
        IconButton(tooltip: 'Semaine précédente', onPressed: semaine == 0 ? null : () => onSemaine(semaine - 1), icon: const Icon(Icons.chevron_left)),
        IconButton(tooltip: 'Semaine suivante', onPressed: semaine >= semaines - 1 ? null : () => onSemaine(semaine + 1), icon: const Icon(Icons.chevron_right)),
      ]),
      const SizedBox(height: 6),
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: _case(debut.add(Duration(days: i)))),
          ],
        ]),
      ),
    ]);
  }

  Widget _case(DateTime j) {
    final on = j == jour, ok = libre(j);
    final c = on ? Colors.white : (ok ? Teintes.encre : const Color(0xFF9AA8C0));
    return Semantics(
      button: true,
      enabled: ok,
      selected: on,
      label: jourLong(j),
      excludeSemantics: true,
      child: Material(
        color: on ? Teintes.cobalt : (ok ? Colors.white : Colors.transparent),
        elevation: on ? 5 : 0,
        shadowColor: const Color(0x661548B8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: on ? Teintes.cobalt : (ok ? Teintes.filet : Colors.transparent))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('jour-${j.month}-${j.day}'),
          onTap: ok ? () => onJour(j) : null,
          child: SizedBox(
            height: 66,
            child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(joursLibelles[j.weekday - 1].substring(0, 3), maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c)),
              Text('${j.day}', style: TextStyle(fontSize: 17, height: 1.25, fontWeight: FontWeight.w800, color: c)),
            ])),
          ),
        ),
      ),
    );
  }
}
