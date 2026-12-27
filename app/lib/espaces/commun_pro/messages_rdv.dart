import 'regles_metier.dart';

/// Transforme la réponse d'une fonction du backend en message clair.
/// `rep` est le résultat de appelerFonction : soit {'code': ...},
/// soit {'code': 'erreur', 'message': ...} quand la base lève une exception.
/// `action` : 'proposer' pour la contre-proposition d'un créneau.
String messageRdv(Map<String, dynamic> rep, {String action = ''}) {
  final brut = rep['code'] == 'erreur'
      ? (rep['message']?.toString() ?? '')
      : (rep['code']?.toString() ?? '');

  switch (brut) {
    case 'non_repondable':
      return "Cette demande a déjà reçu une réponse ou n'est plus en attente.";
    case 'reponse_tardive':
      return 'Le délai de réponse est dépassé : la demande a expiré.';
    case 'creneau_pris':
      return "Ce créneau est déjà occupé par un autre rendez-vous confirmé. La demande a été refusée automatiquement.";
    case 'creneau_indisponible':
      if (action == 'proposer') {
        return 'Ce créneau ne peut pas être proposé : il est déjà occupé, hors de vos horaires « sur rendez-vous », pendant une absence, ou il commence dans moins de ${texteDuree(delaiMinProposition)}. Choisissez-en un autre.';
      }
      return "Ce créneau n'est plus disponible. Choisissez-en un autre.";
    case 'non_annulable':
      return 'Ce rendez-vous ne peut plus être annulé (déjà commencé ou clôturé).';
    case 'non_modifiable':
      return 'Ce rendez-vous ne peut plus être modifié.';
    case 'pas_commence':
      return "Ce rendez-vous n'a pas encore commencé.";
    case 'rendez_vous_introuvable':
      return 'Rendez-vous introuvable.';
    case 'acces_refuse':
      return "Vous n'avez pas (ou plus) accès au dossier de ce patient : le patient a peut-être révoqué l'accès, l'accès a expiré ($joursAccesDossierApresVisite jours après le dernier rendez-vous), ou ce rendez-vous a été confirmé avant l'ouverture automatique des accès.";
    case 'non_medecin':
      return 'Action réservée aux médecins.';
    case 'non_authentifie':
      return 'Session expirée : reconnectez-vous.';
  }

  final code = brut.isEmpty ? 'inconnu' : brut;
  if (action == 'proposer') {
    return 'Le serveur a refusé cette proposition (code : $code). '
        'Rappel : un créneau doit commencer dans plus de ${texteDuree(delaiMinProposition)}.';
  }
  return 'Action refusée par le serveur (code : $code).';
}