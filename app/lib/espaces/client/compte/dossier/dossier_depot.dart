import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../pharmacies/explorer_modeles.dart' show sansAccents;
import 'dossier_modeles.dart';

/// Refus expliqué au patient.
class DossierErreur implements Exception {
  const DossierErreur(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Lecture et écriture du dossier médical. La base (RLS et fonctions) reste seule juge des droits.
class DossierDepot {
  const DossierDepot();

  static const _bucket = 'documents-patients';
  SupabaseClient get _db => Supabase.instance.client;

  String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw const DossierErreur('Votre session a expiré. Reconnectez-vous.');
    return id;
  }

  Future<T?> _lire<T>(String quoi, Future<T> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('$quoi : $e');
      return null;
    }
  }

  Future<DossierPatient> lire() async {
    final uid = _uid;
    final (reperes, antecedents, documents, acces, lectures, consentement) = await (
      _lire('Repères', () async {
        final (fiche, dossier) = await (
          _db.from('client').select('date_naissance, sexe, contact_urgence_nom, contact_urgence_telephone').eq('id', uid).single(),
          _db.from('dossier_medical').select('groupe_sanguin, taille_cm, poids_kg, notes').eq('client_id', uid).single(),
        ).wait;
        return Reperes.depuis(fiche, dossier);
      }),
      _lire('Antécédents', () async => [
            for (final a in await _db.from('antecedent_medical').select('id, type, libelle, date_debut, date_fin, notes').eq('client_id', uid).order('cree_le'))
              Antecedent.depuis(a),
          ]),
      _lire('Documents', () async => [
            for (final d in await _db
                .from('document_patient')
                .select('id, categorie, type_mime, taille_octets, cree_le')
                .eq('client_id', uid)
                .isFilter('consultation_id', null)
                .order('cree_le', ascending: false))
              DocumentPatient.depuis(d),
          ]),
      _lire('Accès', () async {
        final maintenant = DateTime.now();
        final l = await _db.from('autorisation_acces_dossier').select('id, professionnel_id, niveau, expire_le').eq('client_id', uid).isFilter('revoque_le', null);
        return [for (final a in l.map(AccesDossier.depuis)) if (a.expireLe == null || a.expireLe!.isAfter(maintenant)) a];
      }),
      _lire('Lectures', () async => [
            for (final l in await _db
                .from('journal_acces_document')
                .select('acteur_id, document_id, cree_le')
                .eq('client_id', uid)
                .eq('action', 'consultation')
                .neq('acteur_id', uid)
                .order('cree_le', ascending: false)
                .limit(5))
              LectureDossier.depuis(l),
          ]),
      _lire('Consentement', () async => (await _db.from('profiles').select('consentement_sante_le').eq('id', uid).single())['consentement_sante_le'] != null),
    ).wait;
    return DossierPatient(reperes: reperes, antecedents: antecedents, documents: documents, acces: acces, lectures: lectures, consentement: consentement ?? false);
  }

  Future<void> donnerConsentement() => _db.rpc<dynamic>('donner_consentement_sante');

  void _verifier(List<dynamic> lignes) {
    if (lignes.isEmpty) throw const DossierErreur('Rien n’a été enregistré. Rechargez la page puis réessayez.');
  }

  Future<void> enregistrerReperes(Reperes r) async {
    final uid = _uid;
    // Le retour des lignes prouve que l'écriture a bien eu lieu
    _verifier(await _db.from('client').update(r.ligneClient).eq('id', uid).select('id'));
    _verifier(await _db.from('dossier_medical').update(r.ligneDossier).eq('client_id', uid).select('id'));
  }

  Future<void> enregistrerAntecedent(Antecedent a) async {
    final t = _db.from('antecedent_medical');
    _verifier(a.id == null ? await t.insert({...a.ligne, 'client_id': _uid}).select('id') : await t.update(a.ligne).eq('id', a.id!).select('id'));
  }

  Future<void> supprimerAntecedent(String id) async => _verifier(await _db.from('antecedent_medical').delete().eq('id', id).select('id'));

  Future<void> deposer(Uint8List octets, String categorie) async {
    if (octets.length > tailleMaxDocument) throw const DossierErreur('Ce fichier dépasse 10 Mo.');
    final mime = typeFichier(octets);
    if (mime == null) throw const DossierErreur('Format non accepté. Choisissez un PDF, un JPEG ou un PNG.');
    final extension = const {'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png'}[mime];
    // Le nom d'origine n'est pas gardé : il peut contenir une information médicale
    final chemin = '$_uid/${DateTime.now().microsecondsSinceEpoch}.$extension';
    final stockage = _db.storage.from(_bucket);
    await stockage.uploadBinary(chemin, octets, fileOptions: FileOptions(contentType: mime));
    Object? code;
    try {
      code = (await _db.rpc<dynamic>('enregistrer_document', params: {'p_chemin': chemin, 'p_categorie': categorie}) as Map)['code'];
    } catch (e) {
      debugPrint('Enregistrement du document : $e');
    }
    if (code == 'ok') return;
    // Pas de fichier orphelin si l'enregistrement échoue
    await _lire('Nettoyage', () => stockage.remove([chemin]));
    throw const DossierErreur('Le document n’a pas pu être enregistré. Réessayez.');
  }

  Future<void> supprimerDocument(String id) async {
    final r = await _db.rpc<dynamic>('supprimer_document', params: {'p_document_id': id}) as Map;
    if (r['code'] != 'ok') throw const DossierErreur('Seule la personne qui a déposé ce document peut le supprimer.');
    await _lire('Suppression du fichier', () => _db.storage.from(_bucket).remove(['${r['chemin']}']));
  }

  /// Lien signé, valable 60 secondes.
  Future<Uri> lien(String id) async {
    final r = await _db.functions.invoke('lire-document', body: {'document_id': id});
    final url = r.data is Map ? (r.data as Map)['url'] : null;
    if (url is! String) throw const DossierErreur('Ce document ne peut pas être ouvert pour le moment.');
    return Uri.parse(url);
  }

  Future<List<Soignant>> soignants() async {
    final (medecins, infirmiers) = await (
      _db.from('annuaire_medecins').select('id, nom, prenom, specialite'),
      _db.rpc<dynamic>('annuaire_infirmiers'),
    ).wait;
    String nom(Map<dynamic, dynamic> m) => '${m['prenom'] ?? ''} ${m['nom'] ?? ''}'.trim();
    return [
      for (final m in medecins) Soignant(id: '${m['id']}', nom: 'Dr ${nom(m)}', medecin: true, precision: m['specialite'] as String?),
      for (final i in infirmiers as List) Soignant(id: '${(i as Map)['id']}', nom: nom(i), medecin: false),
    ]..sort((a, b) => sansAccents(a.nom).compareTo(sansAccents(b.nom)));
  }

  Future<void> accorder(Soignant s, int jours) async {
    final r = await _db.rpc<dynamic>('accorder_acces', params: {'p_professionnel_id': s.id, 'p_niveau': s.niveau, 'p_duree_jours': jours}) as Map;
    if (r['code'] != 'ok') throw const DossierErreur('Ce professionnel ne peut pas recevoir d’accès pour le moment.');
  }

  Future<void> revoquer(String id) async {
    final r = await _db.rpc<dynamic>('revoquer_acces', params: {'p_autorisation_id': id}) as Map;
    if (r['code'] != 'ok') throw const DossierErreur('Cet accès est déjà retiré.');
  }
}
