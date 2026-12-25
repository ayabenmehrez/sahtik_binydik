import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

bool get ocrDisponible => Platform.isAndroid || Platform.isIOS;

/// Photographie un document et lit son texte SUR L'APPAREIL (alphabet latin).
/// Aucune image n'est envoyée : le fichier temporaire est supprimé après lecture.
Future<String?> lireTexteCamera() async {
  final photo = await ImagePicker()
      .pickImage(source: ImageSource.camera, imageQuality: 90);
  if (photo == null) return null;
  final lecteur = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final resultat =
        await lecteur.processImage(InputImage.fromFilePath(photo.path));
    return resultat.text;
  } finally {
    await lecteur.close();
    try {
      await File(photo.path).delete();
    } catch (_) {}
  }
}