import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:material_ui/material_ui.dart';

import 'role.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Section « 02 / 04 — LES ESPACES » (thème blanc), juste sous le héros.
//
//  • 4 cartes blanches décalées en escalier (desktop), 2 colonnes (tablette),
//    empilées (mobile).
//  • Apparition au défilement : fondu + glissement 40 px + échelle 0,96 → 1,
//    courbe cubic-bezier(0.22, 1, 0.36, 1), 120 ms entre chaque carte.
//  • Les mini-badges de chaque carte « pop » ensuite, l'un après l'autre.
//  • Survol : la carte monte de 6 px et son contour s'illumine.
//  • Chaque bouton appelle [onAcces] avec le rôle (voir accueil_visiteur.dart).
// ─────────────────────────────────────────────────────────────────────────────

const _courbe = Cubic(0.22, 1, 0.36, 1);
const _dureeMs = 2300.0;

abstract final class _C {
  static const fond = Color(0xFFF8FAFC);
  static const bordure = Color(0xFFE2E8F0);
  static const encre = Color(0xFF0F172A);
  static const encreDouce = Color(0xFF64748B);
  static const teal = Color(0xFF0D9488);
  static const or = Color(0xFFD9A21B);
}

/// Progression (0 → 1) d'une phase qui démarre à [debut] ms et dure [duree] ms.
double _phase(double ms, double debut, double duree, [Curve courbe = _courbe]) =>
    courbe.transform(((ms - debut) / duree).clamp(0.0, 1.0).toDouble());

// ───────────────────────────────── Section ─────────────────────────────────

class SectionEspaces extends StatefulWidget {
  const SectionEspaces({super.key, required this.onAcces});

  /// Appelé quand on touche « Accès … » : ouvre la connexion pour ce rôle.
  final void Function(RoleUtilisateur role) onAcces;

  @override
  State<SectionEspaces> createState() => _SectionEspacesState();
}

