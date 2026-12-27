import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/nom_medicament.dart';
import '../../theme/theme_pharmacie.dart';

/// Statistiques du tableau de bord : « IA niveau 1 » (cahier §4.7).
class SectionStatistiques extends StatefulWidget {
  const SectionStatistiques({super.key, required this.alertes});
  final Widget alertes; // carte « Alertes » du tableau de bord
  @override
  State<SectionStatistiques> createState() => _SectionStatistiquesState();
}

class _SectionStatistiquesState extends State<SectionStatistiques> {
  int _jours = 30;
  late Future<_Stats> _futur = _calculer();

  Future<_Stats> _calculer() async {
    final db = Supabase.instance.client;
    final param = await db
        .from('parametre_pharmacie')
        .select('jours_couverture_souhaites, seuil_dormant_j')
        .single();
    final souhaites = param['jours_couverture_souhaites'] as int;
    final dormantJ = param['seuil_dormant_j'] as int;

    final stocks = await db.from('stock_pharmacie').select(
        'id, medicament(nom_commercial, dosage, classe_therapeutique(nom))');
    final vue =
        await db.from('v_stock_pharmacie').select('stock_id, disponible, physique');
    final lots = await db
        .from('lot')
        .select('stock_id, numero_lot, date_expiration, quantite')
        .gt('quantite', 0);
    final maintenant = DateTime.now();
    final depuis = maintenant
        .subtract(Duration(days: math.max(2 * _jours, dormantJ)));
    final mouvements = await db
        .from('mouvement_stock')
        .select('stock_id, type, quantite, cree_le')
        .gte('cree_le', depuis.toUtc().toIso8601String())
        .order('cree_le', ascending: false)
        .limit(1000);
    final demandes = await db.rpc('demandes_non_satisfaites') as List;

    final vendus = <String, int>{};
    final actifs = <String>{}; // vendus pendant le seuil « dormant »
    final serie = List<double>.filled(_jours, 0);
    final variation = List<int>.filled(7, 0);
    var avant = 0; // boîtes vendues pendant la période précédente
    DateTime jour(DateTime d) => DateTime(d.year, d.month, d.day);
    for (final m in mouvements) {
      final id = m['stock_id'] as String;
      final brut = (m['quantite'] as num).toInt();
      final age = jour(maintenant)
          .difference(jour(DateTime.parse(m['cree_le'] as String).toLocal()))
          .inDays;
      if (age >= 0 && age < 7) variation[age] += brut;
      if (!const ['vente', 'annulation_vente', 'reservation_retiree']
          .contains(m['type'])) {
        continue;
      }
      final q = -brut;
      if (age >= 0 && age < _jours) {
        vendus[id] = (vendus[id] ?? 0) + q;
        serie[_jours - 1 - age] += q;
      } else if (age < 2 * _jours) {
        avant += q;
      }
      if (age < dormantJ && q > 0) actifs.add(id);
    }
    var niveau = vue.fold<int>(0, (a, v) => a + (v['physique'] as num).toInt());
    final stock7 = <double>[];
    for (var i = 0; i < 7; i++) {
      stock7.insert(0, niveau.toDouble());
      niveau -= variation[i];
    }
    final dispo = {
      for (final v in vue) v['stock_id'] as String: (v['disponible'] as num)
    };
    final noms = <String, String>{};
    final classes = <String, int>{};
    for (final s in stocks) {
      final id = s['id'] as String;
      final m = s['medicament'] as Map;
      noms[id] = nomMedicament(m['nom_commercial'], m['dosage']);
      final c = m['classe_therapeutique']?['nom'] ?? 'Sans classe';
      if ((vendus[id] ?? 0) > 0) {
        classes['$c'] = (classes['$c'] ?? 0) + vendus[id]!;
      }
    }
    List<_Val> top(Map<String, int> m, String Function(String) nom) {
      final l = m.entries.where((e) => e.value > 0).toList()
        ..sort((a, b) => b.value - a.value);
      return [for (final e in l.take(5)) _Val(nom(e.key), e.value)];
    }

    final couverture = <_Val>[];
    final commander = <_Val>[];
    for (final id in noms.keys) {
      final parJour = (vendus[id] ?? 0) / _jours;
      if (parJour <= 0) continue;
      final stock = dispo[id] ?? 0;
      couverture.add(_Val(noms[id]!, (stock / parJour).floor()));
      final q = (parJour * souhaites - stock).ceil();
      if (q > 0) commander.add(_Val(noms[id]!, q));
    }
    couverture.sort((a, b) => a.n - b.n);
    final risque = <_Val>[];
    for (final l in lots) {
      final id = l['stock_id'] as String;
      final reste = DateTime.parse(l['date_expiration'] as String)
          .difference(maintenant)
          .inDays;
      final prevu = (vendus[id] ?? 0) / _jours * (reste < 0 ? 0 : reste);
      if (reste <= 90 && (l['quantite'] as num) > prevu) {
        risque.add(_Val('${noms[id]}, lot ${l['numero_lot']}', reste));
      }
    }
    risque.sort((a, b) => a.n - b.n);
    return _Stats(
      total: vendus.values.fold(0, (a, b) => a + b),
      ventes: top(vendus, (id) => noms[id] ?? 'Produit'),
      classes: top(classes, (c) => c),
      couverture: couverture.take(6).toList(),
      commander: commander,
      risque: risque,
      dormants: [
        for (final id in noms.keys)
          if ((dispo[id] ?? 0) > 0 && !actifs.contains(id)) noms[id]!
      ],
      demandes: [
        for (final d in demandes)
          _Val('${d['nom_commercial']}', (d['nb_recherches'] as num).toInt())
      ],
      souhaites: souhaites,
      avant: avant,
      serie: serie,
      stock7: stock7,
      stockDormant: [
        for (final id in noms.keys)
          if ((dispo[id] ?? 0) > 0 && !actifs.contains(id))
            _Val(noms[id]!, dispo[id]!.toInt())
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerRight, child: _selecteur()),
      const SizedBox(height: 10),
      FutureBuilder(
        future: _futur,
        builder: (context, s) {
          if (s.hasError) return Text('Lecture impossible : ${s.error}');
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(minHeight: 2);
          }
          return _tableau(s.data!);
        },
      ),
    ]);
  }

  /// Petit sélecteur de période : 7, 30 ou 90 jours.
  Widget _selecteur() => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: CouleursPharmacie.bordure)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final j in const [7, 30, 90])
            InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: () {
                if (j == _jours) return;
                setState(() {
                  _jours = j;
                  _futur = _calculer();
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                    color:
                        j == _jours ? Colors.teal.shade50 : Colors.transparent,
                    borderRadius: BorderRadius.circular(30)),
                child: Text('$j j',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            j == _jours ? FontWeight.w700 : FontWeight.w500,
                        color: j == _jours
                            ? Colors.teal.shade900
                            : CouleursPharmacie.texteDoux)),
              ),
            ),
        ]),
      );

  Widget _carte(String titre, IconData i, Color c, Widget enfant) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CouleursPharmacie.bordure)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    color: c.withAlpha(25),
                    borderRadius: BorderRadius.circular(9)),
                child: Icon(i, color: c, size: 17)),
            const SizedBox(width: 10),
            Expanded(
                child: Text(titre,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 12),
          enfant,
        ]),
      );

  Widget _tableau(_Stats d) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 900;
        // Place les cartes côte à côte sur grand écran, sinon l'une sous l'autre.
        Widget rangee(List<Widget> w, [List<int>? parts]) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: large
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          for (var i = 0; i < w.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(flex: parts?[i] ?? 1, child: w[i]),
                          ]
                        ])
                  : Column(children: [
                      for (var i = 0; i < w.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        w[i],
                      ]
                    ]),
            );
        final tendance = d.avant <= 0
            ? 'pas de comparaison'
            : '${d.total >= d.avant ? '▲' : '▼'} '
                '${((d.total - d.avant).abs() * 100 / d.avant).round()} %';

        final colonnes = large ? 4 : 2;
        final largeurKpi = (c.maxWidth - 10 * (colonnes - 1)) / colonnes;

        return Column(children: [
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final k in [
            _kpi('Boîtes vendues', '${d.total}', tendance,
                Icons.shopping_cart_rounded, Colors.teal, d.serie),
            _kpi(
                'À commander',
                '${d.commander.length}',
                'produits',
                Icons.inventory_2_rounded,
                Colors.blue,
                [for (final e in d.commander) e.n.toDouble()]),
            _kpi('Stock en boîtes', '${d.stock7.last.round()}', 'sur 7 jours',
                Icons.warehouse_rounded, Colors.deepPurple, d.stock7),
            _kpi(
                'Lots à risque',
                '${d.risque.length}',
                'sous 90 jours',
                Icons.warning_rounded,
                Colors.deepOrange,
                [for (final e in d.risque) e.n.toDouble()]),
            ])
              SizedBox(width: largeurKpi, child: k),
          ]),
          const SizedBox(height: 10),
          rangee([
            _carte(
                'Ventes par jour',
                Icons.show_chart_rounded,
                Colors.teal,
                SizedBox(
                    height: 140,
                    width: double.infinity,
                    child: CustomPaint(
                        painter: _Courbe(d.serie, Colors.teal, true)))),
            _carte('Ventes par classe', Icons.donut_large_rounded,
                Colors.indigo, _anneau(d.classes)),
          ], [3, 2]),
          rangee([
            widget.alertes,
            _carte('Produits dormants', Icons.bedtime_rounded, Colors.pink,
                _colonnes(d.stockDormant.take(5).toList())),
            _carte(
                'Évolution du stock',
                Icons.trending_up_rounded,
                Colors.deepPurple,
                _colonnes([
                  for (var i = 0; i < 7; i++)
                    _Val(
                        const ['L', 'M', 'M', 'J', 'V', 'S', 'D'][DateTime.now()
                                .subtract(Duration(days: 6 - i))
                                .weekday -
                            1],
                        d.stock7[i].round())
                ])),
          ]),
          rangee([
            _carte('Autonomie du stock', Icons.speed_rounded, Colors.green,
                _jauges(d)),
            _carte('À commander', Icons.add_shopping_cart_rounded, Colors.blue,
                _barres(d.commander, ' boîtes', [Colors.blue, Colors.cyan])),
          ]),
          rangee([
            _carte('Podium des ventes', Icons.emoji_events_rounded,
                Colors.amber, _barres(d.ventes, ' vendus', _palette)),
            _carte(
                'Lots à risque',
                Icons.hourglass_bottom_rounded,
                Colors.deepOrange,
                _barres(d.risque, ' jours', [Colors.deepOrange])),
            _carte('Recherches sans réponse', Icons.person_search_rounded,
                Colors.pink, _barres(d.demandes, ' fois', [Colors.pink])),
          ]),
        ]);
      });

  Widget _kpi(String titre, String valeur, String note, IconData i,
          MaterialColor c, List<double> serie) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: c.shade50, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(i, color: c.shade700, size: 16),
            const SizedBox(width: 6),
            Expanded(
                child: Text(titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: c.shade900))),
          ]),
          const SizedBox(height: 6),
          Text(valeur,
              style: TextStyle(
                  color: c.shade900,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
          Text(note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: c.shade700)),
          const SizedBox(height: 4),
          SizedBox(
              height: 22,
              width: double.infinity,
              child: CustomPaint(painter: _Courbe(serie, c.shade400, false))),
        ]),
      );

  Widget _colonnes(List<_Val> v) {
    if (v.isEmpty) return const Text('Rien à signaler.');
    final max = v.fold(1, (m, e) => math.max(m, e.n));
    return SizedBox(
      height: 140,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < v.length; i++)
          Expanded(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text('${v[i].n}', style: const TextStyle(fontSize: 11)),
              Container(
                width: 18,
                height: 90 * math.max(0, v[i].n) / max,
                margin: const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                    color: _palette[i % _palette.length],
                    borderRadius: BorderRadius.circular(6)),
              ),
              Text(v[i].nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ]),
          ),
      ]),
    );
  }

  Widget _barres(List<_Val> v, String unite, List<Color> couleurs) {
    if (v.isEmpty) return const Text('Rien à signaler.');
    final max = v.fold(1, (m, e) => math.max(m, e.n));
    return Column(children: [
      for (var i = 0; i < math.min(v.length, 6); i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(v[i].nom, style: const TextStyle(fontSize: 13))),
              Text('${v[i].n}$unite',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 5),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: math.max(0, v[i].n) / max),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, x, __) => LinearProgressIndicator(
                  value: x,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                  backgroundColor: const Color(0xFFF0F3F2),
                  color: couleurs[i % couleurs.length]),
            ),
          ]),
        ),
    ]);
  }

  Widget _anneau(List<_Val> v) {
    if (v.isEmpty) return const Text('Pas encore de ventes.');
    final total = v.fold(0, (a, e) => a + e.n);
    return Wrap(
        spacing: 24,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 116,
            height: 116,
            child: CustomPaint(
              painter: _Anneau(v),
              child: Center(
                  child: Text('$total',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700))),
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < v.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle,
                    size: 12, color: _palette[i % _palette.length]),
                const SizedBox(width: 6),
                Text('${v[i].nom} : ${(v[i].n * 100 / total).round()} %',
                    style: const TextStyle(fontSize: 12)),
              ]),
          ]),
        ]);
  }

  Widget _jauges(_Stats d) {
    if (d.couverture.isEmpty) return const Text('Pas encore de ventes.');
    return Wrap(spacing: 10, runSpacing: 12, children: [
      for (final e in d.couverture)
        SizedBox(
          width: 86,
          child: Column(children: [
            Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(
                    value: (e.n / d.souhaites).clamp(0.0, 1.0).toDouble(),
                    strokeWidth: 5,
                    backgroundColor: const Color(0xFFF0F3F2),
                    color: e.n < d.souhaites / 3
                        ? Colors.red
                        : (e.n < d.souhaites ? Colors.orange : Colors.teal)),
              ),
              Text('${e.n} j',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            Text(e.nom,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12)),
          ]),
        ),
    ]);
  }
}

