import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/ecoute_notifications.dart';
import '../../core/notifications/proposition_push.dart';
import '../../core/notifications/push_service.dart';
import 'accueil/barre_navigation.dart';
import 'accueil/cartes_infos.dart';
import 'accueil/donnees_accueil.dart';
import 'accueil/etat_accueil.dart';
import 'accueil/feuille_notifications.dart';
import 'accueil/mascotte.dart';
import 'accueil/passeport_sante.dart';
import 'accueil/poignee.dart';
import 'accueil/style_accueil.dart';
import 'authentification/page_code_email.dart' show recuperationEnCours;
import 'compte/page_profil.dart';
import 'compte/pages_profil.dart';
import 'pharmacies/medicaments/depot_medicaments.dart';
import 'pharmacies/medicaments/page_medicaments.dart';
import 'pharmacies/medicaments/page_reservation.dart';
import 'pharmacies/page_explorer.dart';
import 'sante_ia/agent_service.dart' show MedicamentChoisi;
import 'sante_ia/page_sante_ia.dart';
import 'sante_ia/page_scanner.dart';
import 'sante_rendez_vous/page_demande_soin.dart';
import 'sante_rendez_vous/page_prise_rdv.dart';
import 'sante_rendez_vous/page_rendez_vous.dart';

/// Espace client : accueil en 3 zones (passeport santé, carte, IA Santé) et menu.
///
/// La carte et le chat n'existent qu'une fois : le plein écran change leur position, pas leur widget.
/// La conversation, la caméra de la carte, la sélection et l'itinéraire sont donc toujours conservés.
class ClientAccueil extends StatefulWidget {
  const ClientAccueil({super.key, this.service = const ServiceAccueil(), this.carte, this.assistant});

  /// Remplacés dans les tests.
  final ServiceAccueil service;
  final Widget? carte, assistant;

  @override
  State<ClientAccueil> createState() => _ClientAccueilState();
}

class _ClientAccueilState extends State<ClientAccueil> {
  final _etat = EtatAccueil();
  final _santeIa = GlobalKey<PageSanteIaState>();
  DonneesAccueil _donnees = const DonneesAccueil();
  bool _chargement = true;
  int _lecture = 0;

  /// Rendez-vous et Profil ne sont construits qu'à leur première ouverture.
  final _ouvertes = <VueClient>{};
  VueClient _vuePrecedente = VueClient.accueil;

  @override
  void initState() {
    super.initState();
    _etat.addListener(_surChangement);
    _etat.restaurer();
    _charger();
    _arreterEcoute = widget.service.ecouterNotifications(_nouvelleNotification);
    _recuperation = widget.service.motDePasseAChoisir.listen((oui) {
      if (oui && !recuperationEnCours && mounted) choisirMotDePasse(context);
    }, onError: (Object e) => debugPrint('Session : $e'));
    // Au retour dans l'application, l'écoute a pu être coupée : on relit tout
    _reprise = AppLifecycleListener(onResume: _charger);
    _push.addListener(_ouvrirPush);
    WidgetsBinding.instance.addPostFrameCallback((_) => _demarrerPush());
  }

  late final void Function() _arreterEcoute;
  late final StreamSubscription<bool> _recuperation;
  late final AppLifecycleListener _reprise;

  final _push = ServicePush.instance;

  /// Contexte placé sous le thème bleu, pour les fenêtres ouvertes d'ici.
  final _sousTheme = GlobalKey();