class _SectionEspacesState extends State<SectionEspaces> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2300),
  );
  ScrollPosition? _position;
  bool _lance = false;
  bool _prevu = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _position?.removeListener(_surDefilement);
    _position = Scrollable.maybeOf(context)?.position;
    _position?.addListener(_surDefilement);
    WidgetsBinding.instance.addPostFrameCallback((_) => _verifier());
  }

  void _surDefilement() {
    if (_prevu || _lance) return;
    _prevu = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prevu = false;
      _verifier();
    });
  }

  /// Lance l'animation (une seule fois) quand le haut de la section est entré
  /// dans l'écran.
  void _verifier() {
    if (_lance || !mounted) return;
    final boite = context.findRenderObject() as RenderBox?;
    if (boite == null || !boite.hasSize) return;
    final haut = boite.localToGlobal(Offset.zero).dy;
    if (haut < MediaQuery.sizeOf(context).height * 0.8) {
      _lance = true;
      _position?.removeListener(_surDefilement);
      _c.forward();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_surDefilement);
    _c.dispose();
    super.dispose();
  }

  Widget _carte(int i) => _CarteEspace(
        spec: _specs[i],
        index: i,
        animation: _c,
        onAcces: widget.onAcces,
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final colonnes = w >= 1000 ? 4 : (w >= 640 ? 2 : 1);
      final rail = w >= 1300;

      final Widget grille;
      if (colonnes == 4) {
        const decalages = [84.0, 56.0, 28.0, 0.0];
        grille = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(child: Padding(padding: EdgeInsets.only(top: decalages[i]), child: _carte(i))),
            ],
          ],
        );
      } else if (colonnes == 2) {
        grille = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Column(children: [_carte(0), const SizedBox(height: 16), _carte(2)])),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 44),
                child: Column(children: [_carte(1), const SizedBox(height: 16), _carte(3)]),
              ),
            ),
          ],
        );
      } else {
        grille = Column(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(height: 16),
              _carte(i),
            ],
          ],
        );
      }

      return Container(
        color: _C.fond,
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _Grille())),
            if (rail) Positioned(left: 28, top: 110, child: _Rail(animation: _c)),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(24, w >= 640 ? 96 : 64, 24, w >= 640 ? 104 : 72),
                  child: Column(
                    children: [
                      _EnTete(animation: _c, largeur: w, afficherRepere: !rail),
                      SizedBox(height: colonnes == 4 ? 32 : 44),
                      grille,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

// ──────────────────────────────── En-tête ────────────────────────────────

class _EnTete extends StatelessWidget {
  const _EnTete({required this.animation, required this.largeur, required this.afficherRepere});
  final Animation<double> animation;
  final double largeur;
  final bool afficherRepere;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final grand = largeur >= 640;
    final titre = t.displaySmall?.copyWith(
      color: _C.encre,
      fontSize: grand ? 46 : 30,
      height: 1.08,
    );
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final e = _phase(animation.value * _dureeMs, 0, 900);
        return Opacity(
          opacity: e,
          child: Transform.translate(
            offset: Offset(0, 28 * (1 - e)),
            child: Column(
              children: [
                if (afficherRepere) ...[
                  const Text(
                    '02 / 04 — LES ESPACES',
                    style: TextStyle(
                        color: _C.encreDouce, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2),
                  ),
                  const SizedBox(height: 18),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F6F3),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: const Color(0xFFC7EAE3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Point(_C.teal, 7),
                      SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          'CONNECTIVITÉ ÉCOSYSTÈME TUNISIEN',
                          style: TextStyle(
                              color: Color(0xFF0F766E),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Un écosystème, ', style: titre),
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (r) => const LinearGradient(
                        colors: [_C.teal, _C.or],
                      ).createShader(r),
                      child: Text('quatre espaces', style: titre?.copyWith(color: Colors.white)),
                    ),
                    Text(' interconnectés', style: titre),
                  ],
                ),
                const SizedBox(height: 18),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Text(
                    'De Tunis à Djerba, chaque acteur de santé dispose de son propre '
                    'terminal intelligent, synchronisé en temps réel.',
                    textAlign: TextAlign.center,
                    style: t.bodyLarge?.copyWith(
                      color: _C.encreDouce,
                      fontSize: grand ? 18 : 16,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Repère vertical à gauche : « 02 / 04 — LES ESPACES », avec un filet qui se remplit.
class _Rail extends StatelessWidget {
  const _Rail({required this.animation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final p = _phase(animation.value * _dureeMs, 0, 1400);
        return Column(
          children: [
            Container(
              width: 2,
              height: 72,
              color: _C.bordure,
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                heightFactor: p,
                child: const ColoredBox(color: _C.teal, child: SizedBox(width: 2)),
              ),
            ),
            const SizedBox(height: 14),
            const RotatedBox(
              quarterTurns: 3,
              child: Text(
                '02 / 04 — LES ESPACES',
                style: TextStyle(
                    color: _C.encreDouce, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2.2),
              ),
            ),
            const SizedBox(height: 14),
            Container(width: 2, height: 72, color: _C.bordure),
          ],
        );
      },
    );
  }
}

/// Quadrillage très discret, estompé en haut et en bas pour se fondre dans la page.
class _Grille extends CustomPainter {
  const _Grille();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x0E0F172A)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 44) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 44) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
    Shader fondu(double debut, double fin, bool haut) => LinearGradient(
          begin: haut ? Alignment.topCenter : Alignment.bottomCenter,
          end: haut ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [_C.fond, Color(0x00F8FAFC)],
        ).createShader(Rect.fromLTWH(0, debut, size.width, fin - debut));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 200), Paint()..shader = fondu(0, 200, true));
    canvas.drawRect(Rect.fromLTWH(0, size.height - 160, size.width, 160),
        Paint()..shader = fondu(size.height - 160, size.height, false));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ───────────────────────────────── Données ─────────────────────────────────

class _Ctx {
  const _Ctx({
    required this.accent,
    required this.fonce,
    required this.pop,
    required this.carte,
  });
  final Color accent;
  final Color fonce;

  /// Enveloppe un mini-badge pour son apparition « pop » (j = ordre d'arrivée).
  final Widget Function(int j, Widget child) pop;

  /// Progression 0 → 1 du tracé de la mini-carte.
  final double carte;

  /// Badge posé à sa place : il apparaît en « pop », puis reste fixe.
  Widget pose(int j, Widget child) => pop(j, child);
}

class _Spec {
  const _Spec({
    required this.role,
    required this.label,
    required this.titre,
    required this.icone,
    required this.accent,
    required this.fonce,
    required this.cta,
    required this.mockup,
  });
  final RoleUtilisateur role;
  final String label;
  final String titre;
  final IconData icone;
  final Color accent;
  final Color fonce;
  final String cta;
  final Widget Function(_Ctx) mockup;
}

final _specs = <_Spec>[
  _Spec(
    role: RoleUtilisateur.client,
    label: '01 — ESPACE PATIENT',
    titre: 'Patient & Famille',
    icone: Icons.person_rounded,
    accent: const Color(0xFF0D9488),
    fonce: const Color(0xFF0F766E),
    cta: 'Accès Patient',
    mockup: _mockPatient,
  ),
  _Spec(
    role: RoleUtilisateur.pharmacien,
    label: '02 — ESPACE PHARMACIE',
    titre: 'Pharmacie & Officine',
    icone: Icons.local_pharmacy_rounded,
    accent: const Color(0xFF16A34A),
    fonce: const Color(0xFF15803D),
    cta: 'Accès Officine',
    mockup: _mockPharmacie,
  ),
  _Spec(
    role: RoleUtilisateur.medecin,
    label: '03 — ESPACE MÉDECIN',
    titre: 'Cabinet & Médecine',
    icone: Icons.medical_services_rounded,
    accent: const Color(0xFF2563EB),
    fonce: const Color(0xFF1D4ED8),
    cta: 'Accès Cabinet',
    mockup: _mockMedecin,
  ),
  _Spec(
    role: RoleUtilisateur.infirmier,
    label: '04 — ESPACE INFIRMIER',
    titre: 'Soins à Domicile',
    icone: Icons.vaccines_rounded,
    accent: const Color(0xFF8B5CF6),
    fonce: const Color(0xFF6D28D9),
    cta: 'Accès Infirmier',
    mockup: _mockInfirmier,
  ),
];

// ────────────────────────────────── Carte ──────────────────────────────────

class _CarteEspace extends StatefulWidget {
  const _CarteEspace({
    required this.spec,
    required this.index,
    required this.animation,
    required this.onAcces,
  });
  final _Spec spec;
  final int index;
  final Animation<double> animation;
  final void Function(RoleUtilisateur) onAcces;

  @override
  State<_CarteEspace> createState() => _CarteEspaceState();
}

class _CarteEspaceState extends State<_CarteEspace> {
  bool _survol = false;
  Offset _incl = Offset.zero;

  void _suivre(PointerHoverEvent e) {
    final taille = context.size;
    if (taille == null || taille.isEmpty) return;
    setState(() => _incl = Offset(
          (e.localPosition.dx / taille.width * 2 - 1).clamp(-1.0, 1.0),
          (e.localPosition.dy / taille.height * 2 - 1).clamp(-1.0, 1.0),
        ));
  }

  /// Inclinaison 3D qui suit la souris, et légère montée au survol.
  Matrix4 get _matrice => Matrix4.translationValues(0, _survol ? -8 : 0, 0)
    ..setEntry(3, 2, 0.0011)
    ..rotateX(-_incl.dy * 0.08)
    ..rotateY(_incl.dx * 0.10);

  @override
  Widget build(BuildContext context) {
    final s = widget.spec;
    final t = Theme.of(context).textTheme;
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final ms = widget.animation.value * _dureeMs;
        final base = 150.0 + widget.index * 120; // 120 ms entre deux cartes
        final e = _phase(ms, base, 1000);

        Widget pop(int j, Widget child) {
          final v = _phase(ms, base + 500 + j * 110, 520, Curves.easeOutBack);
          return Opacity(
            opacity: v.clamp(0.0, 1.0).toDouble(),
            child: Transform.scale(scale: 0.85 + 0.15 * v, alignment: Alignment.centerLeft, child: child),
          );
        }

        final ctx = _Ctx(
          accent: s.accent,
          fonce: s.fonce,
          pop: pop,
          carte: _phase(ms, base + 650, 1200, Curves.easeInOut),
        );

        return Opacity(
          opacity: e,
          child: Transform.translate(
            offset: Offset(0, 40 * (1 - e)),
            child: Transform.scale(
              scale: 0.96 + 0.04 * e,
              child: MouseRegion(
                onEnter: (_) => setState(() => _survol = true),
                onHover: _suivre,
                onExit: (_) => setState(() {
                  _survol = false;
                  _incl = Offset.zero;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: _courbe,
                  transform: _matrice,
                  transformAlignment: Alignment.center,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _survol ? s.accent.withValues(alpha: 0.55) : _C.bordure,
                    ),
                    boxShadow: [
                      const BoxShadow(
                          color: Color(0x140F172A), blurRadius: 40, spreadRadius: -12, offset: Offset(0, 22)),
                      const BoxShadow(color: Color(0x0A0F172A), blurRadius: 6, offset: Offset(0, 2)),
                      if (_survol)
                        BoxShadow(
                            color: s.accent.withValues(alpha: 0.26),
                            blurRadius: 36,
                            spreadRadius: -10,
                            offset: const Offset(0, 14)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: s.fonce, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.3),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: s.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(s.icone, size: 17, color: s.accent),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(s.titre,
                          style: t.headlineSmall?.copyWith(fontSize: 21, color: _C.encre, height: 1.15)),
                      const SizedBox(height: 16),
                      SizedBox(height: _hauteurScene, child: s.mockup(ctx)),
                      const SizedBox(height: 18),
                      _BoutonAcces(
                        libelle: s.cta,
                        accent: s.accent,
                        fonce: s.fonce,
                        onPressed: () => widget.onAcces(s.role),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoutonAcces extends StatefulWidget {
  const _BoutonAcces({
    required this.libelle,
    required this.accent,
    required this.fonce,
    required this.onPressed,
  });
  final String libelle;
  final Color accent;
  final Color fonce;
  final VoidCallback onPressed;

  @override
  State<_BoutonAcces> createState() => _BoutonAccesState();
}

class _BoutonAccesState extends State<_BoutonAcces> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 48,
            decoration: BoxDecoration(
              color: _survol ? widget.fonce : widget.accent,
              borderRadius: BorderRadius.circular(100),
              boxShadow: [
                BoxShadow(
                  color: widget.accent.withValues(alpha: _survol ? 0.4 : 0.18),
                  blurRadius: 22,
                  spreadRadius: -8,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(widget.libelle,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
                const SizedBox(width: 8),
                AnimatedSlide(
                  duration: const Duration(milliseconds: 220),
                  offset: Offset(_survol ? 0.3 : 0, 0),
                  child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );
}

// ─────────────────────────────── Mini-maquettes ───────────────────────────────

const _titreMini = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _C.encre);
const _sousMini = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: _C.encreDouce);

const _hauteurScene = 226.0;

Widget _avatar(_Ctx x, String lettre) => Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [x.accent, x.fonce]),
        shape: BoxShape.circle,
      ),
      child: Text(lettre, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
    );

Widget _mockPatient(_Ctx x) => LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w * 0.14,
            right: 0,
            top: 4,
            child: x.pose(
              0,
              _Fenetre(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _avatar(x, 'S'),
                        const SizedBox(width: 9),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sonia B.', style: _titreMini),
                            Text('Monastir', style: _sousMini),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 120),
                    Row(
                      children: [
                        _IconeCarree(Icons.folder_shared_rounded, x.fonce),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Dossier Médical', maxLines: 1, overflow: TextOverflow.ellipsis, style: _titreMini),
                              Text('partagé', maxLines: 1, overflow: TextOverflow.ellipsis, style: _sousMini),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: _C.encreDouce),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -12,
            top: 54,
            child: x.pose(
              1,
              _Puce(
                icone: Icons.local_pharmacy_rounded,
                couleur: x.accent,
                texte: 'Pharmacie de garde',
                suite: 'Réservé',
                sous: '(1 boîte, FEFO)',
                largeurMax: w * 0.92,
              ),
            ),
          ),
          Positioned(
            left: -12,
            top: 108,
            child: x.pose(
              2,
              _Puce(
                icone: Icons.medication_rounded,
                couleur: const Color(0xFF16A34A),
                texte: 'Doliprane 1000mg',
                suite: 'Dispo',
                fin: const _PointVert(),
                largeurMax: w * 0.92,
              ),
            ),
          ),
        ],
      );
    });

Widget _mockPharmacie(_Ctx x) => LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w * 0.10,
            right: w * 0.02,
            top: 4,
            child: x.pose(
              0,
              _Fenetre(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.inventory_2_rounded, size: 14, color: x.fonce),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text('Stock par lots (FEFO)',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: _titreMini),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text('Vente de caisse', style: _sousMini),
                    const Text('#8841', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _C.encre)),
                    const SizedBox(height: 8),
                    Container(
                      height: 6,
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(color: _C.bordure, borderRadius: BorderRadius.circular(3)),
                      child: FractionallySizedBox(
                        widthFactor: 0.25 + 0.45 * x.carte,
                        child: Container(
                          decoration: BoxDecoration(color: x.accent, borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 72),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -12,
            top: 48,
            child: x.pose(
              1,
              _Puce(
                icone: Icons.sync_alt_rounded,
                couleur: x.accent,
                texte: 'Caisse',
                suite: 'Connectée',
                sous: '(Monastir Ville)',
                largeurMax: w * 0.8,
              ),
            ),
          ),
          Positioned(
            left: -12,
            top: 112,
            child: x.pose(
              2,
              _Puce(
                icone: Icons.medication_liquid_rounded,
                couleur: x.fonce,
                teinte: false,
                texte: 'Médicament lot',
                sous: 'Lot #20412 — Exp: 12/2026',
                largeurMax: w * 0.92,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 190,
            child: Center(
              child: x.pose(3, const _PetitePilule('3 Réservations en attente')),
            ),
          ),
        ],
      );
    });

Widget _ligneAgenda(String heure, Widget contenu) => Row(
      children: [
        SizedBox(width: 34, child: Text(heure, style: _sousMini)),
        Expanded(child: contenu),
      ],
    );

Widget _mockMedecin(_Ctx x) => LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final vide = Container(height: 1, color: _C.bordure);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w * 0.04,
            right: w * 0.08,
            top: 4,
            child: x.pose(
              0,
              _Fenetre(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.calendar_month_rounded, size: 14, color: x.fonce),
                        const SizedBox(width: 6),
                        const Text('Agenda', style: _titreMini),
                        const Spacer(),
                        const Text("Aujourd'hui", style: _sousMini),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _ligneAgenda(
                      '14:30',
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                        decoration: BoxDecoration(
                          color: x.accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border(left: BorderSide(color: x.accent, width: 2.5)),
                        ),
                        child: Text('Consultation Dr. Trabelsi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: x.fonce)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ligneAgenda('13:30', vide),
                    const SizedBox(height: 14),
                    _ligneAgenda('16:30', vide),
                    const SizedBox(height: 14),
                    Container(height: 1, color: _C.bordure),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _avatar(x, 'K'),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Histoire patient', maxLines: 1, overflow: TextOverflow.ellipsis, style: _titreMini),
                              Text('Historique partagé', maxLines: 1, overflow: TextOverflow.ellipsis, style: _sousMini),
                            ],
                          ),
                        ),
                        Icon(Icons.monitor_heart_rounded, size: 17, color: x.accent),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -14,
            top: 82,
            child: x.pose(
              1,
              _Puce(
                icone: Icons.event_available_rounded,
                couleur: x.accent,
                texte: 'Demande de RDV',
                suite: 'Confirmer',
                largeurMax: w * 0.92,
              ),
            ),
          ),
        ],
      );
    });

Widget _mockInfirmier(_Ctx x) => LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w * 0.12,
            right: 0,
            top: 4,
            child: x.pose(
              0,
              _Fenetre(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
                      child: Row(
                        children: [
                          Icon(Icons.place_rounded, size: 14, color: x.fonce),
                          const SizedBox(width: 5),
                          const Expanded(
                            child: Text('Tournée Monastir / Skanes',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: _titreMini),
                          ),
                        ],
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: SizedBox(
                        height: 80,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(painter: _MiniCarte(x.carte, x.accent)),
                            const Positioned(left: 6, bottom: 4, child: _EtiquetteCarte('Monastir')),
                            const Positioned(right: 6, top: 4, child: _EtiquetteCarte('Skanes')),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -12,
            top: 88,
            child: x.pose(
              1,
              _Puce(
                icone: Icons.bloodtype_rounded,
                couleur: const Color(0xFFDC2626),
                texte: 'Prise de sang',
                suite: '17:00',
                largeurMax: w * 0.9,
              ),
            ),
          ),
          Positioned(
            left: w * 0.14,
            top: 142,
            child: x.pose(
              2,
              _Puce(
                icone: Icons.verified_rounded,
                couleur: const Color(0xFF16A34A),
                teinte: false,
                texte: 'Ordonnance papier vérifiée',
                fin: const Icon(Icons.check_rounded, size: 13, color: Color(0xFF16A34A)),
                largeurMax: w * 0.86,
              ),
            ),
          ),
          Positioned(
            left: w * 0.14,
            top: 192,
            child: x.pose(3, const _PetitePilule("2 Visites aujourd'hui")),
          ),
        ],
      );
    });

// ───────────────────────────────── Petits éléments ─────────────────────────────────

/// Petite fenêtre d'application (le « fond » de chaque scène).
class _Fenetre extends StatelessWidget {
  const _Fenetre({required this.child, this.padding = const EdgeInsets.all(10)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _C.bordure),
          boxShadow: const [
            BoxShadow(color: Color(0x140F172A), blurRadius: 26, spreadRadius: -8, offset: Offset(0, 14)),
          ],
        ),
        child: child,
      );
}

