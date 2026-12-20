String? validerEmail(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return 'Saisissez votre adresse e-mail';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
    return 'Adresse e-mail invalide';
  }
  return null;
}

String? validerObligatoire(String? v, String message) =>
    (v == null || v.trim().isEmpty) ? message : null;

/// Numéro tunisien : 8 chiffres, avec ou sans +216.
String? validerTelephone(String? v) {
  final chiffres = (v ?? '').replaceAll(RegExp(r'[\s+]'), '');
  final local = chiffres.startsWith('216') ? chiffres.substring(3) : chiffres;
  if (!RegExp(r'^\d{8}$').hasMatch(local)) return 'Numéro tunisien à 8 chiffres';
  return null;
}