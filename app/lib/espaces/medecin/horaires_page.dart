import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/ui_auth.dart';

const _joursLongs = [
  'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'
];
const _joursCourts = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];

String _hm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String _sql(TimeOfDay t) => '${_hm(t)}:00';
int _min(TimeOfDay t) => t.hour * 60 + t.minute;
TimeOfDay _lireHeure(String s) =>
    TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3, 5)));
String _dureeTxt(int m) {
  final r = m % 60;
  return r == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${r.toString().padLeft(2, '0')}';
}

/// Une plage horaire (ligne de la table horaire_travail).
class _Plage {
  _Plage(this.id, this.jour, this.debut, this.fin, this.mode);
  final String id;
  final int jour; // 1 = lundi ... 7 = dimanche
  final TimeOfDay debut;
  final TimeOfDay fin;
  final String mode; // 'sur_rendez_vous' ou 'sans_rendez_vous'

  bool get sansRdv => mode == 'sans_rendez_vous';
  int get minutes => _min(fin) - _min(debut);

  factory _Plage.depuisJson(Map<String, dynamic> j) => _Plage(
        j['id'].toString(),
        (j['jour'] as num).toInt(),
        _lireHeure(j['heure_debut'].toString()),
        _lireHeure(j['heure_fin'].toString()),
        j['mode'].toString(),
      );
}

/// Page « Horaires de travail » du médecin (cahier §4.4).
/// Écriture directe dans la table horaire_travail (autorisée pour le médecin).
class PageHoraires extends StatefulWidget {
  const PageHoraires({super.key});

  @override
  State<PageHoraires> createState() => _EtatHoraires();
}