const _palette = [
  Color(0xFF4DB6AC), Color(0xFFFFCA6A), Color(0xFF7986CB),
  Color(0xFFF48FB1), Color(0xFFAED581)
];

class _Val {
  const _Val(this.nom, this.n);
  final String nom;
  final int n;
}

class _Stats {
  const _Stats(
      {required this.total,
      required this.ventes,
      required this.classes,
      required this.couverture,
      required this.commander,
      required this.risque,
      required this.dormants,
      required this.demandes,
      required this.souhaites,
      required this.avant,
      required this.serie,
      required this.stock7,
      required this.stockDormant});
  final int total, souhaites, avant;
  final List<double> serie, stock7;
  final List<_Val> stockDormant;
  final List<_Val> ventes, classes, couverture, commander, risque, demandes;
  final List<String> dormants;
}

class _Anneau extends CustomPainter {
  _Anneau(this.v);
  final List<_Val> v;

  @override
  void paint(Canvas canvas, Size size) {
    final total = v.fold(0, (a, e) => a + e.n);
    final zone = (Offset.zero & size).deflate(7);
    var debut = -math.pi / 2;
    for (var i = 0; i < v.length; i++) {
      final angle = v[i].n / total * 2 * math.pi;
      canvas.drawArc(
          zone,
          debut,
          angle,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = _palette[i % _palette.length]);
      debut += angle;
    }
  }

