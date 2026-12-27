import 'package:material_ui/material_ui.dart';

import '../../../../core/ecoute_notifications.dart';
import '../../../../core/nom_medicament.dart';
import '../../accueil/donnees_accueil.dart' show dateCourte;
import '../../accueil/style_accueil.dart';
import '../../pharmacies/medicaments/depot_medicaments.dart' show Medicament;
import '../../pharmacies/medicaments/page_medicaments.dart';
import '../../pharmacies/medicaments/page_reservation.dart';
import '../../sante_ia/agent_service.dart' show MedicamentChoisi;
import '../../sante_rendez_vous/page_demande_soin.dart';
import '../../sante_rendez_vous/page_prise_rdv.dart';
import '../theme_profil.dart';
import 'activites_depot.dart';
import 'activites_modeles.dart';
import 'carte_activite.dart';

/// Rendez-vous, réservations et soins du patient (cahier §10.2).
class PageActivites extends StatelessWidget {
  const PageActivites({super.key, this.onglet = 0, this.depot = const ActivitesDepot()});

  /// 0 rendez-vous, 1 réservations, 2 soins.
  final int onglet;
  final ActivitesDepot depot;

  @override
  Widget build(BuildContext context) => PageElegante(
        titre: 'Mes activités',
        largeur: 860,
        child: DefaultTabController(
          length: 3,
          initialIndex: onglet,
          child: Column(children: [
            const _Onglets(),
            Expanded(
              child: TabBarView(children: [
                ListeActivites(
                  depot: depot,
                  charger: () async => [for (final r in await depot.rendezVous()) lireRendezVous(Map<String, dynamic>.from(r as Map), DateTime.now())],
                  titreEnCours: 'À venir',
                  vide: 'Aucun rendez-vous pour le moment.',
                  aide: 'Trouvez un médecin sur la carte, puis choisissez un créneau.',
                ),
                ListeActivites(
                  depot: depot,
                  charger: () async => [for (final r in await depot.reservations()) lireReservation(Map<String, dynamic>.from(r as Map))],
                  titreEnCours: 'En cours',
                  vide: 'Aucune réservation pour le moment.',
                  aide: 'Cherchez un médicament pour le réserver dans une pharmacie proche.',
                ),
                ListeActivites(
                  depot: depot,
                  charger: () async {
                    final (soins, visites) = await (depot.soins(), depot.visites()).wait;
                    return [for (final s in soins) lireSoin(Map<String, dynamic>.from(s as Map), visites, DateTime.now())];
                  },
                  titreEnCours: 'En cours',
                  vide: 'Aucune demande de soin pour le moment.',
                  aide: 'Un infirmier peut venir à domicile pour un pansement, une injection ou une prise de sang.',
                ),
              ]),
            ),
          ]),
        ),
      );
}

/// Sélecteur en pilule : l'onglet actif est rempli de bleu.
class _Onglets extends StatelessWidget {
  const _Onglets();

  Widget _onglet(IconData icone, String texte) => Tab(
        height: 44,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icone, size: 18), const SizedBox(width: 6), Text(texte)]),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Verre(
          rayon: 30,
          marge: const EdgeInsets.all(5),
          child: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Teintes.encreDouce,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(borderRadius: BorderRadius.circular(25), gradient: const LinearGradient(colors: [Teintes.cobaltFonce, Teintes.cobalt])),
            splashBorderRadius: BorderRadius.circular(25),
            dividerColor: Colors.transparent,
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            tabs: [
              _onglet(Icons.calendar_month_outlined, 'Rendez-vous'),
              _onglet(Icons.medication_outlined, 'Réservations'),
              _onglet(Icons.medical_services_outlined, 'Soins'),
            ],
          ),
        ),
      );
}

class PageAlertes extends StatelessWidget {
  const PageAlertes({super.key, this.depot = const ActivitesDepot()});
  final ActivitesDepot depot;

  @override
  Widget build(BuildContext context) => PageElegante(
        titre: 'Alertes de stock',
        largeur: 860,
        child: ListeActivites(
          depot: depot,
          charger: () async => [for (final a in await depot.alertes()) lireAlerte(Map<String, dynamic>.from(a as Map), DateTime.now())],
          titreEnCours: 'Actives',
          vide: 'Aucune alerte de stock.',
          aide: 'Quand un médicament est introuvable, demandez à être prévenu de son retour.',
        ),
      );
}

class PageHistorique extends StatelessWidget {
  const PageHistorique({super.key, this.depot = const ActivitesDepot()});
  final ActivitesDepot depot;

