import 'dart:convert';

import 'package:http/http.dart' as http;

/// Trajet routier estimé par OSRM (cahier §4.3).
class Trajet {
  const Trajet({required this.points, required this.km, required this.minutes});

  /// [latitude, longitude] le long de la route.
  final List<(double, double)> points;
  final double km;
  final int minutes;

  static Trajet? depuisJson(Map<String, dynamic> d) {
    final routes = d['routes'];
    if (d['code'] != 'Ok' || routes is! List || routes.isEmpty) return null;
    final r = routes.first as Map;
    final points = [
      for (final p in (r['geometry'] as Map)['coordinates'] as List) ((p[1] as num).toDouble(), (p[0] as num).toDouble()),
    ];
    if (points.length < 2) return null;
    final minutes = ((r['duration'] as num) / 60).round();
    return Trajet(points: points, km: (r['distance'] as num) / 1000, minutes: minutes < 1 ? 1 : minutes);
  }
}

/// null si le service ne répond pas : l'application garde alors la distance à vol d'oiseau, sans temps.
Future<Trajet?> calculerTrajet((double, double) depart, (double, double) arrivee, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .get(Uri.https(
          'router.project-osrm.org',
          '/route/v1/driving/${depart.$2},${depart.$1};${arrivee.$2},${arrivee.$1}',
          {'overview': 'full', 'geometries': 'geojson'},
        ))
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    return Trajet.depuisJson(jsonDecode(r.body) as Map<String, dynamic>);
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