class _EtatHoraires extends State<PageHoraires>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<_Plage> _plages = [];
  bool _chargement = true;
  String? _erreurChargement;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!silencieux) {
      setState(() {
        _chargement = true;
        _erreurChargement = null;
      });
    }
    try {
      final uid = supabase.auth.currentUser!.id;
      final l = await supabase
          .from('horaire_travail')
          .select('id, jour, heure_debut, heure_fin, mode')
          .eq('professionnel_id', uid)
          .order('jour')
          .order('heure_debut');
      final plages = [
        for (final e in l) _Plage.depuisJson(Map<String, dynamic>.from(e as Map))
      ];
      if (mounted) {
        setState(() {
          _plages = plages;
          _chargement = false;
          _erreurChargement = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          if (!silencieux) _erreurChargement = '$e';
        });
      }
    }
  }

  void _message(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  /// Retourne un message d'erreur, ou null si tout s'est bien passé.
  Future<String?> _enregistrer(_Plage? existante, List<int> jours,
      TimeOfDay debut, TimeOfDay fin, String mode) async {
    try {
      final uid = supabase.auth.currentUser!.id;
      if (existante == null) {
        await supabase.from('horaire_travail').insert([
          for (final j in jours)
            {
              'professionnel_id': uid,
              'jour': j,
              'heure_debut': _sql(debut),
              'heure_fin': _sql(fin),
              'mode': mode,
            }
        ]);
      } else {
        await supabase.from('horaire_travail').update({
          'heure_debut': _sql(debut),
          'heure_fin': _sql(fin),
          'mode': mode,
        }).eq('id', existante.id);
      }
      await _charger(silencieux: true);
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (_) {
      return 'Erreur réseau, réessayez.';
    }
  }

  Future<void> _supprimer(_Plage p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette plage ?'),
        content: Text(
            '${_joursLongs[p.jour - 1]} · ${_hm(p.debut)} – ${_hm(p.fin)}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Pal.rouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.from('horaire_travail').delete().eq('id', p.id);
      await _charger(silencieux: true);
    } on PostgrestException catch (e) {
      if (mounted) _message(e.message);
    } catch (_) {
      if (mounted) _message('Erreur réseau, réessayez.');
    }
  }

  void _ouvrir({_Plage? existante, int? jour}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: _FormPlage(
              existante: existante,
              jourInitial: jour ?? DateTime.now().weekday,
              plages: _plages,
              onSave: (jours, d, f, m) => _enregistrer(existante, jours, d, f, m),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(color: Pal.fond, child: _corps());
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator(color: Pal.b4));
    }
    if (_erreurChargement != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44, color: Pal.b5),
            const SizedBox(height: 12),
            const Text('Impossible de charger vos horaires.',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Pal.b8)),
            const SizedBox(height: 8),
            Text(_erreurChargement!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.gris)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _charger, child: const Text('Réessayer')),
          ]),
        ),
      );
    }
    return RefreshIndicator(
      color: Pal.b4,
      onRefresh: () => _charger(silencieux: true),
      child: LayoutBuilder(builder: (context, box) {
        final largeur = (box.maxWidth - 40).clamp(0.0, 960.0);
        final colonnes = largeur >= 700 ? 2 : 1;
        final wCarte = (largeur - (colonnes - 1) * 14) / colonnes;
        return ListView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: SizedBox(
                width: largeur,
                child: Column(children: [
                  Apparition(rang: 0, child: _entete()),
                  const SizedBox(height: 18),
                  Wrap(spacing: 14, runSpacing: 14, children: [
                    for (var j = 1; j <= 7; j++) _carteJour(j, wCarte, j),
                  ]),
                ]),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _entete() {
    final total = _plages.fold<int>(0, (a, p) => a + p.minutes);
    final jours = _plages.map((p) => p.jour).toSet().length;

    Widget pastille(int n, String t) => Expanded(
          child: Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Compteur(
                  n,
                  const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700)),
              Text(t,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
            ]),
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Pal.b4, Pal.b6],
          ),
        ),
        child: Stack(children: [
          const Positioned(
              right: -30,
              top: -30,
              child: Flottant(taille: 130, couleur: Color(0x14FFFFFF))),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Mes horaires de travail',
                style: TextStyle(
                    color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Vos plages servent à calculer vos créneaux de rendez-vous.',
                style: TextStyle(color: Pal.b0)),
            const SizedBox(height: 16),
            Row(children: [
              pastille(total ~/ 60, 'h / semaine'),
              pastille(jours, 'jours'),
              pastille(_plages.length, 'plages'),
            ]),
            const SizedBox(height: 14),
            BoutonPlein(
              texte: 'Ajouter une plage',
              style: StyleBouton.blanc,
              onTap: () => _ouvrir(),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _carteJour(int jour, double w, int rang) {
    final l = _plages.where((p) => p.jour == jour).toList();
    return SizedBox(
      width: w,
      child: Apparition(
        rang: rang,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Pal.b0),
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(_joursLongs[jour - 1],
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800, color: Pal.b8)),
                if (l.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: Pal.b0, borderRadius: BorderRadius.circular(10)),
                    child: Text('${l.length}',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Pal.b5)),
                  ),
                ],
                const Spacer(),
                Presse(
                  onTap: () => _ouvrir(jour: jour),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration:
                        const BoxDecoration(color: Pal.b0, shape: BoxShape.circle),
                    child: const Icon(Icons.add, color: Pal.b5, size: 20),
                  ),
                ),
              ]),
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Row(children: [
                    Icon(Icons.nightlight_outlined, size: 18, color: Pal.gris),
                    SizedBox(width: 8),
                    Text('Jour de repos', style: TextStyle(color: Pal.gris)),
                  ]),
                ),
              for (final p in l) _ligne(p),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ligne(_Plage p) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Presse(
        onTap: () => _ouvrir(existante: p),
        child: Container(
          padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6, right: 4),
          decoration: BoxDecoration(
              color: Pal.fond, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.schedule, size: 20, color: Pal.b4),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_hm(p.debut)} – ${_hm(p.fin)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Pal.b8)),
                Text(_dureeTxt(p.minutes),
                    style: const TextStyle(fontSize: 12, color: Pal.gris)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: p.sansRdv ? Pal.b6 : Pal.b0,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(p.sansRdv ? 'Sans RDV' : 'Sur RDV',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.sansRdv ? Colors.white : Pal.b5)),
            ),
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline, color: Pal.gris, size: 22),
              onPressed: () => _supprimer(p),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Formulaire d'ajout / modification d'une plage.
class _FormPlage extends StatefulWidget {
  const _FormPlage({
    required this.existante,
    required this.jourInitial,
    required this.plages,
    required this.onSave,
  });
  final _Plage? existante;
  final int jourInitial;
  final List<_Plage> plages;
  final Future<String?> Function(List<int>, TimeOfDay, TimeOfDay, String) onSave;

  @override
  State<_FormPlage> createState() => _EtatForm();
}

