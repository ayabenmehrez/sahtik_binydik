import 'package:material_ui/material_ui.dart';

import 'animations.dart';
import 'carte_publique.dart';
import '../espaces/client/authentification/page_connexion_client.dart';
import '../espaces/infirmier/authentification/page_connexion_infirmier.dart';
import '../espaces/medecin/authentification/page_connexion_medecin.dart';
import '../espaces/pharmacie/ecrans/auth/ecran_bienvenue.dart' as auth_pharmacie;
import '../espaces/client/authentification/page_inscription_client.dart';
import 'connexion.dart';
import 'marque.dart';
import 'role.dart';
import 'section_cloture.dart';
import 'section_espaces.dart';
import 'theme.dart';

/// Page d'accueil commune (mode visiteur, cahier Client §3) : un héros plein
/// écran avec la carte publique, puis, au défilement, les services et les
/// 4 espaces côte à côte, les étapes, et l'urgence avec l'appel final côte à côte.
class AccueilVisiteur extends StatefulWidget {
  const AccueilVisiteur({super.key});

  static const largeurMax = 1180.0;

  @override
  State<AccueilVisiteur> createState() => _AccueilVisiteurState();
}

class _AccueilVisiteurState extends State<AccueilVisiteur> {
  final _defilement = ScrollController();
  final _espaces = GlobalKey();
  final _barre = ValueNotifier(0); // 0 transparente, 1 sombre, 2 claire

  @override
  void initState() {
    super.initState();
    _defilement.addListener(() {
      final hauteurHero = MediaQuery.sizeOf(context).height;
      final o = _defilement.offset;
      _barre.value = o > hauteurHero - 90 ? 2 : (o > 12 ? 1 : 0);
    });
  }

  @override
  void dispose() {
    _defilement.dispose();
    _barre.dispose();
    super.dispose();
  }

  bool _versInscription = false;

