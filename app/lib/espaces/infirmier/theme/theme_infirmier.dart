import 'package:material_ui/material_ui.dart';
import '../../../core/theme.dart';

const rouge = Color(0xFFC20E3A), rougeFonce = Color(0xFF7A0C25), rose = Color(0xFFFDECEF);

ThemeData themeInfirmier() {
  final b = construireTheme();
  final forme = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  const taille = Size(64, 48);
  OutlineInputBorder bord(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c));
  return b.copyWith(
    textTheme: b.textTheme.apply(bodyColor: const Color(0xFF1B1035), displayColor: const Color(0xFF1B1035)),
    colorScheme: ColorScheme.fromSeed(seedColor: rouge, primary: rouge, surface: Colors.white),
    scaffoldBackgroundColor: const Color(0xFFFBF6F7),
    appBarTheme: b.appBarTheme.copyWith(backgroundColor: const Color(0xFFFBF6F7), foregroundColor: rougeFonce, elevation: 0, scrolledUnderElevation: 0),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: rouge)),
    dialogTheme: DialogThemeData(backgroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: rouge, foregroundColor: Colors.white, minimumSize: taille, shape: forme)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: rougeFonce, minimumSize: taille, shape: forme, side: const BorderSide(color: Color(0xFFF2C4CC)))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFFFFFAFB), enabledBorder: bord(const Color(0xFFF3D5DA)), focusedBorder: bord(rouge)),
    chipTheme: b.chipTheme.copyWith(backgroundColor: Colors.white, selectedColor: rose, shape: const StadiumBorder(), side: const BorderSide(color: Color(0xFFF2C4CC))),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: rose, height: 72),
  );
}

Widget carte(Widget child) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x128E1F33), blurRadius: 24, offset: Offset(0, 10))]),
    child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Color(0xFFF8E3E7))),
        child: Padding(padding: const EdgeInsets.all(18), child: child)));

Widget page(List<Widget> enfants) => Center(
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1040), child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: enfants)));

Widget titre(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(children: [
      Container(width: 4, height: 20, decoration: BoxDecoration(color: rouge, borderRadius: BorderRadius.circular(4))),
      const SizedBox(width: 10),
      Expanded(child: Text(t, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF1B1035)))),
    ]));

Widget pastille(String texte, IconData icone, [Color c = rougeFonce]) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: c.withValues(alpha: .08), borderRadius: BorderRadius.circular(30)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icone, size: 15, color: c),
      const SizedBox(width: 6),
      Text(texte, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
    ]));

IconData iconeSoin(String s) => switch (s) {
      'Injection' => Icons.vaccines_outlined,
      'Prise de sang' || 'Perfusion' => Icons.bloodtype_outlined,
      'Glycémie et insuline' => Icons.water_drop_outlined,
      'Surveillance des constantes' => Icons.monitor_heart_outlined,
      'Aide à la toilette' => Icons.bathtub_outlined,
      'Nébulisation' => Icons.air,
      _ => Icons.healing_outlined,
    };

/// Tracé d’électrocardiogramme décoratif.
class TraceCoeur extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()..moveTo(0, s.height * .6);
    for (final (x, y) in [(.3, .6), (.37, .45), (.43, .6), (.5, .6), (.55, .1), (.61, .95), (.67, .6), (.77, .42), (.85, .6), (1.0, .6)]) {
      p.lineTo(s.width * x, s.height * y);
    }
    canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..color = Colors.white38);
  }

  @override
  bool shouldRepaint(TraceCoeur old) => false;
}

String dateHeure(DateTime d) {
  String z(int n) => '$n'.padLeft(2, '0');
  return '${z(d.day)}/${z(d.month)} à ${z(d.hour)}:${z(d.minute)}';
}
