import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:healthconnect/espaces/client/sante_ia/agent_service.dart';
import 'package:healthconnect/espaces/client/sante_ia/page_sante_ia.dart';
import 'package:healthconnect/espaces/client/sante_ia/scan_ordonnance_service.dart';
import 'package:healthconnect/espaces/client/sante_ia/widgets_resultats_agent.dart';

/// Service simulé : chaque envoi attend que le test donne la réponse.
class _Faux extends AgentService {
  _Faux() : super(db: Supabase.instance.client);
  final envois = <List<String>>[];
  final reponses = <Completer<ReponseAgent>>[];
  List<MedicamentChoisi>? cherches;
  late void Function(String) ecrire;
  late void Function() chercher;

  @override
  Future<void> preparer() async {}
  @override
  Future<bool> consentementDonne() async => true;
  @override
  Future<ReponseAgent> envoyer(List<MessageChat> historique,
      {void Function(String)? surTexte, void Function()? surRecherche}) {
    ecrire = surTexte!;
    chercher = surRecherche!;
    envois.add([for (final m in historique) m.texte]);
    reponses.add(Completer());
    return reponses.last.future;
  }

  @override
  Future<Map<String, dynamic>> chercherPharmacies(List<MedicamentChoisi> medicaments, {int rayonKm = 10}) async {
    cherches = medicaments;
    return {'type': 'pharmacies', 'medicaments': [], 'pharmacies': [], 'completes': [], 'combinaison': [], 'introuvables': []};
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:1',
      publishableKey: 'test',
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false),
    );
  });

  Future<_Faux> ouvrir(WidgetTester t, {Key? cle}) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final f = _Faux();
    await t.pumpWidget(MaterialApp(home: PageSanteIa(key: cle, service: f)));
    await t.pump(const Duration(milliseconds: 400));
    return f;
  }

  Future<void> ecrire(WidgetTester t, String texte) async {
    await t.enterText(find.byType(TextField), texte);
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('urgence affichée même si une réponse est attendue, et réponse tardive ignorée', (t) async {
    final f = await ouvrir(t);
    await ecrire(t, 'sa9i touja3');
    expect(f.envois.length, 1);
    await ecrire(t, 'ma 3adech najem nechhe9');
    expect(find.byType(CarteUrgence), findsOneWidget);
    f.reponses.first.complete(ReponseAgent(code: 'ok', message: 'REPONSE TARDIVE'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('REPONSE TARDIVE'), findsNothing);
    expect(f.envois.length, 1);
  });

  testWidgets('réponse en direct : texte, effacement, recherche, puis réponse finale et fiches', (t) async {
    final f = await ouvrir(t);
    await ecrire(t, 'Une pharmacie ouverte ?');
    expect(find.byType(IndicateurEcriture), findsOneWidget);
    f.ecrire('Première phrase.');
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Première phrase.'), findsOneWidget);
    f.ecrire('');
    await t.pump();
    expect(find.byType(IndicateurEcriture), findsOneWidget);
    f.ecrire('Je cherche une pharmacie.');
    f.chercher();
    await t.pump();
    expect(find.text('Je cherche dans l\'application…'), findsOneWidget);
    f.reponses.last.complete(ReponseAgent(code: 'ok', message: 'Je cherche une pharmacie.\n\n1 pharmacie inscrite.', resultats: {
      'type': 'pharmacies_proches',
      'pharmacies': [
        {'id': 'a', 'nom': 'Pharmacie au nom vraiment très long pour un petit écran', 'adresse': 'Rue X', 'distance_km': 1.2, 'ouverte': true, 'telephone': '71000000', 'latitude': 36.8, 'longitude': 10.1},
      ],
    }));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(BulleEnDirect), findsNothing);
    expect(find.text('Ouverte'), findsOneWidget);          // fiches montrées tout de suite, sans seconde animation
    // Une urgence pendant l'écriture efface le texte en cours
    await ecrire(t, 'Autre question');
    f.ecrire('Texte en cours.');
    await t.pump(const Duration(milliseconds: 700));
    await ecrire(t, 'ma 3adech najem nechhe9');
    expect(find.byType(CarteUrgence), findsOneWidget);
    f.ecrire('Texte en cours. Suite.');
    await t.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('Texte en cours'), findsNothing);
  });

  testWidgets('suivi : rendez-vous du client à l\'heure de Tunis', (t) async {
    final f = await ouvrir(t);
    await ecrire(t, 'Mon rendez-vous ?');
    f.reponses.last.complete(ReponseAgent(code: 'mode_degrade', message: 'x', resultats: {
      'type': 'suivi', 'objet': 'rendez_vous',
      'elements': [{'id': '1', 'statut': 'confirme', 'date': '2026-12-23T08:30:00Z', 'titre': 'Dr A', 'detail': 'Cardiologie'}],
    }));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Le 23/12 à 09:30'), findsOneWidget);
    expect(find.text('Confirmé'), findsOneWidget);
  });

  test('lecture du flux : morceaux coupés, erreur et connexion interrompue', () async {
    Stream<List<int>> flux(String s) async* {
      final o = utf8.encode(s);
      for (var i = 0; i < o.length; i += 7) {
        yield o.sublist(i, i + 7 > o.length ? o.length : i + 7);
      }
    }

    final vus = <String>[];
    const debut = ': debut\n\ndata: {"type":"texte","texte":"وجيعة é"}\n\n';
    final r = await lireFluxAgent(flux('${debut}data: {"type":"fin","reponse":{"code":"ok","message":"m"}}\n\n'), surTexte: vus.add);
    expect(vus, ['وجيعة é']);
    expect(r['message'], 'm');
    await expectLater(lireFluxAgent(flux(debut)), throwsA(isA<AgentException>()));
    await expectLater(lireFluxAgent(flux('data: {"type":"fin","reponse":{"code":"erreur_serveur"}}\n\n')), throwsA(isA<AgentException>()));
  });

  testWidgets('échec : Réessayer renvoie la question une seule fois', (t) async {
    final f = await ouvrir(t);
    await ecrire(t, 'Question un');
    f.reponses.last.completeError(AgentException('Panne'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Réessayer'));
    await t.pump(const Duration(milliseconds: 400));
    expect(f.envois.last, ['Question un']);
    expect(find.text('Panne'), findsNothing);
    f.reponses.last.complete(ReponseAgent(code: 'mode_degrade', message: 'Saturé'));
    await t.pump(const Duration(milliseconds: 400));
    await ecrire(t, 'Question deux');
    expect(f.envois.last, ['Question deux']);
  });

  testWidgets('nouvelle conversation : la réponse de l\'ancienne n\'y apparaît pas', (t) async {
    final f = await ouvrir(t);
    await ecrire(t, 'Question');
    await t.tap(find.byIcon(Icons.more_vert));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Nouvelle conversation'));
    await t.pump(const Duration(milliseconds: 500));
    f.reponses.last.complete(ReponseAgent(code: 'ok', message: 'ANCIENNE'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('ANCIENNE'), findsNothing);
  });

  testWidgets('ordonnance du bouton Scanner : seuls les produits choisis sont cherchés', (t) async {
    final cle = GlobalKey<PageSanteIaState>();
    final f = await ouvrir(t, cle: cle);
    Correspondance c(String id, String d) => Correspondance(id: id, nom: 'Amoxil', dosage: d);
    cle.currentState!.traiterOrdonnance([
      LigneOrdonnance(lu: 'Amoxil', correspondances: [c('a', '1 g')]),
      LigneOrdonnance(lu: 'Autre', dosageAVerifier: true, correspondances: [c('b', '500 mg')]),
    ]);
    await t.pump(const Duration(milliseconds: 500));
    expect(f.cherches!.map((m) => m.id), ['a']);
    expect(find.textContaining('Non recherchés : Autre'), findsOneWidget);
  });
}