/// Badge posé à cheval sur la fenêtre, avec une ombre teintée.
class _Puce extends StatelessWidget {
  const _Puce({
    required this.icone,
    required this.couleur,
    required this.texte,
    this.suite,
    this.sous,
    this.fin,
    this.teinte = true,
    this.largeurMax = 210,
  });
  final IconData icone;
  final Color couleur;
  final String texte;
  final String? suite;
  final String? sous;
  final Widget? fin;
  final bool teinte;
  final double largeurMax;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: largeurMax),
        child: Container(
          padding: const EdgeInsets.fromLTRB(7, 7, 10, 7),
          decoration: BoxDecoration(
            color: teinte ? Color.alphaBlend(couleur.withValues(alpha: 0.09), Colors.white) : Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: teinte ? couleur.withValues(alpha: 0.34) : _C.bordure),
            boxShadow: [
              BoxShadow(
                  color: couleur.withValues(alpha: 0.20), blurRadius: 22, spreadRadius: -6, offset: const Offset(0, 12)),
              const BoxShadow(color: Color(0x0F0F172A), blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: couleur.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icone, size: 13, color: couleur),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: texte,
                        children: [
                          if (suite != null)
                            TextSpan(text: ' • $suite', style: TextStyle(color: couleur)),
                        ],
                      ),
                      style: const TextStyle(
                          fontSize: 10.8, fontWeight: FontWeight.w700, height: 1.25, color: _C.encre),
                    ),
                    if (sous != null) Text(sous!, style: _sousMini),
                  ],
                ),
              ),
              if (fin != null) ...[const SizedBox(width: 6), fin!],
            ],
          ),
        ),
      );
}

