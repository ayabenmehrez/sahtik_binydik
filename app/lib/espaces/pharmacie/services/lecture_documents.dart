/// Extraction de champs à partir du texte brut d'une CIN ou d'un diplôme.
/// Ce sont des suggestions : la personne vérifie et corrige, et le serveur
/// (Edge Function inscrire-professionnel) refait tous les contrôles.

String _chiffresOccidentaux(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    if (c >= 0x0660 && c <= 0x0669) {
      b.writeCharCode(0x30 + c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      b.writeCharCode(0x30 + c - 0x06F0);
    } else {
      b.writeCharCode(c);
    }
  }
  return b.toString();
}

final _dateRe = RegExp(r'\d{1,4}\s*[/.\-]\s*\d{1,2}\s*[/.\-]\s*\d{1,4}');

/// Numéro de CIN : 8 chiffres, hors dates.
String? extraireCin(String texte) {
  final t = _chiffresOccidentaux(texte).replaceAll(_dateRe, ' ');
  final m = RegExp(r'(?<!\d)\d{8}(?!\d)').firstMatch(t);
  if (m != null) return m.group(0);
  for (final ligne in t.split('\n')) {
    final d = ligne.replaceAll(RegExp(r'\D'), '');
    if (d.length == 8) return d;
  }
  return null;
}

class DiplomeLu {
  const DiplomeLu({this.intitule, this.nom, this.prenom});

  final String? intitule;
  final String? nom;
  final String? prenom;

  bool get vide => intitule == null && nom == null && prenom == null;
}

String _nettoyer(String s) =>
    s.trim().replaceAll(RegExp(r'^[\s:;,\-.]+|[\s:;,\-.]+$'), '');

/// Diplôme en français : intitulé (ligne contenant [motif]), nom et prénom.
DiplomeLu lireDiplome(String texte, {String motif = 'pharmac'}) {
  final lignes = texte
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  String? intitule;
  for (final l in lignes) {
    if (RegExp(motif, caseSensitive: false).hasMatch(l)) {
      intitule = _nettoyer(l);
      break;
    }
  }

  String? nom;
  String? prenom;
  final mNom = RegExp(r'(?:^|\n)\s*Nom(?:\s+de\s+famille)?\s*[:\-]\s*([^\n]+)',
          caseSensitive: false)
      .firstMatch(texte);
  final mPrenom = RegExp(r'(?:^|\n)\s*Pr[ée]noms?\s*[:\-]\s*([^\n]+)',
          caseSensitive: false)
      .firstMatch(texte);
  if (mNom != null) nom = _nettoyer(mNom.group(1)!);
  if (mPrenom != null) prenom = _nettoyer(mPrenom.group(1)!);

  // « Monsieur BEN ALI Sami » : NOM en majuscules puis prénom.
  if (nom == null || prenom == null) {
    final civ = RegExp(
        r"(?:Monsieur|Madame|Mademoiselle|Mme|Mlle|M\.)\s+([A-ZÀ-ÖØ-Þ][A-ZÀ-ÖØ-Þ'\-]+)\s+([A-ZÀ-ÖØ-Þ][a-zà-öø-ÿ'\-]+)")
        .firstMatch(texte);
    if (civ != null) {
      nom ??= civ.group(1);
      prenom ??= civ.group(2);
    }
  }
  return DiplomeLu(intitule: intitule, nom: nom, prenom: prenom);
}