import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'explorer_depot.dart';
import 'explorer_detail.dart';
import 'explorer_filtres.dart';
import 'explorer_modeles.dart';
import 'explorer_style.dart';
import 'position.dart';
import 'explorer_trajet.dart';
import 'explorer_villes.dart';

const _hexType = {
  TypeEtab.pharmacie: '#1FB36A',
  TypeEtab.medecin: '#4F6DF5',
  TypeEtab.infirmier: '#17B3C8',
};

/// Carte des établissements (cahier §4). Le même widget sert de panneau dans l'accueil et de page
/// plein écran : son état (caméra, sélection, filtres, itinéraire) est donc conservé en passant de l'un à l'autre.
class PageExplorer extends StatefulWidget {
  const PageExplorer({super.key, this.onOuvrirEtablissement});

  /// Optionnel : remplace l'ouverture de la fiche détail par défaut.
  final void Function(Etablissement)? onOuvrirEtablissement;

  @override
  State<PageExplorer> createState() => _PageExplorerState();
}

class _PageExplorerState extends State<PageExplorer> {
  static const _tunis = LatLng(36.8065, 10.1815);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';
  static const _zoom = 14.3, _inclinaison = 45.0, _cap = -12.0;
  // Sur Android et iOS, les images de la carte sont comptées en pixels physiques
  double get _echelle => kIsWeb ? 1 : MediaQuery.devicePixelRatioOf(context);
  double get _tailleNormale => 0.5 * _echelle;
  double get _tailleSelection => 0.72 * _echelle;

  final _depot = ExplorerDepot();
  final _rechercheCtrl = TextEditingController();

  MapLibreMapController? _map;
  bool _styleCharge = false;
  bool _erreurCarte = false;
  int _cleCarte = 0;
  Timer? _delaiCarte;
  bool _en3D = true;
  bool _choixVille = false;
  LatLng _centre = _tunis;
  LatLng? _moi;

  /// Ville ou lieu choisi par le client ; null = sa position (ou Tunis tant qu'elle est inconnue).
  String? _autourDe;

  List<Etablissement> _tous = [];
  List<String> _specialites = [];
  TypeEtab? _type;
  ExplorerFiltres _filtres = ExplorerFiltres();
  Etablissement? _sel;
  bool _liste = false;
  bool _chargement = true;
  bool _erreurDonnees = false;

  /// Numéro du dernier chargement : une réponse plus ancienne est ignorée.
  int _demande = 0;

  Trajet? _trajet;
  bool _calculTrajet = false;
  Line? _ligne;

  final Map<String, Etablissement> _parSymbole = {};
  final Map<String, Symbol> _symboleDe = {};
  Circle? _halo, _point, _anneau;

