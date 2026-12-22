import 'dart:math' as math;

enum TypeEtab { pharmacie, medecin, infirmier }

/// Une plage d'horaire (pharmacie : `horaire_pharmacie` ; pro : `horaire_travail`).
class HoraireJour {
  HoraireJour({required this.jour, this.debut, this.fin, this.ferme = false, this.mode});
  final int jour; // 1 = lundi … 7 = dimanche
  final String? debut, fin; // "08:00"
  final bool ferme;
  final String? mode; // sur_rendez_vous / sans_rendez_vous (professionnels)
}

class PeriodeGarde {
  PeriodeGarde(this.debut, this.fin);
  final DateTime debut, fin;
}

class SoinPropose {
  SoinPropose(this.nom, {this.dureeMin, this.tarif});
  final String nom;
  final int? dureeMin;
  final double? tarif;
}

class Qualification {
  Qualification(this.intitule, {this.etablissement, this.annee});
  final String intitule;
  final String? etablissement;
  final int? annee;
}

class Etablissement {
  Etablissement({
    required this.id,
    required this.type,
    required this.nom,
    required this.lat,
    required this.lng,
    this.sousTitre,
    this.adresse,
    this.telephone,
    this.whatsapp,
    this.avatarUrl,
    this.photoUrl,
    this.presentation,
    this.cnam = false,
    this.tpe = false,
    this.pmr = false,
    this.sansRdv = false,
    this.deGarde = false,
    this.ouvert = false,
    this.ouvertJusqua,
    this.dispoMaintenant = false,
    this.dispoConnue = true,
    this.surCarte = true,
    this.distanceKm,
    this.zoneRayonKm,
    this.modeDeplacement,
    this.dureeConsultationMin,
    this.soins = const [],
  });

  final String id;
  final TypeEtab type;
  final String nom;
  final String? sousTitre; // spécialité (médecin)
  final String? adresse, telephone, whatsapp;
  final String? avatarUrl; // profiles.avatar_url (médecin, infirmier)
  final String? photoUrl; // pharmacie : pas de colonne photo dans la base pour l'instant
  final String? presentation;
  final double lat, lng;
  final bool cnam, tpe, pmr, sansRdv, deGarde, ouvert;
  bool dispoMaintenant;

  /// false : la base ne dit pas si le professionnel est disponible (ne pas afficher « indisponible »).
  bool dispoConnue;

  /// false : position non communiquée (infirmiers, dont la base ne donne que la distance) : liste seulement.
  final bool surCarte;
  final String? ouvertJusqua; // ex. « 22:00 »
  final int? zoneRayonKm; // infirmier
  final String? modeDeplacement; // infirmier
  final int? dureeConsultationMin; // médecin
  final List<SoinPropose> soins; // infirmier
  double? distanceKm;

  /// Libellé honnête de la disponibilité (inconnue ≠ indisponible).
  String get libelleDispo => dispoMaintenant
      ? 'Disponible maintenant'
      : dispoConnue
          ? (type == TypeEtab.infirmier ? 'Pas disponible maintenant' : 'Pas de créneau dans les 2 h')
          : 'Disponibilité à confirmer';
}

double distanceEntre(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Minuscules sans accents, pour comparer une recherche (« béja » = « Beja »).
String sansAccents(String t) {
  const avec = 'àâäáãéèêëíìîïóòôöõúùûüçñ', sans = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in t.toLowerCase().split('')) {
    final i = avec.indexOf(c);
    b.write(i < 0 ? c : sans[i]);
  }
  return b.toString();
}

String formatDistance(double? km) {
  if (km == null) return '';
  return km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}

const joursLibelles = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];

String hhmm(String? t) => t == null ? '' : (t.length >= 5 ? t.substring(0, 5) : t);

/// Heure murale de Tunis (UTC+1, sans heure d'été).
DateTime maintenantTunis() => DateTime.now().toUtc().add(const Duration(hours: 1));

