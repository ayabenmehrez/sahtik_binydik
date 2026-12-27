// Règles métier partagées. Si le backend change, on modifie ici.

/// Un créneau proposé à un patient doit commencer dans plus de 2 h.
const delaiMinProposition = Duration(hours: 2);

/// L'accès au dossier s'ouvre à la confirmation d'un rendez-vous (ou à
/// l'acceptation d'un soin) et dure jusqu'à 30 jours après la dernière visite.
const joursAccesDossierApresVisite = 30;

/// Une demande de soin « dès que possible » expire après 1 h (et non plus 2 h).
/// À utiliser dans l'espace infirmier.
const expirationSoinDesQuePossible = Duration(hours: 1);

String texteDuree(Duration d) {
  if (d.inHours > 0 && d.inMinutes % 60 == 0) return '${d.inHours} h';
  if (d.inHours > 0) {
    return '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  }
  return '${d.inMinutes} min';
}