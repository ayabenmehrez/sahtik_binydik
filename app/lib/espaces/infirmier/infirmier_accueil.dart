import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/message_app.dart';
import '../../core/notifications/push_service.dart';
import '../../core/supabase.dart';
import '../commun_pro/deconnexion.dart';
import 'donnees/depot_infirmier.dart';
import 'ecrans/detail.dart';
import 'ecrans/pages.dart';
import 'ecrans/profil.dart';
import 'theme/theme_infirmier.dart';
import 'widgets/composants.dart';

const _menu = [
  (Icons.home_rounded, 'Accueil'), (Icons.medical_services_outlined, 'Demandes de soins'), (Icons.event_note_outlined, 'Mon planning'),
  (Icons.person_outline, 'Mon profil'), (Icons.notifications_outlined, 'Notifications'), (Icons.history, 'Historique'), (Icons.settings_outlined, 'Paramètres'), (Icons.place_outlined, 'Zone d’intervention'),
];

class InfirmierAccueil extends StatefulWidget {
  const InfirmierAccueil({super.key});
  @override
  State<InfirmierAccueil> createState() => _EtatAccueil();
}

class _EtatAccueil extends State<InfirmierAccueil> {
  final depot = DepotInfirmier();
  final cle = GlobalKey<ScaffoldState>();
  int onglet = 0;
  bool menuOuvert = true;
  DateTime jour = DateTime.now();
  String recherche = '', nom = '';
  String? avatar;
  bool envoi = false;

