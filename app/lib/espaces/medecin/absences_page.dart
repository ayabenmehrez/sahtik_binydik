
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/appel_fonction.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/ui_auth.dart';

const _jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _mois = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];
const _abandon = '__abandon__';

String _date(DateTime d) =>
    '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _hmT(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _Absence {
  _Absence(this.id, this.debut, this.fin, this.motif);

  final String id;
  final DateTime debut;
  final DateTime fin;
  final String? motif;

  factory _Absence.depuisJson(Map<String, dynamic> j) => _Absence(
        j['id'].toString(),
        DateTime.parse(j['debut'].toString()).toLocal(),
        DateTime.parse(j['fin'].toString()).toLocal(),
        j['motif'] as String?,
      );

  bool get passee => !fin.isAfter(DateTime.now());
  bool get avenir => debut.isAfter(DateTime.now());
  bool get enCours => !avenir && !passee;

  bool get journeesEntieres =>
      debut.hour == 0 &&
      debut.minute == 0 &&
      fin.hour == 0 &&
      fin.minute == 0;

  String get libelle {
    if (journeesEntieres) {
      final n = fin.difference(debut).inDays;
      if (n <= 1) return '${_date(debut)} · journée entière';

      final dernier = DateTime(fin.year, fin.month, fin.day - 1);
      return '${_date(debut)} → ${_date(dernier)} · $n jours';
    }

    final memeJour = debut.year == fin.year &&
        debut.month == fin.month &&
        debut.day == fin.day;

    if (memeJour) {
      return '${_date(debut)} · ${_hm(debut)} – ${_hm(fin)}';
    }

    return '${_date(debut)} ${_hm(debut)} → ${_date(fin)} ${_hm(fin)}';
  }
}

class _RdvConfirme {
  _RdvConfirme(this.id, this.debut, this.fin, this.patient);

  final String id;
  final DateTime debut;
  final DateTime fin;
  final String patient;
}

/// Section « Absences et congés » du médecin.
class PageAbsences extends StatefulWidget {
  const PageAbsences({super.key});

  @override
  State<PageAbsences> createState() => _EtatAbsences();
}

