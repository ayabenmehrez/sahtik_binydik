import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/accueil/passeport_sante.dart';
import 'package:healthconnect/espaces/client/accueil/mascotte.dart';
import 'package:healthconnect/espaces/client/accueil/barre_navigation.dart';
import 'package:healthconnect/espaces/client/accueil/donnees_accueil.dart';
import 'package:healthconnect/espaces/client/accueil/etat_accueil.dart';
import 'package:healthconnect/espaces/client/accueil/poignee.dart';
import 'package:healthconnect/espaces/client/client_accueil.dart';
import 'package:healthconnect/espaces/client/sante_ia/page_sante_ia.dart';
import 'package:healthconnect/espaces/client/sante_ia/widgets_resultats_agent.dart';

class _Service extends ServiceAccueil {
  const _Service(this.donnees);
  final DonneesAccueil donnees;
  @override
  Future<DonneesAccueil> charger() async => donnees;
  @override
  void Function() ecouterNotifications(void Function(String type) surNouvelle) {
    signaler = surNouvelle;
    return () => signaler = null;
  }

  static void Function(String type)? signaler;
  @override
  Stream<bool> get motDePasseAChoisir => const Stream.empty();
}

/// Compte combien de fois la carte est créée : elle ne doit l'être qu'une fois.
class _Carte extends StatefulWidget {
  const _Carte();
  static int creations = 0;
  @override
  State<_Carte> createState() => _CarteState();
}

class _CarteState extends State<_Carte> {
  @override
  void initState() {
    super.initState();
    _Carte.creations++;
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFFDDEEDD), child: SizedBox.expand());
}

