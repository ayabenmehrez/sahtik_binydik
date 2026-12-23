import 'dart:typed_data';

/// Repères médicaux et contact d'urgence saisis par le patient (cahier §10.3).
class Reperes {
  const Reperes({this.naissance, this.sexe, this.groupe, this.taille, this.poids, this.contactNom, this.contactTelephone, this.notes});

  factory Reperes.depuis(Map<String, dynamic> fiche, Map<String, dynamic> dossier) => Reperes(
        naissance: DateTime.tryParse('${fiche['date_naissance']}'),
        sexe: fiche['sexe'] as String?,
        contactNom: texteOuNull(fiche['contact_urgence_nom'] as String?),
        contactTelephone: texteOuNull(fiche['contact_urgence_telephone'] as String?),
        groupe: texteOuNull(dossier['groupe_sanguin'] as String?),
        taille: dossier['taille_cm'] as num?,
        poids: dossier['poids_kg'] as num?,
        notes: texteOuNull(dossier['notes'] as String?),
      );

  final DateTime? naissance;
  final String? sexe, groupe, contactNom, contactTelephone, notes;
  final num? taille, poids;

  /// Repères encore vides, dans l'ordre du formulaire. Les notes restent vraiment facultatives.
  List<ChampRepere> get manquants => [
        if (naissance == null) ChampRepere.naissance,
        if (sexe == null) ChampRepere.sexe,
        if (groupe == null) ChampRepere.groupe,
        if (taille == null) ChampRepere.taille,
        if (poids == null) ChampRepere.poids,
        if (contactNom == null || contactTelephone == null) ChampRepere.contact,
      ];

  bool get vide => manquants.length == ChampRepere.values.length && contactNom == null && contactTelephone == null && notes == null;

  Map<String, dynamic> get ligneClient => {
        'date_naissance': naissance == null ? null : dateIso(naissance!),
        'sexe': sexe,
        'contact_urgence_nom': contactNom,
        'contact_urgence_telephone': contactTelephone,
      };

  Map<String, dynamic> get ligneDossier => {'groupe_sanguin': groupe, 'taille_cm': taille, 'poids_kg': poids, 'notes': notes};

  @override
  bool operator ==(Object other) =>
      other is Reperes &&
      other.naissance == naissance &&
      other.sexe == sexe &&
      other.groupe == groupe &&
      other.taille == taille &&
      other.poids == poids &&
      other.contactNom == contactNom &&
      other.contactTelephone == contactTelephone &&
      other.notes == notes;

  @override
  int get hashCode => Object.hash(naissance, sexe, groupe, taille, poids, contactNom, contactTelephone, notes);
}

enum ChampRepere {
  naissance('Date de naissance'),
  sexe('Sexe'),
  groupe('Groupe sanguin'),
  taille('Taille'),
  poids('Poids'),
  contact('Contact d’urgence');

  const ChampRepere(this.titre);
  final String titre;
}

const groupesSanguins = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Clé en base, titre au pluriel, titre au singulier, exemple de saisie.
const typesAntecedent = <(String, String, String, String)>[
  ('allergie', 'Allergies', 'Allergie', 'Pénicilline, arachide…'),
  ('traitement_en_cours', 'Traitements en cours', 'Traitement', 'Nom du médicament et dose'),
  ('maladie_chronique', 'Maladies chroniques', 'Maladie chronique', 'Diabète de type 2, asthme…'),
  ('chirurgie', 'Chirurgies', 'Chirurgie', 'Appendicectomie…'),
  ('familial', 'Antécédents familiaux', 'Antécédent familial', 'Hypertension (père)…'),
];

