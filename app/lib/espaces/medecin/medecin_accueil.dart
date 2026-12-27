
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/logo_sa7tik.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/profil_service.dart';
import 'accueil_page.dart';
import 'disponibilites_page.dart';
import 'notifications_page.dart';
import 'rendez_vous_page.dart';
import 'profil_page.dart';
class _Onglet {
  const _Onglet(this.titre, this.sousTitre, this.icone, this.iconeActive);

  final String titre;
  final String sousTitre;
  final IconData icone;
  final IconData iconeActive;
}

const _onglets = [
  _Onglet(
    'Accueil',
    "Vue d'ensemble de votre activité",
    Icons.space_dashboard_outlined,
    Icons.space_dashboard,
  ),
  _Onglet(
    'Rendez-vous',
    'Demandes et consultations',
    Icons.calendar_month_outlined,
    Icons.calendar_month,
  ),
  _Onglet(
    'Disponibilités',
    'Horaires de travail et absences',
    Icons.event_available_outlined,
    Icons.event_available,
  ),
  _Onglet(
    'Notifications',
    'Alertes et rappels',
    Icons.notifications_none,
    Icons.notifications,
  ),
  _Onglet(
    'Profil',
    'Vos informations professionnelles',
    Icons.person_outline,
    Icons.person,
  ),
];

/// Cadre de l'espace médecin : navigation, en-tête et pages.
class MedecinAccueil extends StatefulWidget {
  const MedecinAccueil({super.key});

  @override
  State<MedecinAccueil> createState() => _MedecinAccueilState();
}

class _MedecinAccueilState extends State<MedecinAccueil> {
  int _i = 0;

  final _pc = PageController();

  ProfilBase? _profil;
  bool? _dispo;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();

    _chargerProfil();
    _chargerDispo();

