import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/supabase.dart';
import '../commun_pro/acces_dossier.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/appel_fonction.dart';
import '../commun_pro/messages_rdv.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/regles_metier.dart';
import '../commun_pro/ui_auth.dart';
import 'dossier_patient_sheet.dart';
import 'compte_rendu_sheet.dart';
const _jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _mois = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];

String _date(DateTime d) => '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _ini(String nom) {
  final p = nom.split(' ').where((s) => s.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p[0][0].toUpperCase();
  return (p[0][0] + p[1][0]).toUpperCase();
}

String _restant(Duration d) {
  if (d.isNegative) return 'dépassé';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) {
    return '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  }
  return '${d.inDays} j';
}

/// (libellé, couleur du texte, couleur de fond du badge)
(String, Color, Color) _style(String statut) {
  switch (statut) {
    case 'confirme':
      return ('Confirmé', Pal.b4, Pal.b0);
    case 'en_attente':
      return ('À traiter', Pal.orange, const Color(0xFFFBF1DC));
    case 'contre_propose':
      return ('Contre-proposé', Pal.b6, Pal.b1);
    case 'termine':
      return ('Terminé', Pal.gris, const Color(0xFFE8EEF2));
    case 'absent':
      return ('Patient absent', Pal.rouge, const Color(0xFFFAE7E4));
    case 'refuse':
      return ('Refusé', Pal.rouge, const Color(0xFFFAE7E4));
    case 'annule_patient':
      return ('Annulé par le patient', Pal.gris, const Color(0xFFE8EEF2));
    case 'annule_medecin':
      return ('Annulé', Pal.gris, const Color(0xFFE8EEF2));
    case 'expire':
      return ('Expiré', Pal.gris, const Color(0xFFE8EEF2));
    default:
      return (statut, Pal.gris, const Color(0xFFE8EEF2));
  }
}

class _Rdv {
  _Rdv({
    required this.id,
    required this.statut,
    required this.debut,
    required this.fin,
    required this.expireLe,
    required this.motif,
    required this.patientId,
    required this.patient,
    required this.telephone,
    required this.consultationId,
  });
  final String id;
  final String statut;
  final DateTime debut;
  final DateTime fin;
  final DateTime? expireLe;
  final String? motif;
  final String patientId;
  final String patient;
  final String? telephone;
  final String? consultationId;

  factory _Rdv.depuisJson(Map<String, dynamic> j) {
    final p = (j['patient'] as Map?) ?? {};
    final exp = j['expire_le'];
    return _Rdv(
      id: j['id'].toString(),
      statut: j['statut'].toString(),
      debut: DateTime.parse(j['debut'].toString()).toLocal(),
      fin: DateTime.parse(j['fin'].toString()).toLocal(),
      expireLe: exp == null ? null : DateTime.parse(exp.toString()).toLocal(),
      motif: j['motif'] as String?,
      patientId: (p['id'] ?? '').toString(),
      patient: '${p['prenom'] ?? ''} ${p['nom'] ?? ''}'.trim(),
      telephone: p['telephone'] as String?,
      consultationId: j['consultation_id']?.toString(),
    );
  }

  bool get enAttente => statut == 'en_attente';
  bool get contrePropose => statut == 'contre_propose';
  bool get confirme => statut == 'confirme';
  bool get aCloturer => confirme && !debut.isAfter(DateTime.now());
  bool get aVenir => confirme && debut.isAfter(DateTime.now());
  bool get delaiDepasse =>
      (enAttente || contrePropose) &&
      expireLe != null &&
      expireLe!.isBefore(DateTime.now());
  bool get motifAffichable =>
      ['en_attente', 'contre_propose', 'confirme', 'termine', 'absent']
          .contains(statut);
}

/// Page « Rendez-vous » du médecin (cahier §4.1 à 4.6).
class PageRendezVous extends StatefulWidget {
  const PageRendezVous({super.key});

  @override
  State<PageRendezVous> createState() => _EtatRendezVous();
}

