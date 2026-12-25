import 'package:material_ui/material_ui.dart';

import '../authentification/composants_auth.dart' show authAssetLogo;
import '../compte/pages_profil.dart' show PageParametres;
import 'donnees_accueil.dart';
import 'etat_accueil.dart';
import 'style_accueil.dart';

const _options = <(VueClient?, IconData, IconData, String)>[
  (VueClient.accueil, Icons.home_outlined, Icons.home_rounded, 'Accueil'),
  (VueClient.carte, Icons.map_outlined, Icons.map_rounded, 'Explorer'),
  (VueClient.ia, Icons.auto_awesome_outlined, Icons.auto_awesome, 'Santé IA'),
  (null, Icons.document_scanner_outlined, Icons.document_scanner_outlined, 'Scanner'), // action, pas une page
  (VueClient.rendezVous, Icons.calendar_month_outlined, Icons.calendar_month, 'Rendez-vous'),
  (VueClient.profil, Icons.person_outline, Icons.person, 'Profil'),
];

/// Barre supérieure : logo, menu flottant (large et tablette), notifications et portrait.
class BarreHaute extends StatelessWidget {
  const BarreHaute({
    super.key,
    required this.vue,
    required this.donnees,
    required this.onVue,
    required this.onScanner,
    required this.onNotifications,
    this.avecMenu = true,
  });

  final VueClient vue;
  final DonneesAccueil donnees;
  final ValueChanged<VueClient> onVue;
  final VoidCallback onScanner, onNotifications;
  final bool avecMenu;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final marque = c.maxWidth >= 1180 || !avecMenu;
        final libelles = c.maxWidth >= 740;
        final logo = Tooltip(
          message: 'Accueil',
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onVue(VueClient.accueil),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset(authAssetLogo, width: 42, height: 38, errorBuilder: (_, _, _) => const Icon(Icons.favorite, color: Teintes.cobalt, size: 34)),
              if (marque) ...[
                const SizedBox(width: 10),
                Flexible(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Sa7tik binydik', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.4, height: 1.1, color: Teintes.encre)),
                ])),
              ],
            ]),
          ),
        );
        final droite = Row(mainAxisSize: MainAxisSize.min, children: [
          Badge(
            isLabelVisible: donnees.notifications > 0,
            label: Text(donnees.notifications > 99 ? '99+' : '${donnees.notifications}'),
            backgroundColor: Teintes.urgence,
            offset: const Offset(-4, 4),
            child: IconButton(tooltip: 'Notifications', onPressed: onNotifications, icon: const Icon(Icons.notifications_none_rounded, color: Teintes.encre)),
          ),
          IconButton(
            tooltip: 'Paramètres',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PageParametres())),
            icon: const Icon(Icons.settings_outlined, color: Teintes.encre),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'Profil et dossier médical',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onVue(VueClient.profil),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: Teintes.glace,
                foregroundImage: donnees.photo == null ? null : NetworkImage(donnees.photo!),
                onForegroundImageError: donnees.photo == null ? null : (_, _) {},
                child: donnees.initiales.isEmpty
                    ? const Icon(Icons.person_outline, color: Teintes.cobalt, size: 20)
                    : Text(donnees.initiales, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Teintes.cobalt)),
              ),
            ),
          ),
        ]);
        if (!avecMenu) return Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: logo)), droite]);
        return NavigationToolbar(
          leading: logo,
          middle: FittedBox(fit: BoxFit.scaleDown, child: _Menu(vue: vue, libelles: libelles, onVue: onVue, onScanner: onScanner)),
          trailing: droite,
          middleSpacing: 12,
        );
      });
}

class _Menu extends StatelessWidget {
  const _Menu({required this.vue, required this.libelles, required this.onVue, required this.onScanner});

  final VueClient vue;
  final bool libelles;
  final ValueChanged<VueClient> onVue;
  final VoidCallback onScanner;

  @override
  Widget build(BuildContext context) => Verre(
        rayon: 22,
        marge: const EdgeInsets.all(5),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (v, icone, pleine, titre) in _options) _option(v, icone, pleine, titre),
        ]),
      );

  Widget _option(VueClient? v, IconData icone, IconData pleine, String titre) {
    final actif = v != null && v == vue;
    final couleur = actif ? Colors.white : Teintes.encre;
    final bouton = Semantics(
      button: true,
      selected: actif,
      label: titre,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => v == null ? onScanner() : onVue(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          height: 42,
          padding: EdgeInsets.symmetric(horizontal: libelles ? 13 : 14),
          decoration: BoxDecoration(gradient: actif ? const LinearGradient(colors: [Teintes.cobaltFonce, Color(0xFF2F6BE0)]) : null, boxShadow: actif ? const [BoxShadow(color: Color(0x551548B8), blurRadius: 12, offset: Offset(0, 5))] : null, borderRadius: BorderRadius.circular(17)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(actif ? pleine : icone, size: 19, color: actif ? couleur : accentDe(icone)),
            if (libelles || actif) ...[
              const SizedBox(width: 7),
              Text(titre, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: couleur)),
            ],
          ]),
        ),
      ),
    );
    return libelles ? bouton : Tooltip(message: titre, child: bouton);
  }
}

/// Barre du bas sur téléphone, avec le bouton central « Scanner ».
class BarreBasse extends StatelessWidget {
  const BarreBasse({super.key, required this.vue, required this.onVue, required this.onScanner});

  final VueClient vue;
  final ValueChanged<VueClient> onVue;
  final VoidCallback onScanner;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: SizedBox(
              height: 64,
              child: Verre(
                rayon: 24,
                child: Row(children: [
                  for (final (v, icone, pleine, titre) in _options)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: v != null && v == vue,
                        child: InkWell(
                          onTap: () => v == null ? onScanner() : onVue(v),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            if (v == null)
                              const CircleAvatar(radius: 16, backgroundColor: Teintes.cobalt, child: Icon(Icons.document_scanner_outlined, size: 17, color: Colors.white))
                            else
                              Icon(v == vue ? pleine : icone, size: 22, color: v == vue ? Teintes.cobalt : Teintes.encreDouce),
                            const SizedBox(height: 2),
                            Text(
                              v == VueClient.rendezVous ? 'RDV' : titre,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: TextStyle(fontSize: 10.5, fontWeight: v == vue ? FontWeight.w800 : FontWeight.w600, color: v == null || v == vue ? Teintes.cobalt : Teintes.encreDouce),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Bouton « Plein écran » / « Quitter le plein écran » d'un module.
class BoutonPleinEcran extends StatelessWidget {
  const BoutonPleinEcran({super.key, required this.actif, required this.onTap, this.court = false});
  final bool actif, court;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icone = Icon(actif ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded, size: 16);
    final aide = actif ? 'Revenir à l’accueil (Échap)' : 'Afficher en plein écran';
    return court
        ? IconButton.outlined(tooltip: aide, onPressed: onTap, icon: icone, color: Teintes.cobalt, style: IconButton.styleFrom(side: const BorderSide(color: Teintes.filet)))
        : Tooltip(
            message: aide,
            child: OutlinedButton.icon(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 12), textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              icon: icone,
              label: Text(actif ? 'Quitter le plein écran' : 'Plein écran'),
            ),
          );
  }
}
