import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/accueil/style_accueil.dart';
import 'package:healthconnect/espaces/client/compte/dossier/dossier_depot.dart';
import 'package:healthconnect/espaces/client/compte/dossier/dossier_medical.dart';
import 'package:healthconnect/espaces/client/compte/dossier/dossier_modeles.dart';
import 'package:healthconnect/espaces/client/compte/dossier/fiche_urgence.dart';

class _Faux extends DossierDepot {
  _Faux({this.consentement = true, this.panne = false});
  bool consentement, panne;
  int accords = 0;
  Reperes reperes = const Reperes(groupe: 'O+', taille: 172);
  final antecedents = <Antecedent>[];
  final acces = <AccesDossier>[];

  @override
  Future<DossierPatient> lire() async => panne
      ? const DossierPatient()
      : DossierPatient(reperes: reperes, antecedents: [...antecedents], documents: const [], acces: [...acces], consentement: consentement);
  @override
  Future<void> donnerConsentement() async {
    accords++;
    consentement = true;
  }

  @override
  Future<void> enregistrerReperes(Reperes r) async => reperes = r;
  @override
  Future<void> enregistrerAntecedent(Antecedent a) async {
    antecedents.removeWhere((x) => x.id == a.id);
    antecedents.add(Antecedent(id: a.id ?? 'n${antecedents.length}', type: a.type, libelle: a.libelle, debut: a.debut, fin: a.fin, notes: a.notes));
  }

  @override
  Future<void> supprimerAntecedent(String id) async => antecedents.removeWhere((x) => x.id == id);
  @override
  Future<List<Soignant>> soignants() async => const [Soignant(id: 'm1', nom: 'Dr Essai', medecin: true, precision: 'Cardiologue')];
  @override
  Future<void> accorder(Soignant s, int jours) async =>
      acces.add(AccesDossier(id: 'a1', professionnelId: s.id, niveau: s.niveau, expireLe: DateTime.now().add(Duration(days: jours))));
  @override
  Future<void> revoquer(String id) async => acces.removeWhere((a) => a.id == id);
}