class _EtatRendezVous extends State<PageRendezVous>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<_Rdv> _rdvs = [];
  bool _chargement = true;
  String? _erreur;
  int _onglet = 0;
  final Set<String> _occupes = {};
  Timer? _minuteur;
  int _tic = 0;

  @override
  void initState() {
    super.initState();
    _charger();
    _minuteur = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _tic++;
      if (_tic % 4 == 0) {
        _charger(silencieux: true);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!silencieux) {
      setState(() {
        _chargement = true;
        _erreur = null;
      });
    }
    try {
      final rep = await appelerFonction('lire_mes_rendez_vous');
      if (rep['code'] == 'erreur') throw Exception(messageRdv(rep));
      final d = rep['data'];
      if (d is! List) throw Exception('Format des rendez-vous incorrect.');
      final l = [
        for (final e in d) _Rdv.depuisJson(Map<String, dynamic>.from(e as Map))
      ];
      if (mounted) {
        setState(() {
          _rdvs = l;
          _chargement = false;
          _erreur = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          if (!silencieux) _erreur = '$e'.replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _message(String t, {bool erreur = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t),
      behavior: SnackBarBehavior.floating,
      backgroundColor: erreur ? Pal.rouge : null,
    ));
  }

  Future<bool> _confirmer(String titre, String texte,
      {String ok = 'Confirmer', bool danger = true}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titre),
        content: Text(texte),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: danger ? Pal.rouge : Pal.b4),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _executer(
      _Rdv r, Future<Map<String, dynamic>> Function() appel, String succes) async {
    setState(() => _occupes.add(r.id));
    try {
      final rep = await appel();
      final ok = rep['code'] == 'ok';
      if (mounted) _message(ok ? succes : messageRdv(rep), erreur: !ok);
    } finally {
      if (mounted) setState(() => _occupes.remove(r.id));
    }
    await _charger(silencieux: true);
  }

  Future<void> _accepter(_Rdv r) => _executer(
      r,
      () => appelerFonction(
          'repondre_rendez_vous', {'p_rdv_id': r.id, 'p_accepter': true}),
      'Rendez-vous confirmé.');

  Future<void> _refuser(_Rdv r) async {
    final ok = await _confirmer('Refuser cette demande ?',
        'Le patient sera notifié du refus.', ok: 'Refuser');
    if (!ok) return;
    await _executer(
        r,
        () => appelerFonction(
            'repondre_rendez_vous', {'p_rdv_id': r.id, 'p_accepter': false}),
        'Demande refusée.');
  }

  Future<void> _annuler(_Rdv r) async {
    final ok = await _confirmer('Annuler ce rendez-vous ?',
        'Le patient sera notifié de l\'annulation.', ok: 'Annuler le rendez-vous');
    if (!ok) return;
    await _executer(r, () => appelerFonction('annuler_rendez_vous', {'p_rdv_id': r.id}),
        'Rendez-vous annulé.');
  }

  Future<void> _cloturer(_Rdv r, String statut) => _executer(
      r,
      () => appelerFonction(
          'marquer_rendez_vous', {'p_rdv_id': r.id, 'p_statut': statut}),
      statut == 'termine' ? 'Consultation marquée comme effectuée.' : 'Patient marqué absent.');
  Future<void> _ouvrirCompteRendu(_Rdv r) async {
    await showCompteRendu(
      context,
      rdvId: r.id,
      clientId: r.patientId,
      patient: r.patient.isEmpty ? 'Patient' : r.patient,
      debut: r.debut,
      consultationId: r.consultationId,
    );
    if (mounted) _charger(silencieux: true);
  }
  /// Retourne null si la proposition est envoyée, sinon un message clair.
  Future<String?> _proposer(_Rdv r, String debutIso) async {
    final rep = await appelerFonction(
        'proposer_creneau', {'p_rdv_id': r.id, 'p_debut': debutIso});
    if (rep['code'] == 'ok') {
      await _charger(silencieux: true);
      if (mounted) _message('Proposition envoyée au patient.');
      return null;
    }
    final code = rep['code']?.toString();
    if (code == 'non_repondable' || code == 'reponse_tardive') {
      await _charger(silencieux: true);
    }
    return messageRdv(rep, action: 'proposer');
  }

  void _ouvrirProposition(_Rdv r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _ProposerCreneau(
                patient: r.patient, onProposer: (iso) => _proposer(r, iso)),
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
    if (_erreur != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44, color: Pal.b5),
            const SizedBox(height: 12),
            const Text('Impossible de charger vos rendez-vous.',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Pal.b8)),
            const SizedBox(height: 8),
            Text(_erreur!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.gris)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _charger, child: const Text('Réessayer')),
          ]),
        ),
      );
    }

    final aTraiter = _rdvs.where((r) => r.enAttente || r.contrePropose || r.aCloturer).toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));
    final aVenir = _rdvs.where((r) => r.aVenir).toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));
    final historique = _rdvs
        .where((r) => !aTraiter.contains(r) && !aVenir.contains(r))
        .toList()
      ..sort((a, b) => b.debut.compareTo(a.debut));
    final aujourdhui = _rdvs.where((r) {
      final n = DateTime.now();
      return r.confirme &&
          r.debut.year == n.year &&
          r.debut.month == n.month &&
          r.debut.day == n.day;
    }).length;

    final liste = [aTraiter, aVenir, historique][_onglet];
    const vides = [
      ('Rien à traiter', 'Les nouvelles demandes apparaîtront ici.'),
      ('Aucun rendez-vous à venir', 'Les rendez-vous confirmés apparaîtront ici.'),
      ('Historique vide', 'Vos rendez-vous passés apparaîtront ici.'),
    ];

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
                  Apparition(
                      rang: 0,
                      child: _entete(aTraiter.length, aVenir.length, aujourdhui)),
                  const SizedBox(height: 16),
                  Apparition(
                    rang: 1,
                    child: _onglets(aTraiter.length, aVenir.length, historique.length),
                  ),
                  const SizedBox(height: 16),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      layoutBuilder: (c, p) => Stack(
  alignment: Alignment.topCenter,
  children: [...p, ?c],
),
                      child: KeyedSubtree(
                        key: ValueKey(_onglet),
                        child: liste.isEmpty
                            ? _vide(vides[_onglet].$1, vides[_onglet].$2)
                            : Wrap(spacing: 14, runSpacing: 14, children: [
                                for (var i = 0; i < liste.length; i++)
                                  _carte(liste[i], wCarte, i),
                              ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _entete(int aTraiter, int aVenir, int aujourdhui) {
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
            const Text('Mes rendez-vous',
                style: TextStyle(
                    color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Répondez aux demandes et suivez vos consultations.',
                style: TextStyle(color: Pal.b0)),
            const SizedBox(height: 16),
            Row(children: [
              pastille(aTraiter, 'à traiter'),
              pastille(aVenir, 'à venir'),
              pastille(aujourdhui, "aujourd'hui"),
            ]),
          ]),
        ]),
      ),
    );
  }

  Widget _onglets(int a, int b, int c) {
    Widget seg(String t, int n, int i) {
      final actif = _onglet == i;
      return Expanded(
        child: Presse(
          onTap: () => setState(() => _onglet = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: actif ? Pal.b4 : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(t,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: actif ? Colors.white : Pal.b5)),
              if (n > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: actif ? Colors.white : Pal.b0,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$n',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: actif ? Pal.b5 : Pal.b5)),
                ),
              ],
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Pal.b0)),
      child: Row(children: [
        seg('À traiter', a, 0),
        seg('À venir', b, 1),
        seg('Historique', c, 2),
      ]),
    );
  }

  Widget _vide(String titre, String texte) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Pal.b0)),
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(color: Pal.b0, shape: BoxShape.circle),
          child: const Icon(Icons.event_available, color: Pal.b5, size: 30),
        ),
        const SizedBox(height: 12),
        Text(titre,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: Pal.b8)),
        const SizedBox(height: 4),
        Text(texte,
            textAlign: TextAlign.center, style: const TextStyle(color: Pal.gris)),
      ]),
    );
  }

  Widget _info(IconData i, String t, {Color couleur = Pal.gris}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 16, color: couleur),
          const SizedBox(width: 6),
          Expanded(
              child: Text(t, style: TextStyle(fontSize: 12.5, color: couleur))),
        ]),
      );

  Widget _bouton(String t, IconData i, VoidCallback onTap,
      {bool plein = false, bool danger = false}) {
    final c = danger ? Pal.rouge : (plein ? Colors.white : Pal.b5);
    return Presse(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: plein ? Pal.b4 : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: plein
                  ? Pal.b4
                  : (danger ? Pal.rouge.withValues(alpha: 0.5) : Pal.b1)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 18, color: c),
          const SizedBox(width: 6),
          Text(t,
              style: TextStyle(
                  color: c, fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
      ),
    );
  }

  Widget _carte(_Rdv r, double w, int rang) {
    final (libelle, couleur, fond) = _style(r.statut);
    final nom = r.patient.isEmpty ? 'Patient' : r.patient;
    final occupe = _occupes.contains(r.id);
    final now = DateTime.now();
    final infos = <Widget>[];
    final actions = <Widget>[];

    if (r.enAttente) {
      if (r.delaiDepasse) {
        infos.add(_info(Icons.timer_off_outlined,
            'Délai de réponse dépassé : la demande va expirer.',
            couleur: Pal.rouge));
      } else if (r.expireLe != null) {
        infos.add(_info(Icons.timer_outlined,
            'Répondre avant ${_date(r.expireLe!)} ${_hm(r.expireLe!)} (dans ${_restant(r.expireLe!.difference(now))})',
            couleur: Pal.orange));
        actions.addAll([
          _bouton('Accepter', Icons.check, () => _accepter(r), plein: true),
          _bouton('Refuser', Icons.close, () => _refuser(r), danger: true),
          _bouton('Autre créneau', Icons.schedule_send_outlined,
              () => _ouvrirProposition(r)),
        ]);
      }
    } else if (r.contrePropose) {
      infos.add(_info(Icons.hourglass_top,
          r.delaiDepasse
              ? 'Le patient n\'a pas répondu à temps.'
              : 'En attente de la réponse du patient${r.expireLe != null ? ' (avant ${_date(r.expireLe!)} ${_hm(r.expireLe!)})' : ''}.'));
      actions.add(_bouton('Annuler', Icons.close, () => _annuler(r), danger: true));
    } else if (r.aCloturer) {
      infos.add(_info(Icons.flag_outlined,
          'Rendez-vous passé : indiquez s\'il a eu lieu.',
          couleur: Pal.orange));
      actions.addAll([
        _bouton('Consultation effectuée', Icons.task_alt,
            () => _cloturer(r, 'termine'), plein: true),
        _bouton('Patient absent', Icons.person_off_outlined,
            () => _cloturer(r, 'absent'), danger: true),
        _bouton('Dossier', Icons.folder_shared_outlined,
            () => showDossierPatient(context, clientId: r.patientId, nom: nom)),
      ]);
    } else if (r.aVenir) {
      actions.addAll([
        _bouton('Dossier', Icons.folder_shared_outlined,
            () => showDossierPatient(context, clientId: r.patientId, nom: nom)),
        _bouton('Annuler', Icons.close, () => _annuler(r), danger: true),
      ]);
    }  else if (r.statut == 'termine' || r.statut == 'absent') {
  if (r.statut == 'termine') {
    infos.add(_info(
        r.consultationId != null ? Icons.description_outlined : Icons.edit_note,
        r.consultationId != null ? 'Compte rendu rédigé' : 'Compte rendu à rédiger',
        couleur: r.consultationId != null ? Pal.b5 : Pal.orange));

    actions.add(_bouton(
        r.consultationId != null
            ? 'Compte rendu'
            : 'Rédiger le compte rendu',
        Icons.edit_note,
        () => _ouvrirCompteRendu(r),
        plein: r.consultationId == null));

    actions.add(_bouton('Dossier', Icons.folder_shared_outlined,
        () => showDossierPatient(context,
            clientId: r.patientId, nom: nom)));
  }
}
    if ((r.confirme || r.statut == 'termine' || r.statut == 'absent') &&
        r.telephone != null &&
        r.telephone!.isNotEmpty) {
      infos.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Presse(
          onTap: () {
            Clipboard.setData(ClipboardData(text: r.telephone!));
            _message('Numéro copié.');
          },
          child: Row(children: [
            const Icon(Icons.phone_outlined, size: 16, color: Pal.b4),
            const SizedBox(width: 6),
            Text(r.telephone!,
                style: const TextStyle(
                    fontSize: 12.5, color: Pal.b4, fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
            const Icon(Icons.copy, size: 14, color: Pal.gris),
          ]),
        ),
      ));
    }

    if (r.confirme || r.statut == 'termine') infos.add(AccesDossierInfo(clientId: r.patientId));
    final urgent = (r.enAttente && !r.delaiDepasse) || r.aCloturer;
    return SizedBox(
      width: w,
      child: Apparition(
        rang: rang.clamp(0, 8),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: urgent ? Pal.b2 : Pal.b0, width: urgent ? 1.5 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Pal.b0,
                child: Text(_ini(nom),
                    style: const TextStyle(
                        color: Pal.b5, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: Pal.b8, fontSize: 15)),
                  Text('${_date(r.debut)} · ${_hm(r.debut)} – ${_hm(r.fin)}',
                      style: const TextStyle(color: Pal.gris, fontSize: 13)),
                  if (r.motifAffichable && r.motif != null && r.motif!.isNotEmpty)
                    Text(r.motif!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.gris, fontSize: 12.5)),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: fond, borderRadius: BorderRadius.circular(10)),
                child: Text(libelle,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: couleur)),
              ),
            ]),
            ...infos,
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: occupe
                    ? const SizedBox(
                        height: 36,
                        child: Center(
                          child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.5, color: Pal.b4)),
                        ),
                      )
                    : Wrap(spacing: 8, runSpacing: 8, children: actions),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Creneau {
  _Creneau(this.brut, this.debut, this.fin);
  final String brut;
  final DateTime debut;
  final DateTime fin;
}