  @override
  Widget build(BuildContext context) => PageElegante(
        titre: 'Historique des visites',
        largeur: 860,
        child: ListeActivites(
          depot: depot,
          charger: () async {
            final (rdv, soins, visites) = await (depot.rendezVous(), depot.soins(), depot.visites()).wait;
            final maintenant = DateTime.now();
            return [
              for (final r in rdv) if (r is Map && r['statut'] == 'termine') lireRendezVous(Map<String, dynamic>.from(r), maintenant),
              for (final s in soins) if (s is Map && s['statut'] == 'terminee') lireSoin(Map<String, dynamic>.from(s), visites, maintenant),
            ];
          },
          titreEnCours: '',
          vide: 'Aucune visite terminée.',
          aide: 'Vos consultations et vos soins terminés apparaîtront ici.',
        ),
      );
}

/// Médecins, infirmiers et pharmacies déjà rencontrés, avec leurs moyens de contact.
class PageContacts extends StatefulWidget {
  const PageContacts({super.key, this.depot = const ActivitesDepot()});
  final ActivitesDepot depot;

  @override
  State<PageContacts> createState() => _PageContactsState();
}

class _PageContactsState extends State<PageContacts> {
  late Future<List<Contact>> _futur = _charger();

  Future<List<Contact>> _charger() async {
    final (r, v, p) = await (widget.depot.rendezVous(), widget.depot.visites(), widget.depot.reservations()).wait;
    return contactsConnus(r, v, p);
  }

  @override
  Widget build(BuildContext context) => PageElegante(
        titre: 'Mes soignants et pharmacies',
        largeur: 860,
        child: FutureBuilder<List<Contact>>(
          future: _futur,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return _Info('Chargement impossible.', 'Vérifiez votre connexion.', onReessayer: () => setState(() => _futur = _charger()));
            final l = s.data!;
            if (l.isEmpty) return const _Info('Personne pour le moment.', 'Les professionnels apparaissent ici après un premier rendez-vous, soin ou retrait.');
            return ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
              itemCount: l.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final c = l[i];
                return Verre(
                  rayon: 20,
                  marge: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(children: [
                    Icon(iconeGenre(c.genre), color: Teintes.cobalt, size: 22),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.nom, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Teintes.encre)),
                        Text([?c.detail, ?c.adresse].join(', '), style: const TextStyle(fontSize: 13.5, height: 1.35, color: Teintes.encreDouce)),
                        Text('${c.derniere.isAfter(DateTime.now()) ? 'Prévu' : 'Dernière fois'} : ${dateCourte(c.derniere)}', style: const TextStyle(fontSize: 13, color: Teintes.encreDouce)),
                      ]),
                    ),
                    ...boutonsContact(context, telephone: c.telephone, whatsapp: c.whatsapp, position: c.position),
                  ]),
                );
              },
            );
          },
        ),
      );
}

// ---------------------------------------------------------------- Liste

class ListeActivites extends StatefulWidget {
  const ListeActivites({super.key, required this.depot, required this.charger, required this.titreEnCours, required this.vide, required this.aide});

  final ActivitesDepot depot;
  final Future<List<Activite>> Function() charger;
  final String titreEnCours, vide, aide;

  @override
  State<ListeActivites> createState() => _ListeActivitesState();
}

