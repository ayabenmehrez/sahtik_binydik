import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/accueil/style_accueil.dart';
import 'package:healthconnect/espaces/client/pharmacies/explorer_modeles.dart';
import 'package:healthconnect/espaces/client/pharmacies/medicaments/depot_medicaments.dart';
import 'package:healthconnect/espaces/client/pharmacies/medicaments/page_medicaments.dart';
import 'package:healthconnect/espaces/client/pharmacies/medicaments/page_reservation.dart';
import 'package:healthconnect/espaces/client/sante_ia/agent_service.dart' show MedicamentChoisi;
import 'package:healthconnect/espaces/client/sante_rendez_vous/choix_jour.dart';
import 'package:healthconnect/espaces/client/sante_rendez_vous/depot_sante.dart';
import 'package:healthconnect/espaces/client/sante_rendez_vous/page_demande_soin.dart';
import 'package:healthconnect/espaces/client/sante_rendez_vous/page_prise_rdv.dart';
import 'package:healthconnect/espaces/client/sante_rendez_vous/page_rendez_vous.dart';

/// Images de contrôle : `flutter test --dart-define=CAPTURES=dossier test/rendez_vous_test.dart`.
const _captures = String.fromEnvironment('CAPTURES');

Etablissement _medecin(String id, String nom, String specialite) => Etablissement(
      id: id, type: TypeEtab.medecin, nom: nom, sousTitre: specialite, lat: 36.8, lng: 10.18, adresse: '12 rue d’essai, Tunis',
      telephone: '+21671000000', cnam: true, dureeConsultationMin: 30);

class _Sante extends DepotSante {
  _Sante({this.reponse = const {'code': 'ok', 'rendez_vous_id': 'r1'}, this.libreDans = 3, this.panne = false});
  Map<String, dynamic> reponse;
  final int? libreDans;
  final bool panne;
  final envois = <Object>[];

  @override
  Future<List<Etablissement>> medecins() async =>
      panne ? throw Exception('réseau') : [_medecin('m1', 'Dr Essai Un', 'Cardiologue'), _medecin('m2', 'Dr Essai Deux', 'Pédiatre')];
  @override
  Future<Etablissement?> medecin(String id) async => id == 'm1' ? _medecin('m1', 'Dr Essai Un', 'Cardiologue') : null;
  @override
  Future<List<DateTime>> creneaux(String id, DateTime jour) async => libreDans != null && jour == aujourdhuiTunis().add(Duration(days: libreDans!))
      ? [for (final h in [9, 10, 11, 15, 16]) instantTunis(jour.year, jour.month, jour.day, h)]
      : const [];
  @override
  Future<Map<String, dynamic>> demanderRendezVous(String id, DateTime debut) async {
    envois.add(debut);
    return reponse;
  }

  @override
  Future<List<TypeSoin>> typesSoin() async => const [
        TypeSoin(id: 's1', nom: 'Injection', dureeMin: 15, surOrdonnance: true),
        TypeSoin(id: 's2', nom: 'Pansement', dureeMin: 30),
        TypeSoin(id: 's3', nom: 'Autre', dureeMin: 30, autre: true),
      ];
  @override
  Future<List<Etablissement>> infirmiers(Position2? lieu) async => [
          Etablissement(id: 'i1', type: TypeEtab.infirmier, nom: 'Infirmier Essai', lat: 0, lng: 0, surCarte: false, distanceKm: lieu == null ? null : 3, zoneRayonKm: 10, soins: [SoinPropose('Pansement', tarif: 15)]),
        ];
  @override
  Future<List<AdresseClient>> adresses() async => const [AdresseClient(id: 'a1', adresse: '5 rue d’essai, Tunis', libelle: 'Maison', position: (lat: 36.8, lng: 10.18))];
  @override
  Future<Map<String, dynamic>> envoyerDemande(DemandeSoin d) async {
    envois.add(d);
    return reponse;
  }
}

class _Medicaments extends DepotMedicaments {
  _Medicaments([this.reponses = const []]);
  final List<Map<String, dynamic>> reponses;
  final paniers = <Map<String, int>>[];
  final cles = <String>[];
  String? alerte;

