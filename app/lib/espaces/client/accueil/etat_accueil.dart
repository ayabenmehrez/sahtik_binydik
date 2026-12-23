import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show Size, Rect;
import 'package:shared_preferences/shared_preferences.dart';

/// Options du menu. [carte] et [ia] sont aussi les deux modules de l'accueil en plein écran :
/// le menu et le bouton « Plein écran » changent donc la même valeur et restent toujours synchronisés.
enum VueClient { accueil, carte, ia, rendezVous, profil }

/// Colonne redimensionnable par sa poignée.
enum Colonne { passeport, ia }

/// État de l'accueil : vue active, largeurs choisies par le client (gardées sur l'appareil).
class EtatAccueil extends ChangeNotifier {
  static const _cles = {Colonne.passeport: 'accueil_largeur_passeport', Colonne.ia: 'accueil_largeur_ia'};

  VueClient _vue = VueClient.accueil;
  VueClient get vue => _vue;

  /// Largeurs voulues ; absente = largeur par défaut.
  final Map<Colonne, double> _largeurs = {};
  double? largeur(Colonne c) => c == Colonne.ia && _iaAgrandie ? Zones.maxIa : _largeurs[c];

  /// Élargissement temporaire pendant la saisie : n'écrase pas la largeur choisie par le client.
  bool _iaAgrandie = false;

  void agrandirIa() {
    if (_vue != VueClient.accueil || _iaAgrandie) return;
    _iaAgrandie = true;
    notifyListeners();
  }

  void reduireIa() {
    if (!_iaAgrandie) return;
    _iaAgrandie = false;
    notifyListeners();
  }

  Colonne? _glisse;
  bool get enGlissement => _glisse != null;
  bool _ferme = false;

  void aller(VueClient v) {
    if (v == _vue) return;
    _vue = v;
    _iaAgrandie = false;
    notifyListeners();
  }

  /// Bouton « Plein écran » d'un module : l'ouvre, ou revient à la vue 3 colonnes.
  void basculerPleinEcran(VueClient module) => aller(_vue == module ? VueClient.accueil : module);

  Future<void> restaurer() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_ferme) return;
      for (final e in _cles.entries) {
        final l = p.getDouble(e.value);
        if (l != null && l.isFinite && !_largeurs.containsKey(e.key)) _largeurs[e.key] = l;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Largeurs : $e');
    }
  }

  void commencerGlissement(Colonne c) {
    _glisse = c;
    notifyListeners();
  }

  void redimensionner(Colonne c, double l) {
    if (c == Colonne.ia) _iaAgrandie = false;
    if (_largeurs[c] == l) return;
    _largeurs[c] = l;
    notifyListeners();
  }

  void terminerGlissement() {
    if (_glisse == null) return;
    _glisse = null;
    notifyListeners();
    _enregistrer();
  }

  void reinitialiser(Colonne c) {
    if (c == Colonne.ia) _iaAgrandie = false;
    _largeurs.remove(c);
    notifyListeners();
    _enregistrer();
  }

  Future<void> _enregistrer() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final e in _cles.entries) {
        final l = _largeurs[e.key];
        l == null ? await p.remove(e.value) : await p.setDouble(e.value, l);
      }
    } catch (e) {
      debugPrint('Largeurs : $e');
    }
  }

  @override
  void dispose() {
    _ferme = true;
    super.dispose();
  }
}

enum Format { large, moyen, etroit }

/// Position de chaque zone de l'accueil. Calcul pur : mêmes règles pour le glissement, le clavier et les tests.
class Zones {
  const Zones({
    required this.format,
    required this.passeport,
    required this.carte,
    required this.infos,
    required this.ia,
    this.poigneePasseport,
    this.poigneeIa,
  });

  final Format format;

  /// Sur téléphone, [ia] est la barre « Demander à Sa7tik » : le chat s'ouvre en plein écran.
  final Rect passeport, carte, infos, ia;
  final Rect? poigneePasseport, poigneeIa;

  static const ecart = 18.0;
  static const minPasseport = 252.0, maxPasseport = 380.0;
  static const minIa = 320.0, maxIa = 780.0;
  static const minCarte = 340.0;

  static Format formatPour(double largeurEcran) => largeurEcran >= 1040
      ? Format.large
      : largeurEcran >= 720
          ? Format.moyen
          : Format.etroit;

  static double _borner(double v, double min, double max) => math.max(min, math.min(v, math.max(min, max)));

  static Zones calculer(Size s, Format format, {double? passeport, double? ia}) {
    final w = s.width, h = s.height;
    switch (format) {
      case Format.large:
        final p = _borner(passeport ?? w * .225, minPasseport, math.min(maxPasseport, w - minIa - minCarte - 2 * ecart));
        final i = _borner(ia ?? w * .29, minIa, math.min(maxIa, w - p - minCarte - 2 * ecart));
        final c = w - p - i - 2 * ecart;
        final hInfos = h >= 620 ? 118.0 : 104.0;
        final hCarte = math.max(0.0, h - hInfos - ecart);
        return Zones(
          format: format,
          passeport: Rect.fromLTWH(0, 0, p, h),
          carte: Rect.fromLTWH(p + ecart, 0, c, hCarte),
          infos: Rect.fromLTWH(p + ecart, hCarte + ecart, c, hInfos),
          ia: Rect.fromLTWH(p + c + 2 * ecart, 0, i, h),
          poigneePasseport: Rect.fromLTWH(p, 0, ecart, h),
          poigneeIa: Rect.fromLTWH(p + ecart + c, 0, ecart, h),
        );
      case Format.moyen:
        const haut = 132.0;
        final i = _borner(ia ?? w * .47, minIa, math.min(maxIa, w - minCarte - ecart));
        final c = w - i - ecart;
        final hBas = math.max(0.0, h - haut - ecart);
        return Zones(
          format: format,
          passeport: Rect.fromLTWH(0, 0, w * .44, haut),
          infos: Rect.fromLTWH(w * .44 + ecart, 0, w * .56 - ecart, haut),
          carte: Rect.fromLTWH(0, haut + ecart, c, hBas),
          ia: Rect.fromLTWH(c + ecart, haut + ecart, i, hBas),
          poigneeIa: Rect.fromLTWH(c, haut + ecart, ecart, hBas),
        );
      case Format.etroit:
        const e = 10.0, hPasseport = 104.0, hInfos = 92.0, hIa = 56.0;
        final hCarte = math.max(0.0, h - hPasseport - hInfos - hIa - 3 * e);
        return Zones(
          format: format,
          passeport: Rect.fromLTWH(0, 0, w, hPasseport),
          infos: Rect.fromLTWH(0, hPasseport + e, w, hInfos),
          carte: Rect.fromLTWH(0, hPasseport + hInfos + 2 * e, w, hCarte),
          ia: Rect.fromLTWH(0, h - hIa, w, hIa),
        );
    }
  }
}