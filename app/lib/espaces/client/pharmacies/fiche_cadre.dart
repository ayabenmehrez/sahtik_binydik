import '../accueil/style_accueil.dart' show accentDe;
import 'package:material_ui/material_ui.dart';

import '../sante_rendez_vous/depot_sante.dart' show Position2, lirePosition;
import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'explorer_trajet.dart';

/// Une information clé affichée sous la bannière.
typedef Repere = ({IconData icone, String valeur, String libelle});

/// Bannière en haut, repères clés, puis deux colonnes sur PC (actions à gauche) ; sur téléphone les actions restent en bas.
class FicheCadre extends StatelessWidget {
  const FicheCadre({super.key, required this.etab, required this.couleur, required this.identite, required this.blocs, required this.action, required this.onAction, this.reperes = const []});
  final Etablissement etab;
  final Color couleur;
  final Widget identite;
  final List<Widget> blocs;
  final List<Repere> reperes;
  final String action;
  final VoidCallback onAction;

  Widget _principal() => FilledButton.icon(
        onPressed: onAction,
        icon: Icon(etab.type == TypeEtab.pharmacie ? Icons.medication_outlined : (etab.type == TypeEtab.medecin ? Icons.calendar_month_rounded : Icons.home_rounded), size: 20),
        label: Text(action, textAlign: TextAlign.center),
        style: FilledButton.styleFrom(
          backgroundColor: couleur,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      );

  List<(IconData, String, String)> get _contacts {
    final tel = etab.telephone?.replaceAll(' ', '') ?? '';
    var wa = chiffres(etab.whatsapp);
    if (wa.length == 8) wa = '216$wa';
    return [
      if (tel.isNotEmpty) (Icons.call_outlined, 'Appeler', 'tel:$tel'),
      if (wa.isNotEmpty) (Icons.chat_outlined, 'WhatsApp', 'https://wa.me/$wa'),
      if (etab.surCarte) (Icons.directions_outlined, 'Itinéraire', 'https://www.google.com/maps/dir/?api=1&destination=${etab.lat},${etab.lng}'),
    ];
  }

  Widget _barreBas(BuildContext context) => Row(children: [
        for (final (icone, aide, url) in _contacts)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: aide,
              onPressed: () => lancer(context, url),
              constraints: const BoxConstraints.tightFor(width: 50, height: 50),
              icon: Icon(icone, color: couleur),
              style: IconButton.styleFrom(backgroundColor: couleur.withValues(alpha: .09), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            ),
          ),
        Expanded(child: _principal()),
      ]);

  Widget _panneau(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: _carte(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _principal(),
          if (_contacts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              for (final (i, (icone, libelle, url)) in _contacts.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: Material(
                    color: couleur.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => lancer(context, url),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                        child: Column(children: [
                          Icon(icone, color: couleur, size: 22),
                          const SizedBox(height: 5),
                          Text(libelle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: couleur)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ],
          if (etab.surCarte) LigneTrajet(etab),
        ]),
      );

  Widget _reperes(double largeur) {
    final colonnes = largeur >= 640 ? reperes.length : 2;
    final l = (largeur - 12 * (colonnes - 1)) / colonnes;
    return Wrap(spacing: 12, runSpacing: 12, children: [
      for (final (i, r) in reperes.indexed)
        Container(
          width: l,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Color.alphaBlend(const [Color(0xFF1548B8), Color(0xFFB26A00), Color(0xFF0E7C8C), Color(0xFF6B4FD8)][i % 4].withValues(alpha: .06), Colors.white), borderRadius: BorderRadius.circular(18), border: Border.all(color: const [Color(0xFF1548B8), Color(0xFFB26A00), Color(0xFF0E7C8C), Color(0xFF6B4FD8)][i % 4].withValues(alpha: .22))),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: const [Color(0xFF1548B8), Color(0xFFB26A00), Color(0xFF0E7C8C), Color(0xFF6B4FD8)][i % 4], shape: BoxShape.circle),
              child: Icon(r.icone, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.valeur, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Palette.texte)),
                Text(r.libelle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Palette.doux)),
              ]),
            ),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 900;
        final marge = large ? 28.0 : 14.0;
        final utile = c.maxWidth - 2 * marge > 1100 ? 1100.0 : c.maxWidth - 2 * marge;
        final contenu = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocs);
        return Scaffold(
          backgroundColor: const Color(0xFFF1F4FB),
          appBar: AppBar(backgroundColor: const Color(0xFFF1F4FB), foregroundColor: Palette.texte, elevation: 0, title: Text(libelleType(etab.type))),
          bottomNavigationBar: large ? null : Material(color: Colors.white, elevation: 8, child: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: _barreBas(context)))),
          body: SingleChildScrollView(
            padding: EdgeInsets.all(marge),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  identite,
                  if (reperes.isNotEmpty) ...[const SizedBox(height: 14), _reperes(utile)],
                  const SizedBox(height: 14),
                  if (large)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: contenu),
                      const SizedBox(width: 18),
                      SizedBox(width: 340, child: _panneau(context)),
                    ])
                  else ...[
                    if (etab.surCarte) LigneTrajet(etab),
                    if (etab.surCarte) const SizedBox(height: 14),
                    contenu,
                  ],
                ]),
              ),
            ),
          ),
        );
      });
}