  void _connexion(
      {bool inscription = false, RoleUtilisateur? role, bool remplacer = false}) {
    final route = PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, _, _) => switch (role) {
        RoleUtilisateur.client => Stack(children: [
            inscription
                ? PageInscriptionClient(
                    surConnexion: () => _connexion(
                        role: RoleUtilisateur.client, remplacer: true))
                : const PageConnexionClient(),
            const SafeArea(child: Material(type: MaterialType.transparency, child: BackButton())),
          ]),
        RoleUtilisateur.pharmacien => const auth_pharmacie.EcranBienvenue(),
        RoleUtilisateur.medecin => const PageConnexionMedecin(),
        RoleUtilisateur.infirmier => const PageConnexionInfirmier(),
        null => EcranConnexion(inscriptionInitiale: inscription),
      },
      transitionsBuilder: (_, a, _, enfant) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: courbeDouce)),
          child: enfant,
        ),
      ),
    );
    final navigateur = Navigator.of(context);
    remplacer ? navigateur.pushReplacement(route) : navigateur.push(route);
  }

  /// « Se connecter » : montre les quatre espaces ; chaque « Accès » ouvre sa connexion.
  void _choisirEspace({bool inscription = false}) {
    _versInscription = inscription;
    final cible = _espaces.currentContext;
    if (cible == null) return;
    Scrollable.ensureVisible(cible, duration: const Duration(milliseconds: 800), curve: courbeDouce);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final moyen = c.maxWidth >= 640;
        return Stack(
          children: [
            CustomScrollView(
              controller: _defilement,
              slivers: [
                SliverToBoxAdapter(
                  child: _Hero(
                    large: large,
                    moyen: moyen,
                    hauteurEcran: c.maxHeight,
                    onInscription: () => _choisirEspace(inscription: true),
                    onConnexion: () => _choisirEspace(),
                    onDecouvrir: () => _defilement.animateTo(
                      c.maxHeight - 60,
                      duration: const Duration(milliseconds: 900),
                      curve: courbeDouce,
                    ),
                  ),
                ),
                if (!large) const SliverToBoxAdapter(child: _CarteMobile()),
                SliverToBoxAdapter(key: _espaces, child: SectionEspaces(onAcces: (r) => _connexion(role: r, inscription: _versInscription))),
                SliverToBoxAdapter(child: _Etapes(large: moyen)),
                SliverToBoxAdapter(
                  child: BandeauCloture(
                    onInscription: () => _choisirEspace(inscription: true),
                    onConnexion: () => _choisirEspace(),
                  ),
                ),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<int>(
                valueListenable: _barre,
                builder: (_, etat, _) => _BarreNavigation(
                  etat: etat,
                  moyen: moyen,
                  onConnexion: () => _choisirEspace(),
                  onInscription: () => _choisirEspace(inscription: true),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// Centre le contenu et limite sa largeur.
class _Contenu extends StatelessWidget {
  const _Contenu({required this.child, this.haut = 0, this.bas = 0});
  final Widget child;
  final double haut;
  final double bas;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AccueilVisiteur.largeurMax),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, haut, 24, bas),
            child: child,
          ),
        ),
      );
}

class _Etiquette extends StatelessWidget {
  const _Etiquette(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(texte,
            style: const TextStyle(
                color: Color(0xFF065F46), fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

class _Point extends StatelessWidget {
  const _Point(this.couleur);
  final Color couleur;
  static const taille = 8.0;

  @override
  Widget build(BuildContext context) => Container(
        width: taille,
        height: taille,
        decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
      );
}

// ──────────────────────────── Barre du haut ────────────────────────────

class _BarreNavigation extends StatelessWidget {
  const _BarreNavigation({
    required this.etat,
    required this.moyen,
    required this.onConnexion,
    required this.onInscription,
  });
  final int etat;
  final bool moyen;
  final VoidCallback onConnexion;
  final VoidCallback onInscription;

  @override
  Widget build(BuildContext context) {
    final opaque = etat == 2;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 84,
      decoration: BoxDecoration(
        color: switch (etat) {
          2 => Colors.white.withValues(alpha: 0.97),
          1 => Couleurs.nuit.withValues(alpha: 0.94),
          _ => Colors.transparent,
        },
        boxShadow: opaque
            ? const [BoxShadow(color: Color(0x14052E29), blurRadius: 24, offset: Offset(0, 6))]
            : const [],
      ),
      child: _Contenu(
        child: SizedBox(
          height: 84,
          child: Row(
            children: [
              Logo(taille: moyen ? 42 : 36, sousTitre: moyen, clair: !opaque),
              const Spacer(),
              if (moyen)
                TextButton(
                  onPressed: onConnexion,
                  style: TextButton.styleFrom(
                    foregroundColor: opaque ? Couleurs.encre : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  child: const Text('Se connecter'),
                ),
              const SizedBox(width: 8),
              // Sur fond blanc : le vert de l'interface (comme le logo) ;
              // sur le héros sombre : la menthe lumineuse.
              if (opaque)
                BoutonPrimaire(
                  libelle: moyen ? 'Créer un compte' : 'Connexion',
                  onPressed: moyen ? onInscription : onConnexion,
                )
              else
                BoutonMenthe(
                  compact: true,
                  libelle: moyen ? 'Créer un compte' : 'Connexion',
                  onPressed: moyen ? onInscription : onConnexion,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────── Héros ────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({
    required this.large,
    required this.moyen,
    required this.hauteurEcran,
    required this.onInscription,
    required this.onConnexion,
    required this.onDecouvrir,
  });
  final bool large;
  final bool moyen;
  final double hauteurEcran;
  final VoidCallback onInscription;
  final VoidCallback onConnexion;
  final VoidCallback onDecouvrir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final rayon = Radius.circular(moyen ? 56 : 36);

    final texte = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Apparition(
          delai: const Duration(milliseconds: 50),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PointVivant(Couleurs.menthe),
                SizedBox(width: 10),
                Text('Santé connectée en Tunisie',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),
        Apparition(
          delai: const Duration(milliseconds: 180),
          child: Text(
            'Vos soins, vos médicaments, vos professionnels de santé.',
            style: (large ? t.displayMedium : (moyen ? t.displaySmall : t.headlineLarge))
                ?.copyWith(color: Colors.white),
          ),
        ),
        const SizedBox(height: 24),
        Apparition(
          delai: const Duration(milliseconds: 320),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'Trouvez une pharmacie qui a votre médicament et réservez-le, prenez '
              'rendez-vous chez un médecin ou demandez un soin infirmier à domicile, '
              'le tout depuis une seule application.',
              style: t.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: moyen ? 19 : 16,
                height: 1.65,
              ),
            ),
          ),
        ),
        const SizedBox(height: 36),
        Apparition(
          delai: const Duration(milliseconds: 460),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              BoutonMenthe(
                libelle: 'Créer mon compte',
                icone: Icons.arrow_forward_rounded,
                onPressed: onInscription,
              ),
              BoutonVerre(libelle: "J'ai déjà un compte", onPressed: onConnexion),
            ],
          ),
        ),
      ],
    );

    final hauteurVisuel = (hauteurEcran - 230).clamp(440.0, 580.0);

    return ClipRRect(
      borderRadius: BorderRadius.only(bottomLeft: rayon, bottomRight: rayon),
      child: Container(
        color: Couleurs.nuit,
        constraints: BoxConstraints(minHeight: hauteurEcran),
        child: Stack(
          children: [
            const Positioned(top: -260, right: -150, child: Lueur(couleur: Color(0x6B2DD4BF), taille: 720)),
            const Positioned(
                bottom: -250, left: -170, child: Lueur(couleur: Color(0x33FBBF24), taille: 580, inverse: true)),
            const Positioned.fill(child: CustomPaint(painter: Quadrillage())),
            const Positioned(left: 0, right: 0, bottom: 0, child: LigneEcg(hauteur: 90)),
            _Contenu(
              haut: 84,
              bas: large ? 120 : 90,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: hauteurEcran - 84 - (large ? 120 : 90)),
                child: large
                    ? Row(
                        children: [
                          Expanded(flex: 10, child: texte),
                          const SizedBox(width: 56),
                          Expanded(
                            flex: 11,
                            child: Apparition(
                              delai: const Duration(milliseconds: 320),
                              decalage: 40,
                              child: _VisuelCarte(hauteur: hauteurVisuel),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          texte,
                          const SizedBox(height: 40),
                          Apparition(
                            delai: const Duration(milliseconds: 800),
                            child: Center(child: _IndiceDefilement(onTap: onDecouvrir)),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PointVivant extends StatelessWidget {
  const _PointVivant(this.couleur);
  final Color couleur;

  @override
  Widget build(BuildContext context) => Boucle(
        duree: const Duration(milliseconds: 2400),
        builder: (_, t, _) => Opacity(
          opacity: 0.95 - 0.65 * (t < 0.7 ? t / 0.7 : (1 - t) / 0.3),
          child: _Point(couleur),
        ),
      );
}

class _IndiceDefilement extends StatelessWidget {
  const _IndiceDefilement({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Text('Découvrir',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
            Boucle(
              duree: const Duration(milliseconds: 1400),
              allerRetour: true,
              builder: (_, t, _) => Transform.translate(
                offset: Offset(0, 8 * Curves.easeInOut.transform(t)),
                child: const Icon(Icons.keyboard_arrow_down_rounded, color: Couleurs.menthe, size: 30),
              ),
            ),
          ],
        ),
      );
}

/// Carte réelle encadrée, avec sa légende des épingles placée SOUS la carte
/// (jamais par-dessus).
class _VisuelCarte extends StatelessWidget {
  const _VisuelCarte({required this.hauteur});
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: hauteur,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: Colors.white.withValues(alpha: 0.22), width: 6),
                boxShadow: const [
                  BoxShadow(color: Color(0xA6000000), blurRadius: 90, spreadRadius: -30, offset: Offset(0, 50)),
                ],
              ),
              child: const CartePublique(),
            ),
          ),
          const SizedBox(height: 14),
          const _LegendeCarte(surSombre: true),
        ],
      ),
    );
  }
}

/// Légende des épingles : une pastille par type de lieu (couleur + icône
/// identiques à l'épingle de la carte).
class _LegendeCarte extends StatelessWidget {
  const _LegendeCarte({required this.surSombre});
  final bool surSombre;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final type in TypeLieu.values)
            Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
              decoration: BoxDecoration(
                color: surSombre ? Colors.white.withValues(alpha: 0.10) : Colors.white,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                    color: surSombre ? Colors.white.withValues(alpha: 0.22) : Couleurs.bordure),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: type.couleur, shape: BoxShape.circle),
                    child: Icon(type.icone, color: Colors.white, size: 14),
                  ),
                  const SizedBox(width: 8),
                  Text(type.libelle,
                      style: TextStyle(
                          color: surSombre ? Colors.white : Couleurs.encre,
                          fontWeight: FontWeight.w600,
                          fontSize: 13)),
                ],
              ),
            ),
        ],
      );
}

// ───────────────────────── Carte (petits écrans) ─────────────────────────

class _CarteMobile extends StatelessWidget {
  const _CarteMobile();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Contenu(
      haut: 40,
      child: Apparition(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Etiquette('Autour de vous'),
            const SizedBox(height: 14),
            Text('Les lieux de santé vérifiés près de chez vous', style: t.headlineMedium),
            const SizedBox(height: 20),
            Container(
              height: 460,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Rayons.carte),
                border: Border.all(color: Colors.white, width: 5),
                boxShadow: ombreDouce,
              ),
              child: const CartePublique(compacte: true),
            ),
            const SizedBox(height: 14),
            const _LegendeCarte(surSombre: false),
          ],
        ),
      ),
    );
  }
}