/// Réponses fréquentes proposées à l'ajout, pour éviter les fautes de frappe.
const suggestionsAntecedent = <String, List<String>>{
  'allergie': ['Pénicilline', 'Aspirine', 'Ibuprofène', 'Arachide', 'Latex', 'Pollen', 'Acariens'],
  'maladie_chronique': ['Diabète de type 1', 'Diabète de type 2', 'Hypertension artérielle', 'Asthme', 'Hypothyroïdie', 'Épilepsie'],
  'familial': ['Diabète', 'Hypertension artérielle', 'Maladie cardiaque', 'Cancer du sein'],
};

class Antecedent {
  const Antecedent({this.id, required this.type, required this.libelle, this.debut, this.fin, this.notes});

  factory Antecedent.depuis(Map<String, dynamic> m) => Antecedent(
        id: m['id'] as String?,
        type: '${m['type']}',
        libelle: '${m['libelle']}',
        debut: DateTime.tryParse('${m['date_debut']}'),
        fin: DateTime.tryParse('${m['date_fin']}'),
        notes: texteOuNull(m['notes'] as String?),
      );

  final String? id, notes;
  final String type, libelle;
  final DateTime? debut, fin;

  /// Faux pour un traitement dont la date de fin est passée.
  bool enCours(DateTime jour) => fin == null || !fin!.isBefore(DateTime(jour.year, jour.month, jour.day));

  Map<String, dynamic> get ligne => {
        'type': type,
        'libelle': libelle,
        'date_debut': debut == null ? null : dateIso(debut!),
        'date_fin': fin == null ? null : dateIso(fin!),
        'notes': notes,
      };

  /// « Depuis le 03/02/2020 », « Du … au … », « Le … » pour une chirurgie.
  String? get periode => switch ((debut, fin)) {
        (null, null) => null,
        (final d?, null) => type == 'chirurgie' ? 'Le ${dateSaisie(d)}' : 'Depuis le ${dateSaisie(d)}',
        (null, final f?) => 'Jusqu’au ${dateSaisie(f)}',
        (final d?, final f?) => 'Du ${dateSaisie(d)} au ${dateSaisie(f)}',
      };
}

const categoriesDocument = {'analyse': 'Analyse', 'imagerie': 'Imagerie', 'compte_rendu': 'Compte rendu', 'autre': 'Autre document'};

class DocumentPatient {
  const DocumentPatient({required this.id, required this.categorie, required this.mime, required this.taille, required this.deposeLe});

  factory DocumentPatient.depuis(Map<String, dynamic> m) => DocumentPatient(
        id: '${m['id']}',
        categorie: '${m['categorie'] ?? 'autre'}',
        mime: '${m['type_mime']}',
        taille: (m['taille_octets'] as num?)?.toInt() ?? 0,
        deposeLe: DateTime.parse('${m['cree_le']}'),
      );

  final String id, categorie, mime;
  final int taille;
  final DateTime deposeLe;

  bool get estPdf => mime == 'application/pdf';
  String get titre => categoriesDocument[categorie] ?? 'Document';
  String get detail => '${estPdf ? 'PDF' : 'Image'}, ${tailleLisible(taille)}, déposé le ${dateSaisie(deposeLe.toUtc().add(const Duration(hours: 1)))}';
}

/// Soignant à qui le patient peut ouvrir son dossier. Jamais un pharmacien.
class Soignant {
  const Soignant({required this.id, required this.nom, required this.medecin, this.precision});
  final String id, nom;
  final bool medecin;
  final String? precision;

  String get niveau => medecin ? 'dossier_complet' : 'instructions_soin';
}

class AccesDossier {
  const AccesDossier({required this.id, required this.professionnelId, required this.niveau, this.expireLe});

  factory AccesDossier.depuis(Map<String, dynamic> m) => AccesDossier(
        id: '${m['id']}',
        professionnelId: '${m['professionnel_id']}',
        niveau: '${m['niveau']}',
        expireLe: DateTime.tryParse('${m['expire_le']}'),
      );

  final String id, professionnelId, niveau;
  final DateTime? expireLe;

  String get portee => niveau == 'dossier_complet' ? 'Dossier complet et documents' : 'Allergies, traitements et maladies chroniques';
}

