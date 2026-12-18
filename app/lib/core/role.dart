/// Nom de la colonne du rôle dans la table `profiles` (à vérifier, voir étape 1).
const colonneRole = 'role';

enum RoleUtilisateur {
  client,
  pharmacien,
  medecin,
  infirmier;

  static RoleUtilisateur? depuis(String? valeur) {
    for (final r in RoleUtilisateur.values) {
      if (r.name == valeur) return r;
    }
    return null;
  }
}