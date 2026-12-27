import 'dart:math';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/carte_publique.dart' show gouvernorats, styleCarte;
import '../../../core/theme.dart';
import '../theme/theme_infirmier.dart';

/// Contour d'un cercle de [rayonKm] autour de [centre], fermé, prêt pour la carte.
List<LatLng> contourZone(LatLng centre, double rayonKm, {int points = 64}) {
  final dLat = rayonKm / 111.32;
  final dLng = dLat / cos(centre.latitude * pi / 180);
  return [
    for (var i = 0; i <= points; i++) LatLng(centre.latitude + dLat * sin(2 * pi * i / points), centre.longitude + dLng * cos(2 * pi * i / points)),
  ];
}

/// Zone d'intervention sur la carte : un appui place le centre.
class CarteZone extends StatefulWidget {
  const CarteZone({super.key, required this.latitude, required this.longitude, required this.rayon, required this.onCentre, this.hauteur = 320});
  final double? latitude, longitude;
  final double rayon, hauteur;
  final void Function(double latitude, double longitude) onCentre;

  @override
  State<CarteZone> createState() => _EtatCarteZone();
}

class _EtatCarteZone extends State<CarteZone> {
  static const _source = 'zone';
  MapLibreMapController? _carte;
  bool _prete = false;

  LatLng? get _centre => widget.latitude == null || widget.longitude == null ? null : LatLng(widget.latitude!, widget.longitude!);

  /// Le cercle entier tient dans la hauteur de la carte (tuiles de 512 px : 78 271,5 m par pixel au zoom 0).
  double get _zoom => (log(78271.52 * cos((_centre?.latitude ?? 36.8) * pi / 180) * widget.hauteur * .42 / (widget.rayon * 1000)) / ln2).clamp(5, 16);

  Map<String, dynamic> get _formes {
    final c = _centre;
    return {
      'type': 'FeatureCollection',
      'features': [
        if (c != null) ...[
          {'type': 'Feature', 'properties': {'genre': 'zone'}, 'geometry': {'type': 'Polygon', 'coordinates': [[for (final p in contourZone(c, widget.rayon)) [p.longitude, p.latitude]]]}},
          {'type': 'Feature', 'properties': {'genre': 'centre'}, 'geometry': {'type': 'Point', 'coordinates': [c.longitude, c.latitude]}},
        ],
      ],
    };
  }

  Future<void> _styleCharge() async {
    final c = _carte;
    if (c == null) return;
    final couleur = Couleurs.hex(rouge);
    await c.addGeoJsonSource(_source, _formes);
    await c.addFillLayer(_source, 'zone-fond', FillLayerProperties(fillColor: couleur, fillOpacity: .16), filter: ['==', ['get', 'genre'], 'zone'], enableInteraction: false);
    await c.addLineLayer(_source, 'zone-bord', LineLayerProperties(lineColor: couleur, lineWidth: 2), filter: ['==', ['get', 'genre'], 'zone'], enableInteraction: false);
    await c.addCircleLayer(_source, 'zone-centre', CircleLayerProperties(circleColor: couleur, circleRadius: 8, circleStrokeColor: '#ffffff', circleStrokeWidth: 3), filter: ['==', ['get', 'genre'], 'centre'], enableInteraction: false);
    _prete = true;
  }

  @override
  void didUpdateWidget(CarteZone ancienne) {
    super.didUpdateWidget(ancienne);
    if (!_prete || (ancienne.latitude == widget.latitude && ancienne.longitude == widget.longitude && ancienne.rayon == widget.rayon)) return;
    final c = _centre;
    _carte?.setGeoJsonSource(_source, _formes);
    if (c != null) _carte?.moveCamera(CameraUpdate.newLatLngZoom(c, _zoom));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: widget.hauteur,
            width: double.infinity,
            child: MapLibreMap(
              styleString: styleCarte,
              initialCameraPosition: CameraPosition(target: _centre ?? gouvernorats['Tunis']!, zoom: _centre == null ? 9 : _zoom),
              onMapCreated: (c) => _carte = c,
              onStyleLoadedCallback: _styleCharge,
              onMapClick: (_, p) => widget.onCentre(p.latitude, p.longitude),
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              compassEnabled: false,
              logoEnabled: false,
              attributionButtonPosition: AttributionButtonPosition.bottomRight,
            ),
          ),
        ),
      );
}