class _PetitePilule extends StatelessWidget {
  const _PetitePilule(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: _C.bordure),
          boxShadow: const [BoxShadow(color: Color(0x0F0F172A), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule_rounded, size: 12, color: _C.encreDouce),
            const SizedBox(width: 5),
            Text(texte,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _C.encreDouce)),
          ],
        ),
      );
}

class _IconeCarree extends StatelessWidget {
  const _IconeCarree(this.icone, this.couleur);
  final IconData icone;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: couleur.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icone, size: 14, color: couleur),
      );
}

class _Point extends StatelessWidget {
  const _Point(this.couleur, this.taille);
  final Color couleur;
  final double taille;

  @override
  Widget build(BuildContext context) => Container(
        width: taille,
        height: taille,
        decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
      );
}

class _PointVert extends StatelessWidget {
  const _PointVert();

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Color(0xFF22C55E),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x5922C55E), blurRadius: 0, spreadRadius: 3)],
        ),
      );
}

class _EtiquetteCarte extends StatelessWidget {
  const _EtiquetteCarte(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(texte,
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: _C.encreDouce)),
      );
}

/// Mini-carte stylisée : routes, mer, et itinéraire qui se trace de Monastir à Skanes.
class _MiniCarte extends CustomPainter {
  const _MiniCarte(this.t, this.couleur);
  final double t;
  final Color couleur;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEEF2F7));

    // Mer en bas.
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.88)
        ..quadraticBezierTo(w * 0.5, h * 0.66, w, h * 0.84)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = const Color(0xFFDBEAFE),
    );

    // Routes.
    final route = Paint()
      ..color = Colors.white
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, h * 0.30), Offset(w, h * 0.46), route);
    canvas.drawLine(Offset(w * 0.28, 0), Offset(w * 0.40, h), route);
    canvas.drawLine(Offset(w * 0.74, 0), Offset(w * 0.62, h), route);

    // Itinéraire.
    final chemin = Path()
      ..moveTo(w * 0.10, h * 0.72)
      ..cubicTo(w * 0.30, h * 0.15, w * 0.50, h * 0.85, w * 0.68, h * 0.42)
      ..lineTo(w * 0.90, h * 0.28);
    final trait = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in chemin.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), trait);
    }

    // Départ (toujours visible) et arrivée (quand le tracé est fini).
    final depart = Offset(w * 0.10, h * 0.72);
    canvas.drawCircle(depart, 6, Paint()..color = Colors.white);
    canvas.drawCircle(
        depart,
        6,
        Paint()
          ..color = couleur
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    if (t > 0.96) {
      final arrivee = Offset(w * 0.90, h * 0.28);
      canvas.drawCircle(arrivee, 8, Paint()..color = Colors.white);
      canvas.drawCircle(arrivee, 5, Paint()..color = couleur);
    }
  }

  @override
  bool shouldRepaint(_MiniCarte old) => old.t != t || old.couleur != couleur;
}