import 'dart:async';
import 'package:material_ui/material_ui.dart';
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

String _date(DateTime d) => '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _relatif(DateTime d) {
  final n = DateTime.now();
  final diff = n.difference(d);
  if (diff.inMinutes < 1) return "À l'instant";
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  final memeJour = n.year == d.year && n.month == d.month && n.day == d.day;
  if (memeJour) return 'il y a ${diff.inHours} h';
  return '${_date(d)} · ${_hm(d)}';
}

String _groupe(DateTime d) {
  final n = DateTime.now();
  final auj = DateTime(n.year, n.month, n.day);
  final jour = DateTime(d.year, d.month, d.day);
  final ecart = auj.difference(jour).inDays;
  if (ecart <= 0) return "Aujourd'hui";
  if (ecart == 1) return 'Hier';
  return _date(d);
}

/// Nombre de notifications non lues (sert au badge de l'onglet).
final ValueNotifier<int> notificationsNonLues = ValueNotifier<int>(0);

/// Relit le nombre de notifications non lues auprès du serveur.
Future<void> rafraichirNonLues() async {
  try {
    final n = await supabase.rpc('compter_notifications_non_lues');
    notificationsNonLues.value = (n as num).toInt();
  } catch (_) {
    // On garde l'ancienne valeur : le badge n'est pas critique.
  }
}

/// Icône d'onglet avec pastille du nombre de notifications non lues.
class IconeNotifications extends StatelessWidget {
  const IconeNotifications({super.key, required this.icone});
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: notificationsNonLues,
      builder: (context, n, child) => Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        child: Icon(icone),
      ),
    );
  }
}

class _Notif {
  _Notif({
    required this.id,
    required this.type,
    required this.params,
    required this.lue,
    required this.cree,
  });
  final String id;
  final String type;
  final Map<String, dynamic> params;
  bool lue;
  final DateTime cree;

  factory _Notif.depuisJson(Map<String, dynamic> j) {
    final p = j['parametres'];
    return _Notif(
      id: j['id'].toString(),
      type: j['type'].toString(),
      params: p is Map ? Map<String, dynamic>.from(p) : {},
      lue: j['lue'] == true,
      cree: DateTime.parse(j['cree_le'].toString()).toLocal(),
    );
  }

  DateTime? get debut {
    final d = params['debut'];
    return d == null ? null : DateTime.tryParse(d.toString())?.toLocal();
  }
}

class _Aspect {
  const _Aspect(this.titre, this.detail, this.icone, this.couleur, this.fond,
      {this.versRendezVous = false});
  final String titre;
  final String? detail;
  final IconData icone;
  final Color couleur;
  final Color fond;
  final bool versRendezVous; // true : toucher la notification ouvre l'onglet Rendez-vous
}

const _fondOrange = Color(0xFFFBF1DC);
const _fondGris = Color(0xFFE8EEF2);
const _fondRouge = Color(0xFFFAE7E4);

/// Texte, icône et couleur de chaque type de notification reçu par un médecin.
_Aspect _aspect(_Notif n) {
  final d = n.debut;
  final quand = d == null ? null : '${_date(d)} · ${_hm(d)}';
  switch (n.type) {
    case 'rdv_demande':
      return _Aspect('Nouvelle demande de rendez-vous',
          quand == null ? 'À traiter dans l\'onglet Rendez-vous.' : 'Créneau demandé : $quand',
          Icons.event_available, Pal.orange, _fondOrange,
          versRendezVous: true);
    case 'rdv_annule_patient':
      return _Aspect('Rendez-vous annulé par le patient',
          quand == null ? null : 'Rendez-vous du $quand',
          Icons.event_busy, Pal.rouge, _fondRouge,
          versRendezVous: true);
    case 'rdv_contre_proposition_reponse':
      final ok = n.params['acceptee'] == true;
      return _Aspect(
          ok ? 'Le patient a accepté votre autre créneau' : 'Le patient a refusé votre autre créneau',
          ok ? 'Le rendez-vous est confirmé.' : 'Le rendez-vous est annulé.',
          ok ? Icons.check_circle_outline : Icons.highlight_off,
          ok ? Pal.b4 : Pal.rouge,
          ok ? Pal.b0 : _fondRouge,
          versRendezVous: true);
    case 'rdv_expire':
      return const _Aspect('Demande expirée', 'Elle est restée sans réponse dans le délai.',
          Icons.timer_off_outlined, Pal.gris, _fondGris,
          versRendezVous: true);
    case 'rdv_rappel':
      return _Aspect('Rappel : rendez-vous dans moins de 24 h',
          quand == null ? null : 'Rendez-vous du $quand',
          Icons.alarm, Pal.b5, Pal.b0,
          versRendezVous: true);
  }
  // Type inconnu de cet écran : on l'affiche quand même, lisiblement.
  final t = n.type.replaceAll('_', ' ');
  final titre = t.isEmpty ? 'Notification' : t[0].toUpperCase() + t.substring(1);
  return _Aspect(titre, null, Icons.notifications_none, Pal.gris, _fondGris);
}