class _EtatForm extends State<_FormPlage> {
  late final Set<int> _jours = <int>{widget.existante?.jour ?? widget.jourInitial};
  late TimeOfDay _debut = widget.existante?.debut ?? const TimeOfDay(hour: 8, minute: 0);
  late TimeOfDay _fin = widget.existante?.fin ?? const TimeOfDay(hour: 12, minute: 0);
  late String _mode = widget.existante?.mode ?? 'sur_rendez_vous';
  String? _erreur;
  bool _enCours = false;

  bool get _edition => widget.existante != null;

  Future<void> _choisir(bool debut) async {
    final t = await showTimePicker(
      context: context,
      initialTime: debut ? _debut : _fin,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    setState(() {
      if (debut) {
        _debut = t;
      } else {
        _fin = t;
      }
      _erreur = null;
    });
  }

  Future<void> _valider() async {
    if (_jours.isEmpty) {
      setState(() => _erreur = 'Choisissez au moins un jour.');
      return;
    }
    if (_min(_fin) <= _min(_debut)) {
      setState(() => _erreur = "L'heure de fin doit être après l'heure de début.");
      return;
    }
    final conflits = <String>[];
    for (final j in (_jours.toList()..sort())) {
      for (final p in widget.plages) {
        final autre = p.id != widget.existante?.id;
        if (p.jour == j &&
            autre &&
            _min(_debut) < _min(p.fin) &&
            _min(_fin) > _min(p.debut)) {
          conflits.add('${_joursLongs[j - 1]} : ${_hm(p.debut)} – ${_hm(p.fin)}');
        }
      }
    }
    if (conflits.isNotEmpty) {
      setState(() => _erreur = conflits.length == 1
          ? 'Cette plage chevauche une plage existante :\n${conflits.first}'
          : 'Cette plage chevauche des plages existantes :\n${conflits.join('\n')}');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    final jours = _jours.toList()..sort();
    final e = await widget.onSave(jours, _debut, _fin, _mode);
    if (!mounted) return;
    if (e == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _erreur = e;
        _enCours = false;
      });
    }
  }

  Widget _tuileHeure(String titre, TimeOfDay t, VoidCallback onTap) {
    return Expanded(
      child: Presse(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Pal.b1)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: const TextStyle(fontSize: 12, color: Pal.gris)),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.access_time, size: 20, color: Pal.b4),
              const SizedBox(width: 8),
              Text(_hm(t),
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(
          color: Pal.fond, borderRadius: BorderRadius.circular(28)),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Pal.b1, borderRadius: BorderRadius.circular(4))),
                ),
                const SizedBox(height: 16),
                Text(_edition ? 'Modifier la plage' : 'Nouvelle plage',
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
                const SizedBox(height: 16),
                Text(_edition ? 'Jour' : 'Jours (un ou plusieurs)',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Pal.b7)),
                const SizedBox(height: 8),
                Row(children: [
                  for (var j = 1; j <= 7; j++)
                    Expanded(
                      child: Presse(
                        onTap: _edition
                            ? () {}
                            : () => setState(() {
                                  if (!_jours.remove(j)) _jours.add(j);
                                  _erreur = null;
                                }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _jours.contains(j) ? Pal.b4 : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: _jours.contains(j) ? Pal.b4 : Pal.b1),
                          ),
                          child: Center(
                            child: Text(_joursCourts[j - 1],
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _jours.contains(j)
                                        ? Colors.white
                                        : Pal.b6)),
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  _tuileHeure('Début', _debut, () => _choisir(true)),
                  const SizedBox(width: 10),
                  _tuileHeure('Fin', _fin, () => _choisir(false)),
                ]),
                const SizedBox(height: 16),
                const Text('Type de plage',
                    style: TextStyle(fontWeight: FontWeight.w700, color: Pal.b7)),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: Pal.b5,
                        selectedForegroundColor: Colors.white),
                    segments: const [
                      ButtonSegment(
                          value: 'sur_rendez_vous', label: Text('Sur rendez-vous')),
                      ButtonSegment(
                          value: 'sans_rendez_vous', label: Text('Sans rendez-vous')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                    _mode == 'sur_rendez_vous'
                        ? 'Les patients réservent un créneau.'
                        : 'Vous recevez les patients sans réservation.',
                    style: const TextStyle(fontSize: 12, color: Pal.gris)),
                const SizedBox(height: 16),
                if (_erreur != null) Bandeau(_erreur!, erreur: true),
                BoutonPlein(
                    texte: 'Enregistrer', chargement: _enCours, onTap: _valider),
              ]),
        ),
      ),
    );
  }
}