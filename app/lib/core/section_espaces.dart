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
  const _Ctx({required this.accent, required this.fonce, required this.pop, required this.carte});
  final Color accent;
  final Color fonce;

  /// Enveloppe un mini-badge pour son apparition « pop » (j = ordre d'arrivée).
  final Widget Function(int j, Widget child) pop;

  /// Progression 0 → 1 du tracé de la mini-carte.
  final double carte;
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
                onExit: (_) => setState(() => _survol = false),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: _courbe,
                  transform: Matrix4.translationValues(0, _survol ? -6 : 0, 0),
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
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _C.fond,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _C.bordure),
                        ),
                        child: s.mockup(ctx),
                      ),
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

const _gap = SizedBox(height: 8);

Widget _mockPatient(_Ctx x) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        x.pop(
          0,
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [x.accent, x.fonce]),
                  shape: BoxShape.circle,
                ),
                child: const Text('S', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sonia B.', style: _titreMini),
                  SizedBox(height: 1),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.place_rounded, size: 11, color: _C.encreDouce),
                      SizedBox(width: 2),
                      Text('Monastir', style: _sousMini),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        x.pop(
          1,
          _Pastille(
            icone: Icons.local_pharmacy_rounded,
            couleur: x.accent,
            texte: 'Pharmacie de garde • Réservé (1 boîte, FEFO)',
          ),
        ),
        _gap,
        x.pop(
          2,
          const _Pastille(
            icone: Icons.medication_rounded,
            couleur: Color(0xFF16A34A),
            texte: 'Doliprane 1000mg • Dispo',
            fin: _PointVert(),
          ),
        ),
        _gap,
        x.pop(
          3,
          _Pastille(
            icone: Icons.folder_shared_rounded,
            couleur: x.fonce,
            texte: 'Dossier Médical partagé',
            fin: const Icon(Icons.chevron_right_rounded, size: 18, color: _C.encreDouce),
          ),
        ),
      ],
    );

Widget _mockPharmacie(_Ctx x) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        x.pop(
          0,
          Row(
            children: [
              Icon(Icons.inventory_2_rounded, size: 15, color: x.fonce),
              const SizedBox(width: 7),
              const Expanded(child: Text('Stock par lots (FEFO)', style: _titreMini)),
            ],
          ),
        ),
        _gap,
        x.pop(
          1,
          _Pastille(
            icone: Icons.point_of_sale_rounded,
            couleur: x.accent,
            texte: 'Caisse • Connectée (Monastir Ville)',
            fin: const _PointVert(),
          ),
        ),
        _gap,
        x.pop(
          2,
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.bordure),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Médicament lot', style: _sousMini),
                      SizedBox(height: 2),
                      Text('Lot #20412', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('Exp: 12/2026',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
                ),
              ],
            ),
          ),
        ),
        _gap,
        x.pop(3, _Compteur(valeur: '3', texte: 'Réservations en attente', couleur: x.accent)),
      ],
    );

Widget _mockMedecin(_Ctx x) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        x.pop(
          0,
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.bordure),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, size: 15, color: x.fonce),
                    const SizedBox(width: 7),
                    const Text('Agenda', style: _titreMini),
                    const Spacer(),
                    const Text("Aujourd'hui", style: _sousMini),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 38,
                  child: Row(
                    children: [
                      Container(
                        width: 3,
                        decoration: BoxDecoration(color: x.accent, borderRadius: BorderRadius.circular(3)),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('14:30', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                            SizedBox(height: 2),
                            Text('Consultation • Dr. Trabelsi', style: _sousMini, maxLines: 1),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _gap,
        x.pop(
          1,
          _Pastille(
            icone: Icons.event_available_rounded,
            couleur: x.accent,
            texte: 'Demande de RDV',
            fin: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: x.accent, borderRadius: BorderRadius.circular(100)),
              child: const Text('Confirmer',
                  style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        _gap,
        x.pop(
          2,
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.bordure),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: x.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.description_rounded, size: 15, color: x.accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Histoire patient', style: _titreMini),
                      const SizedBox(height: 6),
                      _Squelette(largeur: 90),
                      const SizedBox(height: 4),
                      _Squelette(largeur: 56),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

Widget _mockInfirmier(_Ctx x) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        x.pop(
          0,
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.bordure),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
                  child: Row(
                    children: [
                      Icon(Icons.map_rounded, size: 14, color: x.fonce),
                      const SizedBox(width: 6),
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
                    height: 84,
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
        _gap,
        x.pop(
          1,
          _Pastille(icone: Icons.water_drop_rounded, couleur: x.accent, texte: 'Prise de sang • 17:00'),
        ),
        _gap,
        x.pop(
          2,
          const _Pastille(
            icone: Icons.verified_rounded,
            couleur: Color(0xFF16A34A),
            texte: 'Ordonnance papier vérifiée ✓',
          ),
        ),
        _gap,
        x.pop(3, _Compteur(valeur: '2', texte: "Visites aujourd'hui", couleur: x.accent)),
      ],
    );

// ───────────────────────────────── Petits éléments ─────────────────────────────────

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

class _Pastille extends StatelessWidget {
  const _Pastille({required this.icone, required this.couleur, required this.texte, this.fin});
  final IconData icone;
  final Color couleur;
  final String texte;
  final Widget? fin;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _C.bordure),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: couleur.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icone, size: 14, color: couleur),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texte,
                style: const TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.3, color: _C.encre),
              ),
            ),
            if (fin != null) ...[const SizedBox(width: 6), fin!],
          ],
        ),
      );
}

class _Compteur extends StatelessWidget {
  const _Compteur({required this.valeur, required this.texte, required this.couleur});
  final String valeur;
  final String texte;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
        decoration: BoxDecoration(
          color: couleur.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: couleur.withValues(alpha: 0.22)),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
              child: Text(valeur,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(texte,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _C.encre)),
            ),
          ],
        ),
      );
}

class _Squelette extends StatelessWidget {
  const _Squelette({required this.largeur});
  final double largeur;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: largeur,
          height: 6,
          decoration: BoxDecoration(color: _C.bordure, borderRadius: BorderRadius.circular(3)),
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