/// Page « Notifications » du médecin (cahier §8).
/// Lecture directe de la table notification ; marquer comme lu et supprimer
/// passent par les fonctions du backend.
class PageNotifications extends StatefulWidget {
  const PageNotifications({super.key, this.onAller});

  /// Pour ouvrir un autre onglet du cadre médecin (1 = Rendez-vous).
  final void Function(int index)? onAller;

  @override
  State<PageNotifications> createState() => _EtatNotifications();
}

class _EtatNotifications extends State<PageNotifications>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<_Notif> _liste = [];
  bool _chargement = true;
  String? _erreur;
  int _filtre = 0; // 0 = toutes, 1 = non lues
  bool _action = false;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _charger();
    _minuteur = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _charger(silencieux: true);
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
      final uid = supabase.auth.currentUser!.id;
      final l = await supabase
          .from('notification')
          .select('id, type, parametres, lue, cree_le')
          .eq('destinataire_id', uid)
          .order('cree_le', ascending: false)
          .limit(100);
      final liste = [
        for (final e in l) _Notif.depuisJson(Map<String, dynamic>.from(e as Map))
      ];
      if (mounted) {
        setState(() {
          _liste = liste;
          _chargement = false;
          _erreur = null;
        });
      }
      rafraichirNonLues();
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          if (!silencieux) _erreur = '$e';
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

  Future<void> _marquerLue(_Notif n) async {
    if (n.lue) return;
    setState(() => n.lue = true); // affichage immédiat
    final rep = await appelerFonction('marquer_notifications_lues', {
      'p_ids': [n.id]
    });
    if (rep['code'] == 'erreur') {
      if (mounted) {
        setState(() => n.lue = false);
        _message('Impossible de marquer cette notification comme lue.', erreur: true);
      }
      return;
    }
    rafraichirNonLues();
  }

  Future<void> _toutLire() async {
    setState(() => _action = true);
    // Sans paramètre : toutes mes notifications non lues.
    final rep = await appelerFonction('marquer_notifications_lues');
    if (!mounted) return;
    setState(() => _action = false);
    if (rep['code'] == 'erreur') {
      _message('Action impossible : ${rep['message']}', erreur: true);
    }
    await _charger(silencieux: true);
  }

  Future<void> _supprimer(_Notif n) async {
    setState(() => _liste.remove(n)); // retrait immédiat
    final rep = await appelerFonction('supprimer_notifications', {
      'p_ids': [n.id]
    });
    if (rep['code'] == 'erreur' && mounted) {
      _message('Suppression impossible : ${rep['message']}', erreur: true);
    }
    await _charger(silencieux: true);
  }

  Future<void> _toutSupprimer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer toutes les notifications ?'),
        content: const Text(
            'Cette action est définitive. Elle ne touche pas à vos rendez-vous.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Pal.rouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tout supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _action = true);
    // Sans paramètre : supprime TOUTES mes notifications.
    final rep = await appelerFonction('supprimer_notifications');
    if (!mounted) return;
    setState(() => _action = false);
    if (rep['code'] == 'erreur') {
      _message('Suppression impossible : ${rep['message']}', erreur: true);
    }
    await _charger(silencieux: true);
  }

  void _ouvrir(_Notif n) {
    _marquerLue(n);
    if (_aspect(n).versRendezVous) widget.onAller?.call(1);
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
            const Text('Impossible de charger vos notifications.',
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

    final nonLues = _liste.where((n) => !n.lue).length;
    final n0 = DateTime.now();
    final aujourdhui = _liste
        .where((n) =>
            n.cree.year == n0.year && n.cree.month == n0.month && n.cree.day == n0.day)
        .length;
    final visibles = _filtre == 1 ? _liste.where((n) => !n.lue).toList() : _liste;

    final enfants = <Widget>[];
    String? groupe;
    var rang = 2;
    for (final n in visibles) {
      final g = _groupe(n.cree);
      if (g != groupe) {
        groupe = g;
        enfants.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 10, left: 4),
          child: Text(g,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: Pal.gris)),
        ));
      }
      enfants.add(_carte(n, rang++));
    }

    return RefreshIndicator(
      color: Pal.b4,
      onRefresh: () => _charger(silencieux: true),
      child: ListView(
        physics:
            const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Apparition(rang: 0, child: _entete(nonLues, aujourdhui, _liste.length)),
                const SizedBox(height: 16),
                Apparition(rang: 1, child: _filtres(nonLues)),
                const SizedBox(height: 16),
                if (visibles.isEmpty)
                  _vide(_filtre == 1 && _liste.isNotEmpty)
                else
                  ...enfants,
                if (_liste.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton.icon(
                      onPressed: _action ? null : _toutSupprimer,
                      icon: const Icon(Icons.delete_sweep_outlined, color: Pal.rouge),
                      label: const Text('Tout supprimer',
                          style: TextStyle(
                              color: Pal.rouge, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entete(int nonLues, int aujourdhui, int total) {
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
            const Text('Mes notifications',
                style: TextStyle(
                    color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Ce qui demande votre attention.',
                style: TextStyle(color: Pal.b0)),
            const SizedBox(height: 16),
            Row(children: [
              pastille(nonLues, 'non lues'),
              pastille(aujourdhui, "aujourd'hui"),
              pastille(total, 'au total'),
            ]),
            if (nonLues > 0) ...[
              const SizedBox(height: 14),
              BoutonPlein(
                texte: 'Tout marquer comme lu',
                style: StyleBouton.blanc,
                chargement: _action,
                onTap: _toutLire,
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _filtres(int nonLues) {
    Widget seg(String t, int i, {int? n}) {
      final actif = _filtre == i;
      return Expanded(
        child: Presse(
          onTap: () => setState(() => _filtre = i),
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
              if (n != null && n > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: actif ? Colors.white : Pal.b0,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$n',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800, color: Pal.b5)),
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
        seg('Toutes', 0),
        seg('Non lues', 1, n: nonLues),
      ]),
    );
  }

  Widget _vide(bool toutesLues) {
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
          child: Icon(
              toutesLues ? Icons.done_all : Icons.notifications_none,
              color: Pal.b5,
              size: 30),
        ),
        const SizedBox(height: 12),
        Text(toutesLues ? 'Tout est lu' : 'Aucune notification',
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: Pal.b8)),
        const SizedBox(height: 4),
        Text(
            toutesLues
                ? 'Vous n\'avez aucune notification non lue.'
                : 'Les demandes, annulations et rappels apparaîtront ici.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Pal.gris)),
      ]),
    );
  }

  Widget _carte(_Notif n, int rang) {
    final a = _aspect(n);
    return Apparition(
      rang: rang.clamp(0, 8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: n.lue ? Colors.white : const Color(0xFFF1F8FD),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: n.lue ? Pal.b0 : Pal.b2, width: n.lue ? 1 : 1.5),
        ),
        child: Presse(
          onTap: () => _ouvrir(n),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: a.fond, shape: BoxShape.circle),
                child: Icon(a.icone, color: a.couleur),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.titre,
                      style: TextStyle(
                          fontWeight: n.lue ? FontWeight.w600 : FontWeight.w800,
                          color: Pal.b8)),
                  if (a.detail != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(a.detail!,
                          style: const TextStyle(color: Pal.gris, fontSize: 13)),
                    ),
                  const SizedBox(height: 4),
                  Text(_relatif(n.cree),
                      style: const TextStyle(color: Pal.gris, fontSize: 12)),
                ]),
              ),
              if (!n.lue)
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 2),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration:
                        const BoxDecoration(color: Pal.b4, shape: BoxShape.circle),
                  ),
                ),
              IconButton(
                tooltip: 'Supprimer',
                icon: const Icon(Icons.close, color: Pal.gris, size: 20),
                onPressed: () => _supprimer(n),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}