  @override
  Future<List<Medicament>> chercher(String t) async => const [Medicament(id: 'd1', nom: 'Produit A', dci: 'substance a', forme: 'comprimé'), Medicament(id: 'd2', nom: 'Produit B', dci: 'substance b', surOrdonnance: true)];
  @override
  Future<List<PharmacieOffres>> pharmacies(List<String> ids, double lat, double lng, {double rayonKm = 10}) async => grouperOffres([
        for (final id in ids)
          {
            'pharmacie_id': 'p1', 'nom': 'Pharmacie Essai', 'adresse': 'Tunis', 'latitude': lat, 'longitude': lng, 'telephone': '71000000', 'distance_km': 1.2,
            'ouverte_maintenant': false, 'medicament_id': id, 'disponibilite': id == 'd3' ? 'indisponible' : 'disponible', 'prix': 4.5,
          },
      ]);
  @override
  Future<Map<String, dynamic>> reserver(String id, Map<Medicament, int> panier, {required bool ordonnanceVue, required String cle}) async {
    paniers.add({for (final e in panier.entries) e.key.id: e.value});
    cles.add(cle);
    final r = reponses[paniers.length - 1];
    if (r['code'] == 'coupure') throw Exception('réseau');
    return r;
  }

  @override
  Future<String> alerter(String id, {String? pharmacieId, double? lat, double? lng, int rayonKm = 5}) async {
    alerte = '$id $rayonKm';
    return 'ok';
  }
}

