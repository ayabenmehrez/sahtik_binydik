import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import '../../../../core/ecoute_notifications.dart';
import '../../../../core/notifications/push_service.dart';
import '../../../../core/supabase.dart';
import '../../../commun_pro/deconnexion.dart';
import '../../models/donnees_accueil.dart';
import '../../models/depot_stock.dart';
import '../../models/depot_reservations.dart';
import '../../models/depot_accueil.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import '../../widgets/graphique_courbe.dart';
import '../../widgets/habillage_pharmacie.dart' show MarquePharmacie;
import '../reservations/ecran_detail_reservation.dart';
import '../reservations/kanban_reservations.dart';
import '../stock/ecran_stock.dart';
import '../alertes/ecran_alertes.dart';
import '../catalogue/ecran_catalogue.dart';
import '../stock/ecran_historique.dart';
import 'section_statistiques.dart';
import '../gestion/ecran_profil.dart';
import '../gestion/ecran_parametres.dart';
import '../gestion/ecran_caisse.dart';
import '../vente/ecran_vente.dart';
import '../../widgets/message_pharmacie.dart'; // adaptez au dossier réel de ecran_vente.dart

class _Entree {
  const _Entree(this.libelle, this.icone, this.couleur);
  final String libelle;
  final IconData icone;
  final Pastel couleur;
}

// Les 9 modules de l'espace Pharmacie (cahier V16, §3).
const _menu = [
  _Entree('Tableau de bord', Icons.dashboard_rounded, Pastel.menthe),
  _Entree('Stock', Icons.inventory_2_rounded, Pastel.bleu),
  _Entree('Vente rapide', Icons.point_of_sale_rounded, Pastel.violet),
  _Entree('Réservations', Icons.shopping_bag_rounded, Pastel.orange),
  _Entree('Catalogue', Icons.menu_book_rounded, Pastel.jaune),
  _Entree('Historique', Icons.history_rounded, Pastel.rose),
  _Entree('Profil pharmacie', Icons.storefront_rounded, Pastel.menthe),
  _Entree('Paramètres', Icons.settings_rounded, Pastel.violet),
];

Pastel _couleurAlerte(String niveau) => switch (niveau) {
      'Urgent' => Pastel.rose,
      'Stock bas' => Pastel.jaune,
      'À risque' => Pastel.orange,
      'Caisse' => Pastel.violet,
      _ => Pastel.turquoise,
    };

/// Message affiché quand une notification arrive, application ouverte (cahier §11).
String texteNotificationPharmacie(String type) => switch (type) {
      'reservation_nouvelle' => 'Nouvelle réservation : répondez avant son expiration.',
      'reservation_rappel' => 'Rappel : une réservation attend votre réponse.',
      'reservation_expiree' => 'Une réservation a expiré sans réponse.',
      'reservation_retrait_non_effectue' => 'Un retrait n\'a pas été effectué à temps : le stock est libéré.',
      'reservation_annulee_client' => 'Un client a annulé sa réservation.',
      'reservation_a_risque' => 'Une réservation confirmée est à risque : vérifiez le stock.',
      'alerte_stock_bas' || 'alerte_rappel_faible_stock' => 'Un produit passe sous le seuil de stock.',
      'alerte_rupture' => 'Un produit est en rupture.',
      'alerte_expiration_90' || 'alerte_expiration_30' => 'Un lot expire bientôt.',
      'alerte_lot_bloque' => 'Un lot proche de l\'expiration a été bloqué.',
      'alerte_lot_expire' => 'Un lot est expiré : retirez-le du stock.',
      'caisse_a_corriger' => 'Une vente de caisse est à corriger.',
      _ => 'Nouvelle activité dans votre pharmacie.',
    };

/// Déconnexion puis retour à la première page de l'app.
Future<void> _deconnecter(BuildContext context) async {
  final navigateur = Navigator.of(context);
  await deconnecterCompte();
  navigateur.popUntil((r) => r.isFirst);
}

/// Tableau de bord Pharmacie (données factices pour l'instant).
class EcranTableauBord extends StatefulWidget {
  const EcranTableauBord({super.key});

  @override
  State<EcranTableauBord> createState() => _EcranTableauBordState();
}

