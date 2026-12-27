import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/authentification/page_code_email.dart';
import 'package:healthconnect/espaces/client/authentification/page_connexion_client.dart';
import 'package:healthconnect/espaces/client/authentification/page_inscription_client.dart';
import 'package:healthconnect/espaces/client/compte/page_adresses.dart';
import 'package:healthconnect/espaces/client/sante_rendez_vous/depot_sante.dart';

class _Code extends ServiceCode {
  _Code();
  final appels = <String>[];
  String? refusMotDePasse;
  @override
  Future<void> verifier(String email, String code, {required bool recuperation}) async {
    appels.add('code $code $recuperation');
    if (code == '000000') throw const AuthException('Token has expired or is invalid');
  }

  @override
  Future<void> renvoyer(String email, {required bool recuperation}) async => appels.add('renvoi');
  @override
  Future<void> changerMotDePasse(String motDePasse) async {
    appels.add('mdp');
    if (refusMotDePasse != null) throw AuthException(refusMotDePasse!);
  }
}

class _Depot extends DepotSante {
  _Depot(this.liste);
  List<AdresseClient> liste;
  final appels = <String>[];
  @override
  Future<List<AdresseClient>> adresses() async => liste;
  @override
  Future<void> supprimerAdresse(String id) async {
    appels.add('supprimer $id');
    liste = [for (final a in liste) if (a.id != id) a];
  }

  @override
  Future<void> choisirPrincipale(String id) async => appels.add('principale $id');
  @override
  Future<Position2?> localiser(String adresse) async => (lat: 36.8, lng: 10.1);
  @override
  Future<void> garderAdresse(String adresse, Position2 p, String? acces, {String? id, String? libelle}) async => appels.add('garder $id $adresse $libelle');
}

const _maison = AdresseClient(id: 'a1', adresse: '5 rue test, Tunis', libelle: 'Maison', principale: true, position: (lat: 36.8, lng: 10.1));
const _travail = AdresseClient(id: 'a2', adresse: '8 rue test, Ariana', position: (lat: 36.8, lng: 10.1));

void main() {
  // La police de test est bien plus large que la vraie : elle ferait déborder des lignes correctes.
  setUpAll(() async {
    final dossier = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final l = FontLoader('Roboto');
    for (final f in ['Regular', 'Medium', 'Bold', 'Black']) {
      l.addFont(File('$dossier/Roboto-$f.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await l.load();
  });

  Future<void> ouvrir(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(390, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: ThemeData(), home: const Scaffold(body: Text('racine')), locale: langueApp, supportedLocales: const [langueApp], localizationsDelegates: GlobalMaterialLocalizations.delegates));
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => page));
    await t.pumpAndSettle();
  }

  testWidgets('inscription : l’accord santé est demandé', (t) async {
    await ouvrir(t, const PageInscriptionClient());
    await t.tap(find.byType(ElevatedButton));
    await t.pumpAndSettle();
    expect(find.text('Cochez cette case pour créer votre compte.'), findsOneWidget);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    expect(find.text('Cochez cette case pour créer votre compte.'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('petit téléphone et texte agrandi : rien ne déborde', (t) async {
    for (final page in [const PageConnexionClient(), const PageInscriptionClient(), PageCodeEmail(email: 'a@exemple.test', recuperation: true, service: _Code()), PageAdresses(depot: _Depot([_maison, _travail]))]) {
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: ThemeData(), home: page));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$page');
    }
  });

  testWidgets('onglets : on passe d’inscription à connexion, retour revient à l’accueil', (t) async {
    await ouvrir(t, const PageInscriptionClient());
    await t.tap(find.text('Connexion'));
    await t.pumpAndSettle();
    expect(find.text('Se connecter'), findsOneWidget);
    await t.tap(find.text('Créer un compte'));
    await t.pumpAndSettle();
    expect(find.text('Créer mon compte'), findsOneWidget);
    await t.tap(find.byTooltip('Retour'));
    await t.pumpAndSettle();
    expect(find.text('racine'), findsOneWidget);
  });

  testWidgets('code d’inscription : mauvais code puis bon code', (t) async {
    final s = _Code();
    await ouvrir(t, PageCodeEmail(email: 'a@exemple.test', service: s));
    await t.enterText(find.byType(TextField), '12');
    await t.tap(find.text('Confirmer'));
    await t.pumpAndSettle();
    expect(s.appels, isEmpty);
    await t.enterText(find.byType(TextField), '000000');
    await t.tap(find.text('Confirmer'));
    await t.pumpAndSettle();
    expect(find.textContaining('Code incorrect'), findsOneWidget);
    await t.enterText(find.byType(TextField), '123456');
    await t.tap(find.text('Confirmer'));
    await t.pumpAndSettle();
    expect(s.appels.last, 'code 123456 false');
    expect(find.text('racine'), findsOneWidget);
  });

  testWidgets('mot de passe refusé : le code déjà accepté n’est pas renvoyé', (t) async {
    final s = _Code()..refusMotDePasse = 'New password should be different from the old password.';
    await ouvrir(t, PageCodeEmail(email: 'a@exemple.test', recuperation: true, service: s));
    expect(recuperationEnCours, isTrue);
    await t.enterText(find.byType(TextField).first, '123456');
    await t.enterText(find.byType(TextField).last, 'motdepasse1');
    await t.tap(find.text('Changer le mot de passe'));
    await t.pumpAndSettle();
    expect(find.textContaining('différent de l’ancien'), findsOneWidget);
    s.refusMotDePasse = null;
    await t.tap(find.text('Changer le mot de passe'));
    // Le bouton de la page tourne encore derrière l'alerte : pumpAndSettle n'en finirait pas
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Mot de passe modifié'), findsOneWidget);
    await t.tap(find.text('Continuer'));
    await t.pumpAndSettle();
    expect(s.appels, ['code 123456 true', 'mdp', 'mdp']);
    expect(find.text('racine'), findsOneWidget);
    expect(recuperationEnCours, isFalse);
  });

  testWidgets('renvoi du code : pas avant une minute', (t) async {
    final s = _Code();
    await ouvrir(t, PageCodeEmail(email: 'a@exemple.test', service: s));
    await t.tap(find.text('Renvoyer un code'));
    await t.pumpAndSettle();
    expect(s.appels, isEmpty);
    expect(find.textContaining('Attendez'), findsOneWidget);
  });

  testWidgets('adresses : choisir, supprimer après confirmation', (t) async {
    final d = _Depot([_maison, _travail]);
    await ouvrir(t, PageAdresses(depot: d));
    expect(find.text('Principale'), findsOneWidget);
    await t.tap(find.text('Choisir comme principale'));
    await t.pumpAndSettle();
    await t.tap(find.text('Supprimer').last);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await t.pumpAndSettle();
    expect(d.appels, ['principale a2', 'supprimer a2']);
    expect(find.text('8 rue test, Ariana'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('adresse modifiée : la position est à refaire', (t) async {
    final d = _Depot([_maison]);
    await ouvrir(t, PageAdresses(depot: d));
    await t.tap(find.text('Modifier'));
    await t.pumpAndSettle();
    expect(find.text('Adresse située.'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), '9 rue neuve, Tunis');
    await t.pumpAndSettle();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(d.appels, isEmpty);
    expect(find.textContaining('Situez l’adresse'), findsOneWidget);
    await t.tap(find.text('Trouver l’adresse'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(d.appels, ['garder a1 9 rue neuve, Tunis Maison']);
  });
}