/// Feuille « Proposer un autre créneau » : règle des 2 h + message clair du serveur.
class _ProposerCreneau extends StatefulWidget {
  const _ProposerCreneau({required this.patient, required this.onProposer});
  final String patient;
  final Future<String?> Function(String debutIso) onProposer;

  @override
  State<_ProposerCreneau> createState() => _EtatProposer();
}

class _EtatProposer extends State<_ProposerCreneau> {
  DateTime _jour = DateTime.now();
  List<_Creneau> _creneaux = [];
  _Creneau? _choix;
  bool _chargement = true;
  bool _envoi = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  String get _regle => texteDuree(delaiMinProposition);

  bool _tropProche(_Creneau c) =>
      !c.debut.isAfter(DateTime.now().add(delaiMinProposition));

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
      _choix = null;
    });
    try {
      final d =
          '${_jour.year}-${_jour.month.toString().padLeft(2, '0')}-${_jour.day.toString().padLeft(2, '0')}';
      final l = await supabase.rpc('creneaux_disponibles', params: {
        'p_medecin_id': supabase.auth.currentUser!.id,
        'p_date': d,
      });
      final liste = [
        for (final e in (l as List))
          () {
            final m = Map<String, dynamic>.from(e as Map);
            return _Creneau(
              m['debut'].toString(),
              DateTime.parse(m['debut'].toString()).toLocal(),
              DateTime.parse(m['fin'].toString()).toLocal(),
            );
          }()
      ];
      if (mounted) {
        setState(() {
          _creneaux = liste;
          _chargement = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          _erreur = 'Impossible de charger les créneaux : $e';
        });
      }
    }
  }

  Future<void> _choisirDate() async {
    final auj = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _jour,
      firstDate: DateTime(auj.year, auj.month, auj.day),
      lastDate: DateTime(auj.year, auj.month, auj.day + 60),
    );
    if (d == null) return;
    setState(() => _jour = d);
    _charger();
  }

  void _decaler(int n) {
    final auj = DateTime.now();
    final cible = DateTime(_jour.year, _jour.month, _jour.day + n);
    if (cible.isBefore(DateTime(auj.year, auj.month, auj.day))) return;
    setState(() => _jour = cible);
    _charger();
  }

  Future<void> _envoyer() async {
    final c = _choix;
    if (c == null) {
      setState(() => _erreur = 'Choisissez un créneau.');
      return;
    }
    if (_tropProche(c)) {
      setState(() => _erreur =
          'Un créneau proposé doit commencer dans plus de $_regle. Choisissez un créneau plus tard.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final e = await widget.onProposer(c.brut);
    if (e != null) _charger().then((_) { if (mounted) setState(() => _erreur = e); });
    if (!mounted) return;
    if (e == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _erreur = e;
        _envoi = false;
      });
    }
  }

  Widget _fleche(IconData i, int n) => Presse(
        onTap: () => _decaler(n),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Pal.b1)),
          child: Icon(i, color: Pal.b5),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final libres = _creneaux.where((c) => !_tropProche(c)).length;
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration:
          BoxDecoration(color: Pal.fond, borderRadius: BorderRadius.circular(28)),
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
                const Text('Proposer un autre créneau',
                    style: TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
                const SizedBox(height: 4),
                Text('Pour ${widget.patient.isEmpty ? 'le patient' : widget.patient}',
                    style: const TextStyle(color: Pal.gris)),
                const SizedBox(height: 14),
                Bandeau(
                    'Le créneau doit commencer dans plus de $_regle. Le patient répond avant 24 h au plus, et au plus tard 1 h avant le créneau.',
                    alerte: true),
                Row(children: [
                  _fleche(Icons.chevron_left, -1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Presse(
                      onTap: _choisirDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Pal.b1)),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.calendar_today_outlined,
                                  size: 18, color: Pal.b4),
                              const SizedBox(width: 8),
                              Text(_date(_jour),
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Pal.b8)),
                            ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _fleche(Icons.chevron_right, 1),
                ]),
                const SizedBox(height: 16),
                if (_chargement)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator(color: Pal.b4)),
                  )
                else if (_creneaux.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 14),
                    child: Text(
                        'Aucun créneau libre ce jour-là. Rappel : un créneau doit commencer dans plus de 2 h, se trouver dans vos horaires « sur rendez-vous » et hors absence.',
                        style: TextStyle(color: Pal.gris)),
                  )
                else ...[
                  if (libres == 0)
                    const Bandeau(
                        'Tous les créneaux de ce jour commencent trop tôt : choisissez une autre date.',
                        erreur: true),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in _creneaux) _puce(c),
                  ]),
                  const SizedBox(height: 14),
                ],
                if (_erreur != null) Bandeau(_erreur!, erreur: true),
                BoutonPlein(
                    texte: 'Envoyer la proposition',
                    chargement: _envoi,
                    onTap: _envoyer),
              ]),
        ),
      ),
    );
  }

  Widget _puce(_Creneau c) {
    final tropProche = _tropProche(c);
    final actif = _choix == c;
    return Presse(
      onTap: () {
        if (tropProche) {
          setState(() => _erreur =
              'Ce créneau commence dans moins de $_regle : un créneau proposé doit commencer dans plus de $_regle.');
        } else {
          setState(() {
            _choix = c;
            _erreur = null;
          });
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: tropProche
              ? const Color(0xFFE8EEF2)
              : (actif ? Pal.b4 : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: actif ? Pal.b4 : Pal.b1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (tropProche) ...[
            const Icon(Icons.lock_clock, size: 15, color: Pal.gris),
            const SizedBox(width: 5),
          ],
          Text('${_hm(c.debut)} – ${_hm(c.fin)}',
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: tropProche
                      ? Pal.gris
                      : (actif ? Colors.white : Pal.b6))),
        ]),
      ),
    );
  }
}