// Choisit l'implémentation selon la plateforme : l'OCR n'existe que sur
// Android et iOS ; sur le Web, ocrDisponible vaut false et rien n'est importé.
export 'ocr_indisponible.dart' if (dart.library.io) 'ocr_mobile.dart';