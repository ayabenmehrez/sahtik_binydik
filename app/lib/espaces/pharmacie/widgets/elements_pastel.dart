import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Une couleur pastel : fond clair, texte foncé de la même famille, accent vif.
class Pastel {
  const Pastel(this.fond, this.texte, this.accent);
  final Color fond;
  final Color texte;
  final Color accent;

  static const menthe = Pastel(Color(0xFFC9EEDD), Color(0xFF145A41), Color(0xFF2FA87C));
  static const bleu = Pastel(Color(0xFFCFE4F9), Color(0xFF184A7C), Color(0xFF4C8FD6));
  static const jaune = Pastel(Color(0xFFFFF1BF), Color(0xFF5F4600), Color(0xFFE0B020));
  static const rose = Pastel(Color(0xFFFFD9DF), Color(0xFF7E2336), Color(0xFFE0607A));
  static const violet = Pastel(Color(0xFFE3DAF8), Color(0xFF43337A), Color(0xFF8A70D6));
  static const orange = Pastel(Color(0xFFFFE6D0), Color(0xFF8A4510), Color(0xFFF28B3C));
  static const turquoise = Pastel(Color(0xFFD6F1F4), Color(0xFF17717D), Color(0xFF3DB5C4));
}

/// Petite étiquette arrondie.
class Pastille extends StatelessWidget {
  const Pastille(this.texte, this.couleur, {super.key});

  final String texte;
  final Pastel couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: couleur.fond,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texte,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: couleur.texte)),
    );
  }
}

/// Temps restant avant [limite], mis à jour chaque seconde.
/// Affiche mm:ss, ou h:mm:ss au-delà d'une heure (une réservation faite
/// pendant la fermeture peut avoir une échéance à plusieurs heures).
class CompteARebours extends StatefulWidget {
  const CompteARebours({super.key, required this.limite, this.style});

  final DateTime limite;
  final TextStyle? style;

  @override
  State<CompteARebours> createState() => _CompteAReboursState();
}

class _CompteAReboursState extends State<CompteARebours> {
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _minuteur = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reste = widget.limite.difference(DateTime.now());
    if (reste.isNegative) return Text('expirée', style: widget.style);
    final h = reste.inHours;
    final mm = (reste.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (reste.inSeconds % 60).toString().padLeft(2, '0');
    return Text(h > 0 ? '$h:$mm:$ss' : '$mm:$ss', style: widget.style);
  }
}

/// Carte d'indicateur colorée (icône, grand chiffre, libellé).
class CarteKpi extends StatelessWidget {
  const CarteKpi({
    super.key,
    required this.libelle,
    required this.valeur,
    required this.icone,
    required this.couleur,
  });

  final String libelle;
  final String valeur;
  final IconData icone;
  final Pastel couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: couleur.fond,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icone, color: couleur.accent, size: 21),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valeur,
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: couleur.texte)),
          ),
          const SizedBox(height: 2),
          Text(libelle, style: TextStyle(fontSize: 12.5, color: couleur.texte)),
        ],
      ),
    );
  }
}