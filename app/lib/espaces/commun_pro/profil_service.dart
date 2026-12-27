import '../../core/supabase.dart';

class ProfilBase {
  final String prenom;
  final String nom;
  const ProfilBase({required this.prenom, required this.nom});
}

/// Lit le prénom et le nom de la personne connectée.
Future<ProfilBase> lireMonProfil() async {
  final utilisateur = supabase.auth.currentUser;
  if (utilisateur == null) {
    throw Exception('Aucun utilisateur connecté');
  }
  final ligne = await supabase
      .from('profiles')
      .select('prenom, nom')
      .eq('id', utilisateur.id)
      .single();
  return ProfilBase(
    prenom: (ligne['prenom'] ?? '') as String,
    nom: (ligne['nom'] ?? '') as String,
  );
}