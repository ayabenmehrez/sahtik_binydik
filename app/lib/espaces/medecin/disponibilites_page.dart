import 'package:material_ui/material_ui.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/palette.dart';
import 'absences_page.dart';
import 'horaires_page.dart';

/// Onglet « Disponibilités » : horaires de travail + absences (cahier §4.4).
class PageDisponibilites extends StatefulWidget {
  const PageDisponibilites({super.key});

  @override
  State<PageDisponibilites> createState() => _EtatDisponibilites();
}

class _EtatDisponibilites extends State<PageDisponibilites>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _pc = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _aller(int i) {
    setState(() => _i = i);
    _pc.animateToPage(i,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  Widget _segment(String titre, IconData icone, int index) {
    final actif = _i == index;
    return Expanded(
      child: Presse(
        onTap: () => _aller(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: actif ? Pal.b4 : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icone, size: 20, color: actif ? Colors.white : Pal.b5),
            const SizedBox(width: 8),
            Text(titre,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: actif ? Colors.white : Pal.b5)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: Pal.fond,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Pal.b0),
                ),
                child: Row(children: [
                  _segment('Horaires', Icons.schedule, 0),
                  _segment('Absences', Icons.beach_access_outlined, 1),
                ]),
              ),
            ),
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pc,
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              PageHoraires(),
              PageAbsences(),
            ],
          ),
        ),
      ]),
    );
  }
}