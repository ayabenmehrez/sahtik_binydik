import 'package:material_ui/material_ui.dart';
import '../donnees/depot_infirmier.dart';
import '../theme/theme_infirmier.dart';

/// Logo seul, sans cadre : blanc sur fond rouge.
class LogoSa7tik extends StatelessWidget {
  const LogoSa7tik({super.key, this.taille = 52, this.clair = true});
  final double taille;
  final bool clair;
  @override
  Widget build(BuildContext context) => Image.asset('assets/infirmier/logo_${clair ? 'blanc' : 'rouge'}.png', width: taille, height: taille, filterQuality: FilterQuality.high, errorBuilder: (_, _, _) => Icon(Icons.favorite, color: clair ? Colors.white : rouge, size: taille));
}

String quand(DateTime d) {
  final n = DateUtils.dateOnly(d).difference(DateUtils.dateOnly(DateTime.now())).inDays;
  final s = dateHeure(d).split(' à ');
  return '${n == 0 ? 'Aujourd’hui' : n == 1 ? 'Demain' : s.first} • ${s.last}';
}

class Ecg extends CustomPainter {
  const Ecg(this.couleur);
  final Color couleur;
  @override
  void paint(Canvas c, Size s) {
    final p = Path()..moveTo(0, s.height * .65);
    for (final (x, y) in [(.42, .65), (.46, .5), (.49, .65), (.53, .15), (.57, .9), (.61, .65), (.66, .48), (.71, .65), (1.0, .65)]) {
      p.lineTo(s.width * x, s.height * y);
    }
    c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = couleur);
  }

  @override
  bool shouldRepaint(Ecg old) => false;
}

/// Illustration vectorielle : nette à toutes les tailles.
Widget illustration(IconData icone) {
  Widget bulle(IconData i, double d, Color fond, Color c) => Container(width: d, height: d, decoration: BoxDecoration(color: fond, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x337A0C25), blurRadius: 12, offset: Offset(0, 6))]), child: Icon(i, color: c, size: d * .55));
  return SizedBox(width: 170, height: 130, child: Stack(alignment: Alignment.center, children: [
    for (final (d, a) in [(128.0, .07), (100.0, .10)]) Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: rouge.withValues(alpha: a))),
    Transform.rotate(angle: -.1, child: Container(width: 76, height: 76, decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF0506E), rougeFonce]), boxShadow: const [BoxShadow(color: Color(0x667A0C25), blurRadius: 18, offset: Offset(0, 10))]), child: Icon(icone, color: Colors.white, size: 40))),
    Positioned(left: 12, top: 14, child: bulle(Icons.favorite, 36, Colors.white, rouge)),
    Positioned(right: 10, top: 6, child: bulle(Icons.add, 30, rouge, Colors.white)),
    Positioned(right: 16, bottom: 8, child: bulle(Icons.medication_outlined, 40, Colors.white, rougeFonce)),
  ]));
}

/// Photo de assets/infirmier, fondue dans le fond. [repli] s’affiche si elle manque.
Widget photo(String nom, {Widget repli = const SizedBox(), BoxFit cadrage = BoxFit.cover, bool fondu = true}) {
  final image = Image.asset('assets/infirmier/$nom.png', fit: cadrage, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.high, errorBuilder: (_, _, _) => Center(child: repli));
  return !fondu
      ? image
      : ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent], stops: [0, .3, .8, 1]).createShader(r),
          child: image);
}

Widget bandeau(String titre, String sousTitre, IconData icone, [List<(String, String)> chiffres = const []]) => Container(
    margin: const EdgeInsets.only(bottom: 18),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), border: Border.all(color: const Color(0xFFF8DCE2)), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, Color(0xFFFCE3E8)])),
    child: LayoutBuilder(builder: (_, t) => Padding(
        padding: const EdgeInsets.all(22),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: rougeFonce)),
            Text(sousTitre),
            if (chiffres.isNotEmpty) const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (n, nom) in chiffres)
                Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x147A0C25), blurRadius: 10, offset: Offset(0, 4))]),
                    child: Text.rich(TextSpan(children: [TextSpan(text: '$n  ', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: rouge)), TextSpan(text: nom, style: const TextStyle(fontSize: 12.5))]))),
            ]),
          ])),
          if (t.maxWidth > 520) illustration(icone),
        ]))));

/// Tracé cardiaque animé.
class Moniteur extends StatefulWidget {
  const Moniteur({super.key});
  @override
  State<Moniteur> createState() => _EtatMoniteur();
}

class _EtatMoniteur extends State<Moniteur> with SingleTickerProviderStateMixin {
  late final anim = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: anim,
      builder: (_, child) => ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(colors: const [Color(0x22000000), Colors.black, Color(0x22000000)], stops: [(anim.value - .3).clamp(0.0, 1.0), anim.value, (anim.value + .05).clamp(0.0, 1.0)]).createShader(r),
          child: child),
      child: const CustomPaint(size: Size.infinite, painter: Ecg(rouge)));
}

/// Calendrier mensuel en français, avec un point sur les jours d’intervention.
class CalendrierFr extends StatefulWidget {
  const CalendrierFr(this.depot, this.choisi, this.onChoix, {super.key});
  final DepotInfirmier depot;
  final DateTime choisi;
  final ValueChanged<DateTime> onChoix;
  @override
  State<CalendrierFr> createState() => _EtatCalendrier();
}

class _EtatCalendrier extends State<CalendrierFr> {
  late DateTime mois = DateTime(widget.choisi.year, widget.choisi.month);
  static const noms = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];

  Widget _fleche(IconData i, int pas) => IconButton(icon: Icon(i), onPressed: () => setState(() => mois = DateTime(mois.year, mois.month + pas)));

  Widget _jour(int n) {
    final d = DateTime(mois.year, mois.month, n);
    final choisi = DateUtils.isSameDay(d, widget.choisi);
    final occupe = widget.depot.acceptees.any((x) => DateUtils.isSameDay(x.debut, d));
    return InkWell(
        customBorder: const CircleBorder(),
        onTap: () => widget.onChoix(d),
        child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle, color: choisi ? rouge : null),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('$n', style: TextStyle(fontSize: 13, color: choisi ? Colors.white : null, fontWeight: FontWeight.w600)),
              if (occupe) Icon(Icons.circle, size: 5, color: choisi ? Colors.white : rouge),
            ])));
  }

  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: Column(children: [
        Row(children: [
          _fleche(Icons.chevron_left, -1),
          Expanded(child: Text('${noms[mois.month - 1]} ${mois.year}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          _fleche(Icons.chevron_right, 1),
        ]),
        GridView.count(crossAxisCount: 7, childAspectRatio: 1.1, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), children: [
          for (final j in ['Lu', 'Ma', 'Me', 'Je', 'Ve', 'Sa', 'Di']) Center(child: Text(j, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
          for (var i = 1; i < mois.weekday; i++) const SizedBox(),
          for (var n = 1; n <= DateUtils.getDaysInMonth(mois.year, mois.month); n++) _jour(n),
        ]),
      ])));
}