  /// Sans effet tant que Firebase n'est pas configuré.
  Future<void> _demarrerPush() async {
    _ouvrirPush();
    final proposer = await _push.demarrer();
    if (!proposer || !mounted || recuperationEnCours || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    await proposerPush(_sousTheme.currentContext ?? context);
  }

  /// Notification push touchée, application fermée ou en arrière-plan : on ouvre la page concernée.
  void _ouvrirPush() {
    final o = _push.ouverture;
    if (o == null || !mounted) return;
    _push.ouvertureTraitee();
    final page = pageNotification(o.type);
    page == null ? _notifications() : _ouvrir(page);
  }

  /// Une notification arrive pendant que l'application est ouverte : compteur à jour et message court.
  void _nouvelleNotification(String type) {
    if (!mounted) return;
    _charger();
    signalNotification.value++;
    final page = pageNotification(type);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 7),
        persist: false,
        content: Text(texteNotification(type)),
        action: page == null ? null : SnackBarAction(label: 'Voir', onPressed: () => mounted ? _ouvrir(page) : null),
      ));
  }

  @override
  void dispose() {
    _arreterEcoute();
    _recuperation.cancel();
    _reprise.dispose();
    _push.removeListener(_ouvrirPush);
    _etat
      ..removeListener(_surChangement)
      ..dispose();
    super.dispose();
  }

  void _surChangement() {
    if (!mounted) return;
    final v = _etat.vue;
    if (v != _vuePrecedente) {
      _vuePrecedente = v;
      _ouvertes.add(v);
      Tooltip.dismissAllToolTips(); // sinon la bulle du bouton quitté reste affichée et retient la touche Échap
      final focus = FocusManager.instance.primaryFocus;
      if (focus is! FocusScopeNode) focus?.unfocus();
      if (v == VueClient.accueil) _charger();
    }
    setState(() {});
  }

  Future<void> _charger() async {
    final n = ++_lecture;
    final d = await widget.service.charger();
    if (!mounted || n != _lecture) return;
    setState(() {
      _donnees = d;
      _chargement = false;
    });
  }

  Future<void> _ouvrir(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _charger();
  }

  Future<void> _notifications() async {
    await ouvrirNotifications(context);
    if (mounted) _charger();
  }

  /// Réservation proposée par l'assistant : la pharmacie est déjà choisie.
  void _reserver(Map<String, dynamic> p, List<MedicamentChoisi> medicaments) {
    final lat = p['latitude'], lng = p['longitude'];
    _ouvrir(p['id'] == null || lat is! num || lng is! num
        ? PageMedicaments(medicaments: medicaments)
        : PageReservation(
            pharmacieId: '${p['id']}',
            nom: '${p['nom'] ?? 'Pharmacie'}',
            lat: lat.toDouble(),
            lng: lng.toDouble(),
            medicaments: [for (final m in medicaments) Medicament.choisi(m)],
          ));
  }

  void _scanner() {
    // L'ordonnance vérifiée est transmise à l'assistant, qui cherche dans les pharmacies
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => PageScanner(onConfirmer: (lignes) {
        Navigator.of(ctx).pop();
        // Sur grand écran, l'assistant est déjà visible dans l'accueil
        final visible = _etat.vue == VueClient.accueil && Zones.formatPour(MediaQuery.sizeOf(context).width) != Format.etroit;
        if (!visible) _etat.aller(VueClient.ia);
        _santeIa.currentState?.traiterOrdonnance(lignes);
      }),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final vue = _etat.vue;
    final theme = Theme.of(context);
    final format = Zones.formatPour(MediaQuery.sizeOf(context).width);
    final etroit = format == Format.etroit;
    final clavier = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: themeClient(theme, largeur: MediaQuery.sizeOf(context).width),
      child: PopScope(
        key: _sousTheme,
        canPop: vue == VueClient.accueil,
        onPopInvokedWithResult: (parti, _) {
          if (!parti) _etat.aller(VueClient.accueil);
        },
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              _etat.reduireIa();
              if (vue == VueClient.carte || vue == VueClient.ia) _etat.aller(VueClient.accueil);
            },
          },
          // Une portée de focus : la touche Échap marche encore après un clic hors d'un champ
          child: FocusScope(
            autofocus: true,
            child: Scaffold(
              backgroundColor: Teintes.fond,
              body: FondClient(
                child: Material(
                  type: MaterialType.transparency,
                  child: SafeArea(
                    bottom: false,
                    child: Column(children: [
                      if (!etroit || vue == VueClient.accueil)
                        Padding(
                          padding: EdgeInsets.fromLTRB(etroit ? 14 : 24, etroit ? 8 : 14, etroit ? 8 : 24, etroit ? 8 : 26),
                          child: SizedBox(
                            height: etroit ? 44 : 54,
                            child: BarreHaute(
                              vue: vue,
                              donnees: _donnees,
                              avecMenu: !etroit,
                              onVue: _etat.aller,
                              onScanner: _scanner,
                              onNotifications: _notifications,
                            ),
                          ),
                        ),
                      Expanded(child: _pages(format)),
                    ]),
                  ),
                ),
              ),
              bottomNavigationBar: etroit && !clavier ? BarreBasse(vue: vue, onVue: _etat.aller, onScanner: _scanner) : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _pages(Format format) {
    final vue = _etat.vue;
    final etroit = format == Format.etroit;
    Widget page(VueClient v, Widget Function() creer) => Positioned.fill(
          child: _ouvertes.contains(v) || vue == v ? _Cachee(cachee: vue != v, child: creer()) : const SizedBox.shrink(),
        );
    final modules = vue == VueClient.accueil || vue == VueClient.carte || vue == VueClient.ia;
    // Sur téléphone, un module en plein écran occupe tout, sans marge
    final marge = etroit && vue != VueClient.accueil ? EdgeInsets.zero : EdgeInsets.fromLTRB(etroit ? 12 : 24, 0, etroit ? 12 : 24, etroit ? 2 : 20);
    return Stack(children: [
      Positioned.fill(
        child: _Cachee(
          cachee: !modules,
          child: Padding(padding: marge, child: LayoutBuilder(builder: (_, c) => _modules(c.biggest, format))),
        ),
      ),
      page(VueClient.rendezVous, () => const PageRendezVous()),
      page(VueClient.profil, () => PageProfil(donnees: _donnees, onModifie: _charger)),
    ]);
  }

  Widget _modules(Size taille, Format format) {
    final vue = _etat.vue;
    final z = Zones.calculer(taille, format, passeport: _etat.largeur(Colonne.passeport), ia: _etat.largeur(Colonne.ia));
    final accueil = vue != VueClient.carte && vue != VueClient.ia;
    final etroit = format == Format.etroit;
    final plein = Offset.zero & taille;
    final duree = _etat.enGlissement || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280);

    Widget zone(Rect r, Widget child, {required bool visible, Key? key}) => AnimatedPositioned.fromRect(
          key: key,
          rect: r,
          duration: duree,
          curve: Curves.easeInOutCubic,
          child: _Cachee(cachee: !visible, child: child),
        );

    final rayon = etroit && !accueil ? 0.0 : 24.0;
    return Stack(clipBehavior: Clip.none, children: [
      zone(
        key: const ValueKey('passeport'),
        z.passeport,
        visible: accueil,
        PasseportSante(
          donnees: _donnees,
          chargement: _chargement,
          compact: format != Format.large,
          onDossier: () => _etat.aller(VueClient.profil),
          acces: [
            (icone: Icons.folder_shared_outlined, titre: 'Mon dossier médical', onTap: () => _etat.aller(VueClient.profil)),
            (icone: Icons.event_note_outlined, titre: 'Rendez-vous et réservations', onTap: () => _ouvrir(const PageActivites())),
            (icone: Icons.notifications_active_outlined, titre: 'Alertes de stock', onTap: () => _ouvrir(const PageAlertes())),
            (icone: Icons.history, titre: 'Historique des visites', onTap: () => _ouvrir(const PageHistorique())),
            (icone: Icons.settings_outlined, titre: 'Paramètres du compte', onTap: () => _ouvrir(const PageParametres())),
          ],
        ),
      ),
      zone(
        key: const ValueKey('infos'),
        z.infos,
        visible: accueil,
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: CartesInfos(
            donnees: _donnees,
            chargement: _chargement,
            onRendezVous: () => _ouvrir(const PageActivites()),
            onPrendreRdv: () => _etat.aller(VueClient.rendezVous),
            onAlertes: () => _ouvrir(const PageAlertes()),
            onVisites: () => _ouvrir(const PageHistorique()),
          ),
        ),
      ),
      zone(
        key: const ValueKey('carte'),
        vue == VueClient.carte ? plein : z.carte,
        visible: accueil || vue == VueClient.carte,
        Verre(
          rayon: rayon,
          child: Column(children: [
            _EnteteCarte(pleinEcran: vue == VueClient.carte, onPleinEcran: () => _etat.basculerPleinEcran(VueClient.carte), onMedicaments: () => _ouvrir(const PageMedicaments())),
            Expanded(
              child: Stack(children: [
                Positioned.fill(child: widget.carte ?? const PageExplorer()),
                // Pendant un glissement ou sous une fenêtre, la carte ne doit pas capter le pointeur
                if (_etat.enGlissement || !(ModalRoute.isCurrentOf(context) ?? true)) Positioned.fill(child: PointerInterceptor(child: const SizedBox.expand())),
              ]),
            ),
          ]),
        ),
      ),
      // Sur téléphone le chat garde sa taille plein écran, caché derrière la barre « Demander »
      zone(
        key: const ValueKey('ia'),
        vue == VueClient.ia || etroit ? plein : z.ia,
        visible: vue == VueClient.ia || (accueil && !etroit),
        // Un clic hors de l'assistant (et des poignées) lui rend sa largeur
        TapRegion(
          groupId: 'ia',
          onTapOutside: (_) => _etat.reduireIa(),
          child: Verre(
          rayon: rayon,
          child: widget.assistant ??
              PageSanteIa(
                key: _santeIa,
                prenom: _donnees.prenom,
                onRechercheDirecte: () => _etat.aller(VueClient.carte),
                onPrendreRendezVous: (medecin) => _ouvrir(PagePriseRdv(medecinId: '${medecin['id']}')),
                onDemanderSoin: ({typeSoin, infirmier}) => _ouvrir(PageDemandeSoin(typeSoin: typeSoin, infirmierId: infirmier == null ? null : '${infirmier['id']}')),
                onReserver: _reserver,
                mascotteDehors: !etroit,
                onSaisie: _etat.agrandirIa,
                actionEntete: (largeur) => BoutonPleinEcran(actif: vue == VueClient.ia, court: vue != VueClient.ia || largeur < 620, onTap: () => _etat.basculerPleinEcran(VueClient.ia)),
              ),
          ),
        ),
      ),
      if (accueil && etroit)
        Positioned.fromRect(
          rect: z.ia,
          child: _BarreDemander(onTap: () {
            _etat.aller(VueClient.ia);
            _santeIa.currentState?.focaliser();
          }),
        ),
      // La mascotte déborde du panneau : elle est dessinée au-dessus, et suit ses changements de taille
      if (!etroit && vue != VueClient.carte)
        AnimatedPositioned(
          key: const ValueKey('mascotte'),
          duration: duree,
          curve: Curves.easeInOutCubic,
          left: (vue == VueClient.ia ? 0 : z.ia.left) - PlaceMascotte.gauche,
          top: (vue == VueClient.ia ? 0 : z.ia.top) - PlaceMascotte.haut,
          child: const IgnorePointer(child: MascotteSa7tik(pose: PoseSa7tik.salut, hauteur: PlaceMascotte.hauteur, ombre: true)),
        ),
      if (accueil && z.poigneePasseport != null)
        AnimatedPositioned.fromRect(
          key: const ValueKey('poigneePasseport'),
          duration: duree,
          curve: Curves.easeInOutCubic,
          rect: z.poigneePasseport!,
          child: _poignee(Colonne.passeport, 'Étirer le passeport ou la carte', z.passeport.width, 1, taille, format),
        ),
      if (accueil && z.poigneeIa != null)
        AnimatedPositioned.fromRect(
          key: const ValueKey('poigneeIa'),
          duration: duree,
          curve: Curves.easeInOutCubic,
          rect: z.poigneeIa!,
          child: TapRegion(groupId: 'ia', child: _poignee(Colonne.ia, 'Étirer la carte ou l’IA Santé', z.ia.width, -1, taille, format)),
        ),
    ]);
  }

  Widget _poignee(Colonne c, String libelle, double largeur, int sens, Size taille, Format format) => Poignee(
        key: ValueKey(c),
        libelle: libelle,
        largeur: largeur,
        sens: sens,
        onDebut: () => _etat.commencerGlissement(c),
        // On garde la largeur réellement affichée, jamais une valeur hors limites
        onLargeur: (l) {
          final passeport = c == Colonne.passeport;
          final z = Zones.calculer(taille, format, passeport: passeport ? l : _etat.largeur(Colonne.passeport), ia: passeport ? _etat.largeur(Colonne.ia) : l);
          _etat.redimensionner(c, passeport ? z.passeport.width : z.ia.width);
        },
        onFin: _etat.terminerGlissement,
        onReinitialiser: () => _etat.reinitialiser(c),
      );
}

