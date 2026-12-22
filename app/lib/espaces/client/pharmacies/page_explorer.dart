import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import 'explorer_depot.dart';
import 'explorer_detail.dart';
import 'explorer_filtres.dart';
import 'explorer_modeles.dart';
import 'explorer_style.dart';

const _hexType = {
  TypeEtab.pharmacie: '#1FB36A',
  TypeEtab.medecin: '#4F6DF5',
  TypeEtab.infirmier: '#17B3C8',
};

class PageExplorer extends StatefulWidget {
  const PageExplorer({super.key, this.onProfil, this.onNotifications, this.onOuvrirEtablissement});

  final VoidCallback? onProfil;
  final VoidCallback? onNotifications;

  /// Optionnel : remplace l'ouverture de la fiche détail par défaut.
  final void Function(Etablissement)? onOuvrirEtablissement;

  @override
  State<PageExplorer> createState() => _PageExplorerState();
}

class _PageExplorerState extends State<PageExplorer> {
  static const _tunis = LatLng(36.8065, 10.1815);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';
  static const _zoom = 14.3, _inclinaison = 45.0, _cap = -12.0;
  static const _tailleNormale = 0.5, _tailleSelection = 0.72;

  final _depot = ExplorerDepot();
  final _rechercheCtrl = TextEditingController();

  MapLibreMapController? _map;
  bool _styleCharge = false;
  bool _erreurCarte = false;
  int _cleCarte = 0;
  Timer? _delaiCarte;
  bool _en3D = true;
  LatLng _centre = _tunis;
  LatLng? _moi;
  String _ville = 'Tunis';