void main() {
  Future<void> ouvrir(WidgetTester t, _Faux f, {Size taille = const Size(1000, 2200)}) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: themeClient(construireTheme()), home: Scaffold(body: SingleChildScrollView(child: DossierMedical(depot: f)))));
    await t.pumpAndSettle();
  }

  Finder champ(String libelle) => find.widgetWithText(TextFormField, libelle);

  test('dates, nombres et téléphone', () {
    expect(lireDate('7/3/1990'), DateTime(1990, 3, 7));
    expect(lireDate('07031990'), DateTime(1990, 3, 7));
    expect(lireDate('31/02/2020'), null);
    expect(erreurDate('01/01/2030', aujourdhui: DateTime(2026)), isNotNull);
    expect(erreurDate(''), null);
    expect(lireNombre('72,5'), 72.5);
    expect(erreurNombre('17', 40, 250, 'cm'), isNotNull);
    expect(erreurNombre('NaN', 40, 250, 'cm'), isNotNull);
    expect(erreurTelephone('20 123 456'), null);
    expect(erreurTelephone('+216 20123456'), null);
    expect(erreurTelephone('123'), isNotNull);
  });

  test('type réel du fichier', () {
    expect(typeFichier(Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D])), 'application/pdf');
    expect(typeFichier(Uint8List.fromList([0x4D, 0x5A, 0, 0])), null);
    expect(typeFichier(Uint8List(0)), null);
    expect(tailleLisible(1572864), '1,5 Mo');
  });

  test('ligne envoyée à la base', () {
    final r = Reperes.depuis({'date_naissance': '1990-03-07', 'sexe': 'femme', 'contact_urgence_nom': ' '}, {'groupe_sanguin': 'A+', 'taille_cm': 165});
    expect(r.ligneClient, {'date_naissance': '1990-03-07', 'sexe': 'femme', 'contact_urgence_nom': null, 'contact_urgence_telephone': null});
    expect(r.ligneDossier['taille_cm'], 165);
  });

  testWidgets('repères : erreur signalée, puis enregistrés', (t) async {
    final f = _Faux();
    await ouvrir(t, f);
    expect(find.byType(TextFormField), findsNothing);
    await t.tap(find.text('Modifier les repères'));
    await t.pumpAndSettle();
    await t.enterText(champ('Taille'), '1720');
    await t.enterText(champ('Date de naissance'), '07/03/1990');
    await t.pump();
    expect(find.text('Modifications non enregistrées'), findsOneWidget);
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(find.text('Entre 40 et 250 cm.'), findsOneWidget);
    expect(f.reperes.naissance, null);
    await t.enterText(champ('Taille'), '172,5');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(f.reperes.taille, 172.5);
    expect(f.reperes.naissance, DateTime(1990, 3, 7));
    expect(f.reperes.groupe, 'O+');
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('172,5 cm'), findsOneWidget);
    expect(find.text('07/03/1990'), findsOneWidget);
  });

  testWidgets('un repère manquant ouvre directement son champ', (t) async {
    await ouvrir(t, _Faux());
    expect(find.text('Il reste 4 repères à remplir'), findsOneWidget);
    await t.tap(find.widgetWithText(ActionChip, 'Poids'));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(find.descendant(of: champ('Poids'), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
    await t.tap(find.text('Annuler'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('dossier vide : le formulaire est ouvert et se ferme après l\'enregistrement', (t) async {
    final f = _Faux()..reperes = const Reperes();
    await ouvrir(t, f);
    await t.enterText(champ('Poids'), '61');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(f.reperes.poids, 61);
    expect(find.text('61 kg'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  test('fiche d\'urgence : un traitement terminé n\'y figure plus', () {
    final l = lignesUrgence(const Reperes(), [
      Antecedent(type: 'traitement_en_cours', libelle: 'Ancien', fin: DateTime(2026, 1, 1)),
      const Antecedent(type: 'traitement_en_cours', libelle: 'Actuel'),
    ], DateTime(2026, 12, 22));
    expect(l.firstWhere((x) => x.$1 == 'Traitements').$2, 'Actuel');
    expect(l.first.$2, 'Non renseigné');
    expect(lignesUrgence(null, null, DateTime(2026)).first.$2, 'Lecture impossible');
  });

  testWidgets('sans accord, rien n\'est écrit', (t) async {
    final f = _Faux(consentement: false);
    await ouvrir(t, f);
    await t.tap(find.text('Modifier les repères'));
    await t.pumpAndSettle();
    await t.enterText(champ('Poids'), '70');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pas maintenant'));
    await t.pumpAndSettle();
    expect(f.reperes.poids, null);
    expect(find.text('Modifications non enregistrées'), findsOneWidget);
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    await t.tap(find.text('J’accepte'));
    await t.pumpAndSettle();
    expect((f.accords, f.reperes.poids), (1, 70));
  });

  testWidgets('antécédent : une saisie en cours survit, ajout, modification, suppression', (t) async {
    final f = _Faux();
    await ouvrir(t, f);
    await t.tap(find.text('Modifier les repères'));
    await t.pumpAndSettle();
    await t.enterText(champ('Poids'), '66');
    await t.tap(find.text('Antécédents'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ajouter').first);
    await t.pumpAndSettle();
    await t.enterText(champ('Allergie'), 'Pénicilline');
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Enregistrer')));
    await t.pumpAndSettle();
    expect(f.antecedents.single.type, 'allergie');
    // Une même allergie n'est pas ajoutée deux fois
    await t.tap(find.text('Ajouter').first);
    await t.pumpAndSettle();
    await t.enterText(champ('Allergie'), 'penicilline');
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Enregistrer')));
    await t.pumpAndSettle();
    expect(find.text('C’est déjà dans votre dossier.'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Annuler')));
    await t.pumpAndSettle();
    expect(find.text('66', skipOffstage: false), findsOneWidget);
    await t.tap(find.text('Pénicilline').last); // la première est dans la fiche d'urgence
    await t.pumpAndSettle();
    await t.enterText(champ('Allergie'), 'Aspirine');
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Enregistrer')));
    await t.pumpAndSettle();
    expect(f.antecedents.single.libelle, 'Aspirine');
    await t.tap(find.text('Aspirine').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Supprimer'));
    await t.pump();
    expect(f.antecedents, isNotEmpty);
    await t.tap(find.text('Confirmer la suppression'));
    await t.pumpAndSettle();
    expect(f.antecedents, isEmpty);
  });

  testWidgets('accès : autoriser puis retirer un médecin', (t) async {
    final f = _Faux();
    await ouvrir(t, f);
    await t.tap(find.text('Accès'));
    await t.pumpAndSettle();
    await t.tap(find.text('Autoriser un soignant'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dr Essai'));
    await t.pump();
    await t.tap(find.text('Autoriser'));
    await t.pumpAndSettle();
    expect(f.acces.single.niveau, 'dossier_complet');
    await t.tap(find.text('Retirer'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Retirer l’accès'));
    await t.pumpAndSettle();
    expect(f.acces, isEmpty);
  });

  testWidgets('lecture impossible : pas de formulaire vide qui effacerait le dossier', (t) async {
    await ouvrir(t, _Faux(panne: true));
    expect(find.text('Réessayer', skipOffstage: false), findsNWidgets(4));
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('téléphone étroit : aucun débordement', (t) async {
    final f = _Faux()..antecedents.add(const Antecedent(id: '1', type: 'allergie', libelle: 'Une allergie dont le nom est vraiment très long à afficher'));
    await ouvrir(t, f, taille: const Size(320, 640));
    expect(t.takeException(), isNull);
  });
}
