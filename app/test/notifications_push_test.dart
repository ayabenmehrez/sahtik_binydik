import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:healthconnect/core/notifications/proposition_push.dart';
import 'package:healthconnect/core/notifications/push_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Canal implements CanalPush {
  bool pret = true, permis = false, accepte = true, horsLigne = false;
  int inscriptions = 0, desinscriptions = 0;
  final ids = StreamController<String>(), clics = StreamController<OuverturePush>();
  OuverturePush? initiale;
  @override
  String get plateforme => 'android';
  @override
  Future<bool> preparer() async => pret;
  @override
  Future<bool> autorise() async => permis;
  @override
  Future<bool> demanderAutorisation() async => permis = accepte;
  @override
  Future<void> inscrire() async {
    inscriptions++;
    ids.add('fid-1');
  }

  @override
  Future<void> desinscrire() async {
    if (horsLigne) throw Exception('hors ligne');
    desinscriptions++;
  }

  @override
  Stream<String> get identifiants => ids.stream;
  @override
  Stream<OuverturePush> get ouvertures => clics.stream;
  @override
  Future<OuverturePush?> ouvertureInitiale() async => initiale;
}

/// Faux serveur : garde les appels RPC dans l'ordre.
class _Serveur {
  final appels = <(String, Map<String, dynamic>)>[];
  late final db = SupabaseClient('http://localhost', 'cle', authOptions: const AuthClientOptions(autoRefreshToken: false), httpClient: MockClient((r) async {
    final nom = r.url.pathSegments.last;
    if (r.url.path.contains('/rpc/')) appels.add((nom, jsonDecode(r.body) as Map<String, dynamic>));
    if (nom == 'token') return http.Response(jsonEncode(_session), 200, headers: {'content-type': 'application/json'});
    return http.Response('{"code":"ok"}', 200, headers: {'content-type': 'application/json'}, request: r);
  }));

  static String _b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  static final _session = {
    'access_token': '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.${_b64({'sub': 'u1', 'exp': 4102444800})}.c2ln',
    'token_type': 'bearer', 'expires_in': 3600, 'refresh_token': 'r',
    'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': <String, dynamic>{}, 'user_metadata': <String, dynamic>{}, 'created_at': '2026-01-01T00:00:00Z'},
  };
  Future<void> connecter() => db.auth.signInWithPassword(email: 'a@test.tn', password: 'x');
  List<String> get noms => [for (final a in appels) a.$1];
}

Future<void> _laisser() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  late _Canal canal;
  late _Serveur serveur;
  late ServicePush push;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    canal = _Canal();
    serveur = _Serveur();
    push = ServicePush(canal: canal, db: serveur.db);
  });

  test('sans configuration Firebase, tout reste éteint et rien n’est proposé', () async {
    canal.pret = false;
    await serveur.connecter();
    expect(await push.demarrer(), isFalse);
    expect(await push.activer(), isFalse);
    await push.avantDeconnexion();
    expect(push.etat, EtatPush.indisponible);
    expect(serveur.appels, isEmpty);
  });

  test('proposé une seule fois, puis inscrit au compte après accord', () async {
    await serveur.connecter();
    expect(await push.demarrer(), isTrue);
    expect(canal.inscriptions, 0, reason: 'rien avant l’accord');
    await push.propositionFaite();
    expect(await push.demarrer(), isFalse);
    expect(await push.activer(), isTrue);
    await _laisser();
    expect(push.etat, EtatPush.active);
    expect(serveur.appels.single.$1, 'enregistrer_appareil');
    expect(serveur.appels.single.$2, {'p_jeton': 'fid-1', 'p_plateforme': 'android'});
  });

  test('refus du système : pas d’inscription', () async {
    canal.accepte = false;
    await serveur.connecter();
    expect(await push.activer(), isFalse);
    expect(canal.inscriptions, 0);
    expect(push.etat, EtatPush.desactive);
  });

  test('déconnexion : l’appareil est retiré du compte avant la fin de la session', () async {
    canal.permis = true;
    await serveur.connecter();
    await push.demarrer();
    await _laisser();
    await push.avantDeconnexion();
    expect(serveur.noms, ['enregistrer_appareil', 'supprimer_appareil']);
    await serveur.db.auth.signOut();
    await _laisser();
    expect(canal.desinscriptions, 1);
    expect(push.etat, EtatPush.desactive);
  });

  test('déconnexion hors ligne : la désinscription est reprise au lancement suivant', () async {
    canal.permis = true;
    await serveur.connecter();
    await push.demarrer();
    await _laisser();
    canal.horsLigne = true;
    await serveur.db.auth.signOut();
    await _laisser();
    expect(canal.desinscriptions, 0);

    final suivant = _Canal();
    final sansSession = _Serveur();
    await ServicePush(canal: suivant, db: sansSession.db).preparer();
    await sansSession.db.auth.signOut();
    await _laisser();
    expect(suivant.desinscriptions, 1);
  });

  test('coupé dans les paramètres : ne se réactive pas seul', () async {
    canal.permis = true;
    await serveur.connecter();
    await push.demarrer();
    await _laisser();
    await push.desactiver();
    expect(canal.desinscriptions, 1);
    serveur.appels.clear();
    expect(await push.demarrer(), isFalse);
    canal.ids.add('fid-2'); // renouvellement par Firebase
    await _laisser();
    expect(serveur.appels, isEmpty);
    expect(await push.activer(), isTrue);
    await _laisser();
    expect(serveur.noms, ['enregistrer_appareil']);
  });

  test('notification touchée : gardée jusqu’à l’ouverture de l’espace', () async {
    canal.initiale = (type: 'rdv_confirme', id: 'n1');
    await push.preparer();
    expect(push.ouverture?.type, 'rdv_confirme');
    push.ouvertureTraitee();
    var signaux = 0;
    push.addListener(() => signaux++);
    canal.clics.add((type: 'retour_stock', id: 'n2'));
    await _laisser();
    expect((push.ouverture?.id, signaux), ('n2', 1));
  });

  testWidgets('« Plus tard » ne demande rien au système', (t) async {
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () => proposerPush(c, service: push), child: const Text('ouvrir')))));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plus tard'));
    await t.pumpAndSettle();
    expect(canal.inscriptions, 0);
    expect((await SharedPreferences.getInstance()).getBool('push_propose'), isTrue);
  });
}
