// OCR sur l'appareil : Android / iOS uniquement, version vide sur le Web.
export 'lecture_ocr_web.dart' if (dart.library.io) 'lecture_ocr_mobile.dart';
