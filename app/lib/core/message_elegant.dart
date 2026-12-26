import 'package:material_ui/material_ui.dart';

/// Message flottant commun à tous les espaces : carte blanche, icône teintée selon le ton.
SnackBar messageElegant(String texte) {
  final t = texte.toLowerCase();
  final (couleur, icone, titre) =
      RegExp('incorrect|impossible|erreur|échec|invalide|refusé :|action refusée|modification refusée|mot de passe refusé|introuvable|échoué|trop tard|trop de |plus valable|vient d’être pris|déjà passé|n’a pas fonctionné').hasMatch(t)
          ? (const Color(0xFFC62828), Icons.error_outline_rounded, 'Un problème est survenu')
          : RegExp('confirmé|modifié|refusé|mise à jour|enregistré|envoyé|copié|créé|ajouté|partagé|annulé|arrêtée|mis à jour').hasMatch(t) && !t.contains('ne peut')
              ? (const Color(0xFF12734B), Icons.check_circle_outline_rounded, 'C’est fait')
              : (const Color(0xFF1548B8), Icons.info_outline_rounded, 'À savoir');
  const duree = Duration(seconds: 4);
  return SnackBar(
    duration: duree,
    behavior: SnackBarBehavior.floating,
    backgroundColor: Colors.transparent,
    elevation: 0,
    padding: EdgeInsets.zero,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
    content: Center(
      heightFactor: 1,
      // Entrée en douceur : la carte grandit légèrement en apparaissant.
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: .92, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        builder: (_, v, carte) => Transform.scale(scale: v, child: carte),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Color.lerp(Colors.white, couleur, .10)!, Colors.white], stops: const [0, .65]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: [
              BoxShadow(color: couleur.withValues(alpha: .20), blurRadius: 28, offset: const Offset(0, 12)),
              const BoxShadow(color: Color(0x140A2A66), blurRadius: 6, offset: Offset(0, 2)),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 6, 12),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(couleur, Colors.white, .28)!, couleur]),
                    boxShadow: [BoxShadow(color: couleur.withValues(alpha: .35), blurRadius: 12, offset: const Offset(0, 5))],
                  ),
                  child: Icon(icone, color: Colors.white, size: 23),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titre, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF14213D))),
                    const SizedBox(height: 2),
                    Text(texte, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF51607D))),
                  ]),
                ),
                Builder(
                  builder: (context) => IconButton(
                    tooltip: 'Fermer',
                    icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF8A96AE)),
                    onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                  ),
                ),
              ]),
            ),
            // Temps restant avant la fermeture.
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: duree,
              builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 3, color: couleur.withValues(alpha: .55), backgroundColor: Colors.transparent),
            ),
          ]),
        ),
      ),
    ),
  );
}