const _donnees = DonneesAccueil(
  profil: {'prenom': 'Test', 'nom': 'Patient', 'telephone': '20000000', 'avatar_url': null},
  fiche: {'date_naissance': '1990-03-07', 'sexe': null, 'contact_urgence_nom': null, 'contact_urgence_telephone': null},
  dossier: {'groupe_sanguin': 'O+', 'taille_cm': null, 'poids_kg': null},
  allergies: ['Pénicilline'],
  rendezVous: [],
  alertes: [],
  visites: [],
);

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

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> ouvrir(WidgetTester t, Size taille, {DonneesAccueil donnees = _donnees}) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    _Carte.creations = 0;
    await t.pumpWidget(MaterialApp(theme: construireTheme(), home: ClientAccueil(service: _Service(donnees), carte: const _Carte())));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> attendre(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
  }

  VueClient menu(WidgetTester t) => t.widget<BarreHaute>(find.byType(BarreHaute)).vue;
  Finder poignee(Colonne c) => find.byKey(ValueKey(c));

  testWidgets('une notification reçue en direct s’affiche avec un accès à la page', (t) async {
    await ouvrir(t, const Size(1440, 900));
    _Service.signaler!('rdv_accepte');
    await attendre(t);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Voir'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    expect(_Service.signaler, isNull);
  });

  group('Calculs', () {
    test('les colonnes respectent leurs limites et remplissent la largeur', () {
      for (final w in [992.0, 1100.0, 1280.0, 1440.0, 1870.0]) {
        for (final p in [null, 0.0, 300.0, 5000.0]) {
          for (final i in [null, 0.0, 500.0, 5000.0]) {
            final z = Zones.calculer(Size(w, 700), Format.large, passeport: p, ia: i);
            expect(z.passeport.width, inInclusiveRange(Zones.minPasseport, Zones.maxPasseport));
            expect(z.ia.width, inInclusiveRange(Zones.minIa, Zones.maxIa));
            expect(z.carte.width, greaterThanOrEqualTo(Zones.minCarte - .01));
            expect(z.ia.right, closeTo(w, .01));
          }
        }
      }
    });

    test('format selon la largeur', () {
      expect([1440.0, 1040.0, 1039.0, 720.0, 719.0, 360.0].map(Zones.formatPour),
          [Format.large, Format.large, Format.moyen, Format.moyen, Format.etroit, Format.etroit]);
    });

    test('avancement et âge', () {
      expect(completude(['a', null, ' ', 3]), 50);
      expect(completude([]), 0);
      expect(agePour(DateTime(1990, 3, 7), DateTime(2026, 3, 6)), 35);
      expect(agePour(DateTime(1990, 3, 7), DateTime(2026, 3, 7)), 36);
      expect(agePour(DateTime(2030), DateTime(2026)), null);
      expect(_donnees.partProfil, 75);
      expect(_donnees.partDossier, 29);
      expect(const DonneesAccueil().progression, null);
    });

    test('rendez-vous à venir : statut, date et ordre', () {
      final l = rendezVousAVenir([
        {'statut': 'confirme', 'debut': '2027-01-02T09:00:00Z'},
        {'statut': 'en_attente', 'debut': '2027-01-01T09:00:00Z'},
        {'statut': 'annule', 'debut': '2027-01-01T08:00:00Z'},
        {'statut': 'confirme', 'debut': '2026-01-01T09:00:00Z'},
        {'statut': 'confirme', 'debut': null},
      ], DateTime.utc(2026, 12, 22));
      expect(l.map((r) => r['statut']), ['en_attente', 'confirme']);
      expect(dateCourte(DateTime.utc(2026, 12, 31, 23, 30)), 'ven. 1 janv. à 00:30');
    });
  });

  for (final (nom, taille) in [
    ('grand écran', const Size(1440, 900)),
    ('portable peu haut', const Size(1280, 620)),
    ('juste 3 colonnes', const Size(1040, 700)),
    ('tablette', const Size(820, 1100)),
    ('petite tablette', const Size(720, 900)),
    ('téléphone', const Size(390, 844)),
    ('petit téléphone', const Size(320, 640)),
  ]) {
    testWidgets('aucun débordement : $nom', (t) async {
      await ouvrir(t, taille);
      expect(t.takeException(), isNull);
      expect(find.text('Test Patient'), findsOneWidget);
    });
  }

  testWidgets('mascotte : entière, sort du panneau et le suit quand il change de taille', (t) async {
    await ouvrir(t, const Size(1440, 900));
    final mascotte = find.byKey(const ValueKey('mascotte'));
    void verifier() {
      final p = t.getRect(find.byType(PageSanteIa)), m = t.getRect(mascotte);
      expect(m.top, closeTo(p.top - PlaceMascotte.haut, 1));
      expect(m.left, closeTo(p.left - PlaceMascotte.gauche, 1));
      expect(m.top, greaterThanOrEqualTo(0));
      // Elle ne couvre ni le titre ni l'avertissement
      expect(m.overlaps(t.getRect(find.text('IA Santé'))), isFalse);
      expect(m.bottom, lessThanOrEqualTo(t.getRect(find.textContaining('Information générale')).top));
    }

    verifier();
    await t.drag(poignee(Colonne.ia), const Offset(900, 0));
    await attendre(t);
    verifier();
    await t.tap(find.byTooltip('Afficher en plein écran').last);
    await attendre(t);
    verifier();
    await t.tap(find.text('Explorer'));
    await attendre(t);
    expect(mascotte, findsNothing);
  });

  testWidgets('passeport : plus de carte d\'urgence sur grand écran', (t) async {
    await ouvrir(t, const Size(1440, 900));
    expect(find.text('198'), findsNothing);
    expect(find.descendant(of: find.byType(PasseportSante), matching: find.text('190')), findsNothing);
    expect(find.descendant(of: find.byType(PageSanteIa), matching: find.text('190')), findsOneWidget);
  });

  testWidgets('plein écran de l\'IA : synchronisé avec le menu, puis retour', (t) async {
    await ouvrir(t, const Size(1440, 900));
    expect(menu(t), VueClient.accueil);
    await t.tap(find.byTooltip('Afficher en plein écran').last);
    await attendre(t);
    expect(menu(t), VueClient.ia);
    expect(t.getSize(find.byType(PageSanteIa)).width, greaterThan(1300));
    await t.tap(find.text('Quitter le plein écran'));
    await attendre(t);
    expect(menu(t), VueClient.accueil);
    expect(t.getSize(find.byType(PageSanteIa)).width, lessThan(500));
  });

  testWidgets('menu Explorer : carte en plein écran, jamais recréée, Échap pour quitter', (t) async {
    await ouvrir(t, const Size(1440, 900));
    final avant = t.getSize(find.byType(_Carte));
    await t.tap(find.text('Explorer'));
    await attendre(t);
    expect(menu(t), VueClient.carte);
    expect(t.getSize(find.byType(_Carte)).width, greaterThan(avant.width * 1.8));
    expect(find.text('Quitter le plein écran'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await attendre(t);
    expect(menu(t), VueClient.accueil);
    expect(t.getSize(find.byType(_Carte)), avant);
    expect(_Carte.creations, 1);
  });

  testWidgets('Échap marche du premier coup, même avec la souris sur le bouton', (t) async {
    await ouvrir(t, const Size(1440, 900));
    final souris = await t.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(souris.removePointer);
    final bouton = t.getCenter(find.text('Plein écran'));
    await souris.addPointer(location: bouton);
    await t.pump(const Duration(seconds: 1));
    await t.tapAt(bouton, kind: PointerDeviceKind.mouse);
    await attendre(t);
    expect(menu(t), VueClient.carte);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await attendre(t);
    expect(menu(t), VueClient.accueil);
  });

  testWidgets('poignée : étirer, limites, double-clic et mémoire', (t) async {
    await ouvrir(t, const Size(1440, 900));
    final ia = find.byType(PageSanteIa);
    final origine = t.getSize(ia).width;
    await t.drag(poignee(Colonne.ia), const Offset(-120, 0));
    await attendre(t);
    expect(t.getSize(ia).width, closeTo(origine + 120, 1));
    expect((await SharedPreferences.getInstance()).getDouble('accueil_largeur_ia'), closeTo(origine + 122, 3));

    await t.drag(poignee(Colonne.ia), const Offset(900, 0));
    await attendre(t);
    expect(t.getSize(ia).width, closeTo(Zones.minIa, 3));

    await t.tap(poignee(Colonne.ia));
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(poignee(Colonne.ia));
    await attendre(t);
    expect(t.getSize(ia).width, closeTo(origine, 1));
    expect((await SharedPreferences.getInstance()).getDouble('accueil_largeur_ia'), isNull);
    expect(find.byType(Poignee), findsNWidgets(2));
  });

  testWidgets('téléphone : la barre « Demander » ouvre l\'assistant, retour à l\'accueil', (t) async {
    await ouvrir(t, const Size(390, 844));
    expect(find.byType(Poignee), findsNothing);
    await t.tap(find.text('Demander à Sa7tik…'));
    await attendre(t);
    expect(t.widget<BarreBasse>(find.byType(BarreBasse)).vue, VueClient.ia);
    expect(t.getSize(find.byType(PageSanteIa)).width, greaterThan(380));
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(t.widget<BarreBasse>(find.byType(BarreBasse)).vue, VueClient.accueil);
  });

  testWidgets('urgence dans le panneau : affichée aussitôt et gardée en plein écran', (t) async {
    await ouvrir(t, const Size(1440, 900));
    await t.enterText(find.descendant(of: find.byType(PageSanteIa), matching: find.byType(TextField)), 'je n\'arrive plus à respirer');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await attendre(t);
    expect(find.byType(CarteUrgence), findsOneWidget);
    await t.tap(find.text('Santé IA'));
    await attendre(t);
    expect(menu(t), VueClient.ia);
    expect(find.byType(CarteUrgence), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('lecture impossible : jamais affichée comme zéro', (t) async {
    await ouvrir(t, const Size(1440, 900), donnees: const DonneesAccueil());
    expect(find.text('Lecture impossible'), findsNWidgets(3));
    expect(find.text('Mon compte'), findsOneWidget);
    expect(find.textContaining('E-mail'), findsNothing);
  });
}
