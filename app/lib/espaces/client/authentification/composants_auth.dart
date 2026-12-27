import '../../../core/message_elegant.dart';
import 'package:material_ui/material_ui.dart';

// ---------- Couleurs et assets partagés par les pages d'authentification ----------

const Color authBleu = Color(0xFF0B3A8C);
const Color authBleuFonce = Color(0xFF0A2A66);
const Color authBleuVif = Color(0xFF2F7BD6);
const Color authBordure = Color(0xFFC9D8F0);
const Color authOrange = Color(0xFFFFA800);
const Color authOrangeFonce = Color(0xFFF59300);

// Images optionnelles (assets/images/, déclarées dans pubspec.yaml).
// Sans elles, des illustrations de remplacement s'affichent.
const String authAssetLogo = 'assets/images/logo_sa7tik.png';
const String authAssetHero = 'assets/images/login_hero.png';

/// Champ arrondi identique à la page de connexion.
InputDecoration champAuth(String hint, IconData icone, {Widget? suffixe}) {
  OutlineInputBorder bordure(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: c, width: 1.2),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF7B8CA8), fontSize: 16),
    prefixIcon: Icon(icone, color: authBleuFonce, size: 26),
    suffixIcon: suffixe,
    filled: true,
    fillColor: const Color(0xFFF1F6FE),
    contentPadding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
    border: bordure(authBordure),
    enabledBorder: bordure(authBordure),
    focusedBorder: bordure(authBleu),
    errorBorder: bordure(Colors.red),
    focusedErrorBorder: bordure(Colors.red),
  );
}

/// Page d'authentification : marque à gauche et carte à droite (web),
/// les mêmes éléments empilés sur mobile.
class CadreAuth extends StatelessWidget {
  final String ligne1;
  final String ligne2;
  final String description;

  /// null = pas d'onglets. true = « Connexion » actif, false = « Créer un compte » actif.
  final bool? connexionActif;
  final VoidCallback? onConnexion;
  final VoidCallback? onInscription;
  final Widget enfant;

  const CadreAuth({
    super.key,
    required this.ligne1,
    required this.ligne2,
    required this.description,
    required this.enfant,
    this.connexionActif,
    this.onConnexion,
    this.onInscription,
  });

  @override
  Widget build(BuildContext context) {
    // Le thème général est vert ; l'espace client est bleu (curseur, sélection, cases)
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(primary: authBleu),
        textSelectionTheme: const TextSelectionThemeData(cursorColor: authBleu, selectionHandleColor: authBleu, selectionColor: Color(0x330B3A8C)),
      ),
      child: Scaffold(
      body: FondAuth(
        child: SafeArea(
          child: LayoutBuilder(builder: (context, c) {
            final large = c.maxWidth >= 900;
            final largeur = (c.maxWidth - 36).clamp(0.0, 1180.0);
            final defilement = SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 44, 18, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: (c.maxHeight - 68).clamp(0, double.infinity)),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: large ? 1180 : 480),
                    child: large
                        ? Row(children: [
                            Expanded(
                                flex: 11,
                                child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: SizedBox(
                                        width: 420, child: _marque(true)))),
                            const SizedBox(width: 32),
                            Expanded(flex: 9, child: _carte(context)),
                          ])
                        : Column(children: [
                            _marque(false),
                            const SizedBox(height: 18),
                            _carte(context),
                          ]),
                  ),
                ),
              ),
            );
            return Stack(children: [
              // Web : grande photo derrière le texte, sur toute la hauteur.
              if (large) ...[
                // Halo et croix claires pour intégrer la photo au fond.
                Positioned(
                    left: (c.maxWidth - largeur) / 2 + largeur * 0.50 - c.maxHeight * 0.48,
                    top: c.maxHeight * 0.02,
                    child: Container(
                        width: c.maxHeight * 0.96,
                        height: c.maxHeight * 0.96,
                        decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                                colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)])))),
                Positioned(
                    // les mains restent entre les textes et le formulaire
                    left: (c.maxWidth - largeur) / 2 +
                        largeur * 0.50 -
                        c.maxHeight * 0.82 * 0.42,
                    width: c.maxHeight * 0.82,
                    top: 0,
                    bottom: 0,
                    child: const PhotoMainsAuth()),
                for (final (x, y, t) in const [(0.43, 0.10, 62.0), (0.55, 0.80, 44.0), (0.04, 0.08, 34.0)])
                  Positioned(
                      left: c.maxWidth * x,
                      top: c.maxHeight * y,
                      child: Icon(Icons.add_rounded, size: t, color: const Color(0xCCFFFFFF))),
              ],
              Positioned.fill(child: defilement),
            ]);
          }),
        ),
      ),
    ));
  }

  TextStyle _style(double taille, FontWeight poids, [Color c = authBleuFonce]) =>
      TextStyle(fontSize: taille, height: 1.2, fontWeight: poids, color: c);

  Widget _marque(bool large) {
    final textes = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset(authAssetLogo,
              width: large ? 100 : 64,
              errorBuilder: (_, _, _) => Icon(Icons.favorite,
                  size: large ? 90 : 56, color: authBleuVif)),
          const SizedBox(width: 12),
          Text('Sa7tik\nbinydik',
              style: _style(large ? 46 : 30, FontWeight.w800)
                  .copyWith(height: 1.0)),
        ]),
        const SizedBox(height: 6),
        Text('—  صحتك بين يديك  —',
            textDirection: TextDirection.rtl,
            style: _style(large ? 22 : 17, FontWeight.w700)),
        const SizedBox(height: 22),
        Text(ligne1, style: _style(large ? 48 : 34, FontWeight.w800)),
        Text(ligne2,
            style: _style(large ? 42 : 28, FontWeight.w500, authBleuVif)
                .copyWith(fontStyle: FontStyle.italic)),
        const SizedBox(height: 10),
        Text(description, style: _style(large ? 17 : 14, FontWeight.w500)),
        const SizedBox(height: 10),
        Container(width: 72, height: 4, color: authBleu),
      ],
    );
    const services = [
      (Icons.calendar_month, 'Prendre\nrendez-vous'),
      (Icons.folder_shared, 'Consulter\nvotre dossier'),
      (Icons.monitor_heart, 'Suivre votre\nsanté'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(children: [
          // Mobile : la même photo, à droite de l'en-tête.
          if (!large)
            const Positioned(
                right: -18,
                top: 0,
                bottom: 0,
                width: 260,
                child: PhotoMainsAuth()),
          SizedBox(width: double.infinity, child: textes),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          for (final (icone, texte) in services)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                decoration: BoxDecoration(
                    color: const Color(0xB3FFFFFF),
                    borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  Icon(icone, color: authBleu, size: 32),
                  const SizedBox(height: 8),
                  Text(texte,
                      textAlign: TextAlign.center,
                      style: _style(13, FontWeight.w600)),
                ]),
              ),
            ),
        ]),
      ],
    );
  }

  Widget _carte(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(34),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F0B3A8C), blurRadius: 28, offset: Offset(0, 10))
        ],
      ),
      child: Column(children: [
        if (Navigator.of(context).canPop())
          const Align(alignment: Alignment.centerLeft, child: BackButton()),
        const CircleAvatar(
            radius: 36,
            backgroundColor: Color(0xFFEAF1FC),
            child: Icon(Icons.person, size: 46, color: authBleu)),
        const SizedBox(height: 14),
        if (connexionActif != null) ...[
          OngletsAuth(
            connexionActif: connexionActif!,
            onConnexion: onConnexion ?? () {},
            onInscription: onInscription ?? () {},
          ),
          const SizedBox(height: 18),
        ],
        enfant,
      ]),
    );
  }
}

