import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

import '../authentification/composants_auth.dart' show authBleu;
import 'explorer_depot.dart';
import 'explorer_filtres.dart';
import 'explorer_modeles.dart';

// À remplacer par les couleurs de core/theme.dart quand tu veux les unifier.
class _C {
  static const bleu = authBleu;
  static const bleuFonce = Color(0xFF0B2A8A);
  static const vert = Color(0xFF22B35E);
  static const medecin = Color(0xFF4A6CF0);
  static const infirmier = Color(0xFF1FB6C9);
  static const texte = Color(0xFF14224D);
  static const fond = Color(0xFFE9EFFF);
}

Color _couleur(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => _C.vert,
      TypeEtab.medecin => _C.medecin,
      TypeEtab.infirmier => _C.infirmier,
    };

IconData _icone(TypeEtab t) => switch (t) {
      TypeEtab.pharmacie => Icons.local_pharmacy,
      TypeEtab.medecin => Icons.medical_services,
      TypeEtab.infirmier => Icons.vaccines,
    };

class PageExplorer extends StatefulWidget {
  const PageExplorer({super.key, this.onProfil, this.onNotifications, this.onOuvrirEtablissement});

  final VoidCallback? onProfil;
  final VoidCallback? onNotifications;

  /// Appelé quand on touche la flèche de la carte d'un établissement (page détail, à venir).
  final void Function(Etablissement)? onOuvrirEtablissement;

  @override
  State<PageExplorer> createState() => _PageExplorerState();
}

class _PageExplorerState extends State<PageExplorer> {
  static const _tunis = LatLng(36.8065, 10.1815);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';

  final _depot = ExplorerDepot();
  final _rechercheCtrl = TextEditingController();

