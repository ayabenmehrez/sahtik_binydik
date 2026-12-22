import 'package:material_ui/material_ui.dart';

enum Scene { medecin, coeur }

/// Photos réelles, gratuites (licence Unsplash), chargées depuis Internet.
String _url(String id, int largeur) => 'https://images.unsplash.com/photo-$id?fm=jpg&q=80&w=$largeur&auto=format&fit=crop';

const _photos = {
  'calendar': '1777805865927-a6ee4c4eacb1', // bloc-notes et stéthoscope
  'bell': '1676364424409-e87919caffe1', // stéthoscope et masque
  'hospital': '1700832082200-af7deeb63d9b', // stéthoscope et tensiomètre
  'stethoscope': '1584982751601-97dcc096659c',
};

/// Vignette photo. Le nom historique « image3d » évite de modifier les pages.
Widget image3d(String nom, double taille) {
  final id = _photos[nom];
  final secours = Container(
    width: taille,
    height: taille,
    color: nom == 'ambulance' ? const Color(0xFFFDE8EA) : const Color(0xFFE6EDFF),
    child: Icon(nom == 'ambulance' ? Icons.emergency : Icons.medical_services, size: taille * .55, color: nom == 'ambulance' ? const Color(0xFFD92D3A) : const Color(0xFF0B5CF0)),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(taille * .28),
    child: id == null ? secours : Image.network(_url(id, 240), width: taille, height: taille, fit: BoxFit.cover, errorBuilder: (_, __, ___) => secours),
  );
}

/// Bannière : photo pleine largeur, assombrie à gauche pour le texte.
class VisuelSante extends StatelessWidget {
  const VisuelSante({super.key, required this.scene, required this.child});
  final Scene scene;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final id = scene == Scene.medecin ? '1706799191377-96a80beaee24' : '1505751172876-fa1923c5c528';
    return Stack(children: [
      Positioned.fill(
        child: ColoredBox(
          color: const Color(0xFF0B3A75),
          child: Image.network(_url(id, 1600), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        ),
      ),
      const Positioned.fill(
        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xF0052457), Color(0xB3073B73), Color(0x1A0B5C8C)]))),
      ),
      child,
    ]);
  }
}

/// Tracé cardiaque, dessiné de 0 à [part].
class Pouls extends CustomPainter {
  const Pouls(this.part);
  final double part;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2;
    final chemin = Path()..moveTo(0, y);
    for (var x = 0.0; x < s.width; x += 180) {
      chemin
        ..lineTo(x + 60, y)
        ..lineTo(x + 72, y - 8)
        ..lineTo(x + 86, y + 12)
        ..lineTo(x + 100, y - 18)
        ..lineTo(x + 114, y + 8)
        ..lineTo(x + 126, y)
        ..lineTo(x + 180, y);
    }
    canvas.clipRect(Rect.fromLTWH(0, 0, s.width * part, s.height));
    canvas.drawPath(chemin, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..color = const Color(0xFF6FF5D9));
  }

  @override
  bool shouldRepaint(covariant Pouls old) => old.part != part;
}