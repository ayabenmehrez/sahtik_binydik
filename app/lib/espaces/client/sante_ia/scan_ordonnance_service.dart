import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Correspondance du catalogue proposée pour un médicament lu (3 au plus).
class Correspondance {
  Correspondance({required this.id, required this.nom, this.dci, this.dosage, this.forme, this.surOrdonnance = false});
  final dynamic id;
  final String nom;
  final String? dci, dosage, forme;
  final bool surOrdonnance;
  String get libelle => [nom, if (dosage != null && dosage!.isNotEmpty) dosage].join(' ');
}

/// Une ligne de l'ordonnance, avec le choix du client parmi les correspondances.
class LigneOrdonnance {
  LigneOrdonnance({required this.lu, this.dosage, this.forme, this.quantite, this.correspondances = const [], this.dosageAVerifier = false, this.substance}) {
    // Dosage lu absent du catalogue : aucun choix d'office, le client décide
    if (correspondances.isNotEmpty && !dosageAVerifier) choix = correspondances.first;
  }
  final String lu;
  final String? dosage, forme, quantite;
  final List<Correspondance> correspondances;
  final bool dosageAVerifier;

  /// Renseignée si la marque est absente du catalogue : produits de même substance active (DCI).
  final String? substance;
  Correspondance? choix;

  String get affichage => choix?.libelle ?? lu;
  String get detail => [
        if (dosage != null) dosage,
        if (forme != null) forme,
        if (quantite != null) 'qté ${quantite!}',
      ].join(' · ');
  bool get surOrdonnance => choix?.surOrdonnance ?? false;
}

class ResultatScan {
  ResultatScan({required this.lisible, required this.lignes, this.avertissement, this.restant});
  final bool lisible;
  final List<LigneOrdonnance> lignes;
  final String? avertissement;
  final int? restant;
}

class ScanException implements Exception {
  ScanException(this.message);
  final String message;
}

/// Analyse d'une ordonnance via l'Edge Function `scan-prescription`
/// (OCR éphémère : l'image n'est jamais stockée, cahier §9.7).
/// Requête : { mime_type, image_base64 } (JPEG ou PNG, 7 Mo de base64 au plus).
class ScanOrdonnanceService {
  /// Mettre true pour voir le design sans appeler le serveur (ex. fonction non déployée).
  static const bool utiliserMock = false;

  String? _mime(Uint8List b) {
    if (b.length > 4 && b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
    if (b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
    return null;
  }

  Future<ResultatScan> analyser(Uint8List image, {List<String> allergies = const []}) async {
    if (utiliserMock) {
      await Future.delayed(const Duration(seconds: 3));
      return ResultatScan(lisible: true, restant: 29, avertissement: 'Lecture automatique à vérifier.', lignes: [
        LigneOrdonnance(lu: 'Doliprane', dosage: '1000 mg', correspondances: [
          Correspondance(id: 1, nom: 'Doliprane', dci: 'Paracétamol', dosage: '1000 mg'),
          Correspondance(id: 2, nom: 'Efferalgan', dci: 'Paracétamol', dosage: '1000 mg'),
        ]),
        LigneOrdonnance(lu: 'Amoxicilline', dosage: '500 mg', correspondances: [
          Correspondance(id: 3, nom: 'Clamoxyl', dci: 'Amoxicilline', dosage: '500 mg', surOrdonnance: true),
        ]),
        LigneOrdonnance(lu: 'Produit inconnu'),
      ]);
    }

    final mime = _mime(image);
    if (mime == null) throw ScanException('Format non pris en charge : utilise une photo JPEG ou PNG.');
    final b64 = base64Encode(image);
    if (b64.length > 7000000) throw ScanException('Image trop lourde. Reprends la photo ou choisis-en une plus petite.');

    try {
      final r = await Supabase.instance.client.functions
          .invoke('scan-prescription', body: {'mime_type': mime, 'image_base64': b64, 'allergies': allergies})
          .timeout(const Duration(seconds: 80));
      final d = r.data;
      if (d is! Map) throw ScanException('Réponse inattendue du serveur.');
      if (d['lisible'] != true) {
        return ResultatScan(lisible: false, lignes: [], restant: (d['restant'] as num?)?.toInt());
      }
      final lignes = (d['medicaments'] as List).map((m) {
        final lu = (m['lu'] ?? {}) as Map;
        final corr = ((m['correspondances'] ?? []) as List)
            .map((c) => Correspondance(
                  id: c['id'],
                  nom: (c['nom'] ?? '').toString(),
                  dci: c['dci']?.toString(),
                  dosage: c['dosage']?.toString(),
                  forme: c['forme']?.toString(),
                  surOrdonnance: c['sur_ordonnance'] == true,
                ))
            .toList();
        return LigneOrdonnance(
          lu: (lu['nom'] ?? '').toString(),
          dosage: lu['dosage']?.toString(),
          forme: lu['forme']?.toString(),
          quantite: lu['quantite']?.toString(),
          correspondances: corr,
          dosageAVerifier: m['dosage_a_verifier'] == true,
          substance: m['par_substance'] == true ? m['dci_recherchee']?.toString() : null,
        );
      }).toList();
      return ResultatScan(
        lisible: true,
        lignes: lignes,
        avertissement: d['avertissement']?.toString(),
        restant: (d['restant'] as num?)?.toInt(),
      );
    } on TimeoutException {
      throw ScanException('L\'analyse prend trop de temps. Réessaie dans un instant.');
    } on FunctionException catch (e) {
      final code = e.details is Map ? (e.details as Map)['code']?.toString() : null;
      if (e.status == 429) throw ScanException('Limite quotidienne d\'analyses atteinte. Réessaie demain.');
      if (code == 'image_invalide') throw ScanException('Image invalide. Reprends la photo.');
      if (code == 'ia_indisponible') throw ScanException('L\'assistant est indisponible. Utilise la recherche directe de médicaments.');
      throw ScanException('Analyse refusée (${code ?? e.status}).');
    }
  }
}