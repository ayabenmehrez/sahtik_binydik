import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'style_accueil.dart';

/// Poignée entre deux colonnes : glisser (souris, stylet ou doigt), flèches du clavier,
/// double-clic pour revenir à la largeur d'origine.
class Poignee extends StatefulWidget {
  const Poignee({
    super.key,
    required this.libelle,
    required this.largeur,
    required this.sens,
    required this.onDebut,
    required this.onLargeur,
    required this.onFin,
    required this.onReinitialiser,
  });

  final String libelle;

  /// Largeur affichée de la colonne commandée.
  final double largeur;

  /// 1 si la colonne est à gauche de la poignée, -1 si elle est à droite.
  final int sens;
  final VoidCallback onDebut, onFin, onReinitialiser;
  final ValueChanged<double> onLargeur;

  @override
  State<Poignee> createState() => _PoigneeState();
}

class _PoigneeState extends State<Poignee> {
  bool _survol = false, _focus = false, _glisse = false;
  double _departX = 0, _departLargeur = 0;
  DateTime? _dernierClic;

  /// Double-clic maison : celui de Flutter ignore deux clics espacés de moins de 40 ms.
  void _clic() {
    final maintenant = DateTime.now(), avant = _dernierClic;
    final deuxieme = avant != null && maintenant.difference(avant).inMilliseconds < 400;
    _dernierClic = deuxieme ? null : maintenant;
    if (deuxieme) widget.onReinitialiser();
  }

  void _finir() {
    if (!_glisse) return;
    setState(() => _glisse = false);
    widget.onFin();
  }

  KeyEventResult _touche(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final pas = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -24.0,
      LogicalKeyboardKey.arrowRight => 24.0,
      _ => null,
    };
    if (pas != null) {
      widget.onDebut();
      widget.onLargeur(widget.largeur + pas * widget.sens);
      widget.onFin();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      widget.onReinitialiser();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final actif = _survol || _focus || _glisse;
    return Semantics(
      slider: true,
      label: widget.libelle,
      value: '${widget.largeur.round()} pixels',
      child: Focus(
        onFocusChange: (f) => setState(() => _focus = f),
        onKeyEvent: _touche,
        child: Tooltip(
          message: '${widget.libelle}\nDouble-clic : largeur d’origine',
          waitDuration: const Duration(milliseconds: 500),
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            onEnter: (_) => setState(() => _survol = true),
            onExit: (_) => setState(() => _survol = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTap: _clic,
              onHorizontalDragStart: (d) {
                _departX = d.globalPosition.dx;
                _departLargeur = widget.largeur;
                setState(() => _glisse = true);
                widget.onDebut();
              },
              onHorizontalDragUpdate: (d) => widget.onLargeur(_departLargeur + (d.globalPosition.dx - _departX) * widget.sens),
              onHorizontalDragEnd: (_) => _finir(),
              onHorizontalDragCancel: _finir,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: actif ? 6 : 4,
                  height: actif ? 84 : 48,
                  decoration: BoxDecoration(
                    color: actif ? Teintes.cobalt : const Color(0xFFB4C5E2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
