import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/accueil/style_accueil.dart';
import 'package:healthconnect/espaces/client/pharmacies/explorer_depot.dart';
import 'package:healthconnect/espaces/client/pharmacies/explorer_modeles.dart';
import 'package:healthconnect/espaces/client/pharmacies/explorer_trajet.dart';
import 'package:healthconnect/espaces/client/pharmacies/fiche_cadre.dart';
import 'package:healthconnect/espaces/client/pharmacies/page_detail_pharmacie.dart';
import 'package:healthconnect/espaces/client/pharmacies/page_detail_professionnel.dart';

/// Images de contrôle : `flutter test --dart-define=CAPTURES=dossier test/fiches_test.dart`.
const _captures = String.fromEnvironment('CAPTURES');

class _Depot implements ExplorerDepot {
  _Depot({this.horaires = true});
  final bool horaires;

  @override
  Future<List<HoraireJour>> horairesMedecin(String id) async => horaires
      ? [
          for (var j = 1; j <= 5; j++) ...[
            HoraireJour(jour: j, debut: '08:00', fin: '12:00', mode: 'sur_rendez_vous'),
            HoraireJour(jour: j, debut: '14:00', fin: '17:00', mode: 'sans_rendez_vous'),
          ],
        ]
      : [];
  @override
  Future<List<HoraireJour>> horairesPharmacie(String id) async => [for (var j = 1; j <= 6; j++) HoraireJour(jour: j, debut: '08:00', fin: '20:00')];
  @override
  Future<List<PeriodeGarde>> gardes(String id) async => [];
  @override
  Future<List<Qualification>> qualifications(String id) async => [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Etablissement _etab(TypeEtab t, {String? whatsapp}) => Etablissement(
      id: 'e1', type: t, nom: t == TypeEtab.pharmacie ? 'Pharmacie Essai' : 'Dr Essai Un', sousTitre: 'Cardiologie', lat: 36.8, lng: 10.18,
      surCarte: t != TypeEtab.infirmier, adresse: '12 rue d’essai, Tunis', telephone: '71000000', whatsapp: whatsapp, cnam: true, zoneRayonKm: 10, distanceKm: 2);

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

  Future<void> ouvrir(WidgetTester t, Widget page, Size taille) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final theme = themeClient(construireTheme(), largeur: taille.width);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _captures.isEmpty ? theme : theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'Roboto')),
      home: page,
    ));
    await t.pumpAndSettle();
  }

  Future<void> image(String nom) async {
    if (_captures.isEmpty) return;
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_captures/$nom.png', windows: Platform.isWindows)));
  }

  for (final (nom, taille) in const [('petit', Size(320, 640)), ('telephone', Size(390, 844)), ('tablette', Size(768, 1024)), ('web', Size(1440, 900))]) {
    testWidgets('fiches $nom', (t) async {
      await ouvrir(t, PageDetailProfessionnel(etab: _etab(TypeEtab.medecin, whatsapp: '20000000'), depot: _Depot()), taille);
      expect(find.text('Identité vérifiée'), findsOneWidget);
      expect(find.text('Horaires de la semaine'), findsOneWidget);
      expect(find.textContaining('14:00–17:00 sans RDV'), findsWidgets);
      // Barre d'icônes sur téléphone, bouton avec texte sur grand écran
      expect(taille.width >= 900 ? find.text('WhatsApp') : find.byTooltip('WhatsApp'), findsOneWidget);
      await image('fiche_${nom}_medecin');
      await t.ensureVisible(find.text('Horaires de la semaine'));
      await t.pumpAndSettle();
      await image('fiche_${nom}_medecin_horaires');
      await ouvrir(t, PageDetailPharmacie(key: UniqueKey(), etab: _etab(TypeEtab.pharmacie), depot: _Depot()), taille);
      expect(find.text('Pharmacien vérifié'), findsOneWidget);
      // Un numéro fixe de pharmacie n'est pas un compte WhatsApp
      expect(find.byTooltip('WhatsApp'), findsNothing);
      await image('fiche_${nom}_pharmacie');
      await ouvrir(t, PageDetailProfessionnel(key: UniqueKey(), etab: _etab(TypeEtab.infirmier), depot: _Depot()), taille);
      expect(find.byType(LigneTrajet), findsNothing);
      expect(find.text('Horaires de la semaine'), findsNothing);
    });
  }

  testWidgets('horaires du médecin illisibles : le bloc disparaît', (t) async {
    await ouvrir(t, PageDetailProfessionnel(etab: _etab(TypeEtab.medecin), depot: _Depot(horaires: false)), const Size(390, 844));
    expect(find.text('Horaires de la semaine'), findsNothing);
    expect(find.text('Disponibilités'), findsOneWidget);
  });

  group('trajet', () {
    Future<void> ligne(WidgetTester t, {bool position = true, Trajet? trajet}) => ouvrir(
        t,
        Scaffold(body: LigneTrajet(_etab(TypeEtab.medecin), position: () async => position ? (lat: 36.81, lng: 10.18) : null, calcul: (_, _) async => trajet)),
        const Size(390, 844));
    testWidgets('temps en voiture', (t) async {
      await ligne(t, trajet: const Trajet(points: [], km: 2.4, minutes: 7));
      expect(find.text('2,4 km de route, environ 7 min en voiture'), findsOneWidget);
    });
    testWidgets('service en panne : vol d’oiseau, sans temps', (t) async {
      await ligne(t);
      expect(find.textContaining('vol d’oiseau'), findsOneWidget);
      expect(find.textContaining('min'), findsNothing);
    });
    testWidgets('position inconnue : rien', (t) async {
      await ligne(t, position: false, trajet: const Trajet(points: [], km: 2.4, minutes: 7));
      expect(find.byType(Text), findsNothing);
    });
  });

  test('gouvernorat nommé dans une recherche', () {
    expect(gouvernoratDans('beja'), 'Béja');
    expect(gouvernoratDans('12 rue X, Sousse centre'), 'Sousse');
    expect(gouvernoratDans('le kef'), 'Le Kef');
    expect(gouvernoratDans('Tunisie'), null);
  });
}