  Future<void> _changerPhoto() async {
    if (envoi) return;
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, maxHeight: 600, imageQuality: 80);
      if (image == null || !mounted) return;
      setState(() => envoi = true);
      final png = image.name.toLowerCase().endsWith('.png') || image.mimeType == 'image/png';
      final uid = supabase.auth.currentUser!.id;
      final chemin = '$uid/${DateTime.now().microsecondsSinceEpoch}.${png ? 'png' : 'jpg'}';
      final stockage = supabase.storage.from('avatars');
      await stockage.uploadBinary(chemin, await image.readAsBytes(), fileOptions: FileOptions(contentType: png ? 'image/png' : 'image/jpeg'));
      final url = stockage.getPublicUrl(chemin);
      await supabase.from('profiles').update({'avatar_url': url}).eq('id', uid);
      if (mounted) setState(() => avatar = url);
    } catch (e) {
      debugPrint('Photo de profil : $e');
      if (mounted) message(context, 'La photo n’a pas pu être enregistrée.');
    } finally {
      if (mounted) setState(() => envoi = false);
    }
  }

  @override
  void initState() {
    super.initState();
    depot.surNouvelle = (texte) {
      if (mounted) MessageApp.info(context, texte);
    };
    _lireNom();
    _reprise = AppLifecycleListener(onResume: depot.charger);
    _push.addListener(_ouvrirPush);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ouvrirPush());
  }

  late final AppLifecycleListener _reprise;
  final _push = ServicePush.instance;

  /// Notification du téléphone touchée : nouvelle demande, sinon changement de planning.
  void _ouvrirPush() {
    final o = _push.ouverture;
    if (o == null || !mounted) return;
    _push.ouvertureTraitee();
    Navigator.of(context).popUntil((r) => r.isFirst);
    _aller(o.type == 'soin_demande_recue' ? 1 : 2);
  }

  Future<void> _lireNom() async {
    try {
      final p = await supabase.from('profiles').select('prenom, nom, avatar_url').eq('id', supabase.auth.currentUser!.id).single();
      if (mounted) {
        setState(() {
          nom = '${p['prenom'] ?? ''} ${p['nom'] ?? ''}'.trim();
          avatar = p['avatar_url'] as String?;
        });
      }
    } catch (_) {} // sans nom, on affiche « Infirmier »
  }

  void _aller(int i) {
    setState(() => onglet = i);
    depot.charger();
  }

  @override
  void dispose() {
    _reprise.dispose();
    _push.removeListener(_ouvrirPush);
    depot.dispose();
    super.dispose();
  }

  Widget _menuLateral({bool tiroir = false}) => Container(
      width: 252,
      margin: tiroir ? EdgeInsets.zero : const EdgeInsets.all(10),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(tiroir ? 0 : 26), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF93102F), Color(0xFF5E0820)])),
      child: Material(type: MaterialType.transparency, child: ListView(padding: const EdgeInsets.all(14), children: [
        const Row(children: [LogoSa7tik(), SizedBox(width: 12), Text('Sa7tik\nbinydik', style: TextStyle(color: Colors.white, height: 1.05, fontSize: 21, fontWeight: FontWeight.w800))]),
        const SizedBox(height: 28),
        for (final (i, (icone, texte)) in [for (final k in const [0, 1, 2, 7, 3, 4, 5, 6]) (k, _menu[k])])
          Padding(padding: const EdgeInsets.only(bottom: 4), child: ListTile(
              dense: true,
              selected: onglet == i,
              selectedTileColor: rouge,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              leading: Icon(icone, color: Colors.white),
              title: Text(texte, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
              trailing: (i == 1 && depot.nouvelles.isNotEmpty) || (i == 4 && depot.nonLues > 0) ? Badge(backgroundColor: const Color(0xFFF0506E), label: Text('${i == 1 ? depot.nouvelles.length : depot.nonLues}')) : null,
              onTap: () {
                if (tiroir) cle.currentState?.closeDrawer();
                _aller(i);
              })),
        const Divider(color: Colors.white24, height: 36),
        ListTile(dense: true, leading: const Icon(Icons.logout, color: Colors.white), title: const Text('Se déconnecter', style: TextStyle(color: Colors.white)), onTap: deconnecterCompte),
      ])));

  Widget _heros() => LayoutBuilder(builder: (_, t) {
        final large = t.maxWidth > 820;
        final salut = Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(child: Text('Bonjour${nom.isEmpty ? '' : ', ${nom.split(' ').first}'} 👋', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800))),
          const SizedBox(height: 6),
          const Text('Merci pour votre engagement au service de nos patients.'),
        ]);
        final dispo = Container(
            width: large ? 230 : double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: Color(0x1A7A0C25), blurRadius: 18, offset: Offset(0, 6))]),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Ma disponibilité', style: TextStyle(color: Color(0xFF0F6B48), fontWeight: FontWeight.w800))),
                Switch(activeTrackColor: const Color(0xFF16A05D), value: depot.disponible, onChanged: (v) async {
                  final erreur = await depot.changerDisponibilite(v);
                  if (erreur != null && mounted) MessageApp.erreur(context, erreur);
                }),
              ]),
              Text(depot.disponible ? 'Disponible maintenant' : 'Demandes en pause', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]));
        return Container(
            margin: const EdgeInsets.only(bottom: 14),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), gradient: const LinearGradient(colors: [Colors.white, Color(0xFFFBE0E6)])),
            child: large
                ? SizedBox(height: 180, child: Stack(children: [
                    const Positioned(left: 390, right: 275, top: 45, bottom: 45, child: Moniteur()),
                    Positioned(left: 26, top: 0, bottom: 0, right: 270, child: salut),
                    Positioned(right: 18, top: 18, child: dispo),
                  ]))
                : Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [salut, const SizedBox(height: 14), dispo])));
      });

  Widget _chiffre(String texte, int n, int cible, IconData icone, [Color c = rouge]) => InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => _aller(cible),
      child: carte(Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        CircleAvatar(radius: 32, backgroundColor: c.withValues(alpha: .11), child: Icon(icone, color: c, size: 32)),
        const SizedBox(width: 16),
        Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n', style: const TextStyle(fontSize: 30, height: 1.1, fontWeight: FontWeight.w800)),
          Text(texte, style: const TextStyle(fontSize: 13)),
        ])),
      ])));

  Widget _bloc(String t, IconData icone, int cible, List<Widget> contenu) => carte(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icone, color: rougeFonce),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          TextButton(onPressed: () => _aller(cible), child: const Text('Voir tout →', style: TextStyle(color: rouge))),
        ]),
        ...contenu,
      ]));

  Widget _vide(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 36), child: Column(children: [const Icon(Icons.event_available, size: 44, color: Color(0xFFE9A5B2)), const SizedBox(height: 8), Text(t, textAlign: TextAlign.center)]));

  Widget _tournee(BuildContext c) {
    final auj = DateTime.now();
    final jourJ = depot.visites.where((d) => DateUtils.isSameDay(d.debut, auj) && (d.statut == Statut.acceptee || d.statut == Statut.terminee)).toList()..sort((a, b) => a.debut.compareTo(b.debut));
    final faites = jourJ.where((d) => d.statut == Statut.terminee).length;
    return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [rouge, rougeFonce])),
        child: Column(children: [
          Row(children: [
            SizedBox(width: 74, height: 74, child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(child: CircularProgressIndicator(value: jourJ.isEmpty ? 0 : faites / jourJ.length, strokeWidth: 8, color: Colors.white, backgroundColor: Colors.white24)),
              Text('$faites/${jourJ.length}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            ])),
            const SizedBox(width: 16),
            const Expanded(child: Text('Ma tournée du jour\nvisites réalisées', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.5))),
          ]),
          for (final d in jourJ)
            ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => ouvrirDemande(c, depot, d),
                leading: Icon(d.statut == Statut.terminee ? Icons.check_circle : Icons.radio_button_unchecked, color: Colors.white),
                title: Text('${dateHeure(d.debut).split(' à ').last}  ${d.soin}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text(d.zone, style: const TextStyle(color: Color(0xFFFFD5DD)))),
          if (jourJ.isEmpty) const Padding(padding: EdgeInsets.only(top: 14), child: Text('Aucune visite aujourd’hui', style: TextStyle(color: Colors.white))),
        ]));
  }

  Widget _devise() => Container(
      height: 196,
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFF8DCE2)), gradient: const LinearGradient(colors: [Colors.white, Color(0xFFFBE7EC)])),
      child: LayoutBuilder(builder: (_, t) => Stack(children: [
        Positioned(right: 0, top: 0, bottom: 0, width: t.maxWidth * .52, child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .3]).createShader(r),
            child: Image.asset('assets/infirmier/mains_coeur.png', fit: BoxFit.cover, filterQuality: FilterQuality.high, errorBuilder: (_, _, _) => const Icon(Icons.volunteer_activism, size: 70, color: rouge)))),
        Positioned(left: 20, top: 0, bottom: 0, width: t.maxWidth * .55, child: const Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(child: Text('Ensemble pour une\nmeilleure santé ♥', style: TextStyle(fontSize: 19, height: 1.4, fontWeight: FontWeight.w800))),
          SizedBox(height: 14),
          SizedBox(height: 40, width: double.infinity, child: CustomPaint(painter: Ecg(rouge))),
        ])),
      ])));

  Widget _accueil(BuildContext c) => LayoutBuilder(builder: (_, t) {
        final a = depot.acceptees;
        final large = t.maxWidth >= 900;
        final chiffres = [
          _chiffre('Nouvelles demandes', depot.nouvelles.length, 1, Icons.notifications),
          _chiffre('Interventions à venir', a.length, 2, Icons.calendar_month),
          _chiffre('Interventions terminées', depot.terminees.length, 5, Icons.check_circle, const Color(0xFF16A05D)),
        ];
        final prochaine = _bloc('Prochaine intervention', Icons.event_available, 2, [
          if (a.isEmpty) _vide('Acceptez une demande pour la voir ici') else ...[
            const SizedBox(height: 8),
            ligneDemande(c, depot, a.first),
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => ouvrirDemande(c, depot, a.first), icon: const Icon(Icons.arrow_forward, size: 18), label: const Text('Voir les détails'))),
            const SizedBox(height: 6),
          ],
        ]);
        final recentes = _bloc('Demandes récentes', Icons.medical_services_outlined, 1, [
          if (depot.nouvelles.isEmpty) _vide('Aucune nouvelle demande'),
          for (final (i, d) in depot.nouvelles.take(3).indexed) ...[if (i > 0) const Divider(height: 1, color: Color(0xFFF8E3E7)), ligneDemande(c, depot, d)],
        ]);
        final n = a.where((d) => DateUtils.isSameDay(d.debut, jour)).length;
        final planning = carte(Column(children: [
          CalendrierFr(depot, jour, (d) => setState(() => jour = d)),
          const SizedBox(height: 8),
          pastille('$n intervention(s) ce jour', Icons.event),
        ]));
        Widget duo(Widget g, Widget d) => large
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: g), const SizedBox(width: 14), Expanded(flex: 2, child: d)])
            : Column(children: [g, d]);
        return ListView(padding: const EdgeInsets.all(16), children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: Column(children: [
            _heros(),
            if (depot.panne) carte(Row(children: [
              const Icon(Icons.cloud_off_outlined, color: rouge),
              const SizedBox(width: 12),
              const Expanded(child: Text('Les demandes n’ont pas pu être chargées.')),
              TextButton(onPressed: depot.charger, child: const Text('Réessayer')),
            ])),
            if (depot.profilCharge && !depot.zoneDefinie) carte(Row(children: [
              const Icon(Icons.location_off_outlined, color: rouge),
              const SizedBox(width: 12),
              const Expanded(child: Text('Définissez votre zone d’intervention pour recevoir les demandes proches.')),
              TextButton(onPressed: () => _aller(7), child: const Text('Définir')),
            ])),
            if (t.maxWidth >= 700) Row(children: [for (final (i, w) in chiffres.indexed) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: w)]]) else ...chiffres,
            duo(prochaine, _devise()),
            duo(recentes, Column(children: [planning, _tournee(c)])),
            carte(Row(children: [
              const CircleAvatar(backgroundColor: rose, child: Icon(Icons.health_and_safety, color: rouge)),
              const SizedBox(width: 12),
              const Expanded(child: Text('Votre santé, notre priorité', style: TextStyle(fontWeight: FontWeight.w700))),
              OutlinedButton.icon(onPressed: () => assistance(c), icon: const Icon(Icons.support_agent), label: const Text('Assistance')),
            ])),
          ]))),
        ]);
      });

  /// Première connexion : le profil doit être complet avant le reste (cahier §2.3).
  Widget _completer() => page([
        bandeau('Complétez votre profil', 'Obligatoire avant de recevoir des demandes', Icons.assignment_ind_outlined),
        carte(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final t in depot.manquant.values) ListTile(leading: const Icon(Icons.radio_button_unchecked, color: rouge), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700))),
          const SizedBox(height: 8),
          const Text('Ouvrez chaque rubrique, vérifiez puis touchez « Enregistrer ».'),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => _aller(3), child: const Text('Compléter mon profil')),
        ])),
      ]);

  Widget _corps(BuildContext c) => depot.profilIncomplet && !const [3, 6, 7].contains(onglet) ? _completer() : switch (onglet) {
        0 => _accueil(c),
        1 => PageDemandes(depot, recherche),
        2 => PagePlanning(depot),
        3 => Profil(depot, nom, avatar: avatar, envoi: envoi, onPhoto: _changerPhoto),
        4 => PageNotifications(depot),
        5 => PageHistorique(depot),
        7 => page([
          bandeau('Ma zone d’intervention', 'Définissez votre rayon de déplacement', Icons.place_outlined),
          ...Profil(depot, nom).zone(c),
          FilledButton(onPressed: () async {
            final erreur = await depot.enregistrerZone();
            if (c.mounted) annoncer(c, erreur, 'Zone enregistrée.');
          }, child: const Text('Enregistrer ma zone')),
        ]),
        _ => PageParametres(nom: nom, avatar: avatar, onProfil: () => _aller(3)),
      };

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).width >= 900;
    return Theme(
        data: themeInfirmier(),
        child: ListenableBuilder(listenable: depot, builder: (context, _) => Scaffold(
            key: cle,
            drawer: large ? null : Drawer(width: 252, child: _menuLateral(tiroir: true)),
            body: SafeArea(child: Row(children: [
              if (large && menuOuvert) _menuLateral(),
              Expanded(child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(10, 10, 14, 0), child: Row(children: [
                  IconButton(tooltip: 'Menu', icon: const Icon(Icons.menu), onPressed: () => large ? setState(() => menuOuvert = !menuOuvert) : cle.currentState?.openDrawer()),
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: TextField(
                      decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Rechercher un soin ou une zone'),
                      onChanged: (v) => setState(() { recherche = v; onglet = 1; }))))),
                  IconButton(tooltip: 'Notifications', onPressed: () => _aller(4), icon: Badge(isLabelVisible: depot.nonLues > 0, label: Text('${depot.nonLues}'), child: const Icon(Icons.notifications_outlined))),
                  const SizedBox(width: 6),
                  InkWell(onTap: () => _aller(3), child: CircleAvatar(backgroundColor: rose, foregroundImage: avatar == null ? null : NetworkImage(avatar!), child: Text(nom.isEmpty ? 'I' : nom[0], style: const TextStyle(color: rouge, fontWeight: FontWeight.w800)))),
                  if (large) Padding(padding: const EdgeInsets.only(left: 8), child: Text('${nom.isEmpty ? 'Mon compte' : nom}\nInfirmier(e)', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                ])),
                Expanded(child: Builder(builder: _corps)),
              ])),
            ])),
            bottomNavigationBar: large ? null : NavigationBar(
                selectedIndex: onglet < 4 ? onglet : 0,
                onDestinationSelected: _aller,
                destinations: [for (final (i, (icone, _)) in _menu.take(4).indexed) NavigationDestination(icon: Icon(icone), label: const ['Accueil', 'Demandes', 'Planning', 'Profil'][i])]))));
  }
}
