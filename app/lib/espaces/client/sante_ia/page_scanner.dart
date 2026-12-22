import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../authentification/composants_auth.dart' show authBleu;
import 'agent_service.dart';
import 'scan_ordonnance_service.dart';

const _marine = Color(0xFF061440);
const _cyan = Color(0xFF3FA2FF);

/// Scanner d'ordonnance (maquette « Scanner une ordonnance »).
/// [onConfirmer] reçoit la liste de médicaments validée par le client
/// (étape suivante : recherche multi-pharmacies, cahier §9.7).
class PageScanner extends StatefulWidget {
  const PageScanner({super.key, this.onConfirmer});
  final void Function(List<LigneOrdonnance> medicaments)? onConfirmer;

  @override
  State<PageScanner> createState() => _PageScannerState();
}

class _PageScannerState extends State<PageScanner> with SingleTickerProviderStateMixin {
  final _db = Supabase.instance.client;
  final _service = ScanOrdonnanceService();
  final _agent = AgentService();
  late final AnimationController _ligne =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  CameraController? _cam;
  bool _cameraKo = false;
  bool _torche = false;
  bool _analyse = false;
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _demarrer());
  }

  @override
  void dispose() {
    _ligne.dispose();
    _cam?.dispose();
    super.dispose();
  }

  // ---------- Démarrage : consentement puis caméra ----------

  Future<void> _demarrer() async {
    if (!await _consentementOk()) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    try {
      final cams = await availableCameras();
      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final ctrl = CameraController(cam, ResolutionPreset.high, enableAudio: false);
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _cam = ctrl);
    } catch (_) {
      if (mounted) setState(() => _cameraKo = true);
    }
  }

  /// Le consentement santé est requis avant le scan (guide §5, migration 24).
  Future<bool> _consentementOk() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final r = await _db.from('profiles').select('consentement_sante_le').eq('id', uid).maybeSingle();
      if (r?['consentement_sante_le'] != null) return true;
    } catch (_) {}
    if (!mounted) return false;
    final accepte = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Avant de scanner', style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'Ton ordonnance sera envoyée à un fournisseur d\'intelligence artificielle pour en lire les médicaments. '
          'Elle contient des données de santé et des noms (patient, médecin).\n\n'
          'HealthConnect ne conserve aucune image : l\'analyse se fait en mémoire. '
          'Avec l\'offre gratuite utilisée pendant les essais, Google peut utiliser l\'image pour améliorer ses produits : '
          'cache les noms avant de scanner.\n\n'
          'J\'accepte le traitement de mes données de santé (loi n° 2004-63).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Refuser')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: authBleu),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('J\'accepte'),
          ),
        ],
      ),
    );
    if (accepte != true) return false;
    try {
      await _db.rpc('donner_consentement_sante');
      return true;
    } catch (_) {
      _message('Impossible d\'enregistrer ton consentement. Réessaie.');
      return false;
    }
  }

  // ---------- Capture et analyse ----------

  Future<void> _basculerTorche() async {
    final c = _cam;
    if (c == null) return;
    try {
      await c.setFlashMode(_torche ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _torche = !_torche);
    } catch (_) {
      _message('Le flash n\'est pas disponible sur cet appareil.');
    }
  }

  Future<void> _capturer() async {
    final c = _cam;
    if (c == null || _analyse) return;
    try {
      final f = await c.takePicture();
      await _analyser(await f.readAsBytes());
    } catch (_) {
      _message('La capture a échoué. Réessaie.');
    }
  }

  Future<void> _importer() async {
    if (_analyse) return;
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1800, imageQuality: 85);
    if (f != null) await _analyser(await f.readAsBytes());
  }

  Future<void> _analyser(Uint8List octets) async {
    setState(() {
      _photo = octets;
      _analyse = true;
    });
    try {
      final res = await _service.analyser(octets, allergies: await _agent.allergies());
      if (!mounted) return;
      setState(() => _analyse = false);
      if (!res.lisible) {
        _message('Ordonnance illisible. Réessaie avec une photo plus nette et bien éclairée.');
      } else {
        final valide = await showModalBottomSheet<List<LigneOrdonnance>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _FeuilleResultat(resultat: res),
        );
        if (valide != null && valide.isNotEmpty) {
          if (widget.onConfirmer != null) {
            widget.onConfirmer!(valide);
          } else {
            _message('Recherche multi-pharmacies : prochaine étape.');
          }
        }
      }
    } on ScanException catch (e) {
      _message(e.message);
    } catch (_) {
      _message('Analyse impossible pour le moment. Utilise la recherche directe de médicaments.');
    }
    if (mounted) {
      setState(() {
        _analyse = false;
        _photo = null;
      });
    }
  }

  void _message(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _marine,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF040D2E), Color(0xFF0A2574)]),
              ),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 0, height: 240, child: CustomPaint(painter: _VaguesPainter())),
          SafeArea(
            child: Column(
              children: [
                _entete(),
                Expanded(child: Center(child: _cadre())),
                _commandes(),
                _carteIa(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _entete() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          _rond(Icons.arrow_back_ios_new, () => Navigator.of(context).maybePop()),
          const Expanded(
            child: Text('Scanner une ordonnance', textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
          ),
          _rond(_torche ? Icons.flash_on : Icons.bolt, _basculerTorche, actif: _torche),
        ]),
      );

  Widget _rond(IconData i, VoidCallback tap, {bool actif = false}) => GestureDetector(
        onTap: tap,
        child: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: actif ? _cyan.withOpacity(0.35) : Colors.white.withOpacity(0.12),
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(i, color: Colors.white, size: 20),
        ),
      );

  Widget _cadre() {
    return LayoutBuilder(builder: (context, box) {
      final largeur = (box.maxWidth * 0.8).clamp(200.0, 420.0);
      final hauteur = (largeur * 1.2).clamp(200.0, box.maxHeight - 16);
      return SizedBox(
        width: largeur, height: hauteur,
        child: Stack(fit: StackFit.expand, children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: _cyan.withOpacity(0.35), blurRadius: 36, spreadRadius: 2)],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(22), child: _contenuCadre()),
          ),
          CustomPaint(painter: _CoinsPainter()),
          AnimatedBuilder(
            animation: _ligne,
            builder: (_, __) => Positioned(
              left: 8, right: 8, top: 12 + (hauteur - 28) * _ligne.value,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Colors.transparent, _cyan, Colors.transparent]),
                  boxShadow: [BoxShadow(color: _cyan.withOpacity(0.9), blurRadius: 14, spreadRadius: 1)],
                ),
              ),
            ),
          ),
        ]),
      );
    });
  }

  Widget _contenuCadre() {
    if (_photo != null) return Image.memory(_photo!, fit: BoxFit.cover);
    final c = _cam;
    if (c != null && c.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: c.value.aspectRatio * 100, height: 100, child: CameraPreview(c)),
      );
    }
    return Container(
      color: Colors.white.withOpacity(0.06),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: _cameraKo
          ? const Text('Caméra indisponible.\nImporte une photo de ton ordonnance.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white70))
          : const CircularProgressIndicator(color: _cyan),
    );
  }

  Widget _commandes() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _rond(Icons.photo_library_outlined, _importer),
          const SizedBox(width: 28),
          GestureDetector(
            onTap: _capturer,
            child: Container(
              width: 74, height: 74,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: authBleu),
                child: _analyse
                    ? const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                    : const Icon(Icons.document_scanner_outlined, color: Colors.white, size: 30),
              ),
            ),
          ),
          const SizedBox(width: 28),
          const SizedBox(width: 42),
        ]),
      );

  Widget _carteIa() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
        child: SizedBox(
          height: 150,
          child: Stack(clipBehavior: Clip.none, children: [
            // Panneau en verre bleu clair
            Positioned(
              left: 0, right: 0, bottom: 0, height: 104,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [Color(0xFF3B86F0), Color(0xFF1250C4), Color(0xFF0A3A9A)],
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: Colors.white.withOpacity(0.30)),
                    boxShadow: [BoxShadow(color: _cyan.withOpacity(0.35), blurRadius: 18)],
                  ),
                  child: CustomPaint(painter: _OndesCartePainter()),
                ),
              ),
            ),
            // Robot : dépasse du haut du panneau
            Positioned(
              left: 8, bottom: 0, height: 150,
              child: Image.asset('assets/images/robot_ia.png', fit: BoxFit.fitHeight),
            ),
            Positioned(
              left: 112, right: 14, bottom: 0, height: 104,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('IA Santé', style: TextStyle(color: Color(0xFFB9F3FF), fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  _analyse ? 'Analyse de votre ordonnance…\nVeuillez patienter ♡' : 'Cadrez votre ordonnance,\npuis appuyez pour scanner ♡',
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35),
                ),
              ]),
            ),
          ]),
        ),
      );
}