  @override
  bool shouldRepaint(_Anneau old) => old.v != v;
}

class _Courbe extends CustomPainter {
  _Courbe(this.v, this.couleur, this.grille);
  final List<double> v;
  final Color couleur;
  final bool grille;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final max = v.fold<double>(1, math.max);
    Offset point(int i) => Offset(i * size.width / (v.length - 1),
        size.height - 4 - math.max(0, v[i]) / max * (size.height - 16));
    if (grille) {
      final trait = Paint()..color = Colors.black.withAlpha(12);
      for (var k = 0; k < 4; k++) {
        final y = 12 + k * (size.height - 16) / 3;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), trait);
      }
      final texte = TextPainter(
          text: TextSpan(
              text: 'max ${max.round()}',
              style: const TextStyle(fontSize: 11, color: Colors.black54)),
          textDirection: TextDirection.ltr)
        ..layout();
      texte.paint(canvas, Offset.zero);
    }
    final ligne = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < v.length; i++) {
      final a = point(i - 1), b = point(i), m = (a.dx + b.dx) / 2;
      ligne.cubicTo(m, a.dy, m, b.dy, b.dx, b.dy);
    }
    final aire = Path.from(ligne)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(aire, Paint()..color = couleur.withAlpha(30));
    canvas.drawPath(
        ligne,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = couleur);
  }

  @override
  bool shouldRepaint(_Courbe old) => old.v != v;
}