/// Bouton compact vert de l'interface (même dégradé que le logo), sur fond clair.
class BoutonPrimaire extends StatefulWidget {
  const BoutonPrimaire({super.key, required this.libelle, required this.onPressed});
  final String libelle;
  final VoidCallback onPressed;

  @override
  State<BoutonPrimaire> createState() => _BoutonPrimaireState();
}

class _BoutonPrimaireState extends State<BoutonPrimaire> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            transform: Matrix4.translationValues(0, _survol ? -2 : 0, 0),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF16B39C), Couleurs.primaireFonce],
              ),
              boxShadow: [
                BoxShadow(
                  color: Couleurs.primaire.withValues(alpha: _survol ? 0.45 : 0.28),
                  blurRadius: _survol ? 26 : 18,
                  spreadRadius: -6,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Text(widget.libelle,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ),
      );
}

/// Bouton plein vert profond (sur fond clair).
class BoutonSombre extends StatefulWidget {
  const BoutonSombre({super.key, required this.libelle, required this.onPressed, this.icone});
  final String libelle;
  final VoidCallback onPressed;
  final IconData? icone;

  @override
  State<BoutonSombre> createState() => _BoutonSombreState();
}

class _BoutonSombreState extends State<BoutonSombre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            transform: Matrix4.translationValues(0, _survol ? -3 : 0, 0),
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(
              color: _survol ? Couleurs.nuitClaire : Couleurs.nuit,
              borderRadius: BorderRadius.circular(100),
              boxShadow: [
                BoxShadow(
                  color: Couleurs.nuit.withValues(alpha: _survol ? 0.45 : 0.25),
                  blurRadius: 28,
                  spreadRadius: -10,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icone != null) ...[
                  Icon(widget.icone, size: 18, color: Couleurs.menthe),
                  const SizedBox(width: 10),
                ],
                Text(widget.libelle,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              ],
            ),
          ),
        ),
      );
}

