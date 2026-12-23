import 'package:material_ui/material_ui.dart';

import 'donnees_accueil.dart';
import 'style_accueil.dart';

/// Trois bulles reliées sous la carte : rendez-vous, alertes de stock, visites. Chiffres réels du compte.
class CartesInfos extends StatelessWidget {
  const CartesInfos({
    super.key,
    required this.donnees,
    required this.chargement,
    required this.onRendezVous,
    required this.onAlertes,
    required this.onVisites,
    this.onPrendreRdv,
  });

  final DonneesAccueil donnees;
  final bool chargement;
  final VoidCallback onRendezVous, onAlertes, onVisites;
  final VoidCallback? onPrendreRdv;

  String _detail(List<dynamic>? l, String Function(List<dynamic>) texte) =>
      l == null ? (chargement ? 'Chargement…' : 'Lecture impossible') : texte(l);

  static const _lien = 18.0;

  @override
  Widget build(BuildContext context) {
    final rdv = donnees.rendezVous, alertes = donnees.alertes, visites = donnees.visites;
    final sansRdv = rdv != null && rdv.isEmpty;
    final bulles = [
      _Bulle(
        icone: Icons.schedule_rounded,
        couleur: Teintes.sarcelle,
        titre: 'Rendez-vous',
        nombre: rdv?.length,
        detail: _detail(rdv, (l) {
          if (l.isEmpty) return 'Aucun rdv prévu';
          final m = l.first['medecin'];
          final nom = m is Map ? '${m['nom'] ?? ''}'.trim() : '';
          return '${nom.isEmpty ? 'Prochain' : 'Dr $nom'}, ${dateCourte(DateTime.parse('${l.first['debut']}'))}';
        }),
        lien: sansRdv && onPrendreRdv != null ? 'Prendre RDV →' : null,
        onLien: onPrendreRdv,
        onTap: onRendezVous,
      ),
      _Bulle(
        icone: Icons.notifications_rounded,
        couleur: Teintes.ambre,
        titre: 'Alertes',
        nombre: alertes?.length,
        detail: _detail(alertes, (l) {
          if (l.isEmpty) return 'Aucune alerte active';
          final m = l.first is Map ? (l.first as Map)['medicament'] : null;
          final nom = m is Map ? '${m['nom'] ?? ''}'.trim() : '';
          return nom.isEmpty ? 'Retour en stock suivi' : 'Retour en stock : $nom';
        }),
        onTap: onAlertes,
      ),
      _Bulle(
        icone: Icons.medical_services_outlined,
        couleur: Teintes.cobalt,
        titre: 'Consultations',
        nombre: visites?.length,
        detail: _detail(visites, (l) => l.isEmpty ? 'Historique de soins à jour' : 'Consultations et soins terminés'),
        onTap: onVisites,
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 112),
        child: CustomPaint(
          painter: const _Chaine(_lien),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: bulles[0]),
            const SizedBox(width: _lien),
            Expanded(child: bulles[1]),
            const SizedBox(width: _lien),
            Expanded(child: bulles[2]),
          ]),
        ),
      ),
    );
  }
}

/// Fond d'un seul tenant : trois capsules jointes par des ponts incurvés.
class _Chaine extends CustomPainter {
  const _Chaine(this.lien);
  final double lien;

  @override
  void paint(Canvas canvas, Size s) {
    final w = (s.width - 2 * lien) / 3, h = s.height, cy = h / 2;
    final rayon = Radius.circular(h < w ? h * .42 : w * .3);
    var forme = Path();
    for (var i = 0; i < 3; i++) {
      final capsule = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * (w + lien), 0, w, h), rayon));
      forme = Path.combine(PathOperation.union, forme, capsule);
    }
    for (var i = 1; i < 3; i++) {
      final g = i * w + (i - 1) * lien, d = g + lien, m = (g + d) / 2;
      final pont = Path()
        ..moveTo(g - 14, cy - h * .24)
        ..quadraticBezierTo(m, cy - h * .04, d + 14, cy - h * .24)
        ..lineTo(d + 14, cy + h * .24)
        ..quadraticBezierTo(m, cy + h * .04, g - 14, cy + h * .24)
        ..close();
      forme = Path.combine(PathOperation.union, forme, pont);
    }
    canvas.drawShadow(forme, const Color(0x550A2A66), 5, true);
    canvas.drawPath(
      forme,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFEDF3FD)]).createShader(Offset.zero & s),
    );
    canvas.drawPath(
      forme,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Teintes.filet,
    );
  }

  @override
  bool shouldRepaint(_Chaine ancien) => ancien.lien != lien;
}

class _Bulle extends StatelessWidget {
  const _Bulle({required this.icone, required this.couleur, required this.titre, required this.nombre, required this.detail, required this.onTap, this.lien, this.onLien});

  final IconData icone;
  final Color couleur;
  final String titre, detail;
  final int? nombre;
  final String? lien;
  final VoidCallback onTap;
  final VoidCallback? onLien;

  Widget _pastille(double d) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.alphaBlend(couleur.withValues(alpha: .12), Colors.white),
          border: Border.all(color: couleur.withValues(alpha: .55), width: 1.5),
          boxShadow: [BoxShadow(color: couleur.withValues(alpha: .3), blurRadius: 14)],
        ),
        child: Icon(icone, color: couleur, size: d * .52),
      );

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(40),
          child: LayoutBuilder(builder: (context, c) {
            final petit = c.maxWidth < 170;
            final chiffre = Text(nombre?.toString() ?? '–', style: TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, color: couleur));
            final nom = Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: petit ? 12 : 13.5, fontWeight: FontWeight.w700, color: Teintes.encre));
            if (petit) {
              return Tooltip(
                message: detail,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [_pastille(32), const SizedBox(width: 8), chiffre]),
                      const SizedBox(height: 4),
                      nom,
                    ]),
                  ),
                ),
              );
            }
            const doux = TextStyle(fontSize: 11.5, height: 1.25, color: Teintes.encreDouce);
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
              child: Row(children: [
                _pastille(46),
                const SizedBox(width: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, t) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: t.maxWidth,
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          nom,
                          chiffre,
                          Text(detail, maxLines: lien == null ? 2 : 1, overflow: TextOverflow.ellipsis, style: doux),
                          if (lien != null) InkWell(onTap: onLien, child: Text(lien!, style: doux.copyWith(color: Teintes.cobalt, fontWeight: FontWeight.w700))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
            );
          }),
        ),
      );
}