    // Actualiser la disponibilité et le compteur des notifications
    // toutes les 60 secondes.
    _minuteur = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        _chargerDispo();
        rafraichirNonLues();
      },
    );

    // Charger le nombre de notifications non lues dès l'ouverture.
    rafraichirNonLues();
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _pc.dispose();
    super.dispose();
  }

  Future<void> _chargerProfil() async {
    try {
      final p = await lireMonProfil();

      if (mounted) {
        setState(() => _profil = p);
      }
    } catch (_) {
      // Le nom reste « Docteur » si le profil n'est pas chargé.
    }
  }

  /// « Disponible » = dans une plage de travail à cet instant,
  /// hors absence.
  Future<void> _chargerDispo() async {
    try {
      final r = await supabase.rpc('professionnels_disponibles');

      final utilisateur = supabase.auth.currentUser;

      if (utilisateur == null) return;

      var d = false;

      for (final e in (r as List)) {
        final m = Map<String, dynamic>.from(e as Map);

        if (m['id'].toString() == utilisateur.id) {
          d = m['disponible'] == true;
        }
      }

      if (mounted) {
        setState(() => _dispo = d);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _dispo = null);
      }
    }
  }

  void _aller(int i) {
    setState(() => _i = i);

    _pc.animateToPage(
      i,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _deconnecter() async {
    await supabase.auth.signOut();
  }

  String get _initiales {
    final p = _profil;

    if (p == null) return 'Dr';

    final a = p.prenom.isEmpty ? '' : p.prenom[0];
    final b = p.nom.isEmpty ? '' : p.nom[0];

    final s = '$a$b'.toUpperCase();

    return s.isEmpty ? 'Dr' : s;
  }

  /// Icône d'un onglet.
  /// L'onglet Notifications affiche une pastille avec le nombre de non lues.
  Widget _icone(_Onglet o, bool actif, int index) {
    final icone = Icon(
      actif ? o.iconeActive : o.icone,
      color: actif ? Pal.b5 : Pal.gris,
    );

    if (index != 3) return icone;

    return ValueListenableBuilder<int>(
      valueListenable: notificationsNonLues,
      builder: (context, n, _) {
        return Badge(
          isLabelVisible: n > 0,
          label: Text(n > 99 ? '99+' : '$n'),
          backgroundColor: Pal.rouge,
          child: icone,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.fond,
      body: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;

         final pages = PageView(
  controller: _pc,
  physics: const NeverScrollableScrollPhysics(),
  children: [
    PageAccueilMedecin(onAller: _aller),
    const PageRendezVous(),
    const PageDisponibilites(),
    PageNotifications(onAller: _aller),
    const PageProfil(),
  ],
);

          // Version ordinateur / tablette.
          if (w >= 700) {
            return Row(
              children: [
                _Barre(
                  compact: w < 1100,
                  index: _i,
                  onTap: _aller,
                  onDeconnexion: _deconnecter,
                ),
                Expanded(
                  child: Column(
                    children: [
                      _enTete(large: true),
                      Expanded(child: pages),
                    ],
                  ),
                ),
              ],
            );
          }

          // Version mobile.
          return Column(
            children: [
              SafeArea(
                bottom: false,
                child: _enTete(large: false),
              ),
              Expanded(child: pages),
              NavigationBar(
                selectedIndex: _i,
                onDestinationSelected: _aller,
                height: 68,
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                indicatorColor: Pal.b0,
                labelTextStyle:
                    WidgetStateProperty.resolveWith((s) => TextStyle(
                          fontSize: 11,
                          fontWeight: s.contains(WidgetState.selected)
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: s.contains(WidgetState.selected)
                              ? Pal.b6
                              : Pal.gris,
                        )),
                destinations: [
                  for (var i = 0; i < _onglets.length; i++)
                    NavigationDestination(
                      icon: _icone(_onglets[i], false, i),
                      selectedIcon: _icone(_onglets[i], true, i),
                      label: _onglets[i].titre,
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------- Barre du haut ----------

  Widget _enTete({required bool large}) {
    final o = _onglets[_i];

    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: large ? 24 : 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Pal.b0),
        ),
      ),
      child: Row(
        children: [
          if (!large) ...[
            const LogoSa7tik(taille: 34, seulIcone: true),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.titre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: large ? 20 : 17,
                    fontWeight: FontWeight.w700,
                    color: Pal.b8,
                  ),
                ),
                if (large)
                  Text(
                    o.sousTitre,
                    style: const TextStyle(
                      color: Pal.gris,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          _chipDispo(),
          const SizedBox(width: 10),
          if (large)
            ValueListenableBuilder<int>(
              valueListenable: notificationsNonLues,
              builder: (context, n, _) {
                return IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => _aller(3),
                  icon: Badge(
                    isLabelVisible: n > 0,
                    label: Text(n > 99 ? '99+' : '$n'),
                    backgroundColor: Pal.rouge,
                    child: const Icon(
                      Icons.notifications_none,
                      color: Pal.b5,
                    ),
                  ),
                );
              },
            ),
          const SizedBox(width: 4),
          _menuUtilisateur(large),
        ],
      ),
    );
  }

  Widget _chipDispo() {
    final d = _dispo;

    if (d == null) return const SizedBox.shrink();

    return Tooltip(
      message:
          'Calculé à partir de vos horaires de travail et de vos absences',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: d
              ? const Color(0xFFE3F6EC)
              : const Color(0xFFE8EEF2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: d
                    ? const Color(0xFF2E9E5B)
                    : Pal.gris,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              d ? 'Disponible' : 'Hors horaires',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: d
                    ? const Color(0xFF1F7A45)
                    : Pal.gris,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuUtilisateur(bool large) {
    final nom = _profil == null
        ? 'Docteur'
        : 'Dr ${_profil!.nom}';

    return PopupMenuButton<String>(
      tooltip: 'Mon compte',
      offset: const Offset(0, 50),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      onSelected: (v) {
        if (v == 'profil') _aller(4);
        if (v == 'sortie') _deconnecter();
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'profil',
          child: Row(
            children: [
              Icon(Icons.person_outline, color: Pal.b5),
              SizedBox(width: 10),
              Text('Mon profil'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'sortie',
          child: Row(
            children: [
              Icon(Icons.logout, color: Pal.rouge),
              SizedBox(width: 10),
              Text('Déconnexion'),
            ],
          ),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Pal.b0,
            child: Text(
              _initiales,
              style: const TextStyle(
                color: Pal.b5,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          if (large) ...[
            const SizedBox(width: 8),
            Text(
              nom,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Pal.b8,
              ),
            ),
            const Icon(Icons.expand_more, color: Pal.gris),
          ],
        ],
      ),
    );
  }
}

// ---------- Barre latérale ----------

class _Barre extends StatelessWidget {
  const _Barre({
    required this.compact,
    required this.index,
    required this.onTap,
    required this.onDeconnexion,
  });

  final bool compact;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onDeconnexion;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compact ? 88 : 264,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Pal.b4, Pal.b6, Pal.b7],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: compact
                  ? const LogoSa7tik(
                      taille: 40,
                      clair: true,
                      seulIcone: true,
                    )
                  : const Align(
                      alignment: Alignment.centerLeft,
                      child: LogoSa7tik(
                        taille: 44,
                        clair: true,
                        arabe: true,
                      ),
                    ),
            ),
            const SizedBox(height: 30),
            for (var i = 0; i < _onglets.length; i++)
              _ItemMenu(
                icone: index == i
                    ? _onglets[i].iconeActive
                    : _onglets[i].icone,
                titre: _onglets[i].titre,
                actif: index == i,
                compact: compact,
                badge: i == 3,
                onTap: () => onTap(i),
              ),
            const Spacer(),
            _ItemMenu(
              icone: Icons.logout,
              titre: 'Déconnexion',
              actif: false,
              compact: compact,
              onTap: onDeconnexion,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _ItemMenu extends StatefulWidget {
  const _ItemMenu({
    required this.icone,
    required this.titre,
    required this.actif,
    required this.compact,
    required this.onTap,
    this.badge = false,
  });

  final IconData icone;
  final String titre;
  final bool actif;
  final bool compact;
  final bool badge;
  final VoidCallback onTap;

  @override
  State<_ItemMenu> createState() => _EtatItem();
}

class _EtatItem extends State<_ItemMenu> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    Widget icone = Icon(
      widget.icone,
      color: Colors.white,
      size: 24,
    );

    if (widget.badge) {
      icone = ValueListenableBuilder<int>(
        valueListenable: notificationsNonLues,
        builder: (context, n, child) {
          return Badge(
            isLabelVisible: n > 0,
            label: Text(n > 99 ? '99+' : '$n'),
            backgroundColor: Pal.rouge,
            child: child,
          );
        },
        child: icone,
      );
    }

    final contenu = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      margin: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 3,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 0 : 16,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: widget.actif
            ? Colors.white.withValues(alpha: 0.20)
            : (_survol
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.transparent),
        borderRadius: BorderRadius.circular(14),
      ),
      child: widget.compact
          ? Center(child: icone)
          : Row(
              children: [
                icone,
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    widget.titre,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: widget.actif
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: widget.compact
            ? Tooltip(
                message: widget.titre,
                child: contenu,
              )
            : contenu,
      ),
    );
  }
}

/// Page provisoire de l'onglet Profil.
class _PageBientot extends StatelessWidget {
  const _PageBientot({
    required this.icone,
    required this.titre,
    required this.intro,
    required this.points,
  });

  final IconData icone;
  final String titre;
  final String intro;
  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Pal.fond,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Apparition(
                rang: 0,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              color: Pal.b0,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              icone,
                              color: Pal.b5,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titre,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: Pal.b8,
                                  ),
                                ),
                                Text(
                                  intro,
                                  style: const TextStyle(color: Pal.gris),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBF1DC),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'En construction',
                          style: TextStyle(
                            color: Pal.orange,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (var i = 0; i < points.length; i++)
                        Apparition(
                          rang: i + 1,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.check_circle_outline,
                                  size: 20,
                                  color: Pal.b3,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    points[i],
                                    style: const TextStyle(color: Pal.b7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
