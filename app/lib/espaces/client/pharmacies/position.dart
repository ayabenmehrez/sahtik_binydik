import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Réglages de lecture de la position.
///
/// [discret] : lecture lancée par l'application, sans appui du patient. Sur Android elle passe par le GPS
/// du téléphone, sinon Google affiche sa fenêtre « précision de la localisation » à chaque ouverture.
LocationSettings reglagesPosition({required bool discret, LocationAccuracy precision = LocationAccuracy.high, Duration duree = const Duration(seconds: 10)}) =>
    discret && !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(accuracy: precision, timeLimit: duree, forceLocationManager: true)
        : LocationSettings(accuracy: precision, timeLimit: duree);

/// La Tunisie et ses abords : au-delà, la carte s'ouvre sur Tunis plutôt que sur une zone vide.
bool enTunisie(double lat, double lng) => lat >= 30 && lat <= 38 && lng >= 7 && lng <= 12;
