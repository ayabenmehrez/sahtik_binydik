
// Transforme le texte brut de l'OCR en champs d'identité.
// Le résultat sert uniquement à préremplir les champs :
// l'utilisateur vérifie et corrige, puis le serveur refait les contrôles.

class LectureCin {
  const LectureCin({this.cin, this.nom, this.prenom});
  final String? cin, nom, prenom;
}

class LectureDiplome {
  const LectureDiplome({
    this.intitule,
    this.nom,
    this.prenom,
    this.etablissement,
  });

  final String? intitule, nom, prenom, etablissement;
}

final _invisibles = RegExp(
  r'[\u064B-\u065F\u0670\u0640\u200C-\u200F\u202A-\u202E\u2066-\u2069]',
);

String _nettoyer(String s) => s
    .replaceAll(_invisibles, '')
    .replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'),
      (m) => '${m[0]!.codeUnitAt(0) & 0xf}',
    );

List<String> _lignes(String texte) => _nettoyer(texte)
    .split('\n')
    .map((l) => l.trim())
    .where((l) => l.isNotEmpty)
    .toList();

String? _numeroCin(String texte) {
  final lignes = _lignes(texte);

  for (final l in lignes) {
    final seul = l.replaceAll(RegExp(r'[\s.\-|_]'), '');
    if (RegExp(r'^\d{8}$').hasMatch(seul)) return seul;
  }

  for (final l in lignes) {
    final m = RegExp(r'(?<!\d)\d{8}(?!\d)').firstMatch(l);
    if (m != null) return m[0];
  }

  return null;
}

String? _motsArabes(String s) {
  final mots = RegExp(r'[\u0621-\u064A]{2,}')
      .allMatches(s)
      .map((m) => m[0]!)
      .take(4)
      .join(' ');

  return mots.isEmpty ? null : mots;
}

String? _apresLibelle(List<String> lignes, RegExp libelle) {
  for (var i = 0; i < lignes.length; i++) {
    final m = libelle.firstMatch(lignes[i]);
    if (m == null) continue;

    final reste = lignes[i].substring(m.end);
    final valeur = _motsArabes(reste);
    if (valeur != null) return valeur;

    if (i + 1 < lignes.length &&
        !RegExp(r'اللقب|[اإ]سم|تاريخ|مكان').hasMatch(lignes[i + 1])) {
      return _motsArabes(lignes[i + 1]);
    }
  }

  return null;
}

/// texteArabe : résultat OCR en arabe.
/// texteChiffres : résultat OCR en français, généralement meilleur pour les chiffres.
LectureCin analyserCin(String texteArabe, String texteChiffres) {
  final lignes = _lignes(texteArabe);

  return LectureCin(
    cin: _numeroCin(texteChiffres) ?? _numeroCin(texteArabe),
    nom: _apresLibelle(
      lignes,
      RegExp(
        r'(?<![\u0621-\u064A])(?:ال|ا|ل)?لقب(?![\u0621-\u064A])',
      ),
    ),
    prenom: _apresLibelle(
      lignes,
      RegExp(
        r'(?<![\u0621-\u064A])(?:ال|ل)?[اأإ]سم(?![\u0621-\u064A])(?!\s*(?:ولقب\s*)?ال[اأ]م)',
      ),
    ),
  );
}

String _latin(String s) {
  var r = s.toLowerCase();

  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
  };

  accents.forEach((a, b) => r = r.replaceAll(a, b));

  return r.replaceAll(RegExp(r'[^a-z]+'), ' ').trim();
}

String _arabe(String s) => _nettoyer(s)
    .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\u0621-\u064A]+'), ' ')
    .trim();

/// role : 'infirmier', 'medecin' ou 'pharmacien'.
///
/// Le paramètre a une valeur par défaut pour préserver les anciens appels
/// qui analysaient uniquement les diplômes infirmiers.
LectureDiplome analyserDiplome(
  String texte, {
  required bool arabe,
  String role = 'infirmier',
  String nomAttendu = '',
  String prenomAttendu = '',
}) {
  final lignes = _lignes(texte);
  final normaliser = arabe ? _arabe : _latin;

  final RegExp racine;

  
switch (role) {
  case 'medecin':
    racine = arabe
        ? RegExp(r'طبيب|طب')
        : RegExp(r'medecin|docteur|doctor of medicine|medicine');
    break;

  case 'pharmacien':
    racine = arabe
        ? RegExp(r'صيدل')
        : RegExp(r'pharmaci');
    break;

  case 'infirmier':
    racine = arabe
        ? RegExp(r'تمريض|ممرض')
        : RegExp(r'infirmi');
    break;

  default:
    throw ArgumentError('Rôle professionnel invalide : $role');
}


  final motDiplome = arabe
      ? RegExp(r'شهاد|اجاز|ديبلوم|دبلوم')
      : RegExp(r'diplom|licence|brevet|certificat');

  final motEcole = arabe
      ? RegExp(r'معهد|مدرسه|كليه|جامعه')
      : RegExp(r'\b(institut|ecole|faculte|universite)\b');

  String? premiere(bool Function(String) critere) {
    for (final ligne in lignes) {
      if (critere(normaliser(ligne))) return ligne;
    }
    return null;
  }

  final etablissement = premiere(motEcole.hasMatch);

  final intitule =
      premiere((n) => racine.hasMatch(n) && motDiplome.hasMatch(n)) ??
      premiere((n) => racine.hasMatch(n) && !motEcole.hasMatch(n)) ??
      premiere(racine.hasMatch);

  final tout = ' ${normaliser(lignes.join(' '))} ';

  String? present(String attendu, RegExp libelle) {
    final n = normaliser(attendu);

    if (n.isNotEmpty && tout.contains(' $n ')) {
      return attendu.trim();
    }

    for (final ligne in lignes) {
      final m = libelle.firstMatch(ligne);
      final valeur = m?.group(1)?.trim();

      if (valeur != null && valeur.isNotEmpty) {
        return valeur;
      }
    }

    return null;
  }

  return LectureDiplome(
    intitule: intitule,
    etablissement: etablissement,
    nom: present(
      nomAttendu,
      arabe
          ? RegExp(r'^اللقب\s*[:：]\s*([\u0621-\u064A ]+)')
          : RegExp(
              r'^nom\s*[:：]\s*([A-Za-zÀ-ÿ ’\-]+)',
              caseSensitive: false,
            ),
    ),
    prenom: present(
      prenomAttendu,
      arabe
          ? RegExp(r'^ال[اإ]سم\s*[:：]\s*([\u0621-\u064A ]+)')
          : RegExp(
              r'^pr[ée]nom\s*[:：]\s*([A-Za-zÀ-ÿ ’\-]+)',
              caseSensitive: false,
            ),
    ),
  );
}
