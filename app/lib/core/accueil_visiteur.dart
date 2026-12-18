import 'package:material_ui/material_ui.dart';

import 'animations.dart';
import 'carte_publique.dart';
import 'connexion.dart';
import 'marque.dart';
import 'theme.dart';

/// Page d'accueil commune (mode visiteur, cahier Client §3) : un héros plein
/// écran avec la carte publique, puis, au défilement, les services (dans une
/// fenêtre), les 4 espaces, les étapes, l'urgence et l'appel final.
class AccueilVisiteur extends StatefulWidget {
  const AccueilVisiteur({super.key});

  static const largeurMax = 1180.0;

  @override
  State<AccueilVisiteur> createState() => _AccueilVisiteurState();
}

class _AccueilVisiteurState extends State<AccueilVisiteur> {
  final _defilement = ScrollController();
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

  void _connexion({bool inscription = false}) {
    Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, _, _) => EcranConnexion(inscriptionInitiale: inscription),
      transitionsBuilder: (_, a, _, enfant) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: courbeDouce)),
          child: enfant,
        ),
      ),
    ));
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
                    onInscription: () => _connexion(inscription: true),
                    onConnexion: _connexion,
                    onDecouvrir: () => _defilement.animateTo(
                      c.maxHeight - 60,
                      duration: const Duration(milliseconds: 900),
                      curve: courbeDouce,
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: _BandeauMotsCles()),
                if (!large) const SliverToBoxAdapter(child: _CarteMobile()),
                SliverToBoxAdapter(child: _Services(large: large)),
                const SliverToBoxAdapter(child: _Espaces()),
                SliverToBoxAdapter(child: _Etapes(large: moyen)),
                const SliverToBoxAdapter(child: _Urgence()),
                SliverToBoxAdapter(
                  child: _AppelFinal(large: moyen, onInscription: () => _connexion(inscription: true)),
                ),
                const SliverToBoxAdapter(child: _PiedDePage()),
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
                  onConnexion: _connexion,
                  onInscription: () => _connexion(inscription: true),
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
        const SizedBox(height: 36),
        Apparition(
          delai: const Duration(milliseconds: 600),
          child: Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              for (final (couleur, libelle) in const [
                (Couleurs.menthe, 'Professionnels vérifiés'),
                (Couleurs.menthe, 'Données protégées'),
                (Couleurs.ambre, 'Disponibilités à jour'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Point(couleur),
                    const SizedBox(width: 8),
                    Text(libelle,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                  ],
                ),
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
            const Positioned(left: 0, right: 0, bottom: 36, child: LigneEcg()),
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

/// Carte réelle encadrée, avec des cartes flottantes d'illustration et un
/// bandeau « en direct ».
class _VisuelCarte extends StatelessWidget {
  const _VisuelCarte({required this.hauteur});
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: hauteur,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            left: 20,
            bottom: 40,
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
          Positioned(
            right: 20,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
              decoration: BoxDecoration(
                color: Couleurs.nuit,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PointVivant(Couleurs.ambre),
                  SizedBox(width: 12),
                  TexteTournant(
                    phrases: [
                      'Pharmacies, médecins et infirmiers vérifiés',
                      'Rappels de rendez-vous et de traitement',
                      'Soins infirmiers à domicile',
                    ],
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Mots-clés défilants ───────────────────────────

class _BandeauMotsCles extends StatelessWidget {
  const _BandeauMotsCles();

  static const _mots = [
    'Paracétamol', 'Pédiatre', 'Soin à domicile', 'Cardiologue', 'Insuline', 'Vaccination',
    'Dermatologue', 'Pansement', 'Pharmacie de garde', 'Gynécologue', 'Injection', 'Ophtalmologue',
  ];
  static const _couleurs = [Couleurs.mentheVive, Couleurs.pharmacie, Couleurs.medecin, Couleurs.infirmier];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 30, bottom: 6),
        child: SizedBox(
          height: 46,
          child: Defilant(
            elements: [
              for (var i = 0; i < _mots.length; i++)
                Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: Couleurs.bordure),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Point(_couleurs[i % 4]),
                      const SizedBox(width: 9),
                      Text(_mots[i],
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF24433C))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
}

// ───────────────────────── Carte (petits écrans) ─────────────────────────

class _CarteMobile extends StatelessWidget {
  const _CarteMobile();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Contenu(
      haut: 56,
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
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────── Services ────────────────────────────────

class _Service {
  const _Service(this.icone, this.titre, this.texte, this.couleur, this.teinte);
  final IconData icone;
  final String titre;
  final String texte;
  final Color couleur;
  final Color teinte;
}

const _services = [
  _Service(Icons.medication_rounded, 'Médicaments disponibles',
      'Voyez quelles pharmacies proches ont votre médicament en stock et réservez-le avant de vous déplacer.',
      Couleurs.pharmacie, Color(0xFFDCFCE7)),
  _Service(Icons.event_available_rounded, 'Rendez-vous médecin',
      'Choisissez un créneau libre, recevez la confirmation et un rappel avant votre consultation.',
      Couleurs.medecin, Color(0xFFDBEAFE)),
  _Service(Icons.home_rounded, 'Soins à domicile',
      'Demandez une injection, un pansement ou un suivi : un infirmier vérifié se déplace chez vous.',
      Couleurs.infirmier, Color(0xFFEDE9FE)),
  _Service(Icons.notifications_active_rounded, 'Prévenez-moi',
      'Un médicament en rupture ? Soyez alerté dès son retour en stock près de chez vous.',
      Color(0xFFF59E0B), Color(0xFFFEF3C7)),
  _Service(Icons.folder_shared_rounded, 'Dossier de santé',
      'Rangez ordonnances et analyses, et décidez qui peut y accéder, pour combien de temps.',
      Couleurs.primaire, Color(0xFFCCFBF1)),
  _Service(Icons.auto_awesome_rounded, 'Assistant santé IA',
      'Posez vos questions en français, en arabe ou en darija, et laissez-vous orienter vers le bon professionnel.',
      Color(0xFFEC4899), Color(0xFFFCE7F3)),
];

class _Services extends StatelessWidget {
  const _Services({required this.large});
  final bool large;

  void _ouvrir(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 760) {
      showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Fermer',
        barrierColor: const Color(0x99052E29),
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) => const _FenetreServices(),
        transitionBuilder: (_, a, _, enfant) {
          final c = CurvedAnimation(parent: a, curve: courbeDouce);
          return FadeTransition(
            opacity: c,
            child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(c), child: enfant),
          );
        },
      );
    } else {
      // Mobile : panneau latéral qui glisse depuis la droite.
      showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Fermer',
        barrierColor: const Color(0x99052E29),
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) => const _PanneauServices(),
        transitionBuilder: (_, a, _, enfant) => SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: courbeDouce)),
          child: enfant,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bouton = BoutonSombre(
      libelle: 'Découvrir nos 6 services',
      icone: Icons.grid_view_rounded,
      onPressed: () => _ouvrir(context),
    );
    final apercu = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < _services.length; i++)
          Apparition(
            delai: Duration(milliseconds: 80 * i),
            child: Tooltip(
              message: _services[i].titre,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                        color: _services[i].couleur.withValues(alpha: 0.35),
                        blurRadius: 22,
                        spreadRadius: -10,
                        offset: const Offset(0, 10)),
                  ],
                ),
                child: Icon(_services[i].icone, color: _services[i].couleur),
              ),
            ),
          ),
      ],
    );
    return _Contenu(
      haut: 84,
      child: Apparition(
        child: Container(
          padding: EdgeInsets.all(large ? 44 : 28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: Couleurs.bordure),
            boxShadow: const [
              BoxShadow(color: Color(0x1A063C32), blurRadius: 50, spreadRadius: -24, offset: Offset(0, 20)),
            ],
          ),
          child: large
              ? Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Etiquette('Services'),
                          const SizedBox(height: 16),
                          Text('Tout votre parcours de santé, au même endroit',
                              style: t.headlineLarge),
                          const SizedBox(height: 12),
                          Text(
                              'Médicaments, rendez-vous, soins à domicile, alertes, dossier et '
                              'assistant : tout ce dont vous avez besoin, en un seul compte.',
                              style: t.bodyLarge),
                          const SizedBox(height: 26),
                          bouton,
                        ],
                      ),
                    ),
                    const SizedBox(width: 48),
                    SizedBox(width: 196, child: apercu),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _Etiquette('Services'),
                    const SizedBox(height: 16),
                    Text('Tout votre parcours de santé, au même endroit', style: t.headlineMedium),
                    const SizedBox(height: 12),
                    Text('Médicaments, rendez-vous, soins, alertes, dossier et assistant, en un seul compte.',
                        style: t.bodyLarge),
                    const SizedBox(height: 22),
                    apercu,
                    const SizedBox(height: 24),
                    bouton,
                  ],
                ),
        ),
      ),
    );
  }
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

