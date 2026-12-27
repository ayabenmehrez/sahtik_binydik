import '../../core/supabase.dart';
import '../commun_pro/avatar_service.dart';
/// Accès aux données du profil du médecin (cahier §3.1).
/// Lecture : tables profiles et medecin (ses propres lignes).
/// Écriture directe autorisée par la base uniquement sur :
///   profiles : telephone, whatsapp, avatar_url, langue, nom, prenom
///   medecin  : specialite_id, adresse, latitude, longitude, presentation,
///              duree_consultation_min, conventionne_cnam, accepte_tpe, acces_pmr
///   qualification_medecin : tout (ses propres lignes)
/// « accepte_sans_rendez_vous » est calculé par la base : on ne l'écrit jamais.

class Specialite {
  const Specialite(this.id, this.nom);
  final String id;
  final String nom;
}

class Qualification {
  const Qualification(this.id, this.intitule, this.etablissement, this.annee);
  final String id;
  final String intitule;
  final String? etablissement;
  final int? annee;
}

class ProfilMedecin {
  const ProfilMedecin({
    required this.prenom,
    required this.nom,
    required this.email,
    required this.telephone,
    required this.whatsapp,
    required this.identiteVerifiee,
    required this.specialiteId,
    required this.adresse,
    required this.latitude,
    required this.longitude,
    required this.presentation,
    required this.dureeMin,
    required this.cnam,
    required this.tpe,
    required this.pmr,
    required this.sansRdv,
  });
  final String prenom;
  final String nom;
  final String? email;
  final String? telephone;
  final String? whatsapp;
  final bool identiteVerifiee;
  final String? specialiteId;
  final String? adresse;
  final double? latitude;
  final double? longitude;
  final String? presentation;
  final int dureeMin;
  final bool cnam;
  final bool tpe;
  final bool pmr;
  final bool sansRdv; // lecture seule : déduit des horaires « sans rendez-vous »
}

String? _texte(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

Future<ProfilMedecin> lireProfilMedecin() async {
  final uid = supabase.auth.currentUser!.id;
  final p = await supabase
      .from('profiles')
      .select('prenom, nom, email, telephone, whatsapp, identite_verifiee')
      .eq('id', uid)
      .single();
  final m = await supabase
      .from('medecin')
      .select('specialite_id, adresse, latitude, longitude, presentation, '
          'duree_consultation_min, conventionne_cnam, accepte_tpe, acces_pmr, '
          'accepte_sans_rendez_vous')
      .eq('id', uid)
      .single();
  return ProfilMedecin(
    prenom: _texte(p['prenom']) ?? '',
    nom: _texte(p['nom']) ?? '',
    email: _texte(p['email']) ?? supabase.auth.currentUser?.email,
    telephone: _texte(p['telephone']),
    whatsapp: _texte(p['whatsapp']),
    identiteVerifiee: p['identite_verifiee'] == true,
    specialiteId: _texte(m['specialite_id']),
    adresse: _texte(m['adresse']),
    latitude: (m['latitude'] as num?)?.toDouble(),
    longitude: (m['longitude'] as num?)?.toDouble(),
    presentation: _texte(m['presentation']),
    dureeMin: (m['duree_consultation_min'] as num?)?.toInt() ?? 30,
    cnam: m['conventionne_cnam'] == true,
    tpe: m['accepte_tpe'] == true,
    pmr: m['acces_pmr'] == true,
    sansRdv: m['accepte_sans_rendez_vous'] == true,
  );
}

Future<List<Specialite>> lireSpecialites() async {
  final l = await supabase.from('specialite').select('id, nom').order('nom');
  return [for (final e in l) Specialite(e['id'].toString(), e['nom'].toString())];
}

/// Identifiant d'une spécialité à partir de son nom (utilisé à l'inscription).
Future<String?> idSpecialiteParNom(String nom) async {
  final r = await supabase.from('specialite').select('id').eq('nom', nom).maybeSingle();
  return r?['id']?.toString();
}

/// Enregistre le profil. Lève une PostgrestException si la base refuse.
/// Les deux écritures ne sont pas atomiques : en cas d'erreur sur la seconde,
/// le téléphone est déjà mis à jour (on peut simplement réenregistrer).
Future<void> enregistrerProfilMedecin({
  required String telephone,
  required String? whatsapp,
  required String? specialiteId,
  required String? adresse,
  required double? latitude,
  required double? longitude,
  required String? presentation,
  required int dureeMin,
  required bool cnam,
  required bool tpe,
  required bool pmr,
}) async {
  final uid = supabase.auth.currentUser!.id;
  await supabase
      .from('profiles')
      .update({'telephone': telephone, 'whatsapp': whatsapp}).eq('id', uid);
  await supabase.from('medecin').update({
    'specialite_id': specialiteId,
    'adresse': adresse,
    'latitude': latitude,
    'longitude': longitude,
    'presentation': presentation,
    'duree_consultation_min': dureeMin,
    'conventionne_cnam': cnam,
    'accepte_tpe': tpe,
    'acces_pmr': pmr,
  }).eq('id', uid);
}

Future<List<Qualification>> lireQualifications() async {
  final uid = supabase.auth.currentUser!.id;
  final l = await supabase
      .from('qualification_medecin')
      .select('id, intitule, etablissement, annee')
      .eq('medecin_id', uid)
      .order('annee', ascending: false, nullsFirst: false);
  return [
    for (final e in l)
      Qualification(e['id'].toString(), e['intitule'].toString(),
          _texte(e['etablissement']), (e['annee'] as num?)?.toInt())
  ];
}

Future<void> ajouterQualification(
    String intitule, String? etablissement, int? annee) async {
  await supabase.from('qualification_medecin').insert({
    'medecin_id': supabase.auth.currentUser!.id,
    'intitule': intitule,
    'etablissement': etablissement,
    'annee': annee,
  });
}

Future<void> modifierQualification(
    String id, String intitule, String? etablissement, int? annee) async {
  await supabase.from('qualification_medecin').update({
    'intitule': intitule,
    'etablissement': etablissement,
    'annee': annee,
  }).eq('id', id);
}

Future<void> supprimerQualification(String id) async {
  await supabase.from('qualification_medecin').delete().eq('id', id);
}