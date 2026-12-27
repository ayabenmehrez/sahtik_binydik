import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/message_app.dart';
import '../../../core/supabase.dart';
import '../../commun_pro/deconnexion.dart';
import '../donnees/depot_infirmier.dart';
import '../theme/theme_infirmier.dart';
import '../widgets/composants.dart';
import 'detail.dart';

void ouvrirDemande(BuildContext c, DepotInfirmier depot, Demande d) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => Theme(data: themeInfirmier(), child: PageDetail(depot, d))));

Widget ligneDemande(BuildContext c, DepotInfirmier depot, Demande d) {
  final actions = d.statut == Statut.attente
      ? Wrap(spacing: 8, children: [
          FilledButton(onPressed: () => accepterDemande(c, depot, d), child: const Text('Accepter')),
          OutlinedButton(onPressed: () => refuserDemande(c, depot, d), child: const Text('Refuser')),
        ])
      : pastille(libelles[d.statut.index], Icons.check_circle, d.statut == Statut.acceptee || d.statut == Statut.terminee ? const Color(0xFF12875A) : rouge);
  final icone = Container(width: 52, height: 52, decoration: BoxDecoration(color: rose, borderRadius: BorderRadius.circular(16)), child: Icon(iconeSoin(d.soin), color: rouge));
  final infos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(d.soin, style: const TextStyle(fontWeight: FontWeight.w800)),
    Text('${d.dejaDate ? quand(d.debut) : 'Dès que possible'} • ${d.distance}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6480))),
    Text(d.zone, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6480))),
  ]);
  return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => ouvrirDemande(c, depot, d),
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(builder: (_, t) {
            final large = t.maxWidth >= 430;
            final haut = Row(children: [icone, const SizedBox(width: 12), Expanded(child: infos), if (large) actions]);
            return large ? haut : Column(children: [haut, const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: actions)]);
          })));
}

List<Widget> cartes(BuildContext c, DepotInfirmier depot, List<Demande> l) => l.isEmpty
    ? [carte(Column(children: [illustration(Icons.event_available), const Text('Rien à afficher pour le moment', style: TextStyle(fontWeight: FontWeight.w700))]))]
    : [
        LayoutBuilder(builder: (_, t) {
          final largeur = t.maxWidth >= 760 ? (t.maxWidth - 14) / 2 : t.maxWidth;
          return Wrap(spacing: 14, children: [for (final d in l) SizedBox(width: largeur, child: _fiche(c, depot, d))]);
        })
      ];

Widget _fiche(BuildContext c, DepotInfirmier depot, Demande d) {
  final teinte = d.statut == Statut.terminee || d.statut == Statut.acceptee ? const Color(0xFF16A05D) : d.statut == Statut.attente ? rouge : const Color(0xFF8A849C);
  return carte(Column(children: [
    Container(height: 4, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), gradient: LinearGradient(colors: [teinte, teinte.withValues(alpha: .1)]))),
    ligneDemande(c, depot, d),
  ]));
}

class Choix extends StatelessWidget {
  const Choix(this.noms, this.valeur, this.onChoix, {super.key});
  final List<String> noms;
  final int valeur;
  final ValueChanged<int> onChoix;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(spacing: 8, runSpacing: 8, children: [for (final (i, n) in noms.indexed) ChoiceChip(label: Text(n, style: TextStyle(color: i == valeur ? Colors.white : rougeFonce, fontWeight: FontWeight.w700)), selectedColor: rouge, showCheckmark: false, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), selected: i == valeur, onSelected: (_) => onChoix(i))]));
}

class PageDemandes extends StatefulWidget {
  const PageDemandes(this.depot, this.recherche, {super.key});
  final DepotInfirmier depot;
  final String recherche;
  @override
  State<PageDemandes> createState() => _Demandes();
}

class _Demandes extends State<PageDemandes> {
  int filtre = 0;
  @override
  Widget build(BuildContext context) {
    final d = widget.depot;
    final listes = [d.nouvelles, d.acceptees, d.demandes.where((x) => x.statut == Statut.terminee).toList(), d.demandes.where((x) => x.statut == Statut.contreProposee).toList()];
    return page([
      bandeau('Demandes de soins', 'Les patients de votre zone', Icons.medical_services_outlined, [('${d.nouvelles.length}', 'nouvelles'), ('${d.acceptees.length}', 'acceptées')]),
      Choix(const ['Nouvelles', 'Acceptées', 'Terminées', 'En attente du client'], filtre, (i) => setState(() => filtre = i)),
      ...cartes(context, d, listes[filtre].where((x) => '${x.soin} ${x.zone}'.toLowerCase().contains(widget.recherche.toLowerCase())).toList()),
    ]);
  }
}