  List<Etablissement> _tous = [];
  List<String> _specialites = [];
  TypeEtab? _type = TypeEtab.pharmacie;
  ExplorerFiltres _filtres = ExplorerFiltres();
  Etablissement? _sel;
  bool _liste = false;
  bool _chargement = true;
  int _notifs = 0;
  String? _avatar;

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
    _depot.notificationsNonLues().then((n) => mounted ? setState(() => _notifs = n) : null);
    _depot.avatarUrl().then((u) => mounted ? setState(() => _avatar = u) : null);
    _depot.specialites().then((s) => mounted ? setState(() => _specialites = s) : null);
    await _localiser(recharger: false);
    await _recharger();
  }

  // ---------- Données ----------

  Future<void> _recharger() async {
    if (mounted) setState(() => _chargement = true);
    try {
      _tous = await _depot.charger(lat: _centre.latitude, lng: _centre.longitude);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de charger les établissements.')));
    }
    if (mounted) setState(() => _chargement = false);
    _majMarqueurs();
  }

  LatLng get _reference => _moi ?? _centre;

  List<Etablissement> get _visibles {
    final q = _rechercheCtrl.text.trim().toLowerCase();
    return (_tous.where((e) {
      e.distanceKm = distanceEntre(_reference.latitude, _reference.longitude, e.lat, e.lng);
      if (_type != null && e.type != _type) return false;
      if (q.isNotEmpty && !e.nom.toLowerCase().contains(q)) return false;
      return _filtres.accepte(e);
    }).toList())
      ..sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
  }

  Etablissement? get _pharmacieDeGarde {
    final g = _tous.where((e) => e.type == TypeEtab.pharmacie && e.deGarde && e.ouvert).toList();
    if (g.isEmpty) return null;
    for (final e in g) {
      e.distanceKm = distanceEntre(_reference.latitude, _reference.longitude, e.lat, e.lng);
    }
    g.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    return g.first;
  }

  // ---------- Localisation et caméra ----------

  Future<void> _localiser({bool recharger = true}) async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        if (recharger && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Active la localisation pour te situer sur la carte.')));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
      _moi = LatLng(pos.latitude, pos.longitude);
      _centre = _moi!;
      if (mounted) setState(() {});
      _recentrer();
      _majMoi();
      if (recharger) await _recharger();
    } catch (_) {}
  }

  void _recentrer({LatLng? cible, double? zoom}) {
    final c = _map;
    if (c == null || !_styleCharge) return;
    c.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(
      target: cible ?? _reference,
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
      _halo = await c.addCircle(CircleOptions(geometry: _moi!, circleRadius: 30, circleColor: '#1546D6', circleOpacity: 0.16, circleStrokeColor: '#1546D6', circleStrokeWidth: 1, circleStrokeOpacity: 0.35));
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
    cv.drawCircle(centre, 33, Paint()..color = Colors.white.withOpacity(0.95)..style = PaintingStyle.stroke..strokeWidth = 3.5);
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
    _styleCharge = true;
    _recentrer();
    await _majMarqueurs();
    await _majMoi();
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
    final v = _visibles;
    if (_sel != null && !v.any((e) => e.id == _sel!.id)) {
      if (mounted) setState(() => _sel = null);
    }
    if (v.isEmpty) return;
    final symboles = await c.addSymbols([
      for (final e in v)
        SymbolOptions(geometry: LatLng(e.lat, e.lng), iconImage: 'pin_${e.type.name}', iconSize: e.id == _sel?.id ? _tailleSelection : _tailleNormale, iconAnchor: 'bottom'),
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
    if (mounted) setState(() => _sel = e);
    final c = _map;
    if (c == null) return;
    try {
      if (ancien != null && _symboleDe[ancien.id] != null) await c.updateSymbol(_symboleDe[ancien.id]!, const SymbolOptions(iconSize: _tailleNormale));
      if (e == null) {
        if (_anneau != null) {
          await c.removeCircle(_anneau!);
          _anneau = null;
        }
      } else {
        if (_symboleDe[e.id] != null) await c.updateSymbol(_symboleDe[e.id]!, const SymbolOptions(iconSize: _tailleSelection));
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

  // ---------- Recherche / ville / filtres ----------

  Future<void> _soumettreRecherche(String texte) async {
    final q = texte.trim();
    if (q.isEmpty) return;
    final local = _visibles;
    if (local.isNotEmpty) {
      if (_liste) setState(() => _liste = false);
      _choisir(local.first, centrer: true);
      return;
    }
    try {
      final r = await http.get(
        Uri.https('nominatim.openstreetmap.org', '/search', {'q': q, 'format': 'json', 'limit': '1', 'countrycodes': 'tn'}),
        headers: {'User-Agent': 'HealthConnect/1.0 (sahtik_binydik)'},
      );
      final l = jsonDecode(r.body) as List;
      if (l.isEmpty) throw Exception('vide');
      _centre = LatLng(double.parse(l[0]['lat']), double.parse(l[0]['lon']));
      _moi = null;
      _recentrer(cible: _centre, zoom: 14.5);
      await _recharger();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun résultat pour cette recherche.')));
    }
  }

  Future<void> _choisirVille() async {
    final nom = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => DraggableScrollableSheet(
        expand: false, initialChildSize: 0.6, maxChildSize: 0.9,
        builder: (_, ctrl) => ListView(controller: ctrl, children: [
          const Padding(padding: EdgeInsets.all(20), child: Text('Choisir une ville', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          for (final n in gouvernorats.keys)
            ListTile(
              leading: Icon(Icons.location_city, color: Palette.bleu),
              title: Text(n, style: TextStyle(fontWeight: n == _ville ? FontWeight.w900 : FontWeight.w500)),
              trailing: n == _ville ? Icon(Icons.check, color: Palette.bleu) : null,
              onTap: () => Navigator.pop(context, n),
            ),
        ]),
      ),
    );
    if (nom == null) return;
    final g = gouvernorats[nom]!;
    _ville = nom;
    _centre = LatLng(g[0], g[1]);
    _moi = null;
    _sel = null;
    _recentrer(cible: _centre, zoom: 13.8);
    await _recharger();
  }

  Future<void> _ouvrirFiltres() async {
    final f = await ouvrirFiltres(context, actuels: _filtres, specialites: _specialites);
    if (f == null) return;
    _filtres = f;
    _sel = null;
    _aucunChangement();
  }

  // ---------- UI ----------

  /// Sur grand écran (navigateur), le contenu reste dans une colonne de type téléphone.
  Widget _colonne(Widget child) => Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: child));

  @override
  Widget build(BuildContext context) {
    final garde = _pharmacieDeGarde;
    return Scaffold(
      backgroundColor: Palette.fond,
      body: Stack(children: [
        Positioned.fill(child: _liste ? _vueListe() : _vueCarte()),
        if (!_liste) Positioned.fill(child: IgnorePointer(child: _teinte())),
        Positioned(top: 0, left: 0, right: 0, child: SafeArea(bottom: false, child: _colonne(_entete()))),
        // Bas de l'écran : boutons de carte, carte de l'établissement, bascule, bandeau de garde.
        Positioned(
          left: 0, right: 0, bottom: 12,
          child: _colonne(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!_liste)
                Align(
                  alignment: Alignment.centerRight,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _boutonRond(Icons.threed_rotation, _basculer3D, plein: _en3D),
                    const SizedBox(height: 10),
                    _boutonRond(Icons.my_location, () => _localiser()),
                    const SizedBox(height: 12),
                  ]),
                ),
              if (!_liste)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: w)),
                  child: _sel == null
                      ? const SizedBox(key: ValueKey('vide'))
                      : Padding(key: ValueKey(_sel!.id), padding: const EdgeInsets.only(bottom: 12), child: CarteEtab(_sel!, onTap: () => _ouvrir(_sel!))),
                ),
              Center(child: _basculeCarteListe()),
              if (garde != null && _sel == null) ...[const SizedBox(height: 12), _bandeauGarde(garde)],
            ]),
          )),
        ),
        if (_erreurCarte && !_liste)
          Center(
            child: FilledButton.icon(
              onPressed: () => setState(() {
                _oublierCarte();
                _cleCarte++;
              }),
              icon: const Icon(Icons.refresh),
              label: const Text('La carte ne charge pas. Réessayer'),
            ),
          ),
        if (_chargement) const Positioned(top: 210, left: 0, right: 0, child: Center(child: CircularProgressIndicator(strokeWidth: 3))),
      ]),
    );
  }

  /// Voile bleu pâle : adoucit la carte et fond les bords avec l'interface.
  Widget _teinte() => Stack(children: [
        Positioned.fill(child: Container(color: const Color(0x1F5B7CFF))),
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE6E4ECFF), Color(0x00E4ECFF), Color(0x00E4ECFF), Color(0xCCE4ECFF)], stops: [0, 0.26, 0.72, 1]),
            ),
          ),
        ),
      ]);

  Widget _vueCarte() => MapLibreMap(
        styleString: _style,
        initialCameraPosition: CameraPosition(target: _reference, zoom: _zoom, tilt: _inclinaison, bearing: _cap),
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
        onMapClick: (_, __) {
          if (DateTime.now().difference(_dernierAppuiMarqueur).inMilliseconds < 400) return;
          _choisir(null);
        },
        compassEnabled: false,
      );

  Widget _entete() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            _verre(
              onTap: _choisirVille,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              radius: 24,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.location_on, color: Palette.bleu, size: 20),
                const SizedBox(width: 6),
                Text(_ville, style: TextStyle(fontWeight: FontWeight.w800, color: Palette.texte)),
                Icon(Icons.keyboard_arrow_down, color: Palette.texte),
              ]),
            ),
            const Spacer(),
            Stack(clipBehavior: Clip.none, children: [
              _boutonRond(Icons.notifications_none, widget.onNotifications ?? () {}),
              if (_notifs > 0)
                Positioned(
                  right: -2, top: -2,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(color: Color(0xFFE5322D), shape: BoxShape.circle),
                    child: Text('$_notifs', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: widget.onProfil,
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: ombre(0.18, 12)),
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: const Color(0xFFE6EDFF),
                  backgroundImage: _avatar != null ? NetworkImage(_avatar!) : null,
                  child: _avatar == null ? Icon(Icons.person, color: Palette.bleu) : null,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _verre(
                radius: 28,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Icon(Icons.search, color: Palette.bleu),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _rechercheCtrl,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => _aucunChangement(),
                      onSubmitted: _soumettreRecherche,
                      decoration: const InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 17),
                        hintText: 'Rechercher un établissement…',
                        hintStyle: TextStyle(color: Colors.black45),
                      ),
                    ),
                  ),
                  if (_rechercheCtrl.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _rechercheCtrl.clear();
                        _aucunChangement();
                      },
                      child: const Icon(Icons.close, size: 20, color: Colors.black38),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Stack(clipBehavior: Clip.none, children: [
              _boutonRond(Icons.tune, _ouvrirFiltres, plein: true),
              if (_filtres.actifs > 0)
                Positioned(
                  right: -2, top: -2,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(color: Palette.ambre, shape: BoxShape.circle),
                    child: Text('${_filtres.actifs}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ),
            ]),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              _puceType(TypeEtab.pharmacie, 'Pharmacie', Icons.local_pharmacy),
              _puceType(TypeEtab.medecin, 'Médecin', Icons.medical_services),
              _puceType(TypeEtab.infirmier, 'Infirmier', Icons.vaccines),
            ]),
          ),
        ]),
      );

  Widget _puceType(TypeEtab t, String label, IconData icone) {
    final on = _type == t;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: () {
          _type = on ? null : t;
          _sel = null;
          _aucunChangement();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: on ? Palette.bleu : Colors.white.withOpacity(0.94), borderRadius: BorderRadius.circular(24), boxShadow: ombre(on ? 0.3 : 0.12, 12)),
          child: Row(children: [
            Icon(icone, size: 18, color: on ? Colors.white : Palette.bleu),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : Palette.texte)),
          ]),
        ),
      ),
    );
  }

  Widget _basculeCarteListe() => _verre(
        radius: 30,
        padding: const EdgeInsets.all(4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _segment('Carte', Icons.map_outlined, !_liste, () => setState(() => _liste = false)),
          _segment('Liste', Icons.format_list_bulleted, _liste, () => setState(() {
                _oublierCarte();
                _liste = true;
                _sel = null;
              })),
        ]),
      );

  Widget _segment(String label, IconData i, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
          decoration: BoxDecoration(color: on ? Palette.bleu : Colors.transparent, borderRadius: BorderRadius.circular(26)),
          child: Row(children: [
            Icon(i, size: 18, color: on ? Colors.white : Palette.texte),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : Palette.texte)),
          ]),
        ),
      );

  Widget _bandeauGarde(Etablissement g) => GestureDetector(
        onTap: () {
          _filtres = _filtres.copie()..deGarde = true;
          _type = TypeEtab.pharmacie;
          _liste = false;
          setState(() {});
          _majMarqueurs();
          _choisir(g, centrer: true);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Palette.bleuFonce, Palette.bleu]),
            borderRadius: BorderRadius.circular(28),
            boxShadow: ombre(0.4, 18),
          ),
          child: Row(children: [
            Container(
              width: 46, height: 46,
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), shape: BoxShape.circle),
              child: const Icon(Icons.nightlight_round, color: Color(0xFFFFD54F), size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pharmacie de garde', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                Text(g.ouvertJusqua != null ? 'Ouverte jusqu\'à ${g.ouvertJusqua}' : 'Ouverte maintenant', style: const TextStyle(color: Colors.white70)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ]),
        ),
      );

  Widget _vueListe() {
    final v = _visibles;
    return Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFDCE6FF), Color(0xFFF3F6FF)])),
      child: v.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.only(top: 120), child: Text('Aucun résultat avec ces critères.', style: TextStyle(color: Colors.black54))))
          : _colonne(
              ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 250, 16, 120),
                itemCount: v.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (_, i) {
                  final e = v[i];
                  return TweenAnimationBuilder<double>(
                    key: ValueKey('${e.id}-${_type?.name}'),
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 320 + 70 * (i > 6 ? 6 : i)),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 22 * (1 - t)), child: child)),
                    child: CarteEtab(e, detaillee: true, onTap: () => _ouvrir(e)),
                  );
                },
              ),
            ),
    );
  }

  Widget _boutonRond(IconData i, VoidCallback tap, {bool plein = false}) => GestureDetector(
        onTap: tap,
        child: Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: plein ? Palette.bleu : Colors.white.withOpacity(0.96), shape: BoxShape.circle, boxShadow: ombre(plein ? 0.35 : 0.18, 12)),
          child: Icon(i, color: plein ? Colors.white : Palette.bleu),
        ),
      );

  Widget _verre({required Widget child, double radius = 24, EdgeInsets? padding, VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.95),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withOpacity(0.7)),
            boxShadow: ombre(0.16, 20),
          ),
          child: child,
        ),
      );
}