// ---------- Résultat : le client confirme ou corrige la liste (cahier §9.7 étape 1) ----------

class _FeuilleResultat extends StatefulWidget {
  const _FeuilleResultat({required this.resultat});
  final ResultatScan resultat;
  @override
  State<_FeuilleResultat> createState() => _FeuilleResultatState();
}

class _FeuilleResultatState extends State<_FeuilleResultat> {
  late final List<LigneOrdonnance> _lignes = [...widget.resultat.lignes];
  final _ajout = TextEditingController();

  @override
  void dispose() {
    _ajout.dispose();
    super.dispose();
  }

  void _ajouter() {
    final t = _ajout.text.trim();
    if (t.isEmpty) return;
    setState(() => _lignes.add(LigneOrdonnance(lu: t)));
    _ajout.clear();
  }

  Widget _carte(int i) {
    final l = _lignes[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      decoration: BoxDecoration(color: const Color(0xFFF3F6FF), borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(l.affichage, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 20, color: authBleu),
            onPressed: () => setState(() => _lignes.removeAt(i)),
          ),
        ]),
        if (l.detail.isNotEmpty) Text('Lu : ${l.detail}', style: const TextStyle(color: Colors.black54, fontSize: 12.5)),
        const SizedBox(height: 6),
        if (l.substance != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Marque absente du catalogue. Même substance (${l.substance}), à faire vérifier par le pharmacien :',
                style: const TextStyle(color: Color(0xFFB26A00), fontSize: 12.5)),
          )
        else if (l.dosageAVerifier && l.choix == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('Le dosage lu n\'est pas au catalogue. Choisis seulement si un produit correspond à ton ordonnance :',
                style: TextStyle(color: Color(0xFFB26A00), fontSize: 12.5)),
          ),
        if (l.correspondances.isEmpty)
          const Text('Non trouvé dans le catalogue. Tu pourras créer une alerte « Prévenez-moi ».',
              style: TextStyle(color: Color(0xFFB26A00), fontSize: 12.5))
        else
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in l.correspondances)
              ChoiceChip(
                label: Text(c.libelle),
                selected: l.choix == c,
                showCheckmark: false,
                selectedColor: authBleu,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(color: l.choix == c ? Colors.white : const Color(0xFF14224D), fontWeight: FontWeight.w600, fontSize: 13),
                side: BorderSide.none,
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() => l.choix = c),
              ),
          ]),
        if (l.surOrdonnance)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Sur ordonnance : l\'original sera exigé au retrait.',
                style: TextStyle(color: Color(0xFFB3261E), fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.resultat;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(3)))),
            const SizedBox(height: 14),
            const Text('Médicaments reconnus', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              r.avertissement ?? 'Vérifie la liste avant la recherche.',
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(children: [
                  if (_lignes.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Aucun médicament. Ajoute-les ci-dessous.')),
                  for (var i = 0; i < _lignes.length; i++) _carte(i),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _ajout,
                  onSubmitted: (_) => _ajouter(),
                  decoration: InputDecoration(
                    hintText: 'Ajouter un médicament',
                    filled: true,
                    fillColor: const Color(0xFFF3F6FF),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(style: IconButton.styleFrom(backgroundColor: authBleu), onPressed: _ajouter, icon: const Icon(Icons.add)),
            ]),
            if (r.restant != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${r.restant} analyse(s) restante(s) aujourd\'hui', style: const TextStyle(color: Colors.black45, fontSize: 12)),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity, height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: authBleu, shape: const StadiumBorder()),
                onPressed: _lignes.isEmpty ? null : () => Navigator.pop(context, _lignes),
                icon: const Icon(Icons.search),
                label: const Text('Rechercher dans les pharmacies', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------- Dessins ----------

class _CoinsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    const l = 42.0, r = 22.0;
    final glow = Paint()
      ..color = _cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final net = Paint()
      ..color = _cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    Path coin(double x, double y, double sx, double sy) => Path()
      ..moveTo(x, y + sy * l)
      ..lineTo(x, y + sy * r)
      ..quadraticBezierTo(x, y, x + sx * r, y)
      ..lineTo(x + sx * l, y);
    for (final p in [coin(0, 0, 1, 1), coin(s.width, 0, -1, 1), coin(0, s.height, 1, -1), coin(s.width, s.height, -1, -1)]) {
      canvas.drawPath(p, glow);
      canvas.drawPath(p, net);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _OndesCartePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withOpacity(0.18);
    for (var k = 0; k < 4; k++) {
      final y = s.height * (0.25 + 0.17 * k);
      final path = Path()..moveTo(s.width * 0.3, y + 14);
      path.cubicTo(s.width * 0.5, y - 26, s.width * 0.7, y + 40, s.width, y - 12);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _VaguesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    Path vague(double base, double amp, double phase) {
      final p = Path()..moveTo(0, s.height);
      for (double x = 0; x <= s.width; x += 4) {
        p.lineTo(x, base + amp * math.sin(x / s.width * 6.28 + phase));
      }
      return p..lineTo(s.width, s.height)..close();
    }

    canvas.drawPath(vague(s.height * 0.38, 16, 0.5),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height), [const Color(0x661F6BFF), const Color(0x00061440)]));
    canvas.drawPath(vague(s.height * 0.55, 20, 2.2),
        Paint()..shader = ui.Gradient.linear(Offset(0, s.height * 0.4), Offset(0, s.height), [const Color(0x992F8CFF), const Color(0x00061440)]));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}