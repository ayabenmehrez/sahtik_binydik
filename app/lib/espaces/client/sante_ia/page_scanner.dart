import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../accueil/mascotte.dart';
import '../accueil/style_accueil.dart';
import 'agent_service.dart';
import 'depot_fichier.dart';
import 'resultat_scan.dart';
import 'scan_ordonnance_service.dart';

/// Téléphone ou tablette, y compris quand l'application est ouverte dans leur navigateur.
bool get appareilMobile => defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// Lecture d'une ordonnance (cahier §9.7) : choisir l'image, la vérifier, l'analyser, confirmer la liste.
///
/// Sur ordinateur : import d'un fichier seulement. Sur téléphone et tablette : appareil photo ou import.
class PageScanner extends StatefulWidget {
  const PageScanner({super.key, this.onConfirmer, this.service, this.choisir, this.accord});

  /// Reçoit la liste de médicaments validée par le patient.
  final void Function(List<LigneOrdonnance> medicaments)? onConfirmer;

  /// Remplacés dans les tests.
  final ScanOrdonnanceService? service;
  final Future<Uint8List?> Function(ImageSource source)? choisir;
  final Future<bool> Function()? accord;

  @override
  State<PageScanner> createState() => _PageScannerState();
}

class _PageScannerState extends State<PageScanner> {
  late final ScanOrdonnanceService _service = widget.service ?? ScanOrdonnanceService();
  final _agent = AgentService();
  void Function()? _arreterDepot;

  Uint8List? _photo;
  bool _analyse = false, _survol = false;
  String? _erreur;
  ResultatScan? _resultat;
  List<LigneOrdonnance> _lignes = [];

  /// Une analyse abandonnée ou remplacée ne doit plus rien afficher.
  int _demande = 0;

  @override
  void initState() {
    super.initState();
    _arreterDepot = ecouterDepot(
      onSurvol: (s) {
        if (mounted && s != _survol) setState(() => _survol = s);
      },
      onFichier: (o) {
        if (mounted && !_analyse) _montrer(o);
      },
    );
  }

  @override
  void dispose() {
    _arreterDepot?.call();
    super.dispose();
  }

  // ---------- Actions ----------

  Future<Uint8List?> _lireImage(ImageSource source) async {
    final f = await ImagePicker().pickImage(source: source, maxWidth: 1800, maxHeight: 2400, imageQuality: 88);
    return f?.readAsBytes();
  }

  Future<void> _choisir(ImageSource source) async {
    if (_analyse) return;
    try {
      final o = await (widget.choisir ?? _lireImage)(source);
      if (o != null && mounted) await _montrer(o);
    } catch (e) {
      debugPrint('Choix de l’image : $e');
      if (!mounted) return;
      setState(() => _erreur = source == ImageSource.camera
          ? 'L’appareil photo n’est pas accessible. Autorise-le dans les réglages, ou importe une image.'
          : 'Impossible d’ouvrir cette image. Essaie avec une photo JPEG ou PNG.');
    }
  }

  Future<void> _montrer(Uint8List octets) async {
    final image = await preparerImage(octets);
    if (!mounted) return;
    setState(() {
      _demande++;
      _resultat = null;
      _erreur = image == null ? 'Ce fichier n’est pas une image lisible. Choisis une photo JPEG ou PNG.' : null;
      if (image != null) _photo = image;
    });
  }

  void _recommencer() => setState(() {
        _demande++;
        _photo = null;
        _resultat = null;
        _erreur = null;
        _analyse = false;
      });

