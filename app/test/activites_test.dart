import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:healthconnect/core/theme.dart';
import 'package:healthconnect/espaces/client/compte/activites/activites_depot.dart';
import 'package:healthconnect/espaces/client/compte/activites/activites_modeles.dart';
import 'package:healthconnect/espaces/client/compte/activites/page_activites.dart';

String _dans(int heures) => DateTime.now().toUtc().add(Duration(hours: heures)).toIso8601String();
const _medecin = {'id': 'm1', 'nom': 'Un', 'prenom': 'Essai', 'telephone': '20000001', 'specialite': 'Cardiologie', 'adresse': 'Rue de test', 'latitude': 36.8, 'longitude': 10.1};

Map<String, dynamic> _rdv(String id, String statut, int heures, {Map<String, dynamic>? proposition}) =>
    {'id': id, 'statut': statut, 'motif': null, 'debut': _dans(heures), 'medecin': _medecin, 'proposition': proposition};

Map<String, dynamic> _reservation(String statut, {String? motif, String ligne = 'confirmee'}) => {
      'id': 'r1', 'statut': statut, 'motif': motif, 'cree_le': _dans(-1), 'expire_le': _dans(1), 'retrait_limite_le': _dans(3),
      'pharmacie': {'id': 'p1', 'nom': 'Pharmacie test', 'telephone': '71000001', 'latitude': 36.8, 'longitude': 10.1},
      'lignes': [
        {'medicament_id': 'x', 'nom': 'Produit A', 'dosage': '500 mg', 'sur_ordonnance': true, 'quantite': 2, 'prix_unitaire': 3.5, 'statut': ligne},
      ],
    };

class _Depot extends ActivitesDepot {
  _Depot();
  final appels = <(String, Map<String, dynamic>)>[];
  String code = 'ok';
  bool panne = false;
  @override
  Future<List<dynamic>> rendezVous() async => panne ? throw Exception('panne') : [_rdv('b', 'confirme', 48), _rdv('a', 'contre_propose', 24, proposition: {'id': 'prop', 'debut': _dans(30), 'expire_le': _dans(5)}), _rdv('c', 'refuse', -5)];
  @override
  Future<List<dynamic>> reservations() async => [_reservation('confirmee')];
  @override
  Future<List<dynamic>> soins() async => [
        {'id': 's1', 'statut': 'en_attente', 'mode_horaire': 'des_que_possible', 'nb_occurrences': 1, 'cree_le': _dans(-1), 'infirmier': null, 'soins': ['Pansement'], 'nb_contre_propositions': 1},
      ];
  @override
  Future<List<dynamic>> visites() async => [];
  @override
  Future<List<dynamic>> alertes() async => [];
  @override
  Future<Map<String, dynamic>> demandeSoin(String id) async => {
        'destinataires': [
          {'infirmier_id': 'i1', 'nom': 'Trois', 'prenom': 'Essai', 'reponse': 'contre_propose', 'date_proposee': _dans(20), 'distance_km': 2.4},
        ],
      };
  @override
  Future<String> agir(String fonction, Map<String, dynamic> params) async {
    appels.add((fonction, params));
    return code;
  }
}

