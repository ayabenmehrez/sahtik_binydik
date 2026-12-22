import 'package:material_ui/material_ui.dart';

import '../sante_rendez_vous/depot_sante.dart' show Position2, lirePosition;
import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'explorer_trajet.dart';

/// Deux colonnes sur PC, une seule sur téléphone avec les actions en bas.
class FicheCadre extends StatelessWidget {
  const FicheCadre({super.key, required this.etab, required this.couleur, required this.identite, required this.blocs, required this.action, required this.onAction});
  final Etablissement etab;
  final Color couleur;
  final Widget identite;
  final List<Widget> blocs;
  final String action;
  final VoidCallback onAction;

  Widget _actions(BuildContext context) {
    final tel = etab.telephone?.replaceAll(' ', '');
    var wa = chiffres(etab.whatsapp);
    if (wa.length == 8) wa = '216$wa';
    Widget rond(IconData i, String aide, String url) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton.outlined(tooltip: aide, onPressed: () => lancer(context, url), icon: Icon(i, color: couleur)),
        );
    return Row(children: [
      if (tel != null && tel.isNotEmpty) rond(Icons.call_outlined, 'Appeler', 'tel:$tel'),
      if (wa.isNotEmpty) rond(Icons.chat_outlined, 'WhatsApp', 'https://wa.me/$wa'),
      if (etab.surCarte) rond(Icons.directions_outlined, 'Itinéraire', 'https://www.google.com/maps/dir/?api=1&destination=${etab.lat},${etab.lng}'),
      Expanded(
        child: FilledButton(
          onPressed: onAction,
          style: FilledButton.styleFrom(backgroundColor: couleur, foregroundColor: Colors.white, minimumSize: const Size(0, 52)),
          child: Text(action, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 900;
        final contenu = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocs);
        return Scaffold(
          backgroundColor: const Color(0xFFF1F4FB),
          appBar: AppBar(backgroundColor: const Color(0xFFF1F4FB), foregroundColor: Palette.texte, elevation: 0, title: Text(libelleType(etab.type))),
          bottomNavigationBar: large ? null : Material(color: Colors.white, child: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: _actions(context)))),
          body: SingleChildScrollView(
            padding: EdgeInsets.all(large ? 28 : 14),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: large
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 400, child: Column(children: [identite, if (etab.surCarte) LigneTrajet(etab), const SizedBox(height: 16), _actions(context)])),
                        const SizedBox(width: 24),
                        Expanded(child: contenu),
                      ])
                    : Column(children: [identite, if (etab.surCarte) LigneTrajet(etab), const SizedBox(height: 14), contenu]),
              ),
            ),
          ),
        );
      });
}

/// Distance et temps en voiture depuis la position de l'appareil (cahier §4.3).
/// Si le trajet n'est pas calculable : distance à vol d'oiseau, sans temps. N'ouvre jamais la demande d'autorisation.
class LigneTrajet extends StatefulWidget {
  const LigneTrajet(this.etab, {super.key, this.position = _positionConnue, this.calcul = calculerTrajet});
  final Etablissement etab;
  final Future<Position2?> Function() position;
  final Future<Trajet?> Function((double, double) depart, (double, double) arrivee) calcul;

  static Future<Position2?> _positionConnue() => lirePosition(demander: false);

  @override
  State<LigneTrajet> createState() => _LigneTrajetState();
}

class _LigneTrajetState extends State<LigneTrajet> {
  String? _texte;

  @override
  void initState() {
    super.initState();
    _calculer();
  }

  Future<void> _calculer() async {
    final e = widget.etab;
    final moi = await widget.position();
    if (moi == null || !mounted) return;
    setState(() => _texte = 'À ${formatDistance(distanceEntre(moi.lat, moi.lng, e.lat, e.lng))} de vous à vol d’oiseau');
    final t = await widget.calcul((moi.lat, moi.lng), (e.lat, e.lng));
    if (t != null && mounted) setState(() => _texte = '${formatDistance(t.km)} de route, environ ${t.minutes} min en voiture');
  }

  @override
  Widget build(BuildContext context) => _texte == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.directions_car_outlined, size: 18, color: Palette.doux),
            const SizedBox(width: 8),
            Flexible(child: Text(_texte!, style: const TextStyle(fontWeight: FontWeight.w600, color: Palette.texte))),
          ]),
        );
}

class Bloc extends StatelessWidget {
  const Bloc(this.titre, this.child, {super.key});
  final String titre;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFE3E9F8))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.texte)),
          const SizedBox(height: 14),
          child,
        ]),
      );
}

/// La semaine en un coup d'œil : une barre de 24 h par jour, avec l'heure actuelle.
class SemaineRythme extends StatelessWidget {
  const SemaineRythme(this.horaires, this.couleur, {super.key});
  final List<HoraireJour> horaires;
  final Color couleur;

  double _part(String t) {
    final p = hhmm(t).split(':');
    return (int.parse(p[0]) * 60 + int.parse(p[1])) / 1440;
  }

  @override
  Widget build(BuildContext context) {
    if (horaires.isEmpty) return const Text('Horaires non renseignés.', style: TextStyle(color: Palette.doux));
    final now = maintenantTunis();
    return Column(children: [
      for (var j = 1; j <= 7; j++) _jour(j, horaires.where((h) => h.jour == j && !h.ferme && h.debut != null && h.fin != null).toList(), now),
    ]);
  }

  Widget _jour(int j, List<HoraireJour> l, DateTime now) {
    final auj = j == now.weekday;
    final style = TextStyle(color: Palette.texte, fontSize: 13, fontWeight: auj ? FontWeight.w900 : FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(width: 76, child: Text(joursLibelles[j - 1], style: style)),
        Expanded(
          child: SizedBox(
            height: 14,
            child: LayoutBuilder(builder: (_, c) {
              return Stack(children: [
                Container(decoration: BoxDecoration(color: const Color(0xFFEDF1FA), borderRadius: BorderRadius.circular(7))),
                for (final h in l)
                  Positioned(
                    left: c.maxWidth * _part(h.debut!),
                    width: c.maxWidth * ((_part(h.fin!) > _part(h.debut!) ? _part(h.fin!) : 1.0) - _part(h.debut!)),
                    top: 0, bottom: 0,
                    child: DecoratedBox(decoration: BoxDecoration(color: couleur.withOpacity(auj ? 1 : 0.45), borderRadius: BorderRadius.circular(7))),
                  ),
                if (auj) Positioned(left: c.maxWidth * (now.hour * 60 + now.minute) / 1440, width: 3, top: 0, bottom: 0, child: const ColoredBox(color: Palette.ambre)),
              ]);
            }),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          child: Text(l.isEmpty ? 'Fermé' : l.map((h) => '${hhmm(h.debut)}–${hhmm(h.fin)}${h.mode == 'sans_rendez_vous' ? ' sans RDV' : ''}').join('\n'), textAlign: TextAlign.right, style: style),
        ),
      ]),
    );
  }
}