  MapLibreMapController? _map;
  bool _styleCharge = false;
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
  Circle? _halo, _point;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _rechercheCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _depot.notificationsNonLues().then((n) => mounted ? setState(() => _notifs = n) : null);
    _depot.avatarUrl().then((u) => mounted ? setState(() => _avatar = u) : null);
    _depot.specialites().then((s) => mounted ? setState(() => _specialites = s) : null);
    await _localiser(deplacer: false);
    await _recharger();
  }

  // ---------- Données ----------

  Future<void> _recharger() async {
    setState(() => _chargement = true);
    try {
      _tous = await _depot.charger(lat: _centre.latitude, lng: _centre.longitude);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de charger les établissements.')));
      }
    }
    if (mounted) setState(() => _chargement = false);
    _majMarqueurs();
  }

  LatLng get _reference => _moi ?? _centre;

  List<Etablissement> get _visibles {
    final q = _rechercheCtrl.text.trim().toLowerCase();
    final r = _tous.where((e) {
      e.distanceKm = distanceEntre(_reference.latitude, _reference.longitude, e.lat, e.lng);
      if (_type != null && e.type != _type) return false;
      if (q.isNotEmpty && !e.nom.toLowerCase().contains(q)) return false;
      return _filtres.accepte(e);
    }).toList()
      ..sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    return r;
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

  // ---------- Localisation ----------

  Future<void> _localiser({bool deplacer = true}) async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        if (deplacer && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Active la localisation pour te situer sur la carte.')));
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
      );
      _moi = LatLng(pos.latitude, pos.longitude);
      _centre = _moi!;
      if (mounted) setState(() {});
      _majMoi();
      if (deplacer) {
        _map?.animateCamera(CameraUpdate.newLatLngZoom(_moi!, 14));
        await _recharger();
      }
    } catch (_) {
      // Repli silencieux : on reste sur le centre (Tunis ou ville choisie).
    }
  }

  Future<void> _majMoi() async {
    final c = _map;
    if (c == null || !_styleCharge || _moi == null) return;
    if (_halo != null) await c.removeCircle(_halo!);
    if (_point != null) await c.removeCircle(_point!);
    _halo = await c.addCircle(CircleOptions(geometry: _moi!, circleRadius: 26, circleColor: '#1546D6', circleOpacity: 0.18));
    _point = await c.addCircle(CircleOptions(
      geometry: _moi!, circleRadius: 8, circleColor: '#1546D6', circleStrokeColor: '#FFFFFF', circleStrokeWidth: 3,
    ));
  }

  // ---------- Carte ----------

  Future<Uint8List> _pin(Color c, IconData icone) async {
    const w = 96.0, h = 124.0, r = 40.0;
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    const centre = Offset(w / 2, w / 2);
    final path = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: r))
      ..moveTo(w / 2 - 16, w - 14)
      ..lineTo(w / 2, h - 6)
      ..lineTo(w / 2 + 16, w - 14)
      ..close();
    cv.drawShadow(path, Colors.black87, 4, true);
    cv.drawPath(path, Paint()..color = c);
    cv.drawCircle(centre, r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 5);
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icone.codePoint),
        style: TextStyle(fontSize: 44, fontFamily: icone.fontFamily, package: icone.fontPackage, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(cv, centre - Offset(tp.width / 2, tp.height / 2));
    final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    return bd!.buffer.asUint8List();
  }

  Future<void> _onStyleCharge() async {
    final c = _map!;
    for (final t in TypeEtab.values) {
      await c.addImage('pin_${t.name}', await _pin(_couleur(t), _icone(t)));
    }
    _styleCharge = true;
    await _majMarqueurs();
    await _majMoi();
  }

  Future<void> _majMarqueurs() async {
    final c = _map;
    if (c == null || !_styleCharge) return;
    await c.clearSymbols();
    _parSymbole.clear();
    final v = _visibles;
    if (v.isEmpty) return;
    final symboles = await c.addSymbols([
      for (final e in v)
        SymbolOptions(geometry: LatLng(e.lat, e.lng), iconImage: 'pin_${e.type.name}', iconSize: 0.55, iconAnchor: 'bottom'),
    ]);
    for (var i = 0; i < symboles.length; i++) {
      _parSymbole[symboles[i].id] = v[i];
    }
  }

  void _choisir(Etablissement? e, {bool centrer = false}) {
    setState(() => _sel = e);
    if (e != null && centrer) _map?.animateCamera(CameraUpdate.newLatLng(LatLng(e.lat, e.lng)));
  }

  void _aucunChangement() {
    setState(() {});
    _majMarqueurs();
  }

  // ---------- Recherche / ville ----------

  Future<void> _soumettreRecherche(String texte) async {
    final q = texte.trim();
    if (q.isEmpty) return;
    final local = _visibles;
    if (local.isNotEmpty) {
      _choisir(local.first, centrer: true);
      return;
    }
    // Aucun établissement de ce nom : on cherche un lieu (Nominatim, à la validation seulement, cahier §13).
    try {
      final r = await http.get(
        Uri.https('nominatim.openstreetmap.org', '/search', {'q': q, 'format': 'json', 'limit': '1', 'countrycodes': 'tn'}),
        headers: {'User-Agent': 'HealthConnect/1.0 (sahtik_binydik)'},
      );
      final l = jsonDecode(r.body) as List;
      if (l.isEmpty) throw Exception('vide');
      final p = LatLng(double.parse(l[0]['lat']), double.parse(l[0]['lon']));
      _centre = p;
      _map?.animateCamera(CameraUpdate.newLatLngZoom(p, 14));
      await _recharger();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun résultat pour cette recherche.')));
    }
  }

  Future<void> _choisirVille() async {
    final nom = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(padding: EdgeInsets.all(20), child: Text('Choisir une ville', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            for (final n in gouvernorats.keys)
              ListTile(leading: const Icon(Icons.location_city, color: _C.bleu), title: Text(n), onTap: () => Navigator.pop(context, n)),
          ],
        ),
      ),
    );
    if (nom == null) return;
    final g = gouvernorats[nom]!;
    _ville = nom;
    _centre = LatLng(g[0], g[1]);
    _moi = null;
    _map?.animateCamera(CameraUpdate.newLatLngZoom(_centre, 13));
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

  @override
  Widget build(BuildContext context) {
    final garde = _pharmacieDeGarde;
    return Scaffold(
      backgroundColor: _C.fond,
      body: Stack(
        children: [
          Positioned.fill(child: _liste ? _vueListe() : _vueCarte()),
          Positioned(top: 0, left: 0, right: 0, child: SafeArea(bottom: false, child: _entete())),
          if (!_liste)
            Positioned(
              right: 16,
              bottom: 150 + (_sel != null ? 96 : 0),
              child: Column(children: [
                _boutonRond(Icons.navigation_outlined, () => _map?.animateCamera(CameraUpdate.bearingTo(0))),
                const SizedBox(height: 12),
                _boutonRond(Icons.my_location, () => _localiser()),
              ]),
            ),
          Positioned(
            left: 16, right: 16, bottom: 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!_liste && _sel != null) _carteSelection(_sel!),
              if (!_liste && _sel != null) const SizedBox(height: 12),
              _basculeCarteListe(),
              if (garde != null) ...[const SizedBox(height: 12), _bandeauGarde(garde)],
            ]),
          ),
          if (_chargement) const Positioned(top: 190, left: 0, right: 0, child: Center(child: CircularProgressIndicator(strokeWidth: 3))),
        ],
      ),
    );
  }

  Widget _vueCarte() => MapLibreMap(
        styleString: _style,
        initialCameraPosition: CameraPosition(target: _centre, zoom: 13.5),
        onMapCreated: (c) {
          _map = c;
          c.onSymbolTapped.add((s) {
            final e = _parSymbole[s.id];
            if (e != null) _choisir(e, centrer: true);
          });
        },
        onStyleLoadedCallback: _onStyleCharge,
        onMapClick: (_, __) => _choisir(null),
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
                const Icon(Icons.location_on, color: _C.bleu, size: 20),
                const SizedBox(width: 6),
                Text(_ville, style: const TextStyle(fontWeight: FontWeight.w700, color: _C.texte)),
                const Icon(Icons.keyboard_arrow_down, color: _C.texte),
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
              child: CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white,
                backgroundImage: _avatar != null ? NetworkImage(_avatar!) : null,
                child: _avatar == null ? const Icon(Icons.person, color: _C.bleu) : null,
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _verre(
                radius: 28,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _rechercheCtrl,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => _aucunChangement(),
                  onSubmitted: _soumettreRecherche,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Rechercher un établissement…',
                    hintStyle: TextStyle(color: Colors.black45),
                    icon: Icon(Icons.search, color: _C.bleu),
                  ),
                ),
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
                    decoration: const BoxDecoration(color: Color(0xFFFFB020), shape: BoxShape.circle),
                    child: Text('${_filtres.actifs}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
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
          decoration: BoxDecoration(
            color: on ? _C.bleu : Colors.white.withOpacity(0.92),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: _C.bleu.withOpacity(0.12), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Row(children: [
            Icon(icone, size: 18, color: on ? Colors.white : _C.bleu),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : _C.texte)),
          ]),
        ),
      ),
    );
  }

  Widget _carteSelection(Etablissement e) => _verre(
        radius: 26,
        padding: const EdgeInsets.all(12),
        onTap: () => widget.onOuvrirEtablissement?.call(e),
        child: Row(children: [
          _pastille(e, 56),
          const SizedBox(width: 12),
          Expanded(child: _infosEtab(e)),
          const Icon(Icons.chevron_right, color: _C.texte),
        ]),
      );

  Widget _pastille(Etablissement e, double s) => Container(
        width: s, height: s,
        decoration: BoxDecoration(color: _couleur(e.type).withOpacity(0.14), borderRadius: BorderRadius.circular(16)),
        child: Icon(_icone(e.type), color: _couleur(e.type), size: s * 0.5),
      );

  Widget _infosEtab(Etablissement e) {
    final etat = e.ouvert ? (e.ouvertJusqua != null ? 'Ouvert · ferme à ${e.ouvertJusqua}' : 'Ouvert') : 'Fermé';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(e.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _C.texte)),
      if (e.sousTitre != null) Text(e.sousTitre!, style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.circle, size: 9, color: e.ouvert ? _C.vert : Colors.redAccent),
        const SizedBox(width: 5),
        Flexible(child: Text(etat, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
        const SizedBox(width: 10),
        const Icon(Icons.near_me, size: 13, color: _C.bleu),
        const SizedBox(width: 3),
        Text(formatDistance(e.distanceKm), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ]),
    ]);
  }

  Widget _basculeCarteListe() => _verre(
        radius: 28,
        padding: const EdgeInsets.all(4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _segment('Carte', Icons.map_outlined, !_liste, () => setState(() => _liste = false)),
          _segment('Liste', Icons.format_list_bulleted, _liste, () => setState(() {
                _liste = true;
                _sel = null;
              })),
        ]),
      );

  Widget _segment(String label, IconData i, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
          decoration: BoxDecoration(color: on ? _C.bleu : Colors.transparent, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            Icon(i, size: 18, color: on ? Colors.white : _C.texte),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : _C.texte)),
          ]),
        ),
      );

  Widget _bandeauGarde(Etablissement g) => GestureDetector(
        onTap: () {
          _filtres = _filtres.copie()..deGarde = true;
          _type = TypeEtab.pharmacie;
          _aucunChangement();
          _choisir(g, centrer: true);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_C.bleuFonce, _C.bleu]),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [BoxShadow(color: _C.bleu.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Row(children: [
            const Icon(Icons.nightlight_round, color: Color(0xFFFFD54F), size: 34),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pharmacie de garde', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                Text(
                  g.ouvertJusqua != null ? 'Ouverte jusqu\'à ${g.ouvertJusqua}' : 'Ouverte maintenant',
                  style: const TextStyle(color: Colors.white70),
                ),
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
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 250, 16, 200),
              itemCount: v.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final e = v[i];
                return _verre(
                  radius: 24,
                  padding: const EdgeInsets.all(14),
                  onTap: () => widget.onOuvrirEtablissement?.call(e),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [_pastille(e, 52), const SizedBox(width: 12), Expanded(child: _infosEtab(e))]),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      if (e.cnam) _badge('CNAM', Icons.verified_user),
                      if (e.tpe) _badge('TPE', Icons.credit_card),
                      if (e.pmr) _badge('PMR', Icons.accessible),
                      if (e.sansRdv) _badge('Sans RDV', Icons.event_available),
                      if (e.deGarde) _badge('De garde', Icons.nightlight_round),
                    ]),
                  ]),
                );
              },
            ),
    );
  }

  Widget _badge(String t, IconData i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xFFEFF3FF), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: _C.bleu),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _C.texte)),
        ]),
      );

  Widget _boutonRond(IconData i, VoidCallback tap, {bool plein = false}) => GestureDetector(
        onTap: tap,
        child: Container(
          width: 48, height: 48,
          decoration: BoxDecoration(
            color: plein ? _C.bleu : Colors.white.withOpacity(0.94),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: _C.bleu.withOpacity(0.18), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Icon(i, color: plein ? Colors.white : _C.bleu),
        ),
      );

  Widget _verre({required Widget child, double radius = 24, EdgeInsets? padding, VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.94),
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [BoxShadow(color: _C.bleu.withOpacity(0.15), blurRadius: 18, offset: const Offset(0, 6))],
          ),
          child: child,
        ),
      );
}