  Future<void> _analyser() async {
    final photo = _photo;
    if (photo == null || _analyse) return;
    final n = ++_demande;
    setState(() {
      _analyse = true;
      _erreur = null;
    });
    String? erreur;
    ResultatScan? resultat;
    try {
      if (!await (widget.accord ?? _accord)()) {
        erreur = 'Sans ton accord, l’ordonnance n’est pas envoyée. Tu peux écrire les noms des médicaments dans la discussion.';
      } else {
        final allergies = widget.service == null ? await _agent.allergies() : const <String>[];
        if (n != _demande) return;
        final r = await _service.analyser(photo, allergies: allergies);
        if (!r.lisible) {
          erreur = 'Je n’arrive pas à lire cette ordonnance. Reprends-la à plat, bien éclairée, avec tout le texte visible.';
        } else {
          resultat = r;
        }
      }
    } on ScanException catch (e) {
      erreur = e.message;
    } catch (e) {
      debugPrint('Analyse : $e');
      erreur = 'Analyse impossible pour le moment. Réessaie, ou écris les noms des médicaments dans la discussion.';
    }
    if (!mounted || n != _demande) return;
    setState(() {
      _analyse = false;
      _erreur = erreur;
      _resultat = resultat;
      _lignes = [...?resultat?.lignes];
    });
  }

