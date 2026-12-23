import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../compte/pages_profil.dart' show alerteActive, lireHistorique, lireListe;
import '../pharmacies/explorer_modeles.dart' show maintenantTunis;

/// Part des champs remplis, en pourcentage entier.
int completude(Iterable<Object?> champs) {
  final n = champs.length;
  if (n == 0) return 0;
  final faits = champs.where((c) => c != null && '$c'.trim().isNotEmpty).length;
  return (faits * 100 / n).round();
}

int? agePour(DateTime? naissance, DateTime jour) {
  if (naissance == null) return null;
  final passe = jour.month > naissance.month || (jour.month == naissance.month && jour.day >= naissance.day);
  final a = jour.year - naissance.year - (passe ? 0 : 1);
  return a < 0 ? null : a;
}

const _jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// « mar. 9 déc. à 10:00 », heure de Tunis.
String dateCourte(DateTime d) {
  final t = d.toUtc().add(const Duration(hours: 1));
  String z(int n) => n.toString().padLeft(2, '0');
  return '${_jours[t.weekday - 1]} ${t.day} ${_mois[t.month - 1]} à ${z(t.hour)}:${z(t.minute)}';
}

/// Rendez-vous à venir (en attente, confirmé ou contre-proposé), du plus proche au plus lointain.
List<Map<String, dynamic>> rendezVousAVenir(List<dynamic> tous, DateTime maintenant) {
  final l = [
    for (final r in tous)
      if (r is Map &&
          const ['en_attente', 'confirme', 'contre_propose'].contains(r['statut']) &&
          (DateTime.tryParse('${r['debut']}')?.isAfter(maintenant) ?? false))
        Map<String, dynamic>.from(r),
  ];
  return l..sort((a, b) => DateTime.parse('${a['debut']}').compareTo(DateTime.parse('${b['debut']}')));
}

/// Données réelles du compte. Une valeur null = lecture impossible (jamais affichée comme zéro).
class DonneesAccueil {
  const DonneesAccueil({
    this.profil,
    this.fiche,
    this.dossier,
    this.allergies,
    this.rendezVous,
    this.alertes,
    this.visites,
    this.notifications = 0,
  });

  final Map<String, dynamic>? profil, fiche, dossier;
  final List<String>? allergies;
  final List<Map<String, dynamic>>? rendezVous;
  final List<dynamic>? alertes, visites;
  final int notifications;

  String get prenom => '${profil?['prenom'] ?? ''}'.trim();
  String get nomComplet => '$prenom ${profil?['nom'] ?? ''}'.trim();
  String get telephone => '${profil?['telephone'] ?? ''}'.trim();
  String? get photo {
    final u = profil?['avatar_url'];
    return u is String && u.startsWith('http') ? u : null;
  }

  String get initiales =>
      [profil?['prenom'], profil?['nom']].map((t) => '${t ?? ''}'.trim()).where((t) => t.isNotEmpty).map((t) => t[0].toUpperCase()).join();

  String? get groupe => dossier?['groupe_sanguin'] as String?;
  int? get age => agePour(DateTime.tryParse('${fiche?['date_naissance']}'), maintenantTunis());

  int? get partProfil => profil == null ? null : completude([for (final c in const ['prenom', 'nom', 'telephone', 'avatar_url']) profil![c]]);

  /// Les antécédents ne comptent pas : une personne en bonne santé n'en a aucun à déclarer.
  int? get partDossier => fiche == null || dossier == null
      ? null
      : completude([
          for (final c in const ['date_naissance', 'sexe', 'contact_urgence_nom', 'contact_urgence_telephone']) fiche![c],
          for (final c in const ['groupe_sanguin', 'taille_cm', 'poids_kg']) dossier![c],
        ]);

  int? get progression => partProfil == null || partDossier == null ? null : ((partProfil! + partDossier!) / 2).round();
}

/// Lecture des données de l'accueil ; chaque source peut échouer sans bloquer les autres.
class ServiceAccueil {
  const ServiceAccueil();

  /// Appelle [surNouvelle] avec le type de chaque notification qui arrive pendant que l'application est ouverte.
  /// Renvoie la fonction qui arrête l'écoute.
  void Function() ecouterNotifications(void Function(String type) surNouvelle) {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return () {};
    final canal = db
        .channel('notifications-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notification',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'destinataire_id', value: uid),
          callback: (p) => surNouvelle('${p.newRecord['type']}'),
        )
        .subscribe((etat, erreur) {
      if (erreur != null) debugPrint('Notifications en direct : $etat $erreur');
    });
    return () => db.removeChannel(canal);
  }

  /// Vrai quand le client arrive par le lien « mot de passe oublié » reçu par e-mail.
  Stream<bool> get motDePasseAChoisir => Supabase.instance.client.auth.onAuthStateChange.map((e) => e.event == AuthChangeEvent.passwordRecovery);

  Future<T?> _lire<T>(String quoi, Future<T?> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('$quoi : $e');
      return null;
    }
  }

  Future<DonneesAccueil> charger() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return const DonneesAccueil();
    final (profil, fiche, dossier, allergies, rdv, alertes, visites, notifs) = await (
      _lire('Profil', () => db.from('profiles').select('nom, prenom, telephone, avatar_url').eq('id', uid).maybeSingle()),
      _lire('Fiche', () => db.from('client').select('date_naissance, sexe, contact_urgence_nom, contact_urgence_telephone').eq('id', uid).maybeSingle()),
      _lire('Dossier', () => db.from('dossier_medical').select('groupe_sanguin, taille_cm, poids_kg').eq('client_id', uid).maybeSingle()),
      _lire('Allergies', () => db.from('antecedent_medical').select('libelle').eq('client_id', uid).eq('type', 'allergie')),
      _lire('Rendez-vous', () => lireListe('lire_mes_rendez_vous')),
      _lire('Alertes', () => lireListe('lire_mes_alertes_retour_stock')),
      _lire('Visites', lireHistorique),
      _lire('Notifications', () => db.rpc<dynamic>('compter_notifications_non_lues')),
    ).wait;
    return DonneesAccueil(
      profil: profil,
      fiche: fiche,
      dossier: dossier,
      allergies: allergies == null ? null : [for (final a in allergies) '${a['libelle']}'],
      rendezVous: rdv == null ? null : rendezVousAVenir(rdv, DateTime.now()),
      alertes: alertes?.where(alerteActive).toList(),
      visites: visites,
      notifications: notifs is num ? notifs.toInt() : 0,
    );
  }
}
