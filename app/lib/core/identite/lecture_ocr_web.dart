bool get ocrDisponible => false;

Future<List<String>> lireTexte(String chemin, List<String> langues) async =>
    throw UnsupportedError('OCR disponible sur Android et iOS seulement');