BoxDecoration _carte() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFE3E9F8)),
      boxShadow: const [BoxShadow(color: Color(0x120A2A66), blurRadius: 24, offset: Offset(0, 10))],
    );

/// Bannière d'identité : photo, nom, métier, vérification et état.
class BanniereFiche extends StatelessWidget {
  const BanniereFiche({super.key, required this.etab, required this.metier, required this.pastilles});
  final Etablissement etab;
  final String metier;
  final List<Widget> pastilles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 620;
        final pharmacie = etab.type == TypeEtab.pharmacie;
        final portrait = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(pharmacie ? 24 : 70)),
          child: PhotoEtab(etab, largeur: pharmacie && large ? 210 : 112, hauteur: pharmacie && large ? 140 : 112, rayon: pharmacie ? 20 : 56),
        );
        final textes = Column(crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          Text(etab.nom, textAlign: large ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: large ? 30 : 23, height: 1.2, fontWeight: FontWeight.w900, color: Colors.white)),
          const SizedBox(height: 4),
          Text(metier, textAlign: large ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: 14.5, color: Colors.white.withValues(alpha: .86))),
          const SizedBox(height: 8),
          BadgeVerifie(etab.type, couleur: Colors.white),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: large ? WrapAlignment.start : WrapAlignment.center, children: pastilles),
        ]);
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: degradeType(etab.type),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: teinteForte(etab.type).withValues(alpha: .28), blurRadius: 30, offset: const Offset(0, 14))],
          ),
          child: CustomPaint(
            painter: const TracePouls(),
            child: Padding(
              padding: EdgeInsets.all(large ? 26 : 20),
              child: large
                  ? Row(children: [portrait, const SizedBox(width: 24), Expanded(child: textes)])
                  : Column(children: [portrait, const SizedBox(height: 14), textes]),
            ),
          ),
        );
      });
}

/// Pastille blanche de la bannière.
class PastilleFiche extends StatelessWidget {
  const PastilleFiche(this.texte, this.icone, this.couleur, {super.key});
  final String texte;
  final IconData icone;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 15, color: couleur),
          const SizedBox(width: 6),
          Flexible(child: Text(texte, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: couleur))),
        ]),
      );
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
  const Bloc(this.titre, this.child, {super.key, this.icone});
  final String titre;
  final Widget child;
  final IconData? icone;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: _carte(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (icone != null) ...[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: accentDe(icone!), shape: BoxShape.circle),
                child: Icon(icone, size: 19, color: Colors.white),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(titre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Palette.texte))),
          ]),
          const Divider(height: 28, color: Color(0xFFE3E9F8)),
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