/// Lecture du dossier ou d'un document par un soignant, tirée du journal de la base.
class LectureDossier {
  const LectureDossier({required this.acteurId, required this.document, required this.le});

  factory LectureDossier.depuis(Map<String, dynamic> m) =>
      LectureDossier(acteurId: '${m['acteur_id']}', document: m['document_id'] != null, le: DateTime.parse('${m['cree_le']}'));

  final String acteurId;

  /// true = un document, false = le dossier.
  final bool document;
  final DateTime le;
}

/// Tout le dossier. Une partie null = lecture impossible : on propose de réessayer, jamais un formulaire vide.
class DossierPatient {
  const DossierPatient({this.reperes, this.antecedents, this.documents, this.acces, this.lectures, this.consentement = false});
  final Reperes? reperes;
  final List<Antecedent>? antecedents;
  final List<DocumentPatient>? documents;
  final List<AccesDossier>? acces;
  final List<LectureDossier>? lectures;
  final bool consentement;
}

// ---------- Saisie ----------

String? texteOuNull(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

String _z(int n, [int l = 2]) => n.toString().padLeft(l, '0');
String dateIso(DateTime d) => '${_z(d.year, 4)}-${_z(d.month)}-${_z(d.day)}';
String dateSaisie(DateTime d) => '${_z(d.day)}/${_z(d.month)}/${_z(d.year, 4)}';

/// « 7/3/1990 », « 07-03-1990 » ou « 07031990 ». null si la date n'existe pas (31/02…).
DateTime? lireDate(String s) {
  final m = RegExp(r'^\s*(\d{1,2})[/\-. ](\d{1,2})[/\-. ](\d{4})\s*$').firstMatch(s) ?? RegExp(r'^\s*(\d{2})(\d{2})(\d{4})\s*$').firstMatch(s);
  if (m == null) return null;
  final j = int.parse(m[1]!), mo = int.parse(m[2]!), a = int.parse(m[3]!);
  final d = DateTime(a, mo, j);
  return d.year == a && d.month == mo && d.day == j ? d : null;
}

num? lireNombre(String s) {
  final n = num.tryParse(s.trim().replaceAll(',', '.'));
  return n == null || !n.isFinite ? null : n;
}

String? erreurDate(String? s, {DateTime? aujourdhui}) {
  if (texteOuNull(s) == null) return null;
  final d = lireDate(s!);
  if (d == null) return 'Écrivez la date comme 07/03/1990.';
  if (d.isAfter(aujourdhui ?? DateTime.now())) return 'Cette date est dans le futur.';
  if (d.year < 1900) return 'Vérifiez l’année.';
  return null;
}

String? erreurNombre(String? s, num min, num max, String unite) {
  if (texteOuNull(s) == null) return null;
  final n = lireNombre(s!);
  return n == null || n < min || n > max ? 'Entre $min et $max $unite.' : null;
}

String? erreurTelephone(String? s) {
  if (texteOuNull(s) == null) return null;
  final t = s!.replaceAll(RegExp(r'[\s.\-()]'), '');
  return RegExp(r'^(\+|00)?\d{8,15}$').hasMatch(t) ? null : 'Numéro invalide (8 chiffres, ou avec l’indicatif).';
}

// ---------- Fichiers ----------

const tailleMaxDocument = 10 * 1024 * 1024;

/// Type réel d'après les premiers octets : l'extension du fichier ne prouve rien.
String? typeFichier(Uint8List o) {
  bool debut(List<int> s) => o.length >= s.length && [for (var i = 0; i < s.length; i++) o[i] == s[i]].every((b) => b);
  if (debut([0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
  if (debut([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (debut([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  return null;
}

String tailleLisible(int o) => o >= 1024 * 1024 ? '${(o / 1048576).toStringAsFixed(1).replaceAll('.', ',')} Mo' : '${(o / 1024).ceil()} Ko';