class _EtatAbsences extends State<PageAbsences>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<_Absence> _absences = [];
  bool _chargement = true;
  String? _erreurChargement;
  bool _voirPassees = false;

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
          .from('indisponibilite')
          .select('id, debut, fin, motif')
          .eq('professionnel_id', uid)
          .order('debut', ascending: false);

      final liste = [
        for (final e in l)
          _Absence.depuisJson(Map<String, dynamic>.from(e as Map))
      ];

      if (mounted) {
        setState(() {
          _absences = liste;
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t)),
    );
  }

  Future<List<_RdvConfirme>> _rdvConfirmesDans(
      DateTime debut, DateTime fin) async {
    final rep = await appelerFonction('lire_mes_rendez_vous');

    if (rep['code'] == 'erreur') {
      throw Exception(rep['message']);
    }

    final donnees = rep['data'];
    if (donnees is! List) return [];

    final res = <_RdvConfirme>[];

    const statutsConcernes = {
      'en_attente',
      'contre_propose',
      'confirme'
    };

    for (final e in donnees) {
      final j = Map<String, dynamic>.from(e as Map);

      if (!statutsConcernes.contains(j['statut'])) continue;

      final d = DateTime.parse(j['debut'].toString()).toLocal();
      final f = DateTime.parse(j['fin'].toString()).toLocal();

      if (!d.isAfter(DateTime.now())) continue;

      if (d.isBefore(fin) && f.isAfter(debut)) {
        final p = (j['patient'] as Map?) ?? {};

        res.add(
          _RdvConfirme(
            j['id'].toString(),
            d,
            f,
            '${p['prenom'] ?? ''} ${p['nom'] ?? ''}'.trim(),
          ),
        );
      }
    }

    res.sort((a, b) => a.debut.compareTo(b.debut));
    return res;
  }

  Future<bool?> _confirmerAnnulations(List<_RdvConfirme> l) {
    final n = l.length;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          n == 1
              ? 'Un rendez-vous (ou une demande) sera annulé'
              : '$n rendez-vous (ou demandes) seront annulés',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Les patients concernés seront notifiés. '
              'Aucun report automatique : ils pourront choisir un autre créneau.',
            ),
            const SizedBox(height: 12),
            for (final r in l.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${_date(r.debut)} · ${_hm(r.debut)} — '
                  '${r.patient.isEmpty ? 'Patient' : r.patient}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            if (n > 5) Text('… et ${n - 5} autre(s)'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Pal.rouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Confirmer l'absence"),
          ),
        ],
      ),
    );
  }

  Future<String?> _enregistrer(
    DateTime debut,
    DateTime fin,
    String? motif, {
    _Absence? existante,
  }) async {
    try {
      final chevauche = _absences.where(
        (a) =>
            a.id != existante?.id &&
            a.debut.isBefore(fin) &&
            a.fin.isAfter(debut),
      );

      if (chevauche.isNotEmpty) {
        return 'Cette période chevauche une absence déjà déclarée '
            '(${chevauche.first.libelle}).';
      }

      final concernes = await _rdvConfirmesDans(debut, fin);

      if (concernes.isNotEmpty) {
        final ok = await _confirmerAnnulations(concernes);
        if (ok != true) return _abandon;
      }

      final uid = supabase.auth.currentUser!.id;
      final debutIso = debut.toUtc().toIso8601String();
      final finIso = fin.toUtc().toIso8601String();

      if (existante == null) {
        await supabase.from('indisponibilite').insert({
  'professionnel_id': uid,
  'debut': debutIso,
  'fin': finIso,
  ...? (motif == null ? null : {'motif': motif}),
});
      } else {
        await supabase.from('indisponibilite').update({
          'debut': debutIso,
          'fin': finIso,
          'motif': motif,
        }).eq('id', existante.id);
      }

      final base =
          existante == null ? 'Absence enregistrée' : 'Absence modifiée';

      var message = '$base.';

      if (concernes.isNotEmpty) {
        try {
          final restants = await _rdvConfirmesDans(debut, fin);

          for (final r in restants) {
            await appelerFonction(
              'annuler_rendez_vous',
              {'p_rdv_id': r.id},
            );
          }

          final encore = await _rdvConfirmesDans(debut, fin);
          final annules = concernes.length - encore.length;

          message = encore.isEmpty
              ? '$base · $annules rendez-vous ou demande(s) annulé(s), patients notifiés.'
              : "$base, mais ${encore.length} rendez-vous ou demande(s) "
                  "n'ont pas pu être annulés : faites-le depuis l'onglet Rendez-vous.";
        } catch (_) {
          message = "$base, mais l'annulation des rendez-vous a échoué : "
              "faites-le depuis l'onglet Rendez-vous.";
        }
      }

      await _charger(silencieux: true);

      if (mounted) _message(message);

      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Erreur : $e';
    }
  }

  Future<void> _supprimer(_Absence a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette absence ?'),
        content: Text(
          '${a.libelle}\n\n'
          'Les créneaux redeviennent disponibles. '
          'Les rendez-vous déjà annulés ne sont pas rétablis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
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
      await supabase.from('indisponibilite').delete().eq('id', a.id);
      await _charger(silencieux: true);
    } on PostgrestException catch (e) {
      if (mounted) _message(e.message);
    } catch (_) {
      if (mounted) _message('Erreur réseau, réessayez.');
    }
  }

  void _ouvrir({_Absence? existante}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: _FormAbsence(
              existante: existante,
              onSave: (d, f, m) =>
                  _enregistrer(d, f, m, existante: existante),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: Pal.fond,
      child: _corps(),
    );
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(
        child: CircularProgressIndicator(color: Pal.b4),
      );
    }

    if (_erreurChargement != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 44, color: Pal.b5),
              const SizedBox(height: 12),
              const Text(
                'Impossible de charger vos absences.',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Pal.b8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _erreurChargement!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.gris),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _charger,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    final enCours = _absences.where((a) => a.enCours).toList();

    final avenir = _absences.where((a) => a.avenir).toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));

    final passees = _absences.where((a) => a.passee).toList();

    var rang = 1;

    return RefreshIndicator(
      color: Pal.b4,
      onRefresh: () => _charger(silencieux: true),
      child: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Apparition(
                    rang: 0,
                    child: _entete(
                      enCours.length,
                      avenir.length,
                      passees.length,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_absences.isEmpty) _vide(),
                  if (enCours.isNotEmpty) ...[
                    _titre('En cours', enCours.length),
                    for (final a in enCours) _carte(a, rang++),
                  ],
                  if (avenir.isNotEmpty) ...[
                    _titre('À venir', avenir.length),
                    for (final a in avenir) _carte(a, rang++),
                  ],
                  if (passees.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Presse(
                      onTap: () =>
                          setState(() => _voirPassees = !_voirPassees),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              _voirPassees
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: Pal.b4,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _voirPassees
                                  ? 'Masquer les absences passées'
                                  : 'Voir les absences passées (${passees.length})',
                              style: const TextStyle(
                                color: Pal.b4,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _voirPassees
                          ? Column(
                              children: [
                                for (final a in passees) _carte(a, 0),
                              ],
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entete(int enCours, int avenir, int passees) {
    Widget pastille(int n, String t) => Expanded(
          child: Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Compteur(
                  n,
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  t,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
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
        child: Stack(
          children: [
            const Positioned(
              right: -30,
              top: -30,
              child: Flottant(
                taille: 130,
                couleur: Color(0x14FFFFFF),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mes absences et congés',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Vos créneaux sur rendez-vous de ces périodes sont bloqués.',
                  style: TextStyle(color: Pal.b0),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    pastille(enCours, 'en cours'),
                    pastille(avenir, 'à venir'),
                    pastille(passees, 'passées'),
                  ],
                ),
                const SizedBox(height: 14),
                BoutonPlein(
                  texte: 'Déclarer une absence',
                  style: StyleBouton.blanc,
                  onTap: () => _ouvrir(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _titre(String t, int n) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Row(
          children: [
            Text(
              t,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Pal.b8,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Pal.b0,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$n',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Pal.b5,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _vide() {
    return Apparition(
      rang: 1,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Pal.b0),
        ),
        child: const Column(
          children: [
            Icon(Icons.event_available, color: Pal.b3, size: 40),
            SizedBox(height: 10),
            Text(
              'Aucune absence déclarée',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Pal.b8,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Déclarez un congé pour bloquer vos créneaux.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Pal.gris),
            ),
          ],
        ),
      ),
    );
  }

  Widget _carte(_Absence a, int rang) {
    final (etat, couleur, fond) = a.enCours
        ? ('En cours', Pal.orange, const Color(0xFFFBF1DC))
        : a.avenir
            ? ('À venir', Pal.b5, Pal.b0)
            : ('Passée', Pal.gris, const Color(0xFFE8EEF2));

    return Apparition(
      rang: rang,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Pal.b0),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                color: Pal.b0,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.beach_access_outlined,
                color: Pal.b5,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.libelle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Pal.b8,
                    ),
                  ),
                  if (a.motif != null && a.motif!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        a.motif!,
                        style: const TextStyle(
                          color: Pal.gris,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: fond,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      etat,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: couleur,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!a.passee)
              IconButton(
                tooltip: 'Modifier',
                icon: const Icon(Icons.edit_outlined, color: Pal.b5),
                onPressed: () => _ouvrir(existante: a),
              ),
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline, color: Pal.gris),
              onPressed: () => _supprimer(a),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formulaire de déclaration ou de modification d'une absence.
class _FormAbsence extends StatefulWidget {
  const _FormAbsence({
    required this.onSave,
    this.existante,
  });

  final _Absence? existante;
  final Future<String?> Function(DateTime, DateTime, String?) onSave;

  @override
  State<_FormAbsence> createState() => _EtatFormAbsence();
}

class _EtatFormAbsence extends State<_FormAbsence> {
  final _motif = TextEditingController();

  bool _entiere = true;
  DateTime _dDebut = DateTime.now();
  DateTime _dFin = DateTime.now();

  TimeOfDay _hDebut = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _hFin = const TimeOfDay(hour: 18, minute: 0);

  String? _erreur;
  bool _enCours = false;

  bool get _edition => widget.existante != null;

  @override
  void initState() {
    super.initState();

    final a = widget.existante;
    if (a == null) return;

    _motif.text = a.motif ?? '';
    _entiere = a.journeesEntieres;
    _dDebut = a.debut;
    _hDebut = TimeOfDay(hour: a.debut.hour, minute: a.debut.minute);

    if (a.journeesEntieres) {
      _dFin = DateTime(a.fin.year, a.fin.month, a.fin.day - 1);
    } else {
      _dFin = a.fin;
      _hFin = TimeOfDay(hour: a.fin.hour, minute: a.fin.minute);
    }
  }

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  DateTime get _debutFinal => _entiere
      ? DateTime(_dDebut.year, _dDebut.month, _dDebut.day)
      : DateTime(
          _dDebut.year,
          _dDebut.month,
          _dDebut.day,
          _hDebut.hour,
          _hDebut.minute,
        );

  DateTime get _finFinal => _entiere
      ? DateTime(_dFin.year, _dFin.month, _dFin.day + 1)
      : DateTime(
          _dFin.year,
          _dFin.month,
          _dFin.day,
          _hFin.hour,
          _hFin.minute,
        );

  Future<void> _choisirDate(bool debut) async {
    final aujourdhui = DateTime.now();

    final jour0 = DateTime(
      aujourdhui.year,
      aujourdhui.month,
      aujourdhui.day,
    );

    final ex = widget.existante;

    final plusTot = (ex != null && ex.debut.isBefore(jour0))
        ? DateTime(ex.debut.year, ex.debut.month, ex.debut.day)
        : jour0;

    final init = debut ? _dDebut : _dFin;

    final d = await showDatePicker(
      context: context,
      initialDate: init.isBefore(plusTot) ? plusTot : init,
      firstDate: plusTot,
      lastDate: DateTime(
        aujourdhui.year + 2,
        aujourdhui.month,
        aujourdhui.day,
      ),
    );

    if (d == null) return;

    setState(() {
      if (debut) {
        _dDebut = d;
        if (_dFin.isBefore(d)) _dFin = d;
      } else {
        _dFin = d;
        if (_dDebut.isAfter(d)) _dDebut = d;
      }

      _erreur = null;
    });
  }

  Future<void> _choisirHeure(bool debut) async {
    final t = await showTimePicker(
      context: context,
      initialTime: debut ? _hDebut : _hFin,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(
          alwaysUse24HourFormat: true,
        ),
        child: child!,
      ),
    );

    if (t == null) return;

    setState(() {
      if (debut) {
        _hDebut = t;
      } else {
        _hFin = t;
      }

      _erreur = null;
    });
  }

  Future<void> _valider() async {
    final d = _debutFinal;
    final f = _finFinal;

    if (!f.isAfter(d)) {
      setState(() => _erreur = 'La fin doit être après le début.');
      return;
    }

    if (!f.isAfter(DateTime.now())) {
      setState(() => _erreur = 'Cette période est déjà passée.');
      return;
    }

    setState(() {
      _enCours = true;
      _erreur = null;
    });

    final m = _motif.text.trim();

    final e = await widget.onSave(
      d,
      f,
      m.isEmpty ? null : m,
    );

    if (!mounted) return;

    if (e == null) {
      Navigator.pop(context);
    } else if (e == _abandon) {
      setState(() => _enCours = false);
    } else {
      setState(() {
        _erreur = e;
        _enCours = false;
      });
    }
  }

  Widget _tuile(
    String titre,
    String valeur,
    IconData icone,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: Presse(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Pal.b1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                style: const TextStyle(
                  fontSize: 12,
                  color: Pal.gris,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(icone, size: 18, color: Pal.b4),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      valeur,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Pal.b8,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // CORRECTION : le formulaire possède maintenant un ancêtre Material.
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: BoxDecoration(
          color: Pal.fond,
          borderRadius: BorderRadius.circular(28),
        ),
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
                      color: Pal.b1,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _edition
                      ? "Modifier l'absence"
                      : 'Déclarer une absence',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Pal.b8,
                  ),
                ),
                const SizedBox(height: 14),
                const Bandeau(
                  'Les rendez-vous et les demandes de cette période '
                  'seront annulés et les patients notifiés. '
                  'Aucun report automatique.',
                  alerte: true,
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Journées entières',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Pal.b7,
                        ),
                      ),
                    ),
                    Switch(
                      value: _entiere,
                      onChanged: (v) => setState(() => _entiere = v),
                      activeTrackColor: Pal.b4,
                      activeThumbColor: Colors.white,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _tuile(
                      _entiere ? 'Du' : 'Début',
                      _date(_dDebut),
                      Icons.calendar_today_outlined,
                      () => _choisirDate(true),
                    ),
                    const SizedBox(width: 10),
                    _tuile(
                      _entiere ? 'Au (inclus)' : 'Fin',
                      _date(_dFin),
                      Icons.calendar_today_outlined,
                      () => _choisirDate(false),
                    ),
                  ],
                ),
                if (!_entiere) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _tuile(
                        'Heure de début',
                        _hmT(_hDebut),
                        Icons.access_time,
                        () => _choisirHeure(true),
                      ),
                      const SizedBox(width: 10),
                      _tuile(
                        'Heure de fin',
                        _hmT(_hFin),
                        Icons.access_time,
                        () => _choisirHeure(false),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                ChampPro(
                  controleur: _motif,
                  libelle: 'Motif (facultatif)',
                  icone: Icons.notes,
                ),
                if (_erreur != null)
                  Bandeau(_erreur!, erreur: true),
                BoutonPlein(
                  texte: _edition
                      ? 'Enregistrer les modifications'
                      : "Enregistrer l'absence",
                  chargement: _enCours,
                  onTap: _valider,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
