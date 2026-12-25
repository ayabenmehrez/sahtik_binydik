import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../authentification/composants_auth.dart' show authBleu;
import 'explorer_modeles.dart';

export 'explorer_cartes.dart';

class Palette {
  static const bleu = authBleu;
  static const bleuFonce = Color(0xFF0B2A8A);
  static const vert = Color(0xFF1FB36A);
  static const medecin = Color(0xFF4F6DF5);
  static const infirmier = Color(0xFF17B3C8);
  static const texte = Color(0xFF14224D);
  static const doux = Color(0xFF6B7A99);
  static const fond = Color(0xFFE9EFFF);
  static const ambre = Color(0xFFFFB020);
}

Color couleurType(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => Palette.vert,
      TypeEtab.medecin => Palette.medecin,
      TypeEtab.infirmier => Palette.infirmier,
    };

/// Version soutenue de la couleur d'un métier, lisible en texte et sur les boutons.
Color teinteForte(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => const Color(0xFF0F7A4D),
      TypeEtab.medecin => const Color(0xFF2A46B8),
      TypeEtab.infirmier => const Color(0xFF0B7383),
    };

/// Dégradé des en-têtes de cartes.
LinearGradient degradeType(TypeEtab t) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: switch (t) {
        TypeEtab.pharmacie => const [Color(0xFF0A5C46), Color(0xFF1C9C69)],
        TypeEtab.medecin => const [Color(0xFF1B2A72), Color(0xFF4264E0)],
        TypeEtab.infirmier => const [Color(0xFF075465), Color(0xFF1297A8)],
      },
    );

/// Décor santé discret : deux halos et un tracé de pouls.
class TracePouls extends CustomPainter {
  const TracePouls({this.opacite = .2});
  final double opacite;

  @override
  void paint(Canvas canvas, Size s) {
    final halo = Paint()..color = Colors.white.withValues(alpha: opacite * .4);
    canvas.drawCircle(Offset(s.width * .93, s.height * .05), s.height * .7, halo);
    canvas.drawCircle(Offset(s.width * .72, s.height * 1.15), s.height * .45, halo);
    final x = s.width, y = s.height * .76;
    final trace = Path()
      ..moveTo(x * .46, y)
      ..lineTo(x * .64, y)
      ..lineTo(x * .68, y - s.height * .14)
      ..lineTo(x * .73, y + s.height * .16)
      ..lineTo(x * .78, y - s.height * .34)
      ..lineTo(x * .83, y + s.height * .08)
      ..lineTo(x * .86, y)
      ..lineTo(x, y);
    canvas.drawPath(
      trace,
      Paint()
        ..color = Colors.white.withValues(alpha: opacite)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant TracePouls old) => old.opacite != opacite;
}

IconData iconeType(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => Icons.local_pharmacy,
      TypeEtab.medecin => Icons.medical_services,
      TypeEtab.infirmier => Icons.vaccines,
    };

String libelleType(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => 'Pharmacie',
      TypeEtab.medecin => 'Médecin',
      TypeEtab.infirmier => 'Infirmier à domicile',
    };

List<BoxShadow> ombre([double o = 0.16, double flou = 20]) =>
    [BoxShadow(color: Palette.bleu.withOpacity(o), blurRadius: flou, offset: const Offset(0, 8))];

Future<void> lancer(BuildContext context, String url) async {
  try {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir ce lien.')));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir ce lien.')));
    }
  }
}

String chiffres(String? t) => (t ?? '').replaceAll(RegExp(r'[^0-9]'), '');

/// Photo d'un établissement : vitrine illustrée (pharmacie), portrait ou initiales (professionnels).
class PhotoEtab extends StatelessWidget {
  const PhotoEtab(this.e, {super.key, this.largeur = 64, this.hauteur = 64, this.rayon = 18});
  final Etablissement e;
  final double largeur, hauteur, rayon;

  Widget _initialesWidget() {
    final mots = e.nom.split(' ').where((m) => m.isNotEmpty && !m.toLowerCase().startsWith('dr')).toList();
    final initiales = mots.isEmpty ? '?' : (mots.first[0] + (mots.length > 1 ? mots.last[0] : '')).toUpperCase();
    return ColoredBox(
      color: couleurType(e.type),
      child: Center(child: Text(initiales, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: hauteur * .34))),
    );
  }

  Widget _facade() => Image.asset(
        'assets/images/pharmacie_facade.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => CustomPaint(painter: _VitrinePainter()),
      );

  Widget _portrait(String url) {
    if (url.startsWith('asset:')) {
      return Image.asset(url.substring(6), fit: BoxFit.cover, alignment: Alignment.topCenter, errorBuilder: (_, __, ___) => _initialesWidget());
    }
    return Image.network(url, fit: BoxFit.cover, alignment: Alignment.topCenter, errorBuilder: (_, __, ___) => _initialesWidget());
  }

  @override
  Widget build(BuildContext context) {
    final url = e.type == TypeEtab.pharmacie ? e.photoUrl : e.avatarUrl;
    Widget contenu;
    if (e.type == TypeEtab.pharmacie) {
      contenu = (url != null && url.isNotEmpty)
          ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _facade())
          : _facade();
    } else {
      contenu = (url != null && url.isNotEmpty) ? _portrait(url) : _initialesWidget();
    }
    return SizedBox(width: largeur, height: hauteur, child: ClipRRect(borderRadius: BorderRadius.circular(rayon), child: contenu));
  }
}