int _minutes(String t) {
  final p = hhmm(t).split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Ouvert maintenant ? Garde en cours ou plage du jour (RG : Africa/Tunis).
({bool ouvert, String? jusqua}) etatOuverture(List<HoraireJour> horaires, List<PeriodeGarde> gardes) {
  final now = maintenantTunis();
  for (final g in gardes) {
    final d = g.debut.toUtc().add(const Duration(hours: 1));
    final f = g.fin.toUtc().add(const Duration(hours: 1));
    if (!now.isBefore(d) && now.isBefore(f)) {
      return (ouvert: true, jusqua: '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}');
    }
  }
  final minutes = now.hour * 60 + now.minute;
  for (final h in horaires) {
    if (h.jour != now.weekday || h.ferme || h.debut == null || h.fin == null) continue;
    if (minutes >= _minutes(h.debut!) && minutes < _minutes(h.fin!)) {
      return (ouvert: true, jusqua: hhmm(h.fin));
    }
  }
  return (ouvert: false, jusqua: null);
}

String _nomComplet(Map<String, dynamic> m) => [m['prenom'], m['nom']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' ');

String? _texte(dynamic v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();

/// Ligne de la vue `pharmacies_publiques`.
Etablissement pharmacieDepuis(Map<String, dynamic> p, List<HoraireJour> horaires, List<PeriodeGarde> gardes) {
  final etat = etatOuverture(horaires, gardes);
  final maintenant = DateTime.now();
  return Etablissement(
    id: '${p['id']}',
    type: TypeEtab.pharmacie,
    nom: _texte(p['nom']) ?? 'Pharmacie',
    lat: (p['latitude'] as num).toDouble(),
    lng: (p['longitude'] as num).toDouble(),
    adresse: _texte(p['adresse']),
    telephone: _texte(p['telephone']),
    cnam: p['conventionnee_cnam'] == true,
    tpe: p['accepte_tpe'] == true,
    pmr: p['acces_pmr'] == true,
    deGarde: gardes.any((g) => !maintenant.isBefore(g.debut) && maintenant.isBefore(g.fin)),
    ouvert: etat.ouvert,
    ouvertJusqua: etat.jusqua,
    dispoMaintenant: etat.ouvert,
  );
}

/// Ligne de la vue `annuaire_medecins`.
Etablissement medecinDepuis(Map<String, dynamic> m, String? avatar) {
  final lat = (m['latitude'] as num?)?.toDouble(), lng = (m['longitude'] as num?)?.toDouble();
  final nom = _nomComplet(m);
  return Etablissement(
    id: '${m['id']}',
    type: TypeEtab.medecin,
    nom: nom.isEmpty ? 'Médecin' : 'Dr $nom',
    sousTitre: _texte(m['specialite']),
    lat: lat ?? 0,
    lng: lng ?? 0,
    surCarte: lat != null && lng != null,
    adresse: _texte(m['adresse']),
    telephone: _texte(m['telephone']),
    whatsapp: _texte(m['whatsapp']),
    avatarUrl: avatar,
    presentation: _texte(m['presentation']),
    dureeConsultationMin: (m['duree_consultation_min'] as num?)?.toInt(),
    cnam: m['conventionne_cnam'] == true,
    tpe: m['accepte_tpe'] == true,
    pmr: m['acces_pmr'] == true,
    sansRdv: m['accepte_sans_rendez_vous'] == true,
    dispoConnue: false,
  );
}

/// Ligne de la fonction `annuaire_infirmiers` : distance seulement, jamais la position (vie privée).
Etablissement infirmierDepuis(Map<String, dynamic> i, String? avatar, double lat, double lng, List<SoinPropose> soins) {
  final nom = _nomComplet(i);
  return Etablissement(
    id: '${i['id']}',
    type: TypeEtab.infirmier,
    nom: nom.isEmpty ? 'Infirmier' : nom,
    lat: lat,
    lng: lng,
    surCarte: false,
    distanceKm: (i['distance_km'] as num?)?.toDouble(),
    telephone: _texte(i['telephone']),
    whatsapp: _texte(i['whatsapp']),
    avatarUrl: avatar,
    presentation: _texte(i['presentation']),
    zoneRayonKm: (i['zone_rayon_km'] as num?)?.toInt(),
    soins: soins,
    cnam: i['conventionne_cnam'] == true,
    tpe: i['accepte_tpe'] == true,
    dispoConnue: false,
  );
}

/// Filtres du cahier §4.2.
class ExplorerFiltres {
  bool proximite = false; // à moins de 5 km
  bool deGarde = false;
  bool dispoMaintenant = false;
  bool cnam = false, tpe = false, pmr = false, sansRdv = false;
  String? specialite;

  int get actifs => [proximite, deGarde, dispoMaintenant, cnam, tpe, pmr, sansRdv, specialite != null]
      .where((b) => b)
      .length;

  ExplorerFiltres copie() => ExplorerFiltres()
    ..proximite = proximite
    ..deGarde = deGarde
    ..dispoMaintenant = dispoMaintenant
    ..cnam = cnam
    ..tpe = tpe
    ..pmr = pmr
    ..sansRdv = sansRdv
    ..specialite = specialite;

  bool accepte(Etablissement e) {
    if (proximite && (e.distanceKm == null || e.distanceKm! > 5)) return false;
    if (deGarde && !e.deGarde) return false;
    if (dispoMaintenant && !e.dispoMaintenant) return false;
    if (cnam && !e.cnam) return false;
    if (tpe && !e.tpe) return false;
    if (pmr && !e.pmr) return false;
    if (sansRdv && !e.sansRdv) return false;
    if (specialite != null && e.sousTitre != specialite) return false;
    return true;
  }
}

/// Gouvernorat nommé dans une adresse (« Béja centre », « Rue X, Sousse »), ou null.
String? gouvernoratDans(String texte) {
  final t = ' ${sansAccents(texte).replaceAll(RegExp('[^a-z]+'), ' ')} ';
  return gouvernorats.keys.where((g) => t.contains(' ${sansAccents(g)} ')).firstOrNull;
}

/// Gouvernorats (repli du cahier §13 pour le choix de ville).
const gouvernorats = <String, List<double>>{
  'Tunis': [36.8065, 10.1815], 'Ariana': [36.8625, 10.1956], 'Ben Arous': [36.7531, 10.2189],
  'Manouba': [36.8101, 10.0863], 'Nabeul': [36.4561, 10.7376], 'Zaghouan': [36.4029, 10.1429],
  'Bizerte': [37.2744, 9.8739], 'Béja': [36.7256, 9.1817], 'Jendouba': [36.5011, 8.7803],
  'Le Kef': [36.1826, 8.7148], 'Siliana': [36.0850, 9.3708], 'Sousse': [35.8256, 10.6370],
  'Monastir': [35.7643, 10.8113], 'Mahdia': [35.5047, 11.0622], 'Sfax': [34.7406, 10.7603],
  'Kairouan': [35.6781, 10.0963], 'Kasserine': [35.1676, 8.8365], 'Sidi Bouzid': [35.0382, 9.4849],
  'Gabès': [33.8815, 10.0982], 'Médenine': [33.3549, 10.5055], 'Tataouine': [32.9297, 10.4518],
  'Gafsa': [34.4250, 8.7842], 'Tozeur': [33.9197, 8.1335], 'Kébili': [33.7044, 8.9690],
};