// ──────────────────────────────── Étapes ────────────────────────────────

class _Etapes extends StatelessWidget {
  const _Etapes({required this.large});
  final bool large;

  static const _etapes = [
    ('Créez votre compte', 'En une minute, avec votre e-mail. Votre espace s\'adapte à votre profil.'),
    ('Trouvez près de chez vous', 'Pharmacies, médecins et infirmiers vérifiés, avec leurs horaires et disponibilités.'),
    ('Réservez et suivez', 'Un médicament, un rendez-vous ou un soin, avec des rappels au bon moment.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget etape(int i) => Apparition(
          delai: Duration(milliseconds: 120 * i),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Couleurs.nuit,
                  shape: BoxShape.circle,
                  border: Border.all(color: Couleurs.fond, width: 8),
                ),
                child: Text('${i + 1}',
                    style: t.headlineSmall?.copyWith(color: Couleurs.menthe, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 14),
              Text(_etapes[i].$1, textAlign: TextAlign.center, style: t.titleLarge),
              const SizedBox(height: 8),
              Text(_etapes[i].$2, textAlign: TextAlign.center, style: t.bodyMedium),
            ],
          ),
        );

    return _Contenu(
      haut: 56,
      bas: 72,
      child: Column(
        children: [
          Apparition(child: Text('Prêt en trois étapes', textAlign: TextAlign.center, style: t.headlineLarge)),
          const SizedBox(height: 32),
          if (large)
            Stack(
              children: [
                // Rail pointillé avec un point qui le parcourt.
                Positioned(
                  top: 29,
                  left: 0,
                  right: 0,
                  child: FractionallySizedBox(
                    widthFactor: 0.66,
                    child: LayoutBuilder(
                      builder: (_, c) => SizedBox(
                        height: 16,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              top: 6,
                              left: 0,
                              right: 0,
                              child: CustomPaint(size: const Size(double.infinity, 3), painter: _Pointilles()),
                            ),
                            Boucle(
                              duree: const Duration(seconds: 5),
                              allerRetour: true,
                              builder: (_, v, _) => Positioned(
                                left: (c.maxWidth - 15) * Curves.easeInOut.transform(v),
                                child: Container(
                                  width: 15,
                                  height: 15,
                                  decoration: BoxDecoration(
                                    color: Couleurs.ambre,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: Couleurs.ambre.withValues(alpha: 0.35), spreadRadius: 6),
                                    ],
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 28),
                      Expanded(child: etape(i)),
                    ],
                  ],
                ),
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(padding: const EdgeInsets.only(bottom: 32), child: etape(i)),
              ],
            ),
        ],
      ),
    );
  }
}

class _Pointilles extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF9FE0D2)
      ..strokeWidth = 3;
    for (double x = 0; x < size.width; x += 14) {
      canvas.drawLine(Offset(x, 0), Offset(x + 7, 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}