import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

bool get ocrDisponible => Platform.isAndroid || Platform.isIOS;

/// Redresse la photo (Tesseract ignore l'orientation EXIF), la ramène à une
/// taille lisible et la passe en niveaux de gris.
Uint8List _preparer(Uint8List octets) {
  final source = img.decodeImage(octets);
  if (source == null) throw const FormatException('image illisible');
  var image = img.bakeOrientation(source);
  final grandCote = image.width > image.height ? image.width : image.height;
  if (grandCote > 2200 || grandCote < 1500) {
    final cible = grandCote > 2200 ? 2200 : 1500;
    image = image.width >= image.height ? img.copyResize(image, width: cible) : img.copyResize(image, height: cible);
  }
  return img.encodeJpg(img.grayscale(image), quality: 92);
}

/// Lit la photo une fois par langue. La photo et sa copie sont supprimées ensuite
/// (cahier : aucune image n'est envoyée ni conservée).
Future<List<String>> lireTexte(String chemin, List<String> langues) async {
  final photo = File(chemin);
  final copie = File('${chemin}_ocr.jpg');
  try {
    await copie.writeAsBytes(await compute(_preparer, await photo.readAsBytes()), flush: true);
    final textes = <String>[];
    for (final langue in langues) {
      textes.add(await TesseractOcr.extractText(
        copie.path,
        config: OCRConfig(
          language: langue,
          engine: OCREngine.tesseract,
          options: const {TesseractConfig.pageSegMode: PageSegmentationMode.auto},
        ),
      ));
    }
    return textes;
  } finally {
    for (final f in [copie, photo]) {
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