class _EcranTableauBordState extends State<EcranTableauBord> {
  DonneesAccueil _d = accueilVide();

  /// Copie modifiable : le détail met à jour les cartes ici.
  final List<ReservationResume> _resas = [];
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Charge le stock réel : il alimente Stock, Catalogue et Vente rapide.
    _rechargerAccueil();
    _rechargerResas();
    rechargerCatalogueStock()
        .then((_) { if (mounted) setState(() {}); })
        .catchError((_) {});
    // Les réservations des clients arrivent en direct, sans actualiser.
    _canal = ecouterNotifications((n) => _nouvelleNotification('${n['type']}'));
    // Au retour dans l'application, l'écoute a pu être coupée : on relit tout.
    _reprise = AppLifecycleListener(onResume: _toutRecharger);
    _push.addListener(_ouvrirPush);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ouvrirPush());
  }

  RealtimeChannel? _canal;
  late final AppLifecycleListener _reprise;
  final _push = ServicePush.instance;

  void _toutRecharger() {
    _rechargerAccueil();
    _rechargerResas();
  }

  void _nouvelleNotification(String type) {
    if (!mounted) return;
    _toutRecharger();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(messagePharmacie(texteNotificationPharmacie(type), type: TypeMessage.info));
  }

  /// Notification du téléphone touchée : on ouvre la page concernée.
  void _ouvrirPush() {
    final o = _push.ouverture;
    if (o == null || !mounted) return;
    _push.ouvertureTraitee();
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (o.type.startsWith('reservation')) {
      _aller(3);
      _rechargerResas();
    } else {
      _ouvrirAlertes();
    }
  }

  @override
  void dispose() {
    final canal = _canal;
    if (canal != null) supabase.removeChannel(canal);
    _reprise.dispose();
    _push.removeListener(_ouvrirPush);
    super.dispose();
  }

  /// Ouvre le détail ; si le pharmacien agit, la carte change de colonne.
  Future<void> _ouvrirResa(ReservationResume r) async {
    final maj = await Navigator.of(context).push<ReservationResume>(
      MaterialPageRoute(
          builder: (_) => EcranDetailReservation(reservation: r)),
    );
    if (maj == null || !mounted) return;
    await _rechargerResas(); // l'action a été faite en base
    _rechargerAccueil();
  }

  Future<void> _rechargerAccueil() async {
    try {
      final d = await chargerAccueil();
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            messagePharmacie('Tableau de bord : lecture impossible ($e)'));
      }
    }
  }

  /// Change de page ; le tableau de bord se recalcule en y revenant.
  void _aller(int i) {
    setState(() => _index = i);
    if (i == 0) {
      _rechargerAccueil();
      _rechargerResas();
    }
  }

  Future<void> _rechargerResas() async {
    try {
      final liste = await chargerReservations();
      if (!mounted) return;
      setState(() => _resas
        ..clear()
        ..addAll(liste));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            messagePharmacie('Réservations : lecture impossible ($e)'));
      }
    }
  }

  /// Les alertes s'ouvrent depuis la cloche, avec un bouton retour.
  Future<void> _ouvrirAlertes() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
            appBar: AppBar(),
            body: const SafeArea(child: EcranAlertes()))));
    if (mounted) _rechargerAccueil();
  }

  Future<void> _ouvrirCaisse() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const EcranCaisse()));
    if (mounted) _rechargerAccueil();
  }

  Widget _page() {
    switch (_index) {
      case 0:
        return _PageAccueil(
            d: _d,
            resas: _resas,
            onTraiter: () => _aller(3),
            onAlertes: _ouvrirAlertes,
            onCaisse: _ouvrirCaisse);
      case 1:
        return const EcranStock();
      case 2:
        return const EcranVente();
      case 3:
        return _PageReservations(resas: _resas, onResa: _ouvrirResa);
      case 4:
        return const EcranCatalogue();
      case 5:
        return const EcranHistorique();
      case 6:
        return const EcranProfil();
      case 7:
        return const EcranParametres();
      default:
        return Center(
          child: Text('${_menu[_index].libelle} : écran à construire.',
              style: const TextStyle(color: CouleursPharmacie.texteDoux)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).width >= 900;

    if (large) {
      return Scaffold(
        body: Row(
          children: [
            _MenuLateral(
                d: _d, index: _index, onTap: _aller),
            Expanded(child: SafeArea(child: _page())),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const _Marque(),
      ),
      // Le bouton ☰ apparaît automatiquement dans la barre du haut.
      drawer: Drawer(
        width: 240,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: _MenuLateral(
            d: _d,
            index: _index,
            onTap: (i) {
              Navigator.of(context).pop(); // ferme le menu
              _aller(i);
            },
          ),
        ),
      ),
      body: SafeArea(child: _page()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index < 4 ? _index : 0,
        onDestinationSelected: _aller,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_rounded), label: 'Accueil'),
          NavigationDestination(
              icon: Icon(Icons.inventory_2_rounded), label: 'Stock'),
          NavigationDestination(
              icon: Icon(Icons.point_of_sale_rounded), label: 'Ventes'),
          NavigationDestination(
              icon: Icon(Icons.shopping_bag_rounded), label: 'Réserv.'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ marque + menu

class _Marque extends StatelessWidget {
  const _Marque();

  @override
  Widget build(BuildContext context) {
    // La même marque que sur la page de bienvenue, réduite pour la barre.
    return const SizedBox(
      height: 50,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: MarquePharmacie(0.8),
      ),
    );
  }
}

class _MenuLateral extends StatelessWidget {
  const _MenuLateral(
      {required this.d, required this.index, required this.onTap});

  final DonneesAccueil d;
  final int index;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: CouleursPharmacie.bordure)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Align(alignment: Alignment.centerLeft, child: _Marque()),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var i = 0; i < _menu.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Material(
                        color: i == index
                            ? _menu[i].couleur.fond.withValues(alpha: 0.6)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onTap(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                      color: _menu[i].couleur.fond,
                                      borderRadius: BorderRadius.circular(9)),
                                  child: Icon(_menu[i].icone,
                                      size: 18, color: _menu[i].couleur.texte),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(_menu[i].libelle,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: i == index
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: i == index
                                              ? _menu[i].couleur.texte
                                              : CouleursPharmacie.texte)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              decoration: BoxDecoration(
                  color: Pastel.violet.fond.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Pastel.violet.accent,
                    child: Text(d.prenom[0],
                        style: const TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.prenom,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const Text('Pharmacien',
                            style: TextStyle(
                                fontSize: 12,
                                color: CouleursPharmacie.texteDoux)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Se déconnecter',
                    icon:
                        Icon(Icons.logout_rounded, color: Pastel.violet.texte),
                    onPressed: () => _deconnecter(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- page Accueil

class _PageAccueil extends StatelessWidget {
  const _PageAccueil({
    required this.d,
    required this.resas,
    required this.onTraiter,
    required this.onAlertes,
    required this.onCaisse,
  });

  final DonneesAccueil d;
  final List<ReservationResume> resas;
  final VoidCallback onTraiter;
  final VoidCallback onAlertes;
  final VoidCallback onCaisse;

  @override
  Widget build(BuildContext context) {
    final total = d.ventes7Jours.fold<double>(0, (a, b) => a + b);
    final enAttente = resas
        .where((r) => r.statut == StatutResa.enAttente)
        .toList()
      ..sort((a, b) => a.limite.compareTo(b.limite));

    final pastilleOuverte = Pastille(
        d.ouverte ? 'Ouverte' : 'Fermée', d.ouverte ? Pastel.menthe : Pastel.rose);

    return LayoutBuilder(builder: (context, c) {
      final large = c.maxWidth >= 760;
      final colonnes = c.maxWidth >= 900 ? 5 : (c.maxWidth >= 560 ? 3 : 2);
      const ecart = 12.0;
      final largeurKpi = (c.maxWidth - 40 - ecart * (colonnes - 1)) / colonnes;

      Widget kpi(String l, String v, IconData i, Pastel p) => SizedBox(
          width: largeurKpi,
          child: CarteKpi(libelle: l, valeur: v, icone: i, couleur: p));

      final graphique = _Carte(
        titre: 'Ventes de la semaine',
        sousTitre: 'Total : ${formaterMontant(total)}',
        child: GraphiqueCourbe(valeurs: d.ventes7Jours),
      );
      final alertes = _Carte(
        titre: 'Alertes importantes',
        child: Column(children: [
          for (final a in d.alertes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                      width: 82,
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: Pastille(a.niveau, _couleurAlerte(a.niveau)))),
                  Expanded(
                      child:
                          Text(a.texte, style: const TextStyle(fontSize: 13))),
                ],
              ),
            ),
        ]),
      );

      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // En-tête
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bonjour, ${d.prenom}',
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${d.nomPharmacie} · Espace Pharmacie',
                        style: const TextStyle(
                            color: CouleursPharmacie.texteDoux)),
                  ],
                ),
              ),
              if (large) ...[
                pastilleOuverte,
                const SizedBox(width: 12),
              ],
              IconButton(
                tooltip: 'Caisse',
                icon: const Icon(Icons.point_of_sale_rounded, size: 28),
                onPressed: onCaisse,
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onAlertes,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Badge(
                    label: Text('${d.alertes.length}'),
                    child:
                        const Icon(Icons.notifications_none_rounded, size: 28),
                  ),
                ),
              ),
            ],
          ),
          if (!large) ...[
            const SizedBox(height: 10),
            Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [pastilleOuverte]),
          ],
          const SizedBox(height: 16),

          // Bandeau d'urgence
          if (enAttente.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Pastel.orange.fond,
                  borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded,
                      color: Pastel.orange.accent, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${enAttente.length} réservation${enAttente.length > 1 ? 's attendent' : ' attend'} votre réponse',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Pastel.orange.texte)),
                        Wrap(
                          children: [
                            Text('La plus urgente expire dans ',
                                style: TextStyle(
                                    fontSize: 12, color: Pastel.orange.texte)),
                            CompteARebours(
                              limite: enAttente.first.limite,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Pastel.orange.texte),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Pastel.orange.accent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12))),
                    onPressed: onTraiter,
                    child: const Text('Traiter'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),

          // KPI
          Wrap(
            spacing: ecart,
            runSpacing: ecart,
            children: [
              kpi('Valeur du stock', formaterMontant(d.valeurStock),
                  Icons.account_balance_wallet_rounded, Pastel.menthe),
              kpi('Réservations du jour', '${d.reservationsJour}',
                  Icons.shopping_bag_rounded, Pastel.bleu),
              kpi('Proches de l\'expiration', '${d.produitsProchesExpiration}',
                  Icons.hourglass_bottom_rounded, Pastel.jaune),
              kpi('Ruptures', '${d.ruptures}',
                  Icons.production_quantity_limits_rounded, Pastel.rose),
              kpi('Clients en attente', '${d.clientsEnAttente}',
                  Icons.groups_rounded, Pastel.violet),
            ],
          ),
          const SizedBox(height: 16),

          // Graphique + alertes
          if (large)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: graphique),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: alertes),
              ],
            )
          else ...[
            graphique,
            const SizedBox(height: 14),
            alertes,
          ],
          const SizedBox(height: 20),
         SectionStatistiques(alertes: alertes),
        ],
      );
    });
  }
}

// -------------------------------------------------------- page Réservations

class _PageReservations extends StatelessWidget {
  const _PageReservations({required this.resas, required this.onResa});

  final List<ReservationResume> resas;
  final void Function(ReservationResume) onResa;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Réservations',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Confirmez ou refusez avant l\'expiration.',
            style: TextStyle(color: CouleursPharmacie.texteDoux)),
        const SizedBox(height: 16),
        KanbanReservations(reservations: resas, onOuvrir: onResa),
      ],
    );
  }
}

// ---------------------------------------------------------------- carte

class _Carte extends StatelessWidget {
  const _Carte({required this.titre, this.sousTitre, required this.child});

  final String titre;
  final String? sousTitre;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CouleursPharmacie.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titre,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (sousTitre != null) ...[
            const SizedBox(height: 2),
            Text(sousTitre!,
                style: const TextStyle(
                    fontSize: 13, color: CouleursPharmacie.texteDoux)),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}