class _ListeActivitesState extends State<ListeActivites> with AutomaticKeepAliveClientMixin {
  List<Activite>? _liste;
  bool _echec = false;
  String? _occupee;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _actualiser();
    signalNotification.addListener(_actualiser);
  }

  @override
  void dispose() {
    signalNotification.removeListener(_actualiser);
    super.dispose();
  }

  Future<void> _actualiser() async {
    try {
      final l = await widget.charger();
      if (mounted) {
        setState(() {
          _liste = l;
          _echec = false;
        });
      }
    } catch (e) {
      debugPrint('Activités : $e');
      if (mounted) setState(() => _echec = true);
    }
  }

  Future<bool> _confirmer(String titre, String texte, String oui, {String non = 'Retour'}) async =>
      await dialogueClient<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(titre),
          content: Text(texte),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(non)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(oui)),
          ],
        ),
      ) ??
      false;

  Future<void> _executer(Activite a, String fonction, Map<String, dynamic> params, String succes) async {
    if (_occupee != null || !mounted) return;
    setState(() => _occupee = a.id);
    String texte;
    try {
      texte = switch (await widget.depot.agir(fonction, params)) {
        'ok' => succes,
        'non_annulable' => 'Trop tard : cela ne peut plus être annulé.',
        'non_repondable' || 'reponse_tardive' => 'Cette proposition n’est plus valable.',
        'creneau_pris' => 'Ce créneau vient d’être pris. Choisissez-en un autre.',
        'date_passee' => 'Cet horaire est déjà passé.',
        'alerte_introuvable' => 'Cette alerte est déjà arrêtée.',
        _ => 'Action refusée. Actualisez la page puis réessayez.',
      };
    } catch (e) {
      debugPrint('$fonction : $e');
      texte = 'Action impossible. Vérifiez votre connexion puis réessayez.';
    }
    await _actualiser();
    if (!mounted) return;
    setState(() => _occupee = null);
    message(context, texte);
  }

  Future<void> _pousser(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _actualiser();
  }

  Future<void> _agir(Activite a, ActionActivite x) async {
    final s = a.source;
    Map<String, dynamic> m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
    MedicamentChoisi choisi(Map<String, dynamic> l) =>
        MedicamentChoisi(id: '${l['medicament_id']}', nom: nomMedicament(l['nom'], l['dosage']), dci: l['dci'] as String?, surOrdonnance: l['sur_ordonnance'] == true);
    switch (x) {
      case ActionActivite.accepterCreneau || ActionActivite.refuserCreneau:
        final oui = x == ActionActivite.accepterCreneau;
        if (!oui && !await _confirmer('Refuser ce créneau ?', 'La demande de rendez-vous sera fermée. Vous pourrez en faire une autre.', 'Refuser')) return;
        await _executer(a, 'repondre_proposition_creneau', {'p_proposition_id': m(s['proposition'])['id'], 'p_accepter': oui}, oui ? 'Rendez-vous confirmé' : 'Créneau refusé');
      case ActionActivite.voirHoraires:
        await _horaires(a);
      case ActionActivite.partagerDossier:
        final rdv = a.genre == GenreActivite.rendezVous;
        final nom = rdv ? a.titre : nomPersonne(s['infirmier']);
        final portee = rdv ? 'lire tout votre dossier médical' : 'lire l’essentiel pour le soin';
        if (!await _confirmer('Partager votre dossier ?', '$nom pourra $portee pendant 30 jours. Vous pouvez retirer cet accès à tout moment dans Profil.', 'Partager')) return;
        await _executer(
          a,
          'accorder_acces',
          {'p_professionnel_id': m(s[rdv ? 'medecin' : 'infirmier'])['id'], 'p_niveau': rdv ? 'dossier_complet' : 'instructions_soin', 'p_duree_jours': 30},
          'Dossier partagé avec $nom pour 30 jours',
        );
      case ActionActivite.autreCreneau:
        await _pousser(PagePriseRdv(medecinId: '${m(s['medecin'])['id']}'));
      case ActionActivite.relancerSoin:
        await _pousser(PageDemandeSoin(origineId: a.id));
      case ActionActivite.reserverDisponibles:
        final (lat, lng) = a.position!;
        await _pousser(PageReservation(
          pharmacieId: '${m(s['pharmacie'])['id']}',
          nom: a.titre,
          lat: lat,
          lng: lng,
          medicaments: [for (final l in lignesDisponibles(s)) Medicament.choisi(choisi(l))],
        ));
      case ActionActivite.chercherAilleurs:
        final lignes = a.genre == GenreActivite.alerte
            ? [
                {...m(s['medicament']), 'medicament_id': m(s['medicament'])['id']},
              ]
            : lignesManquantes(s);
        await _pousser(PageMedicaments(medicaments: [for (final l in lignes) choisi(l)]));
      case ActionActivite.annuler:
        final (titre, texte, fonction, cle, succes) = switch (a.genre) {
          GenreActivite.rendezVous => ('Annuler ce rendez-vous ?', '${a.titre}, ${a.quand}. Le médecin sera prévenu.', 'annuler_rendez_vous', 'p_rdv_id', 'Rendez-vous annulé'),
          GenreActivite.reservation => ('Annuler cette réservation ?', '${a.titre} sera prévenue et les produits seront remis en vente.', 'annuler_reservation_client', 'p_reservation_id', 'Réservation annulée'),
          GenreActivite.soin => ('Annuler cette demande ?', '${a.titre}. Les infirmiers concernés seront prévenus.', 'annuler_demande_soin', 'p_demande_id', 'Demande annulée'),
          GenreActivite.alerte => ('Arrêter cette alerte ?', 'Vous ne serez plus prévenu du retour de ${a.titre}.', 'annuler_alerte_retour_stock', 'p_alerte_id', 'Alerte arrêtée'),
        };
        if (!await _confirmer(titre, texte, a.genre == GenreActivite.alerte ? 'Arrêter' : 'Annuler', non: 'Garder')) return;
        await _executer(a, fonction, {cle: a.id}, succes);
    }
  }

  /// Horaires proposés par les infirmiers : le patient en accepte un, ou les refuse.
  Future<void> _horaires(Activite a) async {
    final choix = await dialogueClient<(String, bool)>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Horaires proposés'),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<Map<String, dynamic>>(
            future: widget.depot.demandeSoin(a.id),
            builder: (_, s) {
              if (s.hasError) return const Text('Lecture impossible. Fermez puis réessayez.');
              if (!s.hasData) return const SizedBox(height: 90, child: Center(child: CircularProgressIndicator()));
              final l = [for (final d in (s.data!['destinataires'] as List?) ?? const []) if (d is Map && d['reponse'] == 'contre_propose') d];
              if (l.isEmpty) return const Text('Ces propositions ne sont plus valables.');
              return SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, d) in l.indexed) ...[
                    if (i > 0) const Divider(height: 28),
                    Text(nomPersonne(d), style: const TextStyle(fontWeight: FontWeight.w700, color: Teintes.encre)),
                    Text(dateCourte(DateTime.parse('${d['date_proposee']}')), style: const TextStyle(color: Teintes.encre)),
                    if (d['distance_km'] is num) Text('À ${(d['distance_km'] as num).toStringAsFixed(1).replaceAll('.', ',')} km', style: const TextStyle(fontSize: 13, color: Teintes.encreDouce)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton(onPressed: () => Navigator.pop(c, ('${d['infirmier_id']}', true)), child: const Text('Accepter')),
                      TextButton(onPressed: () => Navigator.pop(c, ('${d['infirmier_id']}', false)), child: const Text('Refuser')),
                    ]),
                  ],
                ]),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
      ),
    );
    if (choix == null) return;
    await _executer(a, 'repondre_contre_proposition_soin', {'p_demande_id': a.id, 'p_infirmier_id': choix.$1, 'p_accepter': choix.$2}, choix.$2 ? 'Soin confirmé' : 'Horaire refusé');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = _liste;
    if (l == null) return _echec ? _Info('Chargement impossible.', 'Vérifiez votre connexion.', onReessayer: _actualiser) : const Center(child: CircularProgressIndicator());
    final enCours = [for (final a in l) if (a.enCours) a];
    // Le plus proche d'abord : la base renvoie les rendez-vous du plus lointain au plus proche
    if (enCours.firstOrNull?.genre == GenreActivite.rendezVous) enCours.sort((a, b) => '${a.source['debut']}'.compareTo('${b.source['debut']}'));
    final passees = [for (final a in l) if (!a.enCours) a];
    Widget titre(String t, int nombre) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
          child: Row(children: [
            Semantics(header: true, child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Teintes.encre))),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(color: Teintes.glace, borderRadius: BorderRadius.circular(12)),
              child: Text('$nombre', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Teintes.cobalt)),
            ),
            const SizedBox(width: 12),
            const Expanded(child: Divider()),
          ]),
        );
    Widget carte(Activite a) => Padding(
          key: ValueKey(a.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: CarteActivite(activite: a, occupee: _occupee == a.id, onAction: (x) => _agir(a, x)),
        );
    return RefreshIndicator(
      onRefresh: _actualiser,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (_echec) const Padding(padding: EdgeInsets.all(8), child: Text('Actualisation impossible : liste peut-être ancienne.', style: TextStyle(color: Teintes.ambre))),
          if (l.isEmpty) Padding(padding: const EdgeInsets.only(top: 60), child: _Info(widget.vide, widget.aide)),
          if (enCours.isNotEmpty) ...[titre(widget.titreEnCours, enCours.length), for (final a in enCours) carte(a)],
          if (passees.isNotEmpty) ...[if (widget.titreEnCours.isNotEmpty) titre('Passés', passees.length), for (final a in passees) carte(a)],
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.titre, this.aide, {this.onReessayer});
  final String titre, aide;
  final VoidCallback? onReessayer;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(color: Teintes.glace, shape: BoxShape.circle),
                child: Icon(onReessayer != null ? Icons.cloud_off_outlined : Icons.event_note_outlined, size: 34, color: Teintes.cobalt),
              ),
              const SizedBox(height: 16),
              Text(titre, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Teintes.encre)),
              const SizedBox(height: 6),
              Text(aide, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.45, color: Teintes.encreDouce)),
              if (onReessayer != null) ...[const SizedBox(height: 16), OutlinedButton(onPressed: onReessayer, child: const Text('Réessayer'))],
            ]),
          ),
        ),
      );
}