class PagePlanning extends StatefulWidget {
  const PagePlanning(this.depot, {super.key});
  final DepotInfirmier depot;
  @override
  State<PagePlanning> createState() => _Planning();
}

class _Planning extends State<PagePlanning> {
  DateTime jour = DateTime.now();
  int vue = 0;

  Widget _semaine() {
    final lundi = DateTime(jour.year, jour.month, jour.day - jour.weekday + 1);
    return Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(child: Builder(builder: (_) {
          final d = DateTime(lundi.year, lundi.month, lundi.day + i);
          final choisi = DateUtils.isSameDay(d, jour);
          final style = TextStyle(color: choisi ? Colors.white : null, fontWeight: FontWeight.w800);
          return InkWell(onTap: () => setState(() => jour = d), child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(color: choisi ? rouge : rose, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [Text('LMMJVSD'[i], style: style), Text('${d.day}', style: style)])));
        })),
    ]);
  }

  Widget _etape(Demande d, bool derniere) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 52, child: Padding(padding: const EdgeInsets.only(top: 14), child: Text(dateHeure(d.debut).split(' à ').last, style: const TextStyle(fontWeight: FontWeight.w800, color: rougeFonce)))),
        Column(children: [
          const SizedBox(height: 16),
          const Icon(Icons.radio_button_checked, size: 16, color: rouge),
          if (!derniere) Expanded(child: Container(width: 2, color: const Color(0xFFF2C4CC))),
        ]),
        const SizedBox(width: 12),
        Expanded(child: carte(InkWell(
            onTap: () => ouvrirDemande(context, widget.depot, d),
            child: Row(children: [
              CircleAvatar(backgroundColor: rose, child: Icon(iconeSoin(d.soin), color: rouge)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.soin, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('${vue == 2 ? '${quand(d.debut).split(' • ').first} • ' : ''}${d.zone}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6480))),
              ])),
              const Icon(Icons.chevron_right, color: rouge),
            ])))),
      ]));

  @override
  Widget build(BuildContext context) {
    final tout = widget.depot.acceptees;
    final l = vue == 2 ? tout : tout.where((d) => DateUtils.isSameDay(d.debut, jour)).toList();
    final agenda = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      titre(vue == 2 ? 'Toutes mes interventions' : 'Programme du ${dateHeure(jour).split(' ').first}'),
      if (l.isEmpty) carte(Column(children: [illustration(Icons.free_breakfast_outlined), const Text('Journée libre', style: TextStyle(fontWeight: FontWeight.w800)), const Text('Aucune intervention prévue ce jour.')])),
      for (final (i, d) in l.indexed) _etape(d, i == l.length - 1),
    ]);
    return page([
      bandeau('Mon planning', 'Organisez vos visites à domicile', Icons.calendar_month, [('${tout.length}', 'à venir'), ('${tout.where((d) => DateUtils.isSameDay(d.debut, DateTime.now())).length}', 'aujourd’hui')]),
      Choix(const ['Mois', 'Semaine', 'Liste'], vue, (i) => setState(() => vue = i)),
      LayoutBuilder(builder: (_, t) {
        final calendrier = carte(vue == 0 ? CalendrierFr(widget.depot, jour, (d) => setState(() => jour = d)) : _semaine());
        if (vue == 2) return agenda;
        if (vue == 1 || t.maxWidth < 760) return Column(children: [calendrier, agenda]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 360, child: calendrier), const SizedBox(width: 18), Expanded(child: agenda)]);
      }),
    ]);
  }
}

class PageHistorique extends StatefulWidget {
  const PageHistorique(this.depot, {super.key});
  final DepotInfirmier depot;
  @override
  State<PageHistorique> createState() => _Historique();
}

class _Historique extends State<PageHistorique> {
  int filtre = 0;
  @override
  Widget build(BuildContext context) => page([
        bandeau('Historique', 'Vos interventions passées, en lecture seule', Icons.history, [('${widget.depot.historique.where((d) => d.statut == Statut.terminee).length}', 'réalisées'), ('${widget.depot.historique.where((d) => d.statut != Statut.terminee).length}', 'non réalisées')]),
        Choix(const ['Toutes', 'Réalisées', 'Annulées ou refusées'], filtre, (i) => setState(() => filtre = i)),
        ...cartes(context, widget.depot, widget.depot.historique.where((d) => filtre == 0 || (filtre == 1) == (d.statut == Statut.terminee)).toList()),
      ]);
}

