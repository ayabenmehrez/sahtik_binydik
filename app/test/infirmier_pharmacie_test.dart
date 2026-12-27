import 'package:flutter_test/flutter_test.dart';
import 'package:healthconnect/core/nom_medicament.dart';
import 'package:healthconnect/espaces/infirmier/donnees/depot_infirmier.dart';
import 'package:healthconnect/espaces/infirmier/ecrans/apercu_carte.dart';
import 'package:healthconnect/espaces/pharmacie/ecrans/accueil/ecran_tableau_bord.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

Demande _demande(Statut s, {double? km}) => Demande(id: '1', soin: 'Injection', debut: DateTime(2026, 12, 27), statut: s, km: km);

void main() {
  test('le dosage n’est écrit qu’une fois', () {
    expect(nomMedicament('Paracétamol 1 g', '1 g'), 'Paracétamol 1 g');
    expect(nomMedicament('Paracétamol 1g', '1 g'), 'Paracétamol 1g');
    expect(nomMedicament('Doliprane', '1000 mg'), 'Doliprane 1000 mg');
    expect(nomMedicament('Doliprane', null), 'Doliprane');
    expect(nomMedicament(null, '5 mg'), '5 mg');
  });

  test('une visite acceptée affiche son avancement', () {
    final d = _demande(Statut.acceptee);
    expect(d.etat, 'Acceptée');
    d.enRoute = true;
    expect(d.etat, 'En route');
    d.debutReel = DateTime(2026, 12, 27, 10);
    expect(d.etat, 'En soin');
    expect(_demande(Statut.terminee).etat, 'Terminée');
    expect(_demande(Statut.refusee).favorable, isFalse);
  });

  test('distance lisible', () {
    expect(_demande(Statut.attente, km: 0).distance, 'moins de 1 km');
    expect(_demande(Statut.attente).distance, '');
  });

  test('le contour de la zone est fermé et au bon rayon', () {
    const centre = LatLng(36.8, 10.18);
    final c = contourZone(centre, 10);
    expect(c.first.latitude, closeTo(c.last.latitude, 1e-9));
    expect(c.first.longitude, closeTo(c.last.longitude, 1e-9));
    final nord = c.map((p) => p.latitude).reduce((a, b) => a > b ? a : b);
    expect((nord - centre.latitude) * 111.32, closeTo(10, .05));
  });

  test('chaque notification du pharmacien a son message', () {
    const types = ['reservation_nouvelle', 'reservation_rappel', 'reservation_expiree', 'reservation_annulee_client', 'reservation_a_risque', 'alerte_rupture', 'alerte_lot_expire', 'caisse_a_corriger'];
    final textes = {for (final t in types) texteNotificationPharmacie(t)};
    expect(textes, hasLength(types.length));
    expect(textes, isNot(contains(texteNotificationPharmacie('inconnu'))));
  });
}
