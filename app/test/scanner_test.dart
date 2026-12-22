import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/sante_ia/page_scanner.dart';
import 'package:healthconnect/espaces/client/sante_ia/scan_ordonnance_service.dart';

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _Service extends ScanOrdonnanceService {
  _Service(this.reponse);
  final Future<ResultatScan> Function() reponse;
  int appels = 0;
  @override
  Future<ResultatScan> analyser(Uint8List image, {List<String> allergies = const []}) {
    appels++;
    return reponse();
  }
}

ResultatScan _lu() => ResultatScan(lisible: true, restant: 12, lignes: [
      LigneOrdonnance(lu: 'Produit A', dosage: '500 mg', correspondances: [Correspondance(id: 'a', nom: 'Produit A', dosage: '500 mg', surOrdonnance: true)]),
      LigneOrdonnance(lu: 'Produit B', dosageAVerifier: true, correspondances: [Correspondance(id: 'b', nom: 'Produit B', dosage: '1 g')]),
      LigneOrdonnance(lu: 'Inconnu'),
    ]);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://localhost:1', publishableKey: 'test', authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false));
  });

  Future<void> ouvrir(WidgetTester t, Size taille, {_Service? service, void Function(ImageSource)? source, Future<bool> Function()? accord, void Function(List<LigneOrdonnance>)? onConfirmer, Uint8List? fichier}) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: construireTheme(),
      home: PageScanner(
        service: service ?? _Service(() async => _lu()),
        accord: accord ?? () async => true,
        onConfirmer: onConfirmer ?? (_) {},
        choisir: (s) async {
          source?.call(s);
          return fichier ?? _png;
        },
      ),
    ));
    await t.pump();
  }

  /// Le décodage d'une image a besoin de temps réel.
  Future<void> choisir(WidgetTester t, String bouton) async {
    await t.tap(find.text(bouton));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  const pc = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux});
  final mobile = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('ordinateur : import seulement', (t) async {
    final sources = <ImageSource>[];
    await ouvrir(t, const Size(1280, 800), source: sources.add);
    expect(find.text('Prendre une photo'), findsNothing);
    await choisir(t, 'Choisir un fichier');
    expect(sources, [ImageSource.gallery]);
    expect(find.text('Lire les médicaments'), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: pc);

  for (final taille in const [Size(320, 568), Size(390, 844), Size(820, 1180), Size(1180, 820)]) {
    testWidgets('téléphone et tablette ${taille.width.toInt()} : photo ou import, sans débordement', (t) async {
      final sources = <ImageSource>[];
      await ouvrir(t, taille, source: sources.add);
      expect(find.text('Importer une image'), findsOneWidget);
      await choisir(t, 'Prendre une photo');
      expect(sources, [ImageSource.camera]);
      await t.tap(find.text('Lire les médicaments'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Vérifie la liste'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, variant: mobile);
  }

  testWidgets('la liste est vérifiée avant la recherche', (t) async {
    List<LigneOrdonnance>? recu;
    await ouvrir(t, const Size(390, 1400), onConfirmer: (l) => recu = l);
    await choisir(t, 'Importer une image');
    await t.tap(find.text('Lire les médicaments'));
    await t.pump();
    await t.pump();
    // Dosage à vérifier : jamais choisi d'office
    expect(find.textContaining('Dosage absent du catalogue'), findsOneWidget);
    await t.tap(find.text('Produit B 1 g'));
    await t.pump();
    await t.tap(find.byTooltip('Retirer Inconnu'));
    await t.pump();
    await t.tap(find.text('Chercher dans les pharmacies'));
    expect(recu!.map((l) => l.choix?.id), ['a', 'b']);
  }, variant: mobile);

  testWidgets('sans accord, rien n\'est envoyé', (t) async {
    final s = _Service(() async => _lu());
    await ouvrir(t, const Size(390, 844), service: s, accord: () async => false);
    await choisir(t, 'Importer une image');
    await t.tap(find.text('Lire les médicaments'));
    await t.pump();
    await t.pump();
    expect(s.appels, 0);
    expect(find.textContaining('Sans ton accord'), findsOneWidget);
  }, variant: mobile);

  testWidgets('illisible, erreur du serveur, puis nouvel essai', (t) async {
    var n = 0;
    final s = _Service(() async => switch (n++) {
          0 => ResultatScan(lisible: false, lignes: []),
          1 => throw ScanException('Limite atteinte.'),
          _ => _lu(),
        });
    await ouvrir(t, const Size(390, 844), service: s);
    await choisir(t, 'Importer une image');
    await t.tap(find.text('Lire les médicaments'));
    await t.pump();
    await t.pump();
    expect(find.textContaining('Je n’arrive pas à lire'), findsOneWidget);
    await t.tap(find.text('Réessayer'));
    await t.pump();
    await t.pump();
    expect(find.text('Limite atteinte.'), findsOneWidget);
    await t.tap(find.text('Réessayer'));
    await t.pump();
    await t.pump();
    expect(find.text('Vérifie la liste'), findsOneWidget);
  }, variant: mobile);

  testWidgets('un fichier qui n\'est pas une image est refusé', (t) async {
    await ouvrir(t, const Size(390, 844), fichier: Uint8List.fromList(utf8.encode('%PDF-1.4 rien')));
    await choisir(t, 'Importer une image');
    expect(find.textContaining('n’est pas une image lisible'), findsOneWidget);
    expect(find.text('Lire les médicaments'), findsNothing);
  }, variant: mobile);
}