class _CarteService extends StatefulWidget {
  const _CarteService(this.s);
  final _Service s;

  @override
  State<_CarteService> createState() => _CarteServiceState();
}

class _CarteServiceState extends State<_CarteService> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final t = Theme.of(context).textTheme;
    return MouseRegion(
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        transform: Matrix4.translationValues(0, _survol ? -6 : 0, 0),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE0ECE7)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [s.teinte, Colors.white],
            stops: const [0, 0.7],
          ),
          boxShadow: [
            BoxShadow(
              color: _survol ? s.couleur.withValues(alpha: 0.4) : const Color(0x22063C32),
              blurRadius: _survol ? 44 : 30,
              spreadRadius: -22,
              offset: const Offset(0, 22),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedRotation(
              duration: const Duration(milliseconds: 450),
              curve: Curves.elasticOut,
              turns: _survol ? -0.025 : 0,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 450),
                curve: Curves.elasticOut,
                scale: _survol ? 1.1 : 1,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    boxShadow: [
                      BoxShadow(
                          color: s.couleur.withValues(alpha: 0.45),
                          blurRadius: 24,
                          spreadRadius: -12,
                          offset: const Offset(0, 12)),
                    ],
                  ),
                  child: Icon(s.icone, color: s.couleur, size: 26),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(s.titre, style: t.titleLarge),
            const SizedBox(height: 8),
            Text(s.texte, style: t.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _EnteteServices extends StatelessWidget {
  const _EnteteServices();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nos services', style: t.headlineMedium),
              const SizedBox(height: 6),
              Text('Disponibles dès la création de votre compte.', style: t.bodyMedium),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Fermer',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

class _FenetreServices extends StatelessWidget {
  const _FenetreServices();

  @override
  Widget build(BuildContext context) {
    final largeur = MediaQuery.sizeOf(context).width;
    final colonnes = largeur >= 1100 ? 3 : 2;
    return Center(
      child: Material(
        color: Couleurs.fond,
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: colonnes == 3 ? 1040 : 720,
            maxHeight: MediaQuery.sizeOf(context).height - 64,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _EnteteServices(),
                const SizedBox(height: 26),
                _GrilleCartes(colonnes: colonnes),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PanneauServices extends StatelessWidget {
  const _PanneauServices();

  @override
  Widget build(BuildContext context) {
    final largeur = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Couleurs.fond,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: largeur * 0.9,
          height: double.infinity,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                const _EnteteServices(),
                const SizedBox(height: 20),
                for (var i = 0; i < _services.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Apparition(
                      delai: Duration(milliseconds: 120 + 70 * i),
                      child: _CarteService(_services[i]),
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

class _GrilleCartes extends StatelessWidget {
  const _GrilleCartes({required this.colonnes});
  final int colonnes;

  @override
  Widget build(BuildContext context) {
    final lignes = <Widget>[];
    for (var i = 0; i < _services.length; i += colonnes) {
      if (lignes.isNotEmpty) lignes.add(const SizedBox(height: 18));
      lignes.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var j = 0; j < colonnes; j++) ...[
              if (j > 0) const SizedBox(width: 18),
              Expanded(
                child: i + j < _services.length
                    ? Apparition(
                        delai: Duration(milliseconds: 100 + 70 * (i + j)),
                        child: _CarteService(_services[i + j]),
                      )
                    : const SizedBox(),
              ),
            ],
          ],
        ),
      ));
    }
    return Column(children: lignes);
  }
}

// ──────────────────────────────── Espaces ────────────────────────────────

class _Espace {
  const _Espace(this.icone, this.titre, this.public, this.points, this.couleur);
  final IconData icone;
  final String titre;
  final String public;
  final List<String> points;
  final Color couleur;
}

const _espaces = [
  _Espace(Icons.person_rounded, 'Patient', 'Pour vous et votre famille',
      ['Recherche et réservation', 'Rendez-vous et soins', 'Documents et alertes'], Couleurs.client),
  _Espace(Icons.local_pharmacy_rounded, 'Pharmacie', 'Pour les pharmaciens',
      ['Stock et lots (FEFO)', 'Réservations à traiter', 'Caisse et import'], Couleurs.pharmacie),
  _Espace(Icons.medical_services_rounded, 'Médecin', 'Pour les médecins',
      ['Créneaux et agenda', 'Demandes de rendez-vous', 'Dossiers autorisés'], Couleurs.medecin),
  _Espace(Icons.vaccines_rounded, 'Infirmier', 'Pour les infirmiers',
      ['Demandes dans votre zone', 'Visites à domicile', 'Instructions de soin'], Couleurs.infirmier),
];

class _Espaces extends StatefulWidget {
  const _Espaces();

  @override
  State<_Espaces> createState() => _EspacesState();
}

class _EspacesState extends State<_Espaces> {
  int? _ouvert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Contenu(
      haut: 96,
      child: Column(
        children: [
          Apparition(
            child: Column(
              children: [
                const _Etiquette('Une application, quatre espaces'),
                const SizedBox(height: 16),
                Text('Chacun a son espace,\ntout le monde est connecté',
                    textAlign: TextAlign.center, style: t.headlineLarge),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Text(
                    'Après connexion, l\'espace qui correspond à votre profil s\'ouvre '
                    'automatiquement. Touchez un espace pour voir ce qu\'il propose.',
                    textAlign: TextAlign.center,
                    style: t.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 14,
            runSpacing: 14,
            children: [
              for (var i = 0; i < _espaces.length; i++)
                Apparition(
                  delai: Duration(milliseconds: 90 * i),
                  child: _PuceEspace(
                    espace: _espaces[i],
                    ouvert: _ouvert == i,
                    onTap: () => setState(() => _ouvert = _ouvert == i ? null : i),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Les professionnels s\'inscrivent depuis l\'application mobile, avec vérification '
              'de leur identité et de leur diplôme.',
              textAlign: TextAlign.center, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Puce compacte qui s'agrandit en carte au toucher.
class _PuceEspace extends StatefulWidget {
  const _PuceEspace({required this.espace, required this.ouvert, required this.onTap});
  final _Espace espace;
  final bool ouvert;
  final VoidCallback onTap;

  @override
  State<_PuceEspace> createState() => _PuceEspaceState();
}

class _PuceEspaceState extends State<_PuceEspace> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.espace;
    final o = widget.ouvert;
    final t = Theme.of(context).textTheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          curve: courbeDouce,
          transform: Matrix4.translationValues(0, _survol && !o ? -3 : 0, 0),
          padding: EdgeInsets.fromLTRB(8, 8, o ? 22 : 18, o ? 20 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(o ? 28 : 100),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: o
                  ? [e.couleur.withValues(alpha: 0.10), Colors.white]
                  : [Colors.white, Colors.white],
            ),
            border: Border.all(color: o || _survol ? e.couleur.withValues(alpha: 0.5) : Couleurs.bordure),
            boxShadow: [
              BoxShadow(
                color: o || _survol ? e.couleur.withValues(alpha: 0.35) : const Color(0x14063C32),
                blurRadius: o ? 40 : 26,
                spreadRadius: -18,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 420),
            curve: courbeDouce,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: o ? 260 : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: e.couleur, shape: BoxShape.circle),
                        child: Icon(e.icone, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      if (o)
                        Expanded(child: _titrePuce(e, t))
                      else
                        _titrePuce(e, t),
                      const SizedBox(width: 10),
                      AnimatedRotation(
                        duration: const Duration(milliseconds: 350),
                        turns: o ? 0.5 : 0,
                        child: Icon(Icons.expand_more_rounded, color: e.couleur),
                      ),
                    ],
                  ),
                  if (o) ...[
                    const SizedBox(height: 16),
                    for (var i = 0; i < e.points.length; i++)
                      Apparition(
                        delai: Duration(milliseconds: 60 * i),
                        decalage: 10,
                        duree: const Duration(milliseconds: 500),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 14, bottom: 10),
                          child: Row(
                            children: [
                              _Point(e.couleur),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(e.points[i],
                                    style: const TextStyle(
                                        fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF34504A))),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _titrePuce(_Espace e, TextTheme t) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(e.titre, style: t.titleMedium),
          if (widget.ouvert) Text(e.public, style: t.bodySmall),
        ],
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
      haut: 96,
      child: Column(
        children: [
          Apparition(child: Text('Prêt en trois étapes', textAlign: TextAlign.center, style: t.headlineLarge)),
          const SizedBox(height: 44),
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

// ───────────────────────── Urgence, appel, pied ─────────────────────────

class _Urgence extends StatelessWidget {
  const _Urgence();

  @override
  Widget build(BuildContext context) => _Contenu(
        haut: 72,
        child: Apparition(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F0),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Row(
              children: [
                Onde(
                  couleur: Couleurs.urgence,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(color: Couleurs.urgence, shape: BoxShape.circle),
                    child: const Icon(Icons.emergency_rounded, color: Colors.white, size: 26),
                  ),
                ),
                const SizedBox(width: 18),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('En cas d\'urgence, n\'attendez pas',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: Color(0xFF7F1D1D))),
                      SizedBox(height: 4),
                      Text(
                          'Appelez le 190 (SAMU) ou le 198 (Protection civile). '
                          'HealthConnect ne remplace pas les services d\'urgence.',
                          style: TextStyle(fontSize: 15, height: 1.55, color: Color(0xFF7F1D1D))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _AppelFinal extends StatelessWidget {
  const _AppelFinal({required this.large, required this.onInscription});
  final bool large;
  final VoidCallback onInscription;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final texte = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Prenez soin de vous, simplement.',
            style: (large ? t.headlineLarge : t.headlineMedium)?.copyWith(color: Colors.white)),
        const SizedBox(height: 14),
        Text('Créez votre compte en une minute et retrouvez tous vos services de santé.',
            style: t.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.8), fontSize: 18)),
      ],
    );
    final bouton = BoutonMenthe(
      grand: true,
      libelle: 'Commencer maintenant',
      icone: Icons.arrow_forward_rounded,
      onPressed: onInscription,
    );
    return _Contenu(
      haut: 40,
      child: Apparition(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(40),
          child: Container(
            color: Couleurs.nuit,
            child: Stack(
              children: [
                const Positioned(right: -80, top: -180, child: Lueur(couleur: Color(0x732DD4BF), taille: 460)),
                const Positioned(
                    left: -100, bottom: -200, child: Lueur(couleur: Color(0x38FBBF24), taille: 360, inverse: true)),
                Positioned(
                  right: 40,
                  bottom: -34,
                  child: Text(
                    'صحتك بين يديك',
                    textDirection: TextDirection.rtl,
                    style: t.displayLarge?.copyWith(
                      fontSize: large ? 150 : 90,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      color: Couleurs.menthe.withValues(alpha: 0.09),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: large ? 56 : 28, vertical: large ? 72 : 48),
                  child: large
                      ? Row(children: [Expanded(child: texte), const SizedBox(width: 28), bouton])
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [texte, const SizedBox(height: 28), bouton],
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

class _PiedDePage extends StatelessWidget {
  const _PiedDePage();

  @override
  Widget build(BuildContext context) => _Contenu(
        haut: 40,
        bas: 56,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            const Logo(taille: 30, sousTitre: false),
            Text('© 2026 · Fait en Tunisie · Données hébergées en Europe',
                style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      );
}