class PageNotifications extends StatefulWidget {
  const PageNotifications(this.depot, {super.key});
  final DepotInfirmier depot;
  @override
  State<PageNotifications> createState() => _Notifications();
}

class _Notifications extends State<PageNotifications> {
  int filtre = 0;

  static const _gris = Color(0xFF6B6480);

  String _jour(DateTime d) {
    final ecart = DateUtils.dateOnly(DateTime.now()).difference(DateUtils.dateOnly(d)).inDays;
    return ecart <= 0 ? 'Aujourd’hui' : ecart == 1 ? 'Hier' : 'Plus ancien';
  }

  String _heure(DateTime d) => _jour(d) == 'Plus ancien' ? dateHeure(d) : dateHeure(d).split(' à ').last;

  (IconData, Color) _style(NotifInfirmier n) => switch (n.titre) {
        'Demande annulée' || 'Horaire refusé' => (Icons.event_busy_outlined, const Color(0xFF8A849C)),
        'Horaire accepté' => (Icons.event_available_outlined, const Color(0xFF16A05D)),
        _ => (Icons.medical_services_outlined, rouge),
      };

  Widget _ligne(NotifInfirmier n) {
    final depot = widget.depot;
    final demande = depot.demandes.where((d) => d.id == n.demandeId).firstOrNull;
    final (icone, couleur) = _style(n);
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
            color: n.lue ? Colors.white : const Color(0xFFFFF4F6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: n.lue ? const Color(0xFFF3E4E7) : const Color(0xFFF2C4CC))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: () {
                  if (!n.lue) depot.marquerLues(n.id);
                  if (demande != null) ouvrirDemande(context, depot, demande);
                },
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(width: 46, height: 46, decoration: BoxDecoration(color: couleur.withValues(alpha: .11), borderRadius: BorderRadius.circular(14)), child: Icon(icone, color: couleur)),
                      const SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(n.titre, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                          Text(_heure(n.date), style: const TextStyle(fontSize: 12, color: _gris)),
                          if (!n.lue) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.circle, size: 9, color: rouge, semanticLabel: 'Non lue')),
                        ]),
                        const SizedBox(height: 3),
                        Text(n.detail, style: const TextStyle(fontSize: 13, color: _gris)),
                        if (demande != null) ...[
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 6, children: [
                            pastille(demande.soin, iconeSoin(demande.soin)),
                            if (demande.km != null) pastille(demande.distance, Icons.place_outlined),
                            pastille(libelles[demande.statut.index], Icons.info_outline, demande.statut == Statut.acceptee || demande.statut == Statut.terminee ? const Color(0xFF12875A) : _gris),
                          ]),
                        ],
                      ])),
                      if (demande != null) const Padding(padding: EdgeInsets.only(left: 6, top: 12), child: Icon(Icons.chevron_right, color: rouge)),
                    ])))));
  }

  @override
  Widget build(BuildContext context) {
    final depot = widget.depot;
    final liste = depot.notifications.where((n) => switch (filtre) { 1 => !n.lue, 2 => !n.planning, 3 => n.planning, _ => true }).toList();
    final groupes = <String, List<NotifInfirmier>>{};
    for (final n in liste) {
      groupes.putIfAbsent(_jour(n.date), () => []).add(n);
    }
    return page([
      bandeau('Mes notifications', 'Touchez une notification pour ouvrir la demande', Icons.notifications_active_outlined, [('${depot.nonLues}', 'non lues')]),
      Choix(const ['Toutes', 'Non lues', 'Demandes', 'Planning'], filtre, (i) => setState(() => filtre = i)),
      if (depot.nonLues > 0) Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: depot.marquerLues, icon: const Icon(Icons.done_all, size: 18), label: const Text('Tout marquer comme lu'))),
      if (liste.isEmpty) carte(Column(children: [illustration(Icons.notifications_none), const Text('Aucune notification ici', style: TextStyle(fontWeight: FontWeight.w800))])),
      for (final g in groupes.entries) ...[
        titre(g.key),
        for (final n in g.value) _ligne(n),
      ],
    ]);
  }
}

void assistance(BuildContext c) => showDialog(context: c, builder: (x) => AlertDialog(
    icon: const Icon(Icons.support_agent, color: rouge, size: 40),
    title: const Text('Assistance'),
    content: const Text('En cas d’urgence médicale, appelez le 190 (SAMU).\nLe contact du support de l’application reste à renseigner.', textAlign: TextAlign.center),
    actions: [
      TextButton(onPressed: () => Navigator.pop(x), child: const Text('Fermer')),
      FilledButton.icon(onPressed: () => launchUrl(Uri(scheme: 'tel', path: '190')), icon: const Icon(Icons.call), label: const Text('Appeler le 190')),
    ]));

