import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/explorer_style.dart'
    show PhotoEtab, degradeType, teinteForte;

/// Page ouverte par-dessus l'accueil : même fond, mêmes couleurs, avec un retour.
class CadreClient extends StatelessWidget {
  const CadreClient({
    super.key,
    required this.titre,
    required this.child,
    this.pied,
  });

  final String titre;
  final Widget child;

  /// Barre d'action fixe en bas.
  final Widget? pied;

  @override
  Widget build(BuildContext context) => Theme(
    data: themeClient(
      Theme.of(context),
      largeur: MediaQuery.sizeOf(context).width,
    ),
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: Teintes.fond,
        body: FondClient(
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Retour',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Teintes.encre,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            titre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: Teintes.encre,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                  if (pied != null)
                    Material(
                      color: Colors.white,
                      elevation: 8,
                      shadowColor: const Color(0x330A2A66),
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: pied,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Bloc blanc avec un titre de section.
class BlocClient extends StatelessWidget {
  const BlocClient({
    super.key,
    this.titre,
    this.aide,
    this.icone,
    required this.child,
  });

  final String? titre, aide;
  final IconData? icone;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Verre(
      rayon: 24,
      marge: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titre != null || aide != null) ...[
            Row(
              children: [
                if (icone != null) ...[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Teintes.glace,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icone, size: 21, color: Teintes.cobalt),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (titre != null)
                        Text(
                          titre!,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: Teintes.encre,
                              ),
                        ),
                      if (aide != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            aide!,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: Teintes.encreDouce,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          child,
        ],
      ),
    ),
  );
}

/// Choix à une ou plusieurs options : créneau, soin, mode.
class PastilleChoix extends StatelessWidget {
  const PastilleChoix({
    super.key,
    required this.texte,
    required this.actif,
    required this.onTap,
    this.icone,
    this.largeur,
  });

  final String texte;
  final bool actif;
  final VoidCallback? onTap;
  final IconData? icone;
  final double? largeur;

  @override
  Widget build(BuildContext context) {
    final c = onTap == null
        ? const Color(0xFF9AA8C0)
        : (actif ? Colors.white : Teintes.encre);

    return Semantics(
      button: true,
      selected: actif,
      child: Material(
        color: actif
            ? Teintes.cobalt
            : (onTap == null ? const Color(0xFFF1F4FA) : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: actif ? Teintes.cobalt : Teintes.filet),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(
              minHeight: 44,
              minWidth: largeur ?? 0,
              maxWidth: largeur ?? double.infinity,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: largeur == null ? 14 : 4,
              vertical: 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icone != null) ...[
                  Icon(
                    icone,
                    size: 18,
                    color: actif ? Colors.white : Teintes.cobalt,
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    texte,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: c,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Information, attention ou erreur, dans la page.
class Avis extends StatelessWidget {
  const Avis(
    this.texte, {
    super.key,
    this.icone = Icons.info_outline,
    this.couleur = Teintes.cobalt,
    this.action,
    this.onAction,
  });

  const Avis.erreur(this.texte, {super.key, this.action, this.onAction})
    : icone = Icons.error_outline,
      couleur = Teintes.urgence;

  const Avis.attention(this.texte, {super.key, this.action, this.onAction})
    : icone = Icons.warning_amber_rounded,
      couleur = Teintes.ambre;

  final String texte;
  final IconData icone;
  final Color couleur;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: couleur == Teintes.urgence,
    child: Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 20, color: couleur),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texte,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: Teintes.encre,
                  ),
                ),
                if (action != null)
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                    ),
                    child: Text(action!),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Chargement, panne ou liste vide, au centre d'une zone.
class EtatVide extends StatelessWidget {
  const EtatVide({
    super.key,
    required this.icone,
    required this.texte,
    this.action,
    this.onAction,
  });

  final IconData icone;
  final String texte;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Teintes.glace,
            child: Icon(icone, size: 28, color: Teintes.cobalt),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              texte,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.5,
                color: Teintes.encreDouce,
              ),
            ),
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(onPressed: onAction, child: Text(action!)),
            ),
        ],
      ),
    ),
  );
}

/// Case à cocher obligatoire avec son texte.
class CaseConfirmation extends StatelessWidget {
  const CaseConfirmation({
    super.key,
    required this.texte,
    required this.coche,
    required this.onChange,
  });

  final String texte;
  final bool coche;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    value: coche,
    onChanged: (v) => onChange(v ?? false),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsets.zero,
    title: Text(
      texte,
      style: const TextStyle(fontSize: 14, height: 1.4, color: Teintes.encre),
    ),
  );
}

/// Carte « médecin » ou « infirmier » : portrait, nom, précisions.
class LigneSoignant extends StatelessWidget {
  const LigneSoignant(
    this.e, {
    super.key,
    this.onTap,
    this.actif = false,
    this.detail,
    this.etiquettes = const [],
    this.fin,
  });

  final Etablissement e;
  final VoidCallback? onTap;
  final bool actif;
  final String? detail;
  final List<String> etiquettes;
  final Widget? fin;

  static IconData _icone(String t) {
    if (t == 'CNAM') return Icons.health_and_safety_outlined;
    if (t.startsWith('Sans') || t.startsWith('Aussi')) {
      return Icons.directions_walk_rounded;
    }
    if (t.startsWith('Carte')) return Icons.credit_card_rounded;
    if (t.startsWith('Accès')) return Icons.accessible_rounded;
    if (t.endsWith(' min')) return Icons.schedule_rounded;
    if (t.endsWith(' m') || t.endsWith(' km')) {
      return Icons.place_outlined;
    }
    return Icons.medical_information_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final c = teinteForte(e.type);

    return Semantics(
      button: onTap != null,
      selected: actif,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: actif ? .2 : .08),
              blurRadius: actif ? 28 : 18,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: Material(
          color: actif ? const Color(0xFFF2F6FF) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: actif ? c : Teintes.filet,
              width: actif ? 1.6 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          gradient: degradeType(e.type),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: PhotoEtab(
                            e,
                            largeur: 58,
                            hauteur: 58,
                            rayon: 18,
                          ),
                        ),
                      ),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.verified_rounded,
                            size: 18,
                            color: c,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Teintes.encre,
                          ),
                        ),
                        if (detail != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              detail!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: Teintes.encreDouce,
                              ),
                            ),
                          ),
                        if (etiquettes.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 9),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in etiquettes)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accentDe(_icone(t))
                                          .withValues(alpha: .09),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _icone(t),
                                          size: 13,
                                          color: accentDe(_icone(t)),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            t,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: c,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (fin != null || onTap != null) const SizedBox(width: 8),
                  if (fin != null)
                    fin!
                  else if (onTap != null)
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: actif ? c : Teintes.glace,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        actif
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 18,
                        color: actif ? Colors.white : c,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Demande envoyée : ce qui se passe ensuite.
class Envoye extends StatelessWidget {
  const Envoye({
    super.key,
    required this.titre,
    required this.lignes,
    required this.actions,
  });

  final String titre;
  final List<String> lignes;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Verre(
          marge: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 32,
                  backgroundColor: Color(0xFFE3F4EB),
                  child: Icon(
                    Icons.check_rounded,
                    size: 36,
                    color: Color(0xFF12794A),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                titre,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontSize: 23, color: Teintes.encre),
              ),
              for (final l in lignes)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: Teintes.encreDouce,
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              for (final a in actions)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: a),
            ],
          ),
        ),
      ),
    ),
  );
}
