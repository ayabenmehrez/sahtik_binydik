import 'dart:async';
import 'dart:math' show Point, pi;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import 'supabase.dart';
import 'theme.dart';

/// Style de carte OpenFreeMap (gratuit, sans clé), comme prévu au cahier des charges.
const _styleCarte = 'https://tiles.openfreemap.org/styles/positron';

/// Les 24 gouvernorats (chef-lieu), repli quand la position n'est pas disponible.
const gouvernorats = <String, LatLng>{
  'Tunis': LatLng(36.8065, 10.1815),
  'Ariana': LatLng(36.8625, 10.1956),
  'Ben Arous': LatLng(36.7531, 10.2189),
  'Manouba': LatLng(36.8101, 10.0956),
  'Nabeul': LatLng(36.4561, 10.7376),
  'Zaghouan': LatLng(36.4029, 10.1429),
  'Bizerte': LatLng(37.2744, 9.8739),
  'Béja': LatLng(36.7256, 9.1817),
  'Jendouba': LatLng(36.5011, 8.7802),
  'Le Kef': LatLng(36.1742, 8.7049),
  'Siliana': LatLng(36.0849, 9.3708),
  'Sousse': LatLng(35.8256, 10.6084),
  'Monastir': LatLng(35.7643, 10.8113),
  'Mahdia': LatLng(35.5047, 11.0622),
  'Kairouan': LatLng(35.6781, 10.0963),
  'Kasserine': LatLng(35.1676, 8.8365),
  'Sidi Bouzid': LatLng(35.0382, 9.4849),
  'Sfax': LatLng(34.7406, 10.7603),
  'Gafsa': LatLng(34.4250, 8.7842),
  'Tozeur': LatLng(33.9197, 8.1335),
  'Kébili': LatLng(33.7044, 8.9690),
  'Gabès': LatLng(33.8815, 10.0982),
  'Médenine': LatLng(33.3549, 10.5055),
  'Tataouine': LatLng(32.9297, 10.4518),
};

enum TypeLieu {
  pharmacie('Pharmacies', Icons.local_pharmacy_rounded, Couleurs.pharmacie),
  medecin('Médecins', Icons.medical_services_rounded, Couleurs.medecin),
  infirmier('Infirmiers', Icons.vaccines_rounded, Couleurs.infirmier);

  const TypeLieu(this.libelle, this.icone, this.couleur);
  final String libelle;
  final IconData icone;
  final Color couleur;

  String get image => 'epingle-$name';
}

/// Dessine une épingle (goutte colorée + pastille blanche + icône) en PNG.
Future<Uint8List> _dessinerEpingle(Color couleur, IconData icone, {double ratio = 3}) async {
  const l = 44.0, h = 56.0, r = 19.0;
  final enregistreur = ui.PictureRecorder();
  final c = Canvas(enregistreur)..scale(ratio);
  const centre = Offset(l / 2, r + 2);

  // Ombre portée au sol.
  c.drawOval(
    Rect.fromCenter(center: const Offset(l / 2, h - 3), width: 16, height: 5),
    Paint()
      ..color = const Color(0x40000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
  );

  // Goutte : cercle + pointe.
  final goutte = Path()
    ..addArc(Rect.fromCircle(center: centre, radius: r), pi * 0.80, pi * 1.40)
    ..lineTo(l / 2, h - 4)
    ..close();
  c.drawPath(goutte, Paint()..color = couleur);
  c.drawPath(
    goutte,
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5,
  );

  // Pastille blanche et icône.
  c.drawCircle(centre, r - 5, Paint()..color = Colors.white);
  final texte = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icone.codePoint),
      style: TextStyle(
        fontSize: 18,
        fontFamily: icone.fontFamily,
        package: icone.fontPackage,
        color: couleur,
      ),
    ),
  )..layout();
  texte.paint(c, centre - Offset(texte.width / 2, texte.height / 2));

  final image = await enregistreur
      .endRecording()
      .toImage((l * ratio).round(), (h * ratio).round());
  final donnees = await image.toByteData(format: ui.ImageByteFormat.png);
  return donnees!.buffer.asUint8List();
}

/// Carte publique du mode visiteur (cahier §3) : épingles par type, position
/// seulement, 20 km et 200 marqueurs au plus, fonction `carte_publique`.
class CartePublique extends StatefulWidget {
  const CartePublique({super.key, this.compacte = false});