  /// L'accord est demandé juste avant l'envoi de l'image, jamais pour ouvrir la page.
  Future<bool> _accord() async {
    if (await _agent.consentementDonne()) return true;
    if (!mounted) return false;
    final oui = await dialogueClient<bool>(
      context: context,
      builder: (c) => Theme(data: themeClient(Theme.of(c)), child: AlertDialog(
        title: const Text('Envoyer l’ordonnance ?'),
        content: const SingleChildScrollView(
          child: Text(
            'L’image est envoyée à un fournisseur d’intelligence artificielle pour lire les médicaments. '
            'Elle contient des données de santé et des noms.\n\n'
            'HealthConnect ne conserve pas l’image. Avec l’offre gratuite utilisée pendant les essais, Google peut s’en servir '
            'pour améliorer ses produits : cache les noms avant de photographier.\n\n'
            'J’accepte le traitement de mes données de santé (loi n° 2004-63).',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Refuser')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('J’accepte')),
        ],
      )),
    );
    if (oui != true) return false;
    await _agent.donnerConsentement();
    return true;
  }

  // ---------- Affichage ----------

  bool get _recherchable => _lignes.any((l) => l.choix != null);

  @override
  Widget build(BuildContext context) {
    final largeur = MediaQuery.sizeOf(context).width;
    return Theme(
      data: themeClient(Theme.of(context), largeur: largeur),
      child: Builder(builder: (context) {
        final large = largeur >= 940;
        final resultat = _resultat;
        final Widget corps;
        if (large) {
          corps = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 6, child: _zone(520)),
            const SizedBox(width: 20),
            Expanded(flex: 5, child: resultat == null ? const _Conseils() : _panneauResultat(resultat)),
          ]);
        } else if (resultat != null) {
          corps = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_rappelPhoto(), const SizedBox(height: 14), _panneauResultat(resultat)]);
        } else {
          final h = (MediaQuery.sizeOf(context).height * .42).clamp(400.0, 520.0);
          corps = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_zone(h), const SizedBox(height: 14), const _Conseils()]);
        }
        final actions = _actions();
        // Bandeau blanc seulement quand il touche les deux bords de l'écran
        final pleine = MediaQuery.sizeOf(context).width <= 620;
        return Scaffold(
          backgroundColor: Teintes.fond,
          body: FondClient(
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: large ? 1080 : 620),
                  child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
                      child: Row(children: [
                        IconButton(tooltip: 'Retour', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back, color: Teintes.encre)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text('Lire une ordonnance',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: large ? 28 : 22, height: 1.15, color: Teintes.encre)),
                          ),
                        ),
                      ]),
                    ),
                    Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 20), child: corps)),
                    if (actions != null)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                        decoration: BoxDecoration(
                          color: pleine ? Colors.white.withValues(alpha: .92) : null,
                          border: pleine ? const Border(top: BorderSide(color: Teintes.filet)) : null,
                        ),
                        child: actions,
                      ),
                  ]),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  /// Boutons du bas : toujours visibles et à portée du pouce.
  Widget? _actions() {
    if (_analyse) {
      return SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _recommencer, child: const Text('Arrêter l’analyse')));
    }
    if (_resultat != null) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
          onPressed: _recherchable && widget.onConfirmer != null ? () => widget.onConfirmer!(_lignes) : null,
          icon: const Icon(Icons.local_pharmacy_outlined, size: 20),
          label: const Text('Chercher dans les pharmacies'),
        ),
      );
    }
    if (_photo != null) {
      return Row(children: [
        Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)), onPressed: _recommencer, child: const Text('Changer'))),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 52)), onPressed: _analyser, child: Text(_erreur == null ? 'Lire les médicaments' : 'Réessayer')),
        ),
      ]);
    }
    if (!appareilMobile) return null; // sur ordinateur, le bouton d'import est dans la zone
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
        onPressed: () => _choisir(ImageSource.camera),
        icon: const Icon(Icons.photo_camera_outlined, size: 21),
        label: const Text('Prendre une photo'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
        onPressed: () => _choisir(ImageSource.gallery),
        icon: const Icon(Icons.image_outlined, size: 20),
        label: const Text('Importer une image'),
      ),
    ]);
  }

  Widget _zone(double hauteur) {
    final photo = _photo;
    final Widget contenu;
    if (photo != null) {
      contenu = Stack(fit: StackFit.expand, children: [
        ColoredBox(color: const Color(0xFFDFE8F7), child: InteractiveViewer(maxScale: 5, child: Image.memory(photo, fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Ordonnance choisie'))),
        if (_analyse) const _EnAnalyse(),
      ]);
    } else {
      contenu = _vide();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_erreur != null) ...[_Erreur(_erreur!), const SizedBox(height: 12)],
      AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: hauteur,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _survol ? Teintes.glace : Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        foregroundDecoration: photo != null || appareilMobile
            ? BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: Teintes.filet))
            : null,
        child: photo != null || appareilMobile ? contenu : CustomPaint(foregroundPainter: _Tirets(_survol), child: contenu),
      ),
    ]);
  }

  Widget _vide() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ExcludeSemantics(
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                MascotteSa7tik(pose: PoseSa7tik.face, hauteur: 190, ombre: true),
                SizedBox(width: 12),
                Padding(padding: EdgeInsets.only(bottom: 22), child: CustomPaint(size: Size(92, 112), painter: _Feuille())),
              ]),
            ),
            const SizedBox(height: 18),
            Text(
              appareilMobile ? 'Photographie ton ordonnance' : (_survol ? 'Dépose l’image ici' : 'Importe la photo de ton ordonnance'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Teintes.encre),
            ),
            const SizedBox(height: 6),
            Text(
              appareilMobile ? 'Je lis les médicaments, puis je cherche les pharmacies qui les ont.' : 'JPEG ou PNG${depotPossible ? '. Tu peux aussi la glisser ici.' : '.'}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 1.4, color: Teintes.encreDouce),
            ),
            if (!appareilMobile) ...[
              const SizedBox(height: 20),
              FilledButton.icon(onPressed: () => _choisir(ImageSource.gallery), icon: const Icon(Icons.upload_file_outlined, size: 20), label: const Text('Choisir un fichier')),
            ],
          ]),
        ),
      );

  Widget _panneauResultat(ResultatScan r) => Verre(
        marge: const EdgeInsets.all(18),
        child: ListeMedicamentsLus(resultat: r, lignes: _lignes, onChange: () => setState(() {})),
      );

  Widget _rappelPhoto() => Verre(
        rayon: 18,
        marge: const EdgeInsets.all(10),
        child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_photo!, width: 52, height: 64, fit: BoxFit.cover, excludeFromSemantics: true)),
          const SizedBox(width: 14),
          const Expanded(child: Text('Ordonnance lue', style: TextStyle(fontWeight: FontWeight.w700, color: Teintes.encre))),
          TextButton(onPressed: _recommencer, child: const Text('Recommencer')),
        ]),
      );
}

class _Conseils extends StatelessWidget {
  const _Conseils();

  @override
  Widget build(BuildContext context) {
    Widget ligne(IconData i, Color c, String titre, String detail) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)),
              child: Icon(i, color: c, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Teintes.encre)),
                const SizedBox(height: 2),
                Text(detail, style: const TextStyle(fontSize: 13, height: 1.4, color: Teintes.encreDouce)),
              ]),
            ),
          ]),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: Teintes.filet)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Teintes.cobalt, Teintes.cobaltFonce])),
          child: const Row(children: [
            CircleAvatar(radius: 32, backgroundColor: Colors.white, child: MascotteSa7tik(pose: PoseSa7tik.tete, hauteur: 46)),
            SizedBox(width: 14),
            Expanded(child: Text('Trois conseils pour que je lise bien ton ordonnance', style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w800, color: Colors.white))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 20),
          child: Column(children: [
            ligne(Icons.crop_free, Teintes.cobalt, 'Tout le texte dans l’image', 'Pose la feuille à plat, sans ombre ni reflet.'),
            ligne(Icons.visibility_off_outlined, Teintes.cobalt, 'Cache les noms', 'L’image est lue par un service d’intelligence artificielle externe. HealthConnect ne la conserve pas.'),
            ligne(Icons.fact_check_outlined, Teintes.cobalt, 'Tu vérifies avant la recherche', 'Rien n’est réservé sans toi, et l’ordonnance originale reste exigée en pharmacie.'),
          ]),
        ),
      ]),
    );
  }
}

class _Erreur extends StatelessWidget {
  const _Erreur(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Teintes.urgenceFond, borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.error_outline, size: 20, color: Teintes.urgence),
            const SizedBox(width: 12),
            Expanded(child: Text(texte, style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF7A1D1D)))),
          ]),
        ),
      );
}

class _EnAnalyse extends StatelessWidget {
  const _EnAnalyse();

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xD9F3F7FE),
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: const Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 150, child: LinearProgressIndicator(minHeight: 5, borderRadius: BorderRadius.all(Radius.circular(3)))),
              SizedBox(height: 18),
              Text('Lecture de l’ordonnance…', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Teintes.encre)),
              SizedBox(height: 4),
              Text('Cela peut prendre jusqu’à une minute.', style: TextStyle(fontSize: 13.5, color: Teintes.encreDouce)),
            ]),
          ),
        ),
      );
}

/// Contour en tirets de la zone d'import.
class _Tirets extends CustomPainter {
  const _Tirets(this.actif);
  final bool actif;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = actif ? Teintes.cobalt : const Color(0xFFA9BCDD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = actif ? 2.5 : 1.6;
    final contour = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(1.5), const Radius.circular(23)));
    for (final m in contour.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 13) {
        canvas.drawPath(m.extractPath(d, d + 7), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Tirets a) => a.actif != actif;
}

/// Feuille d'ordonnance stylisée.
class _Feuille extends CustomPainter {
  const _Feuille();

  @override
  void paint(Canvas canvas, Size s) {
    final feuille = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12));
    canvas
      ..drawRRect(feuille, Paint()..color = Teintes.glace)
      ..drawRRect(feuille.deflate(.75), Paint()
        ..color = const Color(0xFFB9CBEA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
    final trait = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    void ligne(double y, double de, double a, Color c) => canvas.drawLine(Offset(s.width * de, s.height * y), Offset(s.width * a, s.height * y), trait..color = c);
    // Croix d'en-tête, trois prescriptions, signature
    final croix = Offset(s.width * .24, s.height * .19);
    trait.color = Teintes.cobalt;
    canvas
      ..drawLine(croix.translate(-7, 0), croix.translate(7, 0), trait)
      ..drawLine(croix.translate(0, -7), croix.translate(0, 7), trait);
    ligne(.19, .46, .82, const Color(0xFFB9CBEA));
    for (final (y, fin) in const [(.42, .8), (.57, .66), (.72, .74)]) {
      canvas.drawCircle(Offset(s.width * .2, s.height * y), 3.5, Paint()..color = Teintes.cobalt);
      ligne(y, .34, fin, const Color(0xFF8FA9D8));
    }
    canvas.drawPath(
      Path()
        ..moveTo(s.width * .55, s.height * .89)
        ..quadraticBezierTo(s.width * .62, s.height * .8, s.width * .68, s.height * .88)
        ..quadraticBezierTo(s.width * .75, s.height * .93, s.width * .84, s.height * .85),
      Paint()
        ..color = Teintes.cobalt
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Feuille a) => false;
}