  // Les mises à jour de la carte sont mises en file : jamais deux en parallèle.
  bool _majEnCours = false, _majEncore = false;
  // Un appui sur un marqueur ne doit pas être pris pour un appui sur la carte vide.
  DateTime _dernierAppuiMarqueur = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _delaiCarte?.cancel();
    _rechercheCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _depot.specialites().then((s) {
      if (mounted) setState(() => _specialites = s);
    }).catchError((_) {});
    // Les établissements s'affichent tout de suite ; la position, plus lente, les reclasse ensuite
    await Future.wait([_recharger(), _localiser(auto: true)]);
  }

  // ---------- Données ----------

  Future<void> _recharger() async {
    final demande = ++_demande;
    if (mounted) {
      setState(() {
        _chargement = true;
        _erreurDonnees = false;
      });
    }
    try {
      final liste = await _depot.charger(lat: _centre.latitude, lng: _centre.longitude);
      if (!mounted || demande != _demande) return;
      _tous = liste;
    } catch (e) {
      debugPrint('Établissements : $e');
      if (!mounted || demande != _demande) return;
      _erreurDonnees = true;
    }
    setState(() => _chargement = false);
    _majMarqueurs();
  }

  List<Etablissement> get _visibles {
    final q = sansAccents(_rechercheCtrl.text.trim());
    final liste = _tous.where((e) {
      if (e.surCarte) e.distanceKm = distanceEntre(_centre.latitude, _centre.longitude, e.lat, e.lng);
      if (_type != null && e.type != _type) return false;
      if (q.isNotEmpty && !sansAccents('${e.nom} ${e.sousTitre ?? ''} ${e.adresse ?? ''}').contains(q)) return false;
      return _filtres.accepte(e);
    }).toList();
    return liste..sort((a, b) => (a.distanceKm ?? 1e9).compareTo(b.distanceKm ?? 1e9));
  }

  Etablissement? get _pharmacieDeGarde {
    final g = _tous.where((e) => e.type == TypeEtab.pharmacie && e.deGarde && e.ouvert).toList()
      ..sort((a, b) => distanceEntre(_centre.latitude, _centre.longitude, a.lat, a.lng)
          .compareTo(distanceEntre(_centre.latitude, _centre.longitude, b.lat, b.lng)));
    return g.isEmpty ? null : g.first;
  }

  // ---------- Localisation et caméra ----------

  /// [auto] : à l'ouverture de la page, un refus reste silencieux.
  Future<void> _localiser({bool auto = false}) async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        if (!auto) _info('Activez la localisation pour vous situer sur la carte.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: reglagesPosition(discret: auto));
      if (!mounted) return;
      final villeChoisie = auto && (_autourDe != null || !enTunisie(pos.latitude, pos.longitude));
      setState(() {
        _moi = LatLng(pos.latitude, pos.longitude);
        if (villeChoisie) {
          _autourDe ??= 'Tunis'; // position hors de Tunisie
        } else {
          _centre = _moi!;
          _autourDe = null;
        }
      });
      _majMoi();
      if (villeChoisie) return;
      _recentrer();
      await _recharger();
    } catch (_) {
      if (!auto) _info('Position introuvable pour le moment.');
    }
  }

  void _recentrer({LatLng? cible, double? zoom}) {
    final c = _map;
    if (c == null || !_styleCharge) return;
    c.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(
      target: cible ?? _centre,
      zoom: zoom ?? _zoom,
      tilt: _en3D ? _inclinaison : 0,
      bearing: _en3D ? _cap : 0,
    )));
  }

  void _basculer3D() {
    setState(() => _en3D = !_en3D);
    _map?.animateCamera(CameraUpdate.tiltTo(_en3D ? _inclinaison : 0));
    if (!_en3D) _map?.animateCamera(CameraUpdate.bearingTo(0));
  }

  Future<void> _majMoi() async {
    final c = _map;
    if (c == null || !_styleCharge || _moi == null) return;
    try {
      if (_halo != null) await c.removeCircle(_halo!);
      if (_point != null) await c.removeCircle(_point!);
      _halo = await c.addCircle(CircleOptions(geometry: _moi!, circleRadius: 24, circleColor: '#1546D6', circleOpacity: 0.14, circleStrokeWidth: 0));
      _point = await c.addCircle(CircleOptions(geometry: _moi!, circleRadius: 8, circleColor: '#1546D6', circleStrokeColor: '#FFFFFF', circleStrokeWidth: 3.5));
    } catch (_) {}
  }

  // ---------- Marqueurs ----------

  /// Marqueur en goutte : dégradé de la couleur du type, anneau blanc et icône.
  Future<Uint8List> _pin(Color c, IconData icone) async {
    const w = 108.0, h = 138.0, r = 44.0;
    const centre = Offset(w / 2, 52);
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    final path = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: r))
      ..moveTo(w / 2 - 18, 84)
      ..lineTo(w / 2, h - 6)
      ..lineTo(w / 2 + 18, 84)
      ..close();
    cv.drawShadow(path, const Color(0xFF0B2A8A), 6, true);
    cv.drawPath(path, Paint()..shader = ui.Gradient.linear(const Offset(0, 8), const Offset(0, h), [Color.lerp(c, Colors.white, 0.28)!, c]));
    cv.drawCircle(centre, 33, Paint()..color = Colors.white.withValues(alpha: 0.95)..style = PaintingStyle.stroke..strokeWidth = 3.5);
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(icone.codePoint), style: TextStyle(fontSize: 40, fontFamily: icone.fontFamily, package: icone.fontPackage, color: Colors.white)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(cv, centre - Offset(tp.width / 2, tp.height / 2));
    final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    return bd!.buffer.asUint8List();
  }

  /// Oublie tout ce qui appartenait à l'ancienne carte.
  void _oublierCarte() {
    _delaiCarte?.cancel();
    _map = null;
    _styleCharge = false;
    _erreurCarte = false;
    _halo = _point = _anneau = null;
    _ligne = null;
    _parSymbole.clear();
    _symboleDe.clear();
  }

  Future<void> _onStyleCharge() async {
    final c = _map;
    if (c == null || !mounted) return;
    _delaiCarte?.cancel();
    if (_erreurCarte) setState(() => _erreurCarte = false);
    for (final t in TypeEtab.values) {
      await c.addImage('pin_${t.name}', await _pin(couleurType(t), iconeType(t)));
    }
    await c.addImage('pin_garde', await _pin(const Color(0xFFC77700), Icons.nightlight_round));
    // Deux établissements voisins restent tous les deux visibles
    await c.setSymbolIconAllowOverlap(true);
    if (!mounted || _map != c) return;
    _styleCharge = true;
    _recentrer();
    await _majMarqueurs();
    await _majMoi();
    await _dessinerTrajet();
  }

  /// Met à jour les marqueurs, une seule opération à la fois ; si une demande arrive
  /// pendant le travail, elle est rejouée juste après (évite doublons et marqueurs fantômes).
  Future<void> _majMarqueurs() async {
    if (_map == null || !_styleCharge) return;
    if (_majEnCours) {
      _majEncore = true;
      return;
    }
    _majEnCours = true;
    try {
      do {
        _majEncore = false;
        await _appliquerMarqueurs();
      } while (_majEncore);
    } catch (_) {
    } finally {
      _majEnCours = false;
    }
  }

  Future<void> _appliquerMarqueurs() async {
    final c = _map!;
    await c.clearSymbols();
    _parSymbole.clear();
    _symboleDe.clear();
    _anneau = null;
    final v = _visibles.where((e) => e.surCarte).toList();
    if (_sel != null) {
      // Après un rechargement, la sélection pointe vers la fiche à jour
      final actuel = v.where((e) => e.id == _sel!.id).firstOrNull;
      if (mounted) setState(() => _sel = actuel);
      if (actuel == null) await _effacerTrajet();
    }
    if (v.isEmpty) return;
    final symboles = await c.addSymbols([
      for (final e in v)
        SymbolOptions(geometry: LatLng(e.lat, e.lng), iconImage: e.deGarde ? 'pin_garde' : 'pin_${e.type.name}', iconSize: e.id == _sel?.id ? _tailleSelection : _tailleNormale, iconAnchor: 'bottom'),
    ]);
    for (var i = 0; i < symboles.length; i++) {
      _parSymbole[symboles[i].id] = v[i];
      _symboleDe[v[i].id] = symboles[i];
    }
    if (_sel != null) await _majAnneau(_sel!);
  }

  Future<void> _majAnneau(Etablissement e) async {
    final c = _map;
    if (c == null) return;
    if (_anneau != null) {
      try {
        await c.removeCircle(_anneau!);
      } catch (_) {}
      _anneau = null;
    }
    _anneau = await c.addCircle(CircleOptions(
      geometry: LatLng(e.lat, e.lng), circleRadius: 34, circleColor: _hexType[e.type]!, circleOpacity: 0.2,
      circleStrokeColor: _hexType[e.type]!, circleStrokeWidth: 1.5, circleStrokeOpacity: 0.55,
    ));
  }

  Future<void> _choisir(Etablissement? e, {bool centrer = false}) async {
    final ancien = _sel;
    if (e != null && !e.surCarte) return _ouvrir(e);
    if (ancien?.id != e?.id) await _effacerTrajet();
    if (mounted) setState(() => _sel = e);
    final c = _map;
    if (c == null) return;
    try {
      if (ancien != null && _symboleDe[ancien.id] != null) await c.updateSymbol(_symboleDe[ancien.id]!, SymbolOptions(iconSize: _tailleNormale));
      if (e == null) {
        if (_anneau != null) {
          await c.removeCircle(_anneau!);
          _anneau = null;
        }
      } else {
        if (_symboleDe[e.id] != null) await c.updateSymbol(_symboleDe[e.id]!, SymbolOptions(iconSize: _tailleSelection));
        await _majAnneau(e);
        if (centrer) c.animateCamera(CameraUpdate.newLatLng(LatLng(e.lat, e.lng)));
      }
    } catch (_) {}
  }

  void _aucunChangement() {
    setState(() {});
    _majMarqueurs();
  }

  void _ouvrir(Etablissement e) {
    if (widget.onOuvrirEtablissement != null) {
      widget.onOuvrirEtablissement!(e);
    } else {
      ouvrirDetail(context, e);
    }
  }

  void _info(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ---------- Itinéraire ----------

  Future<void> _itineraire(Etablissement e) async {
    if (_calculTrajet) return;
    setState(() => _calculTrajet = true);
    if (_moi == null) await _localiser(auto: true);
    final t = !mounted || _moi == null ? null : await calculerTrajet((_moi!.latitude, _moi!.longitude), (e.lat, e.lng));
    if (!mounted) return;
    setState(() => _calculTrajet = false);
    if (_sel?.id != e.id) return;
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_moi == null ? 'Activez la localisation pour voir le trajet ici.' : 'Itinéraire indisponible pour le moment.'),
        action: SnackBarAction(
          label: 'Google Maps',
          onPressed: () => lancer(context, 'https://www.google.com/maps/dir/?api=1&destination=${e.lat},${e.lng}'),
        ),
      ));
      return;
    }
    setState(() => _trajet = t);
    await _dessinerTrajet(cadrer: true);
  }

  Future<void> _dessinerTrajet({bool cadrer = false}) async {
    final c = _map, t = _trajet;
    if (c == null || !_styleCharge || t == null) return;
    try {
      if (_ligne != null) await c.removeLine(_ligne!);
      final points = [for (final (lat, lng) in t.points) LatLng(lat, lng)];
      _ligne = await c.addLine(LineOptions(geometry: points, lineColor: '#1548B8', lineWidth: 5, lineOpacity: 0.9, lineJoin: 'round'));
      if (!cadrer || !mounted) return;
      var s = points.first.latitude, n = s, o = points.first.longitude, e = o;
      for (final p in points) {
        s = math.min(s, p.latitude);
        n = math.max(n, p.latitude);
        o = math.min(o, p.longitude);
        e = math.max(e, p.longitude);
      }
      final h = context.size?.height ?? 400;
      await c.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: LatLng(s, o), northeast: LatLng(n, e)),
        left: 50, right: 60, top: math.min(130, h * .3), bottom: math.min(170, h * .36),
      ));
    } catch (e) {
      debugPrint('Tracé : $e');
    }
  }

  Future<void> _effacerTrajet() async {
    if (_trajet == null) return;
    if (mounted) setState(() => _trajet = null);
    final l = _ligne;
    _ligne = null;
    try {
      if (l != null) await _map?.removeLine(l);
    } catch (_) {}
  }

  // ---------- Recherche / ville / filtres ----------

  Future<void> _soumettreRecherche(String texte) async {
    final q = texte.trim();
    if (q.isEmpty) return;
    final local = _visibles;
    if (local.isNotEmpty) {
      final sur = local.where((e) => e.surCarte).firstOrNull;
      setState(() => _liste = sur == null);
      if (sur != null) _choisir(sur, centrer: true);
      return;
    }
    try {
      final r = await http.get(
        Uri.https('nominatim.openstreetmap.org', '/search', {'q': q, 'format': 'json', 'limit': '1', 'countrycodes': 'tn'}),
        headers: {'User-Agent': 'Sa7tikBinydik/1.0 (sahtik_binydik)'},
      ).timeout(const Duration(seconds: 12));
      final l = jsonDecode(r.body) as List;
      if (!mounted) return;
      if (l.isEmpty && _allerAuGouvernorat(q)) return;
      if (l.isEmpty) return _info('Aucun établissement ni lieu trouvé pour « $q ».');
      // Un lieu a été trouvé : la carte s'y déplace et le champ se vide pour montrer ses établissements
      _rechercheCtrl.clear();
      _allerA(q, LatLng(double.parse(l[0]['lat']), double.parse(l[0]['lon'])));
    } catch (_) {
      if (!mounted) return;
      if (_allerAuGouvernorat(q)) return;
      _info('Recherche impossible. Vérifiez votre connexion.');
    }
  }

  /// Repli du cahier §13 : si le lieu est introuvable ou le service en panne, on va au gouvernorat nommé.
  bool _allerAuGouvernorat(String q) {
    final nom = gouvernoratDans(q);
    if (nom == null) return false;
    final g = gouvernorats[nom]!;
    _rechercheCtrl.clear();
    _allerA(nom, LatLng(g[0], g[1]));
    return true;
  }

  void _choisirVille() {
    FocusManager.instance.primaryFocus?.unfocus();
    _choisir(null);
    setState(() {
      _liste = false;
      _choixVille = true;
    });
  }

  /// Déplace la caméra pendant le défilement, sans encore recharger les établissements.
  void _apercuVille(String nom) {
    final g = gouvernorats[nom]!;
    _recentrer(cible: LatLng(g[0], g[1]), zoom: 12.5);
  }

  void _allerA(String nom, LatLng lieu) {
    if (!mounted) return;
    setState(() {
      _autourDe = nom;
      _centre = lieu;
      _liste = false;
    });
    _choisir(null);
    _recentrer(cible: lieu, zoom: 13);
    _recharger();
  }

  Future<void> _ouvrirFiltres() async {
    final f = await ouvrirFiltres(context, actuels: _filtres, specialites: _specialites);
    if (f == null) return;
    _filtres = f;
    _aucunChangement();
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.fond,
      child: Stack(children: [
        // La carte reste montée sous la liste : elle n'est jamais rechargée
        Positioned.fill(child: _vueCarte()),
        if (!_liste) Positioned.fill(child: IgnorePointer(child: _teinte())),
        if (_liste) Positioned.fill(child: PointerInterceptor(child: _vueListe())),
        if (!_liste && !_choixVille)
          Positioned(
            left: 12, right: 12, bottom: 34, // laisse lisible l'attribution OpenStreetMap, obligatoire
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360), child: _bas()),
                ),
              ),
              const SizedBox(width: 10),
              PointerInterceptor(child: _commandes()),
            ]),
          ),
        Positioned(top: 0, left: 0, right: 0, child: SafeArea(bottom: false, child: _entete())),
        if (_choixVille && !_liste)
          Positioned(
            left: 12, right: 12, bottom: 34,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: PointerInterceptor(
                  child: RoueVilles(
                    villes: gouvernorats.keys.toList(),
                    initiale: _autourDe,
                    onApercu: _apercuVille,
                    onValider: (nom) {
                      setState(() => _choixVille = false);
                      final g = gouvernorats[nom]!;
                      _allerA(nom, LatLng(g[0], g[1]));
                    },
                    onAnnuler: () {
                      setState(() => _choixVille = false);
                      _recentrer();
                    },
                  ),
                ),
              ),
            ),
          ),
        if (_erreurCarte && !_liste)
          Center(
            child: PointerInterceptor(
              child: FilledButton.icon(
                onPressed: () => setState(() {
                  _oublierCarte();
                  _cleCarte++;
                }),
                icon: const Icon(Icons.refresh),
                label: const Text('La carte ne charge pas. Réessayer'),
              ),
            ),
          ),
      ]),
    );
  }

  /// Voile bleu pâle : adoucit la carte et fond ses bords avec l'interface.
  Widget _teinte() => const DecoratedBox(
        decoration: BoxDecoration(color: Color(0x145B7CFF)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xD9E4ECFF), Color(0x00E4ECFF), Color(0x00E4ECFF), Color(0x80E4ECFF)],
              stops: [0, 0.24, 0.8, 1],
            ),
          ),
          child: SizedBox.expand(),
        ),
      );

  Widget _vueCarte() => MapLibreMap(
        styleString: _style,
        initialCameraPosition: CameraPosition(target: _centre, zoom: _zoom, tilt: _en3D ? _inclinaison : 0, bearing: _en3D ? _cap : 0),
        key: ValueKey(_cleCarte),
        onMapCreated: (c) {
          _oublierCarte();
          _map = c;
          _delaiCarte = Timer(const Duration(seconds: 15), () {
            if (mounted && !_styleCharge) setState(() => _erreurCarte = true);
          });
          c.onSymbolTapped.add((s) {
            _dernierAppuiMarqueur = DateTime.now();
            final e = _parSymbole[s.id];
            if (e != null) _choisir(e, centrer: true);
          });
        },
        onStyleLoadedCallback: _onStyleCharge,
        onMapClick: (_, _) {
          if (DateTime.now().difference(_dernierAppuiMarqueur).inMilliseconds < 400) return;
          _choisir(null);
        },
        compassEnabled: false,
        // La surface par défaut devient noire après une fenêtre système (autorisation, appareil photo)
        androidView: const AndroidMapView(surface: AndroidMapSurface.textureView),
      );

  /// Bas de la carte : établissement choisi, sinon l'information la plus utile du moment.
  Widget _bas() {
    final sel = _sel;
    if (sel != null) {
      return PointerInterceptor(
        key: ValueKey(sel.id),
        child: CarteEtabCompacte(
          sel,
          trajet: _trajet,
          calcul: _calculTrajet,
          onOuvrir: () => _ouvrir(sel),
          onItineraire: () => _itineraire(sel),
          onFermer: () => _choisir(null),
        ),
      );
    }
    if (_chargement && _tous.isEmpty) return _avis(Icons.hourglass_empty, 'Recherche des établissements…');
    if (_erreurDonnees) return _avis(Icons.cloud_off_outlined, 'Établissements indisponibles.', action: 'Réessayer', onTap: _recharger);
    final v = _visibles;
    final sur = v.where((e) => e.surCarte).toList();
    if (sur.isEmpty) {
      return v.isEmpty
          ? _avis(Icons.search_off, 'Aucun établissement inscrit ne correspond.')
          : _avis(Icons.home_work_outlined, '${v.length} soignant${v.length > 1 ? 's' : ''} sans position sur la carte.', action: 'Voir la liste', onTap: () => setState(() => _liste = true));
    }
    final proche = sur.first;
    if ((proche.distanceKm ?? 0) > 25) {
      return _avis(Icons.near_me_outlined, 'Le plus proche : ${proche.nom}, à ${formatDistance(proche.distanceKm)}.', action: 'Y aller', onTap: () => _choisir(proche, centrer: true));
    }
    final garde = _pharmacieDeGarde;
    if (garde != null) {
      return _avis(Icons.nightlight_round, 'De garde : ${garde.nom}${garde.ouvertJusqua != null ? ', jusqu’à ${garde.ouvertJusqua}' : ''}.', action: 'Voir', onTap: () {
        // Un filtre actif ne doit pas masquer la pharmacie de garde demandée
        _type = null;
        _filtres = ExplorerFiltres();
        _rechercheCtrl.clear();
        _aucunChangement();
        _choisir(garde, centrer: true);
      });
    }
    return const SizedBox.shrink();
  }

  Widget _avis(IconData icone, String texte, {String? action, VoidCallback? onTap}) => PointerInterceptor(
        child: _verre(
          radius: 16,
          padding: EdgeInsets.fromLTRB(12, action == null ? 11 : 3, action == null ? 14 : 4, action == null ? 11 : 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, size: 18, color: Palette.bleu),
            const SizedBox(width: 8),
            Flexible(child: Text(texte, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Palette.texte, height: 1.3))),
            if (action != null) TextButton(onPressed: onTap, child: Text(action)),
          ]),
        ),
      );

  Widget _commandes() => _verre(
        radius: 16,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _bouton(Icons.add, 'Zoomer', () => _map?.animateCamera(CameraUpdate.zoomIn())),
          _bouton(Icons.remove, 'Dézoomer', () => _map?.animateCamera(CameraUpdate.zoomOut())),
          _bouton(Icons.threed_rotation, _en3D ? 'Vue à plat' : 'Vue en relief', _basculer3D, actif: _en3D),
          _bouton(Icons.my_location, 'Ma position', _localiser),
        ]),
      );

  Widget _entete() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          PointerInterceptor(
            child: Row(children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: _verre(
                    radius: 16,
                    padding: const EdgeInsets.only(left: 14),
                    child: Row(children: [
                      const Icon(Icons.search, color: Palette.bleu, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _rechercheCtrl,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => _aucunChangement(),
                          onSubmitted: _soumettreRecherche,
                          style: const TextStyle(fontSize: 14, color: Palette.texte),
                          decoration: const InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                            hintText: 'Nom, spécialité, ville ou adresse',
                            hintStyle: TextStyle(color: Palette.doux, fontSize: 14),
                          ),
                        ),
                      ),
                      if (_rechercheCtrl.text.isNotEmpty)
                        _bouton(Icons.close, 'Effacer la recherche', () {
                          _rechercheCtrl.clear();
                          _aucunChangement();
                        }),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _verre(
                radius: 16,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Badge(
                    isLabelVisible: _filtres.actifs > 0,
                    label: Text('${_filtres.actifs}'),
                    offset: const Offset(-4, 4),
                    child: _bouton(Icons.tune, 'Filtres', _ouvrirFiltres),
                  ),
                  _bouton(_liste ? Icons.map_outlined : Icons.format_list_bulleted, _liste ? 'Voir la carte' : 'Voir la liste', () => setState(() => _liste = !_liste)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
              _puce(Icons.place_outlined, _autourDe ?? (_moi == null ? 'Tunis' : 'Autour de moi'), false, _choisirVille, menu: true),
              _puce(Icons.local_pharmacy_outlined, 'Pharmacies', _type == TypeEtab.pharmacie, () => _basculerType(TypeEtab.pharmacie)),
              _puce(Icons.nightlight_round, 'De garde', _filtres.deGarde, () {
                _filtres = _filtres.copie()..deGarde = !_filtres.deGarde;
                if (_filtres.deGarde && _type != null) _type = TypeEtab.pharmacie;
                _aucunChangement();
              }),
              _puce(Icons.medical_services_outlined, 'Médecins', _type == TypeEtab.medecin, () => _basculerType(TypeEtab.medecin)),
              _puce(Icons.vaccines_outlined, 'Infirmiers', _type == TypeEtab.infirmier, () => _basculerType(TypeEtab.infirmier)),
            ]),
          ),
        ]),
      );

  void _basculerType(TypeEtab t) {
    _type = _type == t ? null : t;
    // « De garde » ne concerne que les pharmacies
    if (_type != null && _type != TypeEtab.pharmacie && _filtres.deGarde) _filtres = _filtres.copie()..deGarde = false;
    _aucunChangement();
  }

  Widget _puce(IconData icone, String label, bool on, VoidCallback tap, {bool menu = false}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: PointerInterceptor(
          child: Semantics(
            button: true,
            selected: on,
            child: Material(
              color: on ? Palette.bleu : Colors.white.withValues(alpha: .95),
              shape: StadiumBorder(side: BorderSide(color: on ? Palette.bleu : const Color(0xFFD9E2F1))),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: tap,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icone, size: 16, color: on ? Colors.white : Palette.bleu),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : Palette.texte)),
                    ),
                    if (menu) const Icon(Icons.keyboard_arrow_down, size: 18, color: Palette.doux),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _vueListe() {
    final v = _visibles;
    if (v.isEmpty) {
      return ColoredBox(
        color: Palette.fond,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 110, 24, 24),
            child: Text(_chargement ? 'Recherche des établissements…' : 'Aucun établissement inscrit ne correspond.', textAlign: TextAlign.center, style: const TextStyle(color: Palette.doux)),
          ),
        ),
      );
    }
    return ColoredBox(
      color: Palette.fond,
      child: LayoutBuilder(builder: (_, c) {
        final colonnes = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 720 ? 2 : 1);
        final largeur = (c.maxWidth - 32 - 14 * (colonnes - 1)) / colonnes;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 122, 16, 20),
          child: Wrap(spacing: 14, runSpacing: 14, children: [
            for (final e in v.take(60)) SizedBox(width: largeur, child: CarteEtab(e, detaillee: true, onTap: () => _ouvrir(e))),
          ]),
        );
      }),
    );
  }

  Widget _bouton(IconData i, String aide, VoidCallback tap, {bool actif = false}) => IconButton(
        tooltip: aide,
        onPressed: tap,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        icon: Icon(i, size: 20, color: actif ? Colors.white : Palette.bleu),
        style: IconButton.styleFrom(
          backgroundColor: actif ? Palette.bleu : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );

  Widget _verre({required Widget child, double radius = 24, EdgeInsets? padding}) => Material(
        color: Colors.white.withValues(alpha: .95),
        elevation: 3,
        shadowColor: const Color(0x330A2A66),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: const BorderSide(color: Colors.white)),
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      );
}