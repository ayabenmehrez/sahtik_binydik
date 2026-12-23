import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';

import 'explorer_style.dart';

/// Roue des villes posée sur la carte : faire défiler déplace la carte en direct.
class RoueVilles extends StatefulWidget {
  const RoueVilles({super.key, required this.villes, required this.initiale, required this.onApercu, required this.onValider, required this.onAnnuler});

  final List<String> villes;
  final String? initiale;
  final ValueChanged<String> onApercu, onValider;
  final VoidCallback onAnnuler;

  @override
  State<RoueVilles> createState() => _RoueVillesState();
}

class _RoueVillesState extends State<RoueVilles> {
  late int _index = widget.villes.indexOf(widget.initiale ?? 'Tunis').clamp(0, widget.villes.length - 1);
  late final _roue = FixedExtentScrollController(initialItem: _index);
  Timer? _attente;

  void _surVille(int i) {
    setState(() => _index = i);
    // La carte suit dès que le doigt ralentit, sans saccade à chaque ville traversée
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 160), () => widget.onApercu(widget.villes[i]));
  }

  @override
  void dispose() {
    _attente?.cancel();
    _roue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        elevation: 8,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const SizedBox(width: 6),
              const Expanded(child: Text('Choisir une ville', style: TextStyle(fontWeight: FontWeight.w800, color: Palette.texte))),
              IconButton(tooltip: 'Annuler', onPressed: widget.onAnnuler, icon: const Icon(Icons.close)),
            ]),
            SizedBox(
              height: 120,
              // Autorise aussi le glissement à la souris sur le web
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                child: ListWheelScrollView.useDelegate(
                  controller: _roue,
                  itemExtent: 40,
                  diameterRatio: 1.8,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: _surVille,
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: widget.villes.length,
                    builder: (_, i) => InkWell(
                      onTap: () => _roue.animateToItem(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                      child: Center(
                        child: Text(
                          widget.villes[i],
                          style: TextStyle(fontSize: i == _index ? 20 : 15, fontWeight: i == _index ? FontWeight.w800 : FontWeight.w500, color: i == _index ? Palette.bleu : Palette.doux),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => widget.onValider(widget.villes[_index]), child: Text('Voir ${widget.villes[_index]}')),
            ),
          ]),
        ),
      );
}