/// Onglets « Connexion » / « Créer un compte ».
class OngletsAuth extends StatelessWidget {
  final bool connexionActif;
  final VoidCallback onConnexion;
  final VoidCallback onInscription;
  const OngletsAuth(
      {super.key,
      required this.connexionActif,
      required this.onConnexion,
      required this.onInscription});

  Widget _onglet(
      {required bool actif,
      required bool aGauche,
      required IconData icone,
      required String texte,
      required VoidCallback onTap}) {
    final contenu = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(width: 10),
        Icon(icone, color: actif ? Colors.white : authBleuFonce, size: 26),
        const SizedBox(width: 8),
        Flexible(
          // Petit téléphone : le texte se réduit au lieu d'être coupé
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(texte,
                style: TextStyle(
                    color: actif ? Colors.white : authBleuFonce,
                    fontSize: actif ? 18 : 16,
                    fontWeight: actif ? FontWeight.w600 : FontWeight.w500)),
          ),
        ),
        const SizedBox(width: 10),
      ],
    );
    return Expanded(
      flex: actif ? 11 : 10,
      child: InkWell(
        borderRadius: BorderRadius.circular(31),
        onTap: actif ? null : onTap,
        child: Container(
          decoration: actif
              ? BoxDecoration(
                  borderRadius: aGauche
                      ? const BorderRadius.horizontal(
                          left: Radius.circular(31), right: Radius.circular(40))
                      : const BorderRadius.horizontal(
                          left: Radius.circular(40), right: Radius.circular(31)),
                  gradient: const LinearGradient(
                      colors: [authBleuFonce, Color(0xFF1450B8)]),
                )
              : null,
          child: contenu,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF1FC),
        borderRadius: BorderRadius.circular(31),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _onglet(
              actif: connexionActif,
              aGauche: true,
              icone: Icons.person,
              texte: 'Connexion',
              onTap: onConnexion),
          _onglet(
              actif: !connexionActif,
              aGauche: false,
              icone: Icons.person_add_alt_1,
              texte: 'Créer un compte',
              onTap: onInscription),
        ],
      ),
    );
  }
}

