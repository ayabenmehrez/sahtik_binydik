import 'package:flutter/foundation.dart';

/// Incrémenter cette valeur force l'application à relire le rôle du compte
/// (utile juste après l'inscription professionnelle : le rôle passe de
/// « client » à « médecin » côté serveur).
final rafraichirRole = ValueNotifier<int>(0);