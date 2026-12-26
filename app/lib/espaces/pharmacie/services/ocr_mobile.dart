import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

bool get ocrDisponible => Platform.isAndroid || Platform.isIOS;

/// Photographie un document et lit son texte SUR L'APPAREIL (alphabet latin).
/// Sur Android, le scanner de document détecte les bords, recadre et redresse.
/// Aucune image n'est envoyée : le fichier temporaire est supprimé après lecture.
Future<String?> lireTexteCamera() async {
  final chemin = Platform.isAndroid ? await _scanner() : await _photo();
  if (chemin == null) return null;
  final lecteur = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final resultat =
        await lecteur.processImage(InputImage.fromFilePath(chemin));
    return resultat.text;
  } finally {
    await lecteur.close();
    try {
      await File(chemin).delete();
    } catch (_) {}
  }
}

/// Scanner de document (Android). Renvoie null si la personne annule.
Future<String?> _scanner() async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      documentFormats: {DocumentFormat.jpeg},
      mode: ScannerMode.full,
      pageLimit: 1,
      isGalleryImport: false,
    ),
  );
  try {
    final resultat = await scanner.scanDocument();
    final images = resultat.images;
    if (images == null || images.isEmpty) return null;
    final image = images.first;
    return image.startsWith('file:') ? Uri.parse(image).toFilePath() : image;
  } on PlatformException catch (e) {
    if ((e.message ?? '').toLowerCase().contains('cancel')) return null;
    // Scanner indisponible sur ce téléphone : appareil photo classique.
    return _photo();
  } finally {
    await scanner.close();
  }
}

Future<String?> _photo() async {
  final photo = await ImagePicker()
      .pickImage(source: ImageSource.camera, imageQuality: 90);
  return photo?.path;
}