void main() {
  setUpAll(() async {
    if (_captures.isEmpty) return;
    final racine = Platform.environment['FLUTTER_ROOT'];
    final polices = '$racine/bin/cache/artifacts/material_fonts';
    Future<void> police(String famille, List<String> fichiers) async {
      final l = FontLoader(famille);
      for (final f in fichiers) {
        l.addFont(File('$polices/$f').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await l.load();
    }

    await police('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']);
    // Les polices de l'application viennent du réseau : Roboto les remplace sur les images
    for (final f in ['PlusJakartaSans', 'BricolageGrotesque']) {
      for (final (v, r) in [('regular', 'Regular'), ('500', 'Medium'), ('600', 'Bold'), ('700', 'Bold'), ('800', 'Black'), ('900', 'Black')]) {
        await police('${f}_$v', ['Roboto-$r.ttf']);
      }
    }
    await police('MaterialIcons', ['MaterialIcons-Regular.otf']);
  });

  const tailles = {'petit': Size(320, 640), 'telephone': Size(390, 844), 'tablette': Size(768, 1024), 'paysage': Size(1024, 768), 'web': Size(1440, 900)};

  Future<void> ouvrir(WidgetTester t, Widget page, {Size taille = const Size(390, 844)}) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = construireTheme();
    final theme = themeClient(base, largeur: taille.width);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _captures.isEmpty ? theme : theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'Roboto')),
      home: page is PageRendezVous ? Scaffold(body: FondClient(child: Material(type: MaterialType.transparency, child: page))) : page,
    ));
    await t.pumpAndSettle();
  }

  Future<void> image(WidgetTester t, String nom) async {
    if (_captures.isEmpty) return;
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_captures/$nom.png', windows: Platform.isWindows)));
  }

  /// Sur un petit écran, la liste des médecins commence sous les filtres.
  Future<void> amenerMedecin(WidgetTester t) async {
    if (find.text('Dr Essai Un').evaluate().isEmpty) {
      await t.scrollUntilVisible(find.text('Dr Essai Un'), 120, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
      await t.pumpAndSettle();
    }
  }

  Future<void> toucher(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  for (final MapEntry(key: nom, value: taille) in tailles.entries) {
    testWidgets('mise en page $nom', (t) async {
      final s = _Sante();
      await ouvrir(t, PageRendezVous(depot: s), taille: taille);
      await amenerMedecin(t);
      expect(find.text('Dr Essai Un'), findsOneWidget);
      await image(t, '${nom}_1_medecins');
      await toucher(t, find.text('Dr Essai Un'));
      expect(find.text('Choisissez un créneau'), findsOneWidget);
      await image(t, '${nom}_2_creneaux');
      if (taille.width < 940) {
        await t.tap(find.byTooltip('Retour'));
        await t.pumpAndSettle();
      }
      await toucher(t, find.text('Soins à domicile'));
      expect(find.text('De quel soin avez-vous besoin ?'), findsOneWidget);
      await image(t, '${nom}_3_soins');
      await toucher(t, find.text('À une date précise'));
      await toucher(t, find.text('À un infirmier précis'));
      await image(t, '${nom}_4_soins_suite');

      final m = _Medicaments();
      await ouvrir(t, PageMedicaments(key: UniqueKey(), medicaments: [MedicamentChoisi(id: 'd2', nom: 'Produit B', surOrdonnance: true), MedicamentChoisi(id: 'd3', nom: 'Produit C')], depot: m, position: () async => (lat: 36.8, lng: 10.18)), taille: taille);
      await toucher(t, find.text('Chercher les pharmacies'));
      await image(t, '${nom}_5_pharmacies');
      await toucher(t, find.text('Réserver 1 médicament ici'));
      await image(t, '${nom}_6_reservation');
    });
  }

  testWidgets('texte agrandi 1,6 sur petit téléphone', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await ouvrir(t, PageRendezVous(depot: _Sante()), taille: const Size(320, 640));
    await amenerMedecin(t);
    await toucher(t, find.text('Dr Essai Un'));
    await t.tap(find.byTooltip('Retour'));
    await t.pumpAndSettle();
    await toucher(t, find.text('Soins à domicile'));
    await toucher(t, find.text('À une date précise'));
  });

  testWidgets('rendez-vous : premier jour libre ouvert, demande envoyée à la bonne heure', (t) async {
    final s = _Sante(libreDans: 9, reponse: {'code': 'ok', 'expire_le': DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String()});
    await ouvrir(t, PagePriseRdv(medecinId: 'm1', depot: s));
    await toucher(t, find.text('15:00'));
    await toucher(t, find.textContaining('Demander le'));
    final j = aujourdhuiTunis().add(const Duration(days: 9));
    expect(s.envois, [DateTime.utc(j.year, j.month, j.day, 14)]);
    expect(find.textContaining('Demande envoyée'), findsOneWidget);
    expect(find.textContaining('pas encore confirmé'), findsOneWidget);
  });

  testWidgets('rendez-vous : refus, aucun créneau, médecin absent, panne', (t) async {
    await ouvrir(t, PagePriseRdv(medecinId: 'm1', depot: _Sante(reponse: {'code': 'creneau_indisponible'})));
    await toucher(t, find.text('09:00'));
    await toucher(t, find.textContaining('Demander le'));
    expect(find.textContaining('vient d’être pris'), findsOneWidget);
    await ouvrir(t, PagePriseRdv(key: UniqueKey(), medecinId: 'm1', depot: _Sante(libreDans: null)));
    expect(find.textContaining('Aucun créneau libre dans les 4 prochaines semaines'), findsOneWidget);
    await ouvrir(t, PagePriseRdv(key: UniqueKey(), medecinId: 'inconnu', depot: _Sante()));
    expect(find.textContaining('ne prend plus de rendez-vous'), findsOneWidget);
    await ouvrir(t, PageRendezVous(depot: _Sante(panne: true)));
    expect(find.text('Réessayer'), findsOneWidget);
  });

  testWidgets('soin : ordonnance exigée puis demande en diffusion', (t) async {
    final s = _Sante();
    await ouvrir(t, PageDemandeSoin(typeSoin: 'injection', depot: s));
    await toucher(t, find.text('Envoyer la demande'));
    expect(s.envois, isEmpty);
    expect(find.textContaining('Cochez l’information'), findsOneWidget);
    await toucher(t, find.textContaining('J’ai pris connaissance'));
    await toucher(t, find.text('Envoyer la demande'));
    final p = (s.envois.single as DemandeSoin).parametres;
    expect((p['p_mode'], p['p_mode_horaire'], p['p_ordonnance_info_vue'], p['p_infirmier_id'], p['p_nb_occurrences']), ('diffusion', 'des_que_possible', true, null, 1));
    expect(find.text('Demande envoyée'), findsOneWidget);
  });

  testWidgets('soin : infirmier précis, date précise répétée', (t) async {
    final s = _Sante();
    await ouvrir(t, PageDemandeSoin(typeSoin: 'Pansement', infirmierId: 'i1', depot: s));
    await toucher(t, find.text('À une date précise'));
    await toucher(t, find.text('Envoyer la demande'));
    expect(s.envois, isEmpty);
    final j = aujourdhuiTunis().add(const Duration(days: 2));
    await toucher(t, find.byKey(ValueKey('jour-${j.month}-${j.day}')));
    await toucher(t, find.text('Heure de la visite'));
    await t.tap(find.text('06:30').last);
    await t.pumpAndSettle();
    await toucher(t, find.text('Chaque jour'));
    await toucher(t, find.byTooltip('Une visite de plus'));
    await toucher(t, find.text('Envoyer la demande'));
    final p = (s.envois.single as DemandeSoin).parametres;
    expect((p['p_mode'], p['p_infirmier_id'], p['p_recurrence'], p['p_nb_occurrences']), ('direct', 'i1', 'quotidienne', 3));
    expect(DateTime.parse('${p['p_date_souhaitee']}'), DateTime.utc(j.year, j.month, j.day, 5, 30));
  });

  testWidgets('soin : adresse modifiée, position à refaire', (t) async {
    final s = _Sante();
    await ouvrir(t, PageDemandeSoin(typeSoin: 'Pansement', depot: s));
    await t.enterText(find.widgetWithText(TextField, 'Adresse complète'), 'Autre adresse');
    await t.pumpAndSettle();
    await toucher(t, find.text('Envoyer la demande'));
    expect(s.envois, isEmpty);
    expect(find.textContaining('Situez l’adresse'), findsOneWidget);
  });

  testWidgets('médicaments : recherche, pharmacies, alerte pour l’introuvable', (t) async {
    final m = _Medicaments();
    await ouvrir(t, PageMedicaments(medicaments: [MedicamentChoisi(id: 'd3', nom: 'Produit C')], depot: m, position: () async => (lat: 36.8, lng: 10.18)));
    await t.enterText(find.byType(TextField), 'prod');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await toucher(t, find.text('Produit A'));
    await toucher(t, find.text('Chercher les pharmacies'));
    expect(find.textContaining('Aucune pharmacie n’a toute la liste'), findsOneWidget);
    await toucher(t, find.textContaining('Me prévenir'));
    expect(m.alerte, 'd3 10');
  });

  Widget reservation(_Medicaments m, List<Medicament> l) => PageReservation(pharmacieId: 'p1', nom: 'Pharmacie Essai', lat: 36.8, lng: 10.18, medicaments: l, depot: m);

  testWidgets('réservation : même clé après une coupure, nouvelle clé si le panier change', (t) async {
    final m = _Medicaments([{'code': 'coupure'}, {'code': 'coupure'}, {'code': 'ok', 'expire_le': DateTime.now().add(const Duration(hours: 1)).toIso8601String()}]);
    await ouvrir(t, reservation(m, const [Medicament(id: 'd1', nom: 'Produit A')]));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    expect(m.cles[0], m.cles[1]);
    await toucher(t, find.byTooltip('Une boîte de plus'));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    expect(m.cles[2], isNot(m.cles[1]));
    expect(m.paniers.last, {'d1': 2});
    expect(find.textContaining('Réservation envoyée'), findsOneWidget);
  });

  testWidgets('réservation : ordonnance obligatoire, refus détaillé, médicaments possibles', (t) async {
    final m = _Medicaments([
      {
        'code': 'limite_depassee',
        'lignes': [
          {'medicament_id': 'd1', 'statut': 'limite_depassee', 'quantite_demandee': 3, 'quantite_possible': 1, 'reste_autorise': 1},
          {'medicament_id': 'd2', 'statut': 'stock_indisponible', 'quantite_demandee': 1, 'quantite_possible': 0},
        ],
      },
      {'code': 'ok'},
    ]);
    await ouvrir(t, reservation(m, const [Medicament(id: 'd1', nom: 'Produit A'), Medicament(id: 'd2', nom: 'Produit B', surOrdonnance: true)]));
    await toucher(t, find.byTooltip('Une boîte de plus'));
    await toucher(t, find.byTooltip('Une boîte de plus'));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    expect(m.paniers, isEmpty);
    await toucher(t, find.textContaining('J’ai pris connaissance'));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    expect(find.textContaining('il vous reste 1 boîte'), findsOneWidget);
    await toucher(t, find.text('Réserver les médicaments possibles'));
    await toucher(t, find.widgetWithText(FilledButton, 'Réserver'));
    expect(m.paniers, [{'d1': 3, 'd2': 1}, {'d1': 1}]);
  });

  test('demande de soin lue directement dans les tables', () {
    final d = demandeDepuis({
      'id': 'd1', 'adresse_texte': '5 rue', 'latitude': 36.8, 'longitude': 10.1, 'instructions_acces': null, 'notes': 'n',
      'demande_soin_item': [{'type_soin_id': 's1', 'quantite': 1, 'type_soin': {'nom': 'injection'}}],
      'demande_soin_destinataire': [{'infirmier_id': 'i1', 'reponse': 'contre_propose'}, {'infirmier_id': 'parti', 'reponse': 'clos'}],
      'visite': [{'occurrence': 2}, {'occurrence': 1}],
    }, [{'id': 'i1', 'nom': 'Essai', 'prenom': 'Un'}]);
    expect(d['adresse']['texte'], '5 rue');
    expect(d['soins'], [{'type_soin_id': 's1', 'quantite': 1, 'nom': 'injection'}]);
    expect([for (final x in d['destinataires'] as List) x['nom']], ['Essai', null]);
    expect([for (final x in d['visites'] as List) x['occurrence']], [1, 2]);
  });

  test('clé d’envoi au format uuid v4', () {
    final re = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    expect({for (var i = 0; i < 200; i++) nouvelleCle()}.where(re.hasMatch).length, 200);
  });
}
