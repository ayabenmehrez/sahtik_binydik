import 'package:material_ui/material_ui.dart';

import '../theme/theme_pharmacie.dart';

/// Messages et boîtes de dialogue de l'espace Pharmacie.
enum TypeMessage {
  succes('C’est fait', Icons.check_rounded, Color(0xFF0B8A63)),
  erreur('Action impossible', Icons.close_rounded, Color(0xFFD64545)),
  attention('À vérifier', Icons.priority_high_rounded, Color(0xFFC27803)),
  info('Information', Icons.info_outline_rounded, CouleursPharmacie.vert);

  const TypeMessage(this.titre, this.icone, this.couleur);
  final String titre;
  final IconData icone;
  final Color couleur;
}

final _erreurs = RegExp(
    r'^(erreur|échec|refusé|code refusé|vente refusée|lecture impossible)|'
    r'impossible|indisponible|introuvable|incorrect|invalide|refusée|'
    r'n’est pas déployée|n.est pas déployée|lecture impossible|trop longue',
    caseSensitive: false);
final _alertes = RegExp(
    r'déjà|activez|autorisez|indiquez|choisissez|saisissez|rapprochez|aucun|'
    r'trop|doit|n.est pas|pas un compte|pas encore|non confirmée|'
    r'n.exige pas|: disponible|n.est plus|concordent pas|ne correspond pas|'
    r'expiré|cochez|inconnu|obligatoire|en entier|sans ligne|: entre ',
    caseSensitive: false);
final _reussites = RegExp(
    r'enregistré|ajouté|modifié|mis à jour|envoyé|vérifié|copiée|copiés|'
    r'annulée|bloqué|supprimé|détecté|numéro lu|lu sur le diplôme|confirmé|'
    r'validé|réceptionné|retiré|préparé|acceptée|corrigée|lien copié',
    caseSensitive: false);

/// Devine le ton d'un message d'après son texte.
TypeMessage typeDuMessage(String texte) {
  if (_erreurs.hasMatch(texte)) return TypeMessage.erreur;
  if (_alertes.hasMatch(texte)) return TypeMessage.attention;
  if (_reussites.hasMatch(texte)) return TypeMessage.succes;
  return TypeMessage.info;
}

/// Les détails techniques vont dans la console, pas sous les yeux de l'utilisateur.
String _lisible(String texte) {
  final technique = RegExp(r'Exception|Error\b|Error:|Instance of').hasMatch(texte);
  if (!technique) return texte;
  debugPrint('Pharmacie : $texte');
  return texte.toLowerCase().contains('lecture impossible')
      ? 'Lecture des données impossible. Vérifiez votre connexion puis réessayez.'
      : 'L’action n’a pas abouti. Vérifiez votre connexion puis réessayez.';
}

/// Bandeau flottant : carte blanche, pastille colorée et bouton de fermeture.
SnackBar messagePharmacie(String texte, {TypeMessage? type}) {
  final t = type ?? typeDuMessage(texte);
  final duree = Duration(seconds: t == TypeMessage.erreur ? 6 : 4);
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: Colors.transparent,
    elevation: 0,
    padding: EdgeInsets.zero,
    margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
    duration: duree,
    content: _CarteMessage(type: t, texte: _lisible(texte), duree: duree),
  );
}

class _CarteMessage extends StatelessWidget {
  const _CarteMessage({required this.type, required this.texte, required this.duree});

  final TypeMessage type;
  final String texte;
  final Duration duree;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).width >= 700;
    final teinte = type.couleur;
    return Align(
      alignment: large ? Alignment.bottomRight : Alignment.bottomCenter,
      heightFactor: 1,
      // La carte monte doucement en apparaissant.
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, v, enfant) => Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - v)),
            child: Transform.scale(scale: .96 + .04 * v, child: enfant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                const BoxShadow(color: Color(0x1F0B2E33), blurRadius: 28, offset: Offset(0, 12)),
                BoxShadow(color: teinte.withValues(alpha: .10), blurRadius: 14, offset: const Offset(0, 3)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color.alphaBlend(teinte.withValues(alpha: .09), Colors.white), Colors.white],
                    stops: const [0, .55],
                  ),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 15, 8, 13),
                    child: Row(children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color.lerp(teinte, Colors.white, .22)!, teinte],
                          ),
                          boxShadow: [BoxShadow(color: teinte.withValues(alpha: .32), blurRadius: 12, offset: const Offset(0, 5))],
                        ),
                        child: Icon(type.icone, size: 22, color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(type.titre,
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    letterSpacing: -.2,
                                    fontWeight: FontWeight.w800,
                                    color: CouleursPharmacie.texte)),
                            const SizedBox(height: 3),
                            Text(texte,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.4,
                                    color: CouleursPharmacie.texteDoux)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fermer',
                        onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                        icon: const Icon(Icons.close_rounded, size: 17, color: CouleursPharmacie.texteDoux),
                      ),
                    ]),
                  ),
                  // Fil qui se vide : le temps restant avant la fermeture.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 1, end: 0),
                    duration: duree,
                    builder: (_, v, _) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: v,
                        child: Container(height: 3, color: teinte.withValues(alpha: .55)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Même usage qu'un AlertDialog, au style de l'espace Pharmacie.
class DialoguePharmacie extends StatelessWidget {
  const DialoguePharmacie({super.key, this.title, this.content, this.actions});

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final forme = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const taille = Size(112, 48);
    final titre = title;
    final sensible = titre is Text &&
        RegExp(r'annul|supprim|bloquer|déconnect|refus', caseSensitive: false)
            .hasMatch(titre.data ?? '');
    final teinte = sensible ? CouleursPharmacie.erreur : CouleursPharmacie.vert;
    return Theme(
      data: base.copyWith(
        colorScheme: themePharmacie().colorScheme,
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: teinte,
                foregroundColor: Colors.white,
                minimumSize: taille,
                shape: forme)),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
                foregroundColor: CouleursPharmacie.texteDoux,
                minimumSize: taille,
                shape: forme)),
      ),
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        iconPadding: const EdgeInsets.only(top: 28),
        actionsPadding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        icon: Center(
          child: Container(
            width: 72,
            height: 72,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                color: teinte.withValues(alpha: .08), shape: BoxShape.circle),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(teinte, Colors.white, .22)!, teinte],
                ),
              ),
              child: Icon(
                  sensible ? Icons.priority_high_rounded : Icons.local_pharmacy_rounded,
                  size: 27,
                  color: Colors.white),
            ),
          ),
        ),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: CouleursPharmacie.texte),
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
            height: 1.45, color: CouleursPharmacie.texteDoux),
        title: title == null ? null : Center(child: DefaultTextStyle.merge(textAlign: TextAlign.center, child: title!)),
        content: content,
        actions: actions,
      ),
    );
  }
}