void aPropos(BuildContext c) => showDialog(context: c, builder: (x) => AlertDialog(
    content: const SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, children: [
      LogoSa7tik(taille: 76, clair: false),
      SizedBox(height: 10),
      Text('Sa7tik binydik', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
      Text('صحتك بين يديك', textDirection: TextDirection.rtl, style: TextStyle(fontSize: 17, color: rougeFonce)),
      SizedBox(height: 14),
      Text('Espace Infirmier : recevez les demandes de soins à domicile, confirmez-les et organisez vos visites.', textAlign: TextAlign.center, style: TextStyle(height: 1.5)),
    ])),
    actionsAlignment: MainAxisAlignment.center,
    actions: [FilledButton(onPressed: () => Navigator.pop(x), child: const Text('Fermer'))]));

class PageParametres extends StatelessWidget {
  const PageParametres({super.key, required this.nom, required this.avatar, required this.onProfil});
  final String nom;
  final String? avatar;
  final VoidCallback onProfil;

  Future<void> _motDePasse(BuildContext context) async {
    var mdp = '';
    final ok = await showDialog<bool>(context: context, builder: (x) => AlertDialog(
        title: const Text('Nouveau mot de passe'),
        content: TextField(obscureText: true, onChanged: (v) => mdp = v, decoration: const InputDecoration(hintText: '8 caractères minimum', prefixIcon: Icon(Icons.lock_outline))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Modifier')),
        ]));
    if (ok != true || !context.mounted) return;
    if (mdp.length < 8) {
      MessageApp.erreur(context, 'Le mot de passe doit contenir au moins 8 caractères.');
      return;
    }
    String? erreur;
    try {
      await supabase.auth.updateUser(UserAttributes(password: mdp));
    } on AuthException catch (e) {
      erreur = e.message;
    } catch (_) {
      erreur = 'Connexion impossible. Réessayez.';
    }
    if (context.mounted) annoncer(context, erreur, 'Mot de passe modifié.');
  }

  Future<void> _deconnexion(BuildContext context) async {
    if (await confirmer(context, 'Voulez-vous vous déconnecter ?')) await deconnecterCompte();
  }

  Widget _ligne(IconData i, String t, String detail, [VoidCallback? f]) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: rose, borderRadius: BorderRadius.circular(14)), child: Icon(i, color: rouge)),
      title: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(detail, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6480))),
      trailing: f == null ? null : const Icon(Icons.chevron_right, color: rouge),
      onTap: f);

  Widget _groupe(String t, List<Widget> lignes) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        titre(t),
        Container(
            margin: const EdgeInsets.only(bottom: 8),
            child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Color(0xFFF8E3E7))),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [for (final (i, l) in lignes.indexed) ...[if (i > 0) const Divider(height: 1, indent: 74, color: Color(0xFFF8E3E7)), l]]))),
      ]);

  @override
  Widget build(BuildContext context) => page([
        bandeau('Paramètres', 'Votre compte, votre sécurité et l’aide', Icons.settings_outlined),
        carte(Row(children: [
          CircleAvatar(radius: 30, backgroundColor: rose, foregroundImage: avatar == null ? null : NetworkImage(avatar!), child: Text(nom.isEmpty ? 'I' : nom[0], style: const TextStyle(fontSize: 24, color: rouge, fontWeight: FontWeight.w800))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom.isEmpty ? 'Mon compte' : nom, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(supabase.auth.currentUser?.email ?? '', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF6B6480))),
          ])),
          OutlinedButton(onPressed: onProfil, child: const Text('Mon profil')),
        ])),
        _groupe('Sécurité', [_ligne(Icons.lock_outline, 'Mot de passe', 'Modifier le mot de passe du compte', () => _motDePasse(context))]),
        _groupe('Préférences', [_ligne(Icons.language, 'Langue', 'Français (seule langue disponible)')]),
        _groupe('Aide et informations', [
          _ligne(Icons.support_agent, 'Aide et support', 'Urgence et assistance', () => assistance(context)),
          _ligne(Icons.info_outline, 'À propos', 'Présentation de Sa7tik binydik', () => aPropos(context)),
        ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: () => _deconnexion(context), icon: const Icon(Icons.logout), label: const Text('Se déconnecter')),
      ]);
}
