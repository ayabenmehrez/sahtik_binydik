import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'palette.dart';
import 'ui_auth.dart';

/// Page « Vérifiez votre e-mail » : code à 6 chiffres, une case par chiffre,
/// compte à rebours avant renvoi, fond avec vagues (thème bleu).
class PageCodeEmail extends StatefulWidget {
  const PageCodeEmail({
    super.key,
    required this.email,
    required this.attente,
    required this.chargement,
    required this.onVerifier,
    required this.onRenvoyer,
    required this.onRetour,
    this.erreur,
  });

  final String email;
  final int attente; // secondes restantes avant de pouvoir renvoyer le code
  final bool chargement;
  final String? erreur;
  final ValueChanged<String> onVerifier;
  final VoidCallback onRenvoyer;
  final VoidCallback onRetour;

  @override
  State<PageCodeEmail> createState() => _EtatPageCode();
}

class _EtatPageCode extends State<PageCodeEmail> {
  static const _longueur = 6;
  final _c = TextEditingController();
  final _f = FocusNode();

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  String get _temps {
    final m = (widget.attente ~/ 60).toString().padLeft(2, '0');
    final s = (widget.attente % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final code = _c.text;
    final complet = code.length == _longueur;
    return Scaffold(
      backgroundColor: Pal.fond,
      body: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: _Vagues())),
        SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Pal.b6),
                onPressed: widget.onRetour,
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Vérifiez votre e-mail',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              color: Pal.b8)),
                      const SizedBox(height: 28),
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.8),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Pal.b4.withValues(alpha: 0.12),
                                blurRadius: 24,
                                offset: const Offset(0, 8)),
                          ],
                        ),
                        child: const Icon(Icons.mark_email_read_rounded,
                            size: 54, color: Pal.b5),
                      ),
                      const SizedBox(height: 26),
                      const Text('Entrez le code à 6 chiffres envoyé à',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Pal.gris, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(widget.email,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Pal.b6,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 26),
                      if (widget.erreur != null)
                        Bandeau(widget.erreur!, erreur: true),
                      _cases(code),
                      const SizedBox(height: 20),
                      widget.attente > 0
                          ? Text('Renvoyer le code dans $_temps',
                              style: const TextStyle(color: Pal.gris))
                          : TextButton(
                              onPressed: widget.onRenvoyer,
                              child: const Text('Renvoyer le code',
                                  style: TextStyle(
                                      color: Pal.b4,
                                      fontWeight: FontWeight.w700)),
                            ),
                      const SizedBox(height: 14),
                      Opacity(
                        opacity: complet ? 1 : 0.45,
                        child: BoutonPlein(
                          texte: 'Vérifier',
                          chargement: widget.chargement,
                          onTap: () {
                            if (complet) widget.onVerifier(code);
                          },
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  /// Six cases visibles + un champ invisible qui reçoit la saisie et le collage.
  Widget _cases(String code) {
    final actif = code.length < _longueur ? code.length : _longueur - 1;
    return GestureDetector(
      onTap: () => _f.requestFocus(),
      child: Stack(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < _longueur; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 48,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: i == actif ? Pal.b6 : Pal.b1,
                    width: i == actif ? 2 : 1,
                  ),
                ),
                child: Text(i < code.length ? code[i] : '',
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: Pal.b8)),
              ),
            ),
        ]),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: _c,
              focusNode: _f,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(_longueur),
              ],
              showCursor: false,
              enableInteractiveSelection: false,
              decoration: const InputDecoration(
                  border: InputBorder.none, counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Vagues bleues décoratives (haut à droite et bas de page).
class _Vagues extends CustomPainter {
  const _Vagues();

  @override
  void paint(Canvas canvas, Size s) {
    final haut = Path()
      ..moveTo(s.width * 0.45, 0)
      ..quadraticBezierTo(s.width * 0.75, s.height * 0.10, s.width, s.height * 0.05)
      ..lineTo(s.width, 0)
      ..close();
    canvas.drawPath(haut, Paint()..color = Pal.b0.withValues(alpha: 0.55));

    final v1 = Path()
      ..moveTo(0, s.height * 0.84)
      ..quadraticBezierTo(s.width * 0.30, s.height * 0.78, s.width * 0.60, s.height * 0.86)
      ..quadraticBezierTo(s.width * 0.85, s.height * 0.92, s.width, s.height * 0.86)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(v1, Paint()..color = Pal.b0.withValues(alpha: 0.7));

    final v2 = Path()
      ..moveTo(0, s.height * 0.92)
      ..quadraticBezierTo(s.width * 0.35, s.height * 0.86, s.width * 0.65, s.height * 0.94)
      ..quadraticBezierTo(s.width * 0.88, s.height * 0.99, s.width, s.height * 0.93)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(v2, Paint()..color = Pal.b1.withValues(alpha: 0.75));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}