void main() {
  final maintenant = DateTime.now();

  test('réservation : textes, total et actions', () {
    final a = lireReservation(_reservation('confirmee'));
    expect(a.statut, 'À retirer');
    expect(a.lignes, contains('Total indicatif : 7,000 DT'));
    expect(a.note, contains('ordonnance originale'));
    expect(a.actions, [ActionActivite.annuler]);
    final e = lireReservation(_reservation('expiree', motif: 'sans_reponse', ligne: 'annulee'));
    expect(e.enCours, isFalse);
    expect(e.note, 'La pharmacie n’a pas répondu à temps.');
    expect(e.actions, [ActionActivite.chercherAilleurs]);
  });

  test('réservation : motif « autre », vente au comptoir et retrait partiel', () {
    Map<String, dynamic> l(String id, String statut, {String? motif, String? texte, int? prise}) =>
        {'medicament_id': id, 'nom': 'Produit $id', 'quantite': 2, 'prix_unitaire': 5, 'statut': statut, 'motif_refus': motif, 'motif_autre': texte, 'quantite_retiree': prise};
    final refus = lireReservation({..._reservation('refusee', motif: 'refus_pharmacien'), 'lignes': [l('a', 'refusee', motif: 'refus_global'), l('b', 'refusee', motif: 'autre', texte: 'Lot rappelé')]});
    expect(refus.lignes.join(), contains('Lot rappelé'));
    expect(refus.actions, contains(ActionActivite.reserverDisponibles));
    final retrait = lireReservation({..._reservation('retiree'), 'lignes': [l('a', 'retiree', prise: 1)]});
    expect(retrait.lignes.first, startsWith('1 sur 2 × Produit a'));
    final fermee = lireReservation({..._reservation('annulee', motif: 'annulation_pharmacie', ligne: 'annulee'), 'motif_annulation': 'fermeture_imprevue'});
    expect(fermee.note, contains('fermeture imprévue'));
  });

  test('réservation refusée : détail par produit, seuls les manquants sont cherchés ailleurs', () {
    Map<String, dynamic> l(String id, String motif) => {'medicament_id': id, 'nom': 'Produit $id', 'quantite': 1, 'statut': 'refusee', 'motif_refus': motif};
    final r = {
      ..._reservation('refusee', motif: 'refus_pharmacien'),
      'pharmacie': {'id': 'p', 'nom': 'P', 'latitude': 36.8, 'longitude': 10.1},
      'lignes': [l('a', 'refus_global'), l('b', 'stock_indisponible')],
    };
    final a = lireReservation(r);
    expect(a.lignes, ['1 × Produit a (disponible)', '1 × Produit b (indisponible)']);
    expect(a.actions, [ActionActivite.reserverDisponibles, ActionActivite.chercherAilleurs]);
    expect(a.note, contains('chercher le reste ailleurs'));
    expect(lignesDisponibles(r).single['medicament_id'], 'a');
    expect(lignesManquantes(r).single['medicament_id'], 'b');
  });

  test('rendez-vous passé : plus d\'annulation possible', () {
    final a = lireRendezVous(_rdv('x', 'confirme', -2), maintenant);
    expect(a.enCours, isFalse);
    expect(a.actions, isEmpty);
  });

  test('soin : infirmier en route, puis plus d\'annulation', () {
    final a = lireSoin({'id': 's', 'statut': 'acceptee', 'infirmier': {'id': 'i', 'nom': 'T'}, 'soins': ['Injection']}, [
      {'demande_id': 's', 'statut': 'en_route', 'debut_prevu': _dans(1), 'infirmier': {'id': 'i', 'telephone': '20000003'}},
      {'demande_id': 'autre', 'statut': 'planifiee', 'debut_prevu': _dans(0)},
    ], maintenant);
    expect(a.statut, 'Infirmier en route');
    expect(a.telephone, '20000003');
    expect(a.actions, isNot(contains(ActionActivite.annuler)));
  });

  test('contacts : seulement après un échange réel, sans doublon', () {
    final l = contactsConnus([_rdv('a', 'termine', -50), _rdv('b', 'confirme', -5), {..._rdv('c', 'refuse', -1), 'medecin': {..._medecin, 'id': 'm2'}}], [], [_reservation('annulee')]);
    expect(l.map((c) => c.id), ['m1']);
  });

  Future<void> ouvrir(WidgetTester t, Widget page, {Size taille = const Size(390, 844)}) async {
    t.view.physicalSize = taille;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: construireTheme(), home: page));
    await t.pumpAndSettle();
  }

  testWidgets('accepter un autre créneau, puis annuler un rendez-vous', (t) async {
    final d = _Depot();
    await ouvrir(t, PageActivites(depot: d), taille: const Size(390, 1400));
    await t.tap(find.text('Accepter'));
    await t.pumpAndSettle();
    expect(d.appels.single.$1, 'repondre_proposition_creneau');
    expect(d.appels.single.$2, {'p_proposition_id': 'prop', 'p_accepter': true});
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    d.code = 'non_annulable';
    await t.tap(find.text('Annuler').first);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Annuler'));
    await t.pumpAndSettle();
    expect(d.appels.last.$2, {'p_rdv_id': 'b'});
    expect(find.textContaining('Trop tard'), findsOneWidget);
  });

  testWidgets('soin : accepter l\'horaire proposé par un infirmier', (t) async {
    final d = _Depot();
    await ouvrir(t, PageActivites(onglet: 2, depot: d));
    await t.tap(find.text('Voir les horaires proposés'));
    await t.pumpAndSettle();
    await t.tap(find.text('Accepter'));
    await t.pumpAndSettle();
    expect(d.appels.single.$1, 'repondre_contre_proposition_soin');
    expect(d.appels.single.$2, {'p_demande_id': 's1', 'p_infirmier_id': 'i1', 'p_accepter': true});
  });

  testWidgets('panne : jamais affichée comme une liste vide', (t) async {
    await ouvrir(t, PageActivites(depot: _Depot()..panne = true));
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.textContaining('Aucun rendez-vous'), findsNothing);
  });

  for (final l in const [320.0, 390.0, 820.0]) {
    testWidgets('aucun débordement à ${l.toInt()}', (t) async {
      for (final p in [for (var i = 0; i < 3; i++) PageActivites(key: ValueKey(i), onglet: i, depot: _Depot()), PageContacts(depot: _Depot()), PageAlertes(depot: _Depot()), PageHistorique(depot: _Depot())]) {
        await ouvrir(t, p, taille: Size(l, 700));
        expect(t.takeException(), isNull);
      }
    });
  }
}