/// Gros bouton bleu avec flèche dans un cercle blanc.
class BoutonPrincipal extends StatelessWidget {
  final String texte;
  final bool chargement;
  final VoidCallback onPressed;
  const BoutonPrincipal(
      {super.key,
      required this.texte,
      required this.chargement,
      required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(31),
          gradient:
              const LinearGradient(colors: [authBleuFonce, Color(0xFF1450B8)]),
          boxShadow: const [
            BoxShadow(
                color: Color(0x550B3A8C), blurRadius: 14, offset: Offset(0, 6))
          ],
        ),
        child: ElevatedButton(
          onPressed: chargement ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(31)),
          ),
          child: chargement
              ? const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                      strokeWidth: 3, color: Colors.white))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(texte,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 14),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child:
                          const Icon(Icons.arrow_forward, color: authBleuFonce),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

void afficherMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(messageElegant(message));
}


/// Photo médecin et patient : les fondus sont déjà dans le PNG (transparence).
class PhotoMainsAuth extends StatelessWidget {
  const PhotoMainsAuth({super.key});

  @override
  Widget build(BuildContext context) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, .2, .8, 1]).createShader(r),
      child: Image.asset(
        authAssetHero,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ));
}

/// Cœur lumineux avec pouls (en haut, comme sur la maquette).
class CoeurPulseAuth extends StatelessWidget {
  const CoeurPulseAuth({super.key});

  @override
  Widget build(BuildContext context) {
    return const Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.favorite_border,
            size: 78,
            color: Colors.white,
            shadows: [Shadow(color: Color(0xFF5AA9FF), blurRadius: 18)]),
        Icon(Icons.show_chart,
            size: 40,
            color: Colors.white,
            shadows: [Shadow(color: Color(0xFF5AA9FF), blurRadius: 12)]),
      ],
    );
  }
}

/// Fond : dégradé bleu clair, halos, vague bleue avec pouls en bas, croix.
class FondAuth extends StatelessWidget {
  final Widget child;
  const FondAuth({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEAF2FF), Color(0xFFDCE9FB), Color(0xFFC9DCF6)],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _FondPainter())),
          child,
        ],
      ),
    );
  }
}

class _FondPainter extends CustomPainter {
  const _FondPainter();

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;

    void halo(Offset centre, double rayon) {
      c.drawCircle(
        centre,
        rayon,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x99FFFFFF), Color(0x00FFFFFF)],
          ).createShader(Rect.fromCircle(center: centre, radius: rayon)),
      );
    }

    halo(Offset(w * 0.85, h * 0.10), w * 0.55);
    halo(Offset(w * 0.05, h * 0.55), w * 0.45);

    // Vague claire
    final claire = Path()
      ..moveTo(0, h * 0.87)
      ..cubicTo(w * 0.25, h * 0.84, w * 0.6, h * 0.97, w, h * 0.86)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    c.drawPath(claire, Paint()..color = const Color(0x332F7BD6));

    // Vague intermédiaire et pouls terminé par un cœur
    c.drawPath(
      Path()
        ..moveTo(0, h * .91)
        ..cubicTo(w * .2, h * .97, w * .55, h * .86, w, h * .95)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = const Color(0x662F7BD6),
    );
    final px = w * .24, py = h * .915;
    final trait = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round;
    c.drawPath(
      Path()
        ..moveTo(px, py)
        ..relativeLineTo(30, 0)
        ..relativeLineTo(8, -20)
        ..relativeLineTo(10, 38)
        ..relativeLineTo(9, -28)
        ..relativeLineTo(7, 10)
        ..relativeLineTo(34, 0)
        ..relativeCubicTo(-20, -26, 12, -38, 20, -16)
        ..relativeCubicTo(8, -22, 40, -10, 20, 16)
        ..relativeLineTo(-20, 20)
        ..relativeLineTo(-20, -20),
      trait,
    );

    // Vague foncée
    final fonce = Path()
      ..moveTo(0, h * 0.955)
      ..cubicTo(w * 0.3, h * 0.925, w * 0.6, h * 1.0, w, h * 0.915)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    c.drawPath(
      fonce,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF1450B8), Color(0xFF0A2A66)],
        ).createShader(Rect.fromLTWH(0, h * 0.9, w, h * 0.1)),
    );

    // Pouls (ECG) en bas à droite
    final y = h * 0.972, x0 = w * 0.66, u = w * 0.32 / 10;
    final ecg = Path()
      ..moveTo(x0, y)
      ..lineTo(x0 + u * 3, y)
      ..lineTo(x0 + u * 4, y - h * 0.012)
      ..lineTo(x0 + u * 5, y + h * 0.014)
      ..lineTo(x0 + u * 6, y - h * 0.030)
      ..lineTo(x0 + u * 7, y + h * 0.010)
      ..lineTo(x0 + u * 8, y)
      ..lineTo(x0 + u * 10, y);
    c.drawPath(
      ecg,
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );

    // Croix claire en bas à gauche
    final croix = Paint()..color = const Color(0x552F7BD6);
    final cx = w * 0.07, cy = h * 0.93, a = (w * 0.028).clamp(0.0, 14.0), b = (w * 0.075).clamp(0.0, 38.0);
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: b, height: a * 2),
            const Radius.circular(6)),
        croix);
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: a * 2, height: b),
            const Radius.circular(6)),
        croix);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}