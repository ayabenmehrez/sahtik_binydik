import 'package:material_ui/material_ui.dart';

import '../compte/visuel_sante.dart';
import '../pharmacies/explorer_depot.dart';
import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/explorer_style.dart';

class PageRendezVous extends StatefulWidget {
  const PageRendezVous({super.key});

  @override
  State<PageRendezVous> createState() => _PageRendezVousState();
}

class _PageRendezVousState extends State<PageRendezVous> {
  final _depot = ExplorerDepot();
  final _motif = TextEditingController();
  List<Etablissement> _pros = [];
  List<HoraireJour> _horaires = [];
  TypeEtab _type = TypeEtab.medecin;
  Etablissement? _pro;
  DateTime? _jour;
  String? _heure;
  final Set<String> _soins = {};
  String? _erreur;

  bool get _medecin => _type == TypeEtab.medecin;
  Color get _c => _medecin ? const Color(0xFF26337A) : const Color(0xFF0E7C8C);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final l = await _depot.charger(lat: 36.8065, lng: 10.1815);
      if (!mounted) return;
      setState(() => _pros = l);
      _premier();
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Impossible de charger les professionnels.');
    }
  }

  Future<void> _choisir(Etablissement p) async {
    setState(() {
      _pro = p;
      _jour = null;
      _heure = null;
      _horaires = [];
      _soins.clear();
    });
    final h = await _depot.horairesTravail(p.id);
    if (!mounted || _pro != p) return;
    setState(() {
      _horaires = h;
      // Présélectionne le premier jour disponible.
      final auj = maintenantTunis();
      for (var i = 0; i < 14 && _jour == null; i++) {
        final j = DateTime.utc(auj.year, auj.month, auj.day + i);
        if (_medecin ? _creneaux(j).isNotEmpty : h.any((x) => x.jour == j.weekday && !x.ferme)) _jour = j;
      }
    });
  }

  /// Créneaux « sur rendez-vous », au moins 2 heures après maintenant (cahier §7.1).
  List<String> _creneaux(DateTime j) {
    final limite = maintenantTunis().add(const Duration(hours: 2));
    final pas = _pro?.dureeConsultationMin ?? 30;
    int min(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
    final res = <String>[];
    for (final h in _horaires) {
      if (h.jour != j.weekday || h.ferme || h.mode == 'sans_rendez_vous' || h.debut == null || h.fin == null) continue;
      for (var m = min(h.debut!); m + pas <= min(h.fin!); m += pas) {
        if (DateTime.utc(j.year, j.month, j.day, 0, m).isBefore(limite)) continue;
        res.add('${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}');
      }
    }
    return res;
  }

  bool get _pret => _pro != null && _jour != null && (_medecin ? _heure != null : _soins.isNotEmpty);

  void _envoyer() {
    final date = '${_jour!.day}/${_jour!.month}';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.assignment_turned_in_outlined, size: 54, color: _c),
          const SizedBox(height: 12),
          const Text('Récapitulatif (démonstration)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('${_pro!.nom}\n${_medecin ? 'Le $date à $_heure' : '${_soins.join(', ')}, le $date'}', textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text('Aucune demande n’a été envoyée : l’envoi n’est pas encore relié au serveur.', textAlign: TextAlign.center, style: TextStyle(color: Palette.doux)),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ]),
      ),
    );
  }

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
      );

  Widget _choix(String t, bool on, VoidCallback? tap, {double? largeur}) => Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: largeur,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: on ? _lueur : Colors.white.withValues(alpha: tap == null ? .03 : .10),
              borderRadius: BorderRadius.circular(18),
              boxShadow: on ? [BoxShadow(color: _lueur.withValues(alpha: .55), blurRadius: 18)] : null,
            ),
            child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, height: 1.4, color: on ? const Color(0xFF07133D) : (tap == null ? Colors.white30 : Colors.white))),
          ),
        ),
      );

  Color get _lueur => _medecin ? const Color(0xFF8FB0FF) : const Color(0xFF2ED3C6);

  Widget _portrait(Etablissement p) {
    final on = _pro == p;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () => _choisir(p),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 154,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: on ? .18 : .07),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: on ? _lueur : Colors.white12, width: on ? 2 : 1),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            PhotoEtab(p, largeur: 70, hauteur: 70, rayon: 35),
            const SizedBox(height: 10),
            Text(p.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(_medecin ? (p.sousTitre ?? 'Médecin') : 'Soins à domicile', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _lueur, fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  void _premier() {
    for (final p in _pros) {
      if (p.type == _type) {
        _choisir(p);
        return;
      }
    }
  }

  Widget _aide() => Wrap(spacing: 14, runSpacing: 14, children: [
        for (final (img, titre, detail, url) in const [
          ('calendar', 'Au moins 2 heures avant', 'Choisissez un créneau à venir.', null),
          ('bell', 'Réponse du soignant', 'Vous êtes prévenu dès sa réponse.', null),
          ('ambulance', 'Urgence ? Appelez le 190', 'N’attendez pas un rendez-vous.', 'tel:190'),
        ])
          SizedBox(
            width: 340,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: image3d(img, 54),
                title: Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, color: Palette.texte)),
                subtitle: Text(detail),
                onTap: url == null ? null : () => lancer(context, url),
              ),
            ),
          ),
      ]);

  Widget _billet() {
    Widget ligne(IconData i, String label, String? v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Icon(i, size: 20, color: _c),
            const SizedBox(width: 12),
            Text(label, style: const TextStyle(color: Palette.doux)),
            const SizedBox(width: 12),
            Expanded(child: Text(v ?? 'À choisir', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w800, color: v == null ? Colors.black26 : Palette.texte))),
          ]),
        );
    return ClipPath(
      clipper: _Encoches(),
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_medecin ? 'Mon billet de consultation' : 'Mon billet de visite', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _c)),
          const SizedBox(height: 10),
          ligne(Icons.person_outline, 'Avec', _pro?.nom),
          if (!_medecin) ligne(Icons.healing, 'Soins', _soins.isEmpty ? null : _soins.join(', ')),
          ligne(Icons.calendar_today, 'Date', _jour == null ? null : '${joursLibelles[_jour!.weekday - 1]} ${_jour!.day}/${_jour!.month}'),
          if (_medecin) ligne(Icons.schedule, 'Heure', _heure),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _pret ? _envoyer : null,
            style: FilledButton.styleFrom(backgroundColor: _c, foregroundColor: Colors.white, minimumSize: const Size(0, 54)),
            child: Text(_medecin ? 'Demander ce rendez-vous' : 'Demander cette visite'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liste = _pros.where((p) => p.type == _type).toList();
    final auj = maintenantTunis();
    final creneaux = _jour == null ? <String>[] : _creneaux(_jour!);

    final choix = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Qui peut prendre soin de vous ?', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, height: 1.15)),
      const SizedBox(height: 16),
      Row(children: [
        for (final (t, label) in const [(TypeEtab.medecin, 'Médecin'), (TypeEtab.infirmier, 'Infirmier à domicile')])
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _choix(label, _type == t, () => setState(() {
                  _type = t;
                  _pro = null;
                  _jour = null;
                  _heure = null;
                  _soins.clear();
                  _premier();
                })),
          ),
      ]),
      const SizedBox(height: 18),
      if (_erreur != null) Text(_erreur!, style: const TextStyle(color: Colors.white)),
      Wrap(runSpacing: 12, children: [for (final p in liste) SizedBox(height: 164, child: _portrait(p))]),
      if (_pro != null) ...[
        if (!_medecin) ...[
          _titre('De quels soins avez-vous besoin ?'),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final soin in _pro!.soins)
              _choix(soin.nom, _soins.contains(soin.nom), () => setState(() => _soins.contains(soin.nom) ? _soins.remove(soin.nom) : _soins.add(soin.nom))),
          ]),
        ],
        _titre('Quel jour ?'),
        Wrap(runSpacing: 8, children: [
            for (var i = 0; i < 14; i++)
              Builder(builder: (_) {
                final j = DateTime.utc(auj.year, auj.month, auj.day + i);
                final libre = _medecin ? _creneaux(j).isNotEmpty : _horaires.any((h) => h.jour == j.weekday && !h.ferme);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _choix('${joursLibelles[j.weekday - 1].substring(0, 3)}\n${j.day}', _jour == j, libre ? () => setState(() {
                        _jour = j;
                        _heure = null;
                      }) : null, largeur: 64),
                );
              }),
        ]),
        if (_medecin && _jour != null)
          for (final (moment, matin) in const [('Matin', true), ('Après-midi', false)])
            if (creneaux.any((h) => (h.compareTo('12:00') < 0) == matin)) ...[
              _titre(moment),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final h in creneaux.where((h) => (h.compareTo('12:00') < 0) == matin)) _choix(h, _heure == h, () => setState(() => _heure = h)),
              ]),
            ],
        if (_medecin) ...[
          _titre('Motif (facultatif)'),
          TextField(
            controller: _motif,
            style: const TextStyle(color: Palette.texte),
            decoration: InputDecoration(hintText: 'Consultation générale', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
          ),
        ],
      ],
    ]);

    return Scaffold(
      backgroundColor: const Color(0xFF07133D),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF062A6B), Color(0xFF0A5C80)])),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final large = box.maxWidth >= 900;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (Navigator.of(context).canPop()) const BackButton(color: Colors.white),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(32),
                      child: const VisuelSante(
                        scene: Scene.medecin,
                        child: SizedBox(
                          height: 170,
                          width: double.infinity,
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text('Rendez-vous et soins', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                              SizedBox(height: 8),
                              SizedBox(width: 260, height: 34, child: CustomPaint(painter: Pouls(1))),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (large)
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: choix),
                        const SizedBox(width: 28),
                        SizedBox(width: 370, child: _billet()),
                      ])
                    else ...[choix, const SizedBox(height: 24), _billet()],
                    const SizedBox(height: 24),
                    _aide(),
                  ]),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Bords échancrés du billet, à la hauteur du talon.
class _Encoches extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    final y = s.height - 94;
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(28))),
      Path()
        ..addOval(Rect.fromCircle(center: Offset(0, y), radius: 14))
        ..addOval(Rect.fromCircle(center: Offset(s.width, y), radius: 14)),
    );
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}