class _VitrinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFCFE0FF), Color(0xFFF4F8FF)]).createShader(Offset.zero & s));
    // trottoir
    canvas.drawRect(Rect.fromLTWH(0, h * 0.9, w, h * 0.1), Paint()..color = const Color(0xFFDDE6F7));
    // façade
    final facade = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.09, h * 0.22, w * 0.82, h * 0.7), Radius.circular(w * 0.04));
    canvas.drawShadow(Path()..addRRect(facade), const Color(0x552A4BA0), 8, false);
    canvas.drawRRect(facade, Paint()..color = Colors.white);
    // enseigne verte avec croix
    final ens = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.28, w * 0.68, h * 0.17), Radius.circular(w * 0.03));
    canvas.drawRRect(ens, Paint()..shader = const LinearGradient(colors: [Color(0xFF14A85F), Color(0xFF30D58A)]).createShader(ens.outerRect));
    final cx = w * 0.5, cy = h * 0.365, a = h * 0.055, t = h * 0.02;
    final blanc = Paint()..color = Colors.white;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: a * 2, height: t * 2), Radius.circular(t)), blanc);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: t * 2, height: a * 2), Radius.circular(t)), blanc);
    // auvent rayé
    final n = 8;
    final lw = (w * 0.82) / n;
    for (var i = 0; i < n; i++) {
      canvas.drawRect(Rect.fromLTWH(w * 0.09 + i * lw, h * 0.49, lw, h * 0.07), Paint()..color = i.isEven ? const Color(0xFF1FB36A) : const Color(0xFFEAF7F0));
    }
    // vitrine et porte
    final vit = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.15, h * 0.6, w * 0.45, h * 0.26), Radius.circular(w * 0.02));
    canvas.drawRRect(vit, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFBFE3FF), Color(0xFF7DB8F5)]).createShader(vit.outerRect));
    final porte = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.66, h * 0.6, w * 0.19, h * 0.32), Radius.circular(w * 0.02));
    canvas.drawRRect(porte, Paint()..color = const Color(0xFF2F5FD0));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// « Ouvert · ferme à 22:00 » / « Fermé ».
class ChipEtat extends StatelessWidget {
  const ChipEtat({super.key, required this.ouvert, this.jusqua, this.grand = false});
  final bool ouvert;
  final String? jusqua;
  final bool grand;

  @override
  Widget build(BuildContext context) {
    final c = ouvert ? Palette.vert : const Color(0xFFE5484D);
    final texte = ouvert ? (jusqua != null ? 'Ouvert · ferme à $jusqua' : 'Ouvert') : 'Fermé';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: grand ? 14 : 9, vertical: grand ? 8 : 4),
      decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ouvert ? Icons.check_circle : Icons.cancel, size: grand ? 18 : 13, color: c),
        SizedBox(width: grand ? 7 : 4),
        Flexible(child: Text(texte, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: grand ? 14 : 12))),
      ]),
    );
  }
}

/// Pastille de service (CNAM, TPE, PMR…), grisée si non proposée.
class BadgeService extends StatelessWidget {
  const BadgeService(this.label, this.icone, this.actif, {super.key});
  final String label;
  final IconData icone;
  final bool actif;

  @override
  Widget build(BuildContext context) {
    final c = actif ? Palette.bleu : const Color(0xFFB3BDD3);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 52, height: 52,
        decoration: BoxDecoration(color: actif ? const Color(0xFFE6EDFF) : const Color(0xFFF1F4FA), shape: BoxShape.circle),
        child: Icon(icone, color: c, size: 26),
      ),
      const SizedBox(height: 6),
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c)),
    ]);
  }
}

/// Tous les établissements affichés ont une identité contrôlée : la base ne renvoie pas les autres.
class BadgeVerifie extends StatelessWidget {
  const BadgeVerifie(this.type, {super.key, this.couleur = Palette.bleu});
  final TypeEtab type;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.verified, size: 18, color: couleur),
        const SizedBox(width: 6),
        Flexible(child: Text(type == TypeEtab.pharmacie ? 'Pharmacien vérifié' : 'Identité vérifiée', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleur))),
      ]);
}

/// Bouton d'action rond ou pilule du bas des fiches.
class BoutonAction extends StatelessWidget {
  const BoutonAction({super.key, required this.label, required this.icone, required this.onTap, this.plein = false, this.couleur});
  final String label;
  final IconData icone;
  final VoidCallback onTap;
  final bool plein;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final c = couleur ?? Palette.bleu;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: plein ? c : Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: ombre(plein ? 0.35 : 0.12, 14),
        ),
        alignment: Alignment.center,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, color: plein ? Colors.white : c, size: 22),
          const SizedBox(width: 8),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(color: plein ? Colors.white : Palette.texte, fontWeight: FontWeight.w800, fontSize: 14))),
        ]),
      ),
    );
  }
}

/// Bloc de section blanc arrondi.
class Section extends StatelessWidget {
  const Section({super.key, required this.titre, required this.child});
  final String titre;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFFF5F8FF), borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Palette.texte)),
          const SizedBox(height: 10),
          child,
        ]),
      );
}



/// Étapes numérotées, reliées par un fil.
class Etapes extends StatelessWidget {
  const Etapes(this.textes, {super.key});
  final List<String> textes;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (i, t) in textes.indexed)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const [Color(0xFF1548B8), Color(0xFFB26A00), Color(0xFF0E7C8C), Color(0xFF6B4FD8)][i % 4], shape: BoxShape.circle),
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                if (i < textes.length - 1) Expanded(child: Container(width: 2, color: const Color(0xFFD7E1F1))),
              ]),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 7, bottom: i < textes.length - 1 ? 20 : 0),
                  child: Text(t, style: const TextStyle(height: 1.45, fontWeight: FontWeight.w600, color: Palette.texte)),
                ),
              ),
            ]),
          ),
      ]);
}
