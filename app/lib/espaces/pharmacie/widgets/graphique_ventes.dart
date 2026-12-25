import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

/// Histogramme simple des ventes des 7 derniers jours (sans package).
class GraphiqueVentes extends StatelessWidget {
  const GraphiqueVentes({super.key, required this.valeurs});

  final List<double> valeurs;

  static const _jours = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];

  @override
  Widget build(BuildContext context) {
    final max = valeurs.isEmpty
        ? 1.0
        : valeurs.reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < valeurs.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FractionallySizedBox(
                        heightFactor: (valeurs[i] / max).clamp(0.05, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: CouleursPharmacie.vert,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(_jours[i % 7],
                        style: const TextStyle(
                            fontSize: 11, color: CouleursPharmacie.texteDoux)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}