  /// Réduit la légende (petits écrans).
  final bool compacte;

  @override
  State<CartePublique> createState() => _CartePubliqueState();
}

class _CartePubliqueState extends State<CartePublique> {
  static const _source = 'lieux';
  static const _sourceVous = 'vous';
  MapLibreMapController? _carte;
  bool _styleCharge = false;
  bool _localisation = false;
  String _zone = 'Tunis';
  Timer? _attente;
  LatLng? _dernierCentre;

  @override
  void dispose() {
    _attente?.cancel();
    super.dispose();
  }

  Future<void> _quandStyleCharge() async {
    final c = _carte!;
    for (final t in TypeLieu.values) {
      await c.addImage(t.image, await _dessinerEpingle(t.couleur, t.icone), false, 3);
    }
    await c.addGeoJsonSource(_source, _geojson(const []));
    await c.addGeoJsonSource(_sourceVous, _collection(const []));

    // Position de l'utilisateur : halo + point.
    await c.addCircleLayer(
      _sourceVous,
      'vous-halo',
      const CircleLayerProperties(
          circleColor: '#F59E0B', circleRadius: 22, circleOpacity: 0.22),
      enableInteraction: false,
    );
    await c.addCircleLayer(
      _sourceVous,
      'vous-point',
      const CircleLayerProperties(
        circleColor: '#F59E0B',
        circleRadius: 8,
        circleStrokeColor: '#ffffff',
        circleStrokeWidth: 3,
      ),
      enableInteraction: false,
    );

    // Épingles, ancrées par la pointe.
    await c.addSymbolLayer(
      _source,
      'lieux-epingles',
      SymbolLayerProperties(
        iconImage: [
          'match',
          ['get', 'type'],
          for (final t in TypeLieu.values) ...[t.name, t.image],
          TypeLieu.pharmacie.image,
        ],
        iconAnchor: 'bottom',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
    );
    c.onFeatureTapped.add((Point<double> _, LatLng _, String _, String layerId, _) {
      if (layerId == 'lieux-epingles') {
        _message('Connectez-vous pour voir la fiche, les horaires et la disponibilité.');
      }
    });
    _styleCharge = true;
    await _charger(gouvernorats['Tunis']!);
  }

  void _quandCameraImmobile() {
    final centre = _carte?.cameraPosition?.target;
    if (centre == null || !_styleCharge) return;
    final precedent = _dernierCentre;
    // Évite de recharger pour un petit déplacement (< ~2 km).
    if (precedent != null &&
        (precedent.latitude - centre.latitude).abs() < 0.02 &&
        (precedent.longitude - centre.longitude).abs() < 0.02) {
      return;
    }
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 400), () => _charger(centre));
  }

  Future<void> _charger(LatLng centre) async {
    _dernierCentre = centre;
    try {
      final lignes = await supabase.rpc('carte_publique', params: {
        'p_latitude': centre.latitude,
        'p_longitude': centre.longitude,
        'p_rayon_km': 20,
      }) as List<dynamic>;
      await _carte?.setGeoJsonSource(_source, _geojson(lignes));
    } catch (e) {
      debugPrint('carte_publique : $e');
      _message('Impossible de charger la carte pour le moment.');
    }
  }

  Map<String, dynamic> _collection(List<Map<String, dynamic>> f) =>
      {'type': 'FeatureCollection', 'features': f};

  Map<String, dynamic> _point(double lat, double lng, Map<String, dynamic> p, int id) => {
        'type': 'Feature',
        'id': id,
        'properties': p,
        'geometry': {
          'type': 'Point',
          'coordinates': [lng, lat],
        },
      };

  Map<String, dynamic> _geojson(List<dynamic> lignes) => _collection([
        for (var i = 0; i < lignes.length; i++)
          _point((lignes[i]['latitude'] as num).toDouble(),
              (lignes[i]['longitude'] as num).toDouble(), {'type': lignes[i]['type']}, i),
      ]);

  Future<void> _allerA(String nom, LatLng position, {bool vous = false}) async {
    setState(() => _zone = nom);
    // Le chargement part tout de suite : on n'attend pas la fin de l'animation
    // de la caméra (sur le Web, elle peut ne jamais « se terminer »).
    final chargement = _charger(position);
    try {
      await _carte?.setGeoJsonSource(_sourceVous,
          _collection(vous ? [_point(position.latitude, position.longitude, {}, 0)] : []));
      unawaited(_carte
          ?.animateCamera(CameraUpdate.newLatLngZoom(position, vous ? 13 : 12),
              duration: const Duration(milliseconds: 1200))
          .catchError((Object e) {
        debugPrint('camera : $e');
        return null;
      }));
    } catch (e) {
      debugPrint('camera : $e');
    }
    await chargement;
  }

  Future<void> _maPosition() async {
    setState(() => _localisation = true);
    try {
      if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) {
        _message('Activez la localisation de votre appareil, ou choisissez un gouvernorat.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _message('Autorisez la localisation dans votre navigateur, ou choisissez un gouvernorat.');
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
      await _allerA('Ma position', LatLng(p.latitude, p.longitude), vous: true);
    } on TimeoutException {
      _message('La position met trop de temps à arriver. Choisissez un gouvernorat.');
    } catch (e) {
      debugPrint('géolocalisation : $e');
      _message(
          'Position indisponible : activez la localisation de Windows / du téléphone, '
          'ou choisissez un gouvernorat.');
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<void> _choisirGouvernorat() async {
    final choix = await showDialog<String>(
      context: context,
      builder: (_) => _ChoixGouvernorat(actuel: _zone),
    );
    if (choix != null) await _allerA(choix, gouvernorats[choix]!);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Rayons.carte),
      child: Stack(
        children: [
          Positioned.fill(
            child: MapLibreMap(
              styleString: _styleCarte,
              initialCameraPosition:
                  CameraPosition(target: gouvernorats['Tunis']!, zoom: 12),
              onMapCreated: (c) => _carte = c,
              onStyleLoadedCallback: _quandStyleCharge,
              onCameraIdle: _quandCameraImmobile,
              trackCameraPosition: true,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              compassEnabled: false,
              logoEnabled: false,
              attributionButtonPosition: AttributionButtonPosition.bottomRight,
            ),
          ),
          Positioned(
            top: 14,
            left: 14,
            right: 14,
            child: Row(
              children: [
                _Pilule(
                  sombre: true,
                  onTap: _choisirGouvernorat,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.place_rounded, size: 18, color: Color(0xFF5EEAD4)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(_zone,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more_rounded, size: 18, color: Colors.white70),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _Pilule(
                  onTap: _localisation ? null : _maPosition,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _localisation
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.my_location_rounded,
                              size: 18, color: Couleurs.primaire),
                      if (!widget.compacte) ...[
                        const SizedBox(width: 6),
                        const Text('Ma position',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pilule extends StatelessWidget {
  const _Pilule({required this.child, this.onTap, this.sombre = false});
  final Widget child;
  final VoidCallback? onTap;
  final bool sombre;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: sombre ? Couleurs.nuit : Colors.white,
      shape: const StadiumBorder(),
      elevation: 4,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 13, color: Couleurs.encre),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Fenêtre de choix parmi les 24 gouvernorats, avec recherche.
class _ChoixGouvernorat extends StatefulWidget {
  const _ChoixGouvernorat({required this.actuel});
  final String actuel;

  @override
  State<_ChoixGouvernorat> createState() => _ChoixGouvernoratState();
}

class _ChoixGouvernoratState extends State<_ChoixGouvernorat> {
  String _filtre = '';

  static String _simple(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[éèê]'), 'e')
      .replaceAll('ï', 'i');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final liste = gouvernorats.keys
        .where((g) => _simple(g).contains(_simple(_filtre)))
        .toList();
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rayons.carte)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Choisir un gouvernorat', style: t.titleLarge)),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Les 24 gouvernorats de Tunisie', style: t.bodyMedium),
              const SizedBox(height: 16),
              TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _filtre = v),
                decoration: const InputDecoration(
                  hintText: 'Rechercher…',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in liste)
                        ChoiceChip(
                          label: Text(g),
                          selected: g == widget.actuel,
                          showCheckmark: false,
                          selectedColor: Couleurs.nuit,
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: g == widget.actuel ? Colors.white : Couleurs.encre,
                          ),
                          onSelected: (_) => Navigator.pop(context, g),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
