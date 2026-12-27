import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

class ChampPharmacie extends StatefulWidget {
  const ChampPharmacie({
    super.key,
    required this.hint,
    required this.icone,
    this.controller,
    this.motDePasse = false,
    this.type,
    this.validator,
    this.action = TextInputAction.next,
    this.onValider,
  });

  final String hint;
  final IconData icone;
  final TextEditingController? controller;
  final bool motDePasse;
  final TextInputType? type;
  final String? Function(String?)? validator;
  final TextInputAction action;

  /// Touche Entrée du clavier : envoie le formulaire.
  final VoidCallback? onValider;

  @override
  State<ChampPharmacie> createState() => _ChampPharmacieState();
}

class _ChampPharmacieState extends State<ChampPharmacie> {
  late bool _cache = widget.motDePasse;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _cache,
      keyboardType: widget.type,
      textInputAction: widget.action,
      validator: widget.validator,
      onFieldSubmitted:
          widget.onValider == null ? null : (_) => widget.onValider!(),
      autovalidateMode: AutovalidateMode.onUserInteraction, 
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: Icon(widget.icone, color: CouleursPharmacie.texteDoux),
        suffixIcon: widget.motDePasse
            ? IconButton(
                icon: Icon(
                  _cache
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: CouleursPharmacie.texteDoux,
                ),
                onPressed: () => setState(() => _cache = !_cache),
              )
            : null,
      ),
    );
  }
}