/// Garde l'état d'une zone cachée, sans la peindre, l'animer ni la laisser prendre le focus.
class _Cachee extends StatelessWidget {
  const _Cachee({required this.cachee, required this.child});
  final bool cachee;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
        offstage: cachee,
        child: TickerMode(enabled: !cachee, child: ExcludeFocus(excluding: cachee, child: child)),
      );
}

class _EnteteCarte extends StatelessWidget {
  const _EnteteCarte({required this.pleinEcran, required this.onPleinEcran, required this.onMedicaments});
  final bool pleinEcran;
  final VoidCallback onPleinEcran, onMedicaments;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            const Icon(Icons.place_outlined, color: Teintes.cobalt, size: 21),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                c.maxWidth < 460 ? 'Autour de moi' : 'Établissements de santé',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Teintes.encre, letterSpacing: -.2),
              ),
            ),
            if (c.maxWidth < (pleinEcran ? 760 : 660))
              IconButton(tooltip: 'Trouver un médicament', onPressed: onMedicaments, icon: const Icon(Icons.medication_outlined, color: Teintes.cobalt))
            else
              TextButton.icon(onPressed: onMedicaments, icon: const Icon(Icons.medication_outlined, size: 19), label: const Text('Trouver un médicament')),
            const SizedBox(width: 4),
            BoutonPleinEcran(actif: pleinEcran, onTap: onPleinEcran, court: c.maxWidth < (pleinEcran ? 640 : 560)),
          ]),
        ),
      );
}

class _BarreDemander extends StatelessWidget {
  const _BarreDemander({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: Verre(
            rayon: 20,
            child: InkWell(
              onTap: onTap,
              child: const Padding(
                padding: EdgeInsets.only(left: 62, right: 14),
                child: Row(children: [
                  Expanded(child: Text('Demander à Sa7tik…', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: Teintes.encreDouce))),
                  Icon(Icons.arrow_upward_rounded, color: Teintes.cobalt),
                ]),
              ),
            ),
          ),
        ),
        // Dépasse un peu de la barre, dans l'espace libre sous la carte
        const Positioned(left: 12, bottom: 4, child: IgnorePointer(child: MascotteSa7tik(pose: PoseSa7tik.salut, hauteur: 60, ombre: true))),
      ]);
}