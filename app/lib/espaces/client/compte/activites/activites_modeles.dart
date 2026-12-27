import 'package:material_ui/material_ui.dart';

import '../../accueil/donnees_accueil.dart' show dateCourte;
import '../../accueil/style_accueil.dart';
import '../../sante_rendez_vous/depot_sante.dart' show majuscule;

enum GenreActivite { rendezVous, reservation, soin, alerte }

/// Ce que le patient peut faire depuis une fiche d'activité.
enum ActionActivite {
  accepterCreneau('Accepter'),
  refuserCreneau('Refuser'),
  voirHoraires('Voir les horaires proposés'),
  partagerDossier('Partager mon dossier'),
  autreCreneau('Choisir un autre créneau'),
  reserverDisponibles('Réserver les médicaments disponibles'),
  chercherAilleurs('Chercher dans d’autres pharmacies'),
  relancerSoin('Refaire la demande'),
  annuler('Annuler');

  const ActionActivite(this.libelle);
  final String libelle;
}

/// Une activité du compte, telle qu'elle est en base, avec des textes lisibles.
class Activite {
  const Activite({
    required this.genre,
    required this.source,
    required this.titre,
    required this.statut,
    required this.ton,
    required this.enCours,
    this.quand,
    this.date,
    this.lignes = const [],
    this.note,
    this.telephone,
    this.whatsapp,
    this.position,
    this.actions = const [],
  });

  final GenreActivite genre;

  /// Ligne renvoyée par la base.
  final Map<String, dynamic> source;
  final String titre, statut;
  final Color ton;
  final bool enCours;
  final String? quand, note, telephone, whatsapp;
  final List<String> lignes;
  final (double, double)? position;
  final List<ActionActivite> actions;

  /// Date affichée dans la vignette ; nulle si elle n'est pas encore fixée.
  final DateTime? date;

  String get id => '${source['id']}';
}

const _vert = Color(0xFF12734B);

String? _t(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

DateTime? _d(Object? v) => v is String ? DateTime.tryParse(v) : null;
Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
String? _quand(Object? v) {
  final d = _d(v);
  return d == null ? null : dateCourte(d);
}

String nomPersonne(Object? p) => '${_m(p)['prenom'] ?? ''} ${_m(p)['nom'] ?? ''}'.trim();

(double, double)? _position(Map<String, dynamic> m) =>
    m['latitude'] is num && m['longitude'] is num ? ((m['latitude'] as num).toDouble(), (m['longitude'] as num).toDouble()) : null;

String prixTnd(num v) => '${v.toStringAsFixed(3).replaceAll('.', ',')} DT';

Activite lireRendezVous(Map<String, dynamic> r, DateTime maintenant) {
  final m = _m(r['medecin']), s = '${r['statut']}', debut = _d(r['debut']);
  final futur = debut != null && debut.isAfter(maintenant);
  final proposition = _m(r['proposition']);
  final propose = s == 'contre_propose' && proposition.isNotEmpty;
  final (statut, ton) = switch (s) {
    'en_attente' => futur ? ('En attente du médecin', Teintes.ambre) : ('Resté sans réponse', Teintes.encreDouce),
    'confirme' => futur ? ('Confirmé', _vert) : ('Passé', Teintes.encreDouce),
    'contre_propose' => ('Autre créneau proposé', Teintes.cobalt),
    'refuse' => ('Refusé', Teintes.urgence),
    'annule_patient' => ('Annulé par vous', Teintes.encreDouce),
    'annule_medecin' => ('Annulé par le médecin', Teintes.urgence),
    'expire' => ('Resté sans réponse', Teintes.encreDouce),
    'termine' => ('Terminé', _vert),
    'absent' => ('Absence signalée', Teintes.encreDouce),
    _ => (s.replaceAll('_', ' '), Teintes.encreDouce),
  };
  final nom = nomPersonne(m);
  final enCours = propose || (futur && const ['en_attente', 'confirme', 'contre_propose'].contains(s));
  return Activite(
    genre: GenreActivite.rendezVous,
    source: r,
    titre: nom.isEmpty ? 'Médecin' : 'Dr $nom',
    statut: statut,
    ton: ton,
    enCours: enCours,
    quand: _quand(r['debut']),
    date: debut,
    lignes: [?_t(m['specialite']), ?_t(m['adresse'])],
    note: propose
        ? 'Créneau proposé : ${_quand(proposition['debut'])}. À accepter avant ${_quand(proposition['expire_le']) ?? 'son expiration'}.'
        : s == 'refuse' && r['motif'] == 'creneau_pris'
            ? 'Ce créneau a été pris par un autre patient.'
            : null,
    telephone: _t(m['telephone']),
    whatsapp: _t(m['whatsapp']),
    position: _position(m),
    actions: [
      if (propose) ...[ActionActivite.accepterCreneau, ActionActivite.refuserCreneau],
      if (s == 'confirme' && futur) ActionActivite.partagerDossier,
      if (const ['refuse', 'expire', 'annule_medecin'].contains(s)) ActionActivite.autreCreneau,
      if (futur && !propose && const ['en_attente', 'confirme', 'contre_propose'].contains(s)) ActionActivite.annuler,
    ],
  );
}

/// Ce qu'est devenu un produit d'une réservation (cahier §5.3).
String? _etatLigne(Map<String, dynamic> l, String reservation) => switch (l['motif_refus']) {
      // La pharmacie a ce produit : il est refusé seulement parce qu'un autre manque
      'refus_global' => 'disponible',
      'stock_indisponible' => 'indisponible',
      'vendu_comptoir' || 'stock_manquant' => 'n’est plus disponible',
      'non_retiree' => 'non retiré',
      'autre' => 'refusé${_t(l['motif_autre']) == null ? '' : ' : ${_t(l['motif_autre'])}'}',
      _ => l['statut'] == 'refusee' && reservation != 'annulee' ? 'refusé' : null,
    };

/// Produits que la pharmacie avait en stock quand elle a refusé la réservation.
List<Map<String, dynamic>> lignesDisponibles(Map<String, dynamic> r) =>
    r['statut'] == 'refusee' ? [for (final l in (r['lignes'] as List?) ?? const []) if (_m(l)['motif_refus'] == 'refus_global') _m(l)] : const [];

/// Produits à chercher ailleurs : ceux qui manquent, ou toute la liste si aucun n'est signalé manquant.
List<Map<String, dynamic>> lignesManquantes(Map<String, dynamic> r) {
  final lignes = [for (final l in (r['lignes'] as List?) ?? const []) _m(l)];
  final manquantes = [for (final l in lignes) if (l['statut'] == 'refusee' && l['motif_refus'] != 'refus_global') l];
  return manquantes.isEmpty ? lignes : manquantes;
}

/// « 1 sur 2 » quand le patient n'a pas tout pris au retrait.
String _quantite(Map<String, dynamic> l) {
  final q = l['quantite'] as num?, prise = l['quantite_retiree'] as num?;
  return l['statut'] == 'retiree' && q != null && prise != null && prise < q ? '$prise sur $q' : '$q';
}

Activite lireReservation(Map<String, dynamic> r) {
  final p = _m(r['pharmacie']), s = '${r['statut']}';
  final lignes = [for (final l in (r['lignes'] as List?) ?? const []) _m(l)];
  final gardees = [for (final l in lignes) if (!const ['refusee', 'annulee'].contains(l['statut'])) l];
  final disponibles = lignesDisponibles(r), manquants = lignes.any((l) => l['statut'] == 'refusee' && l['motif_refus'] != 'refus_global');
  final refusees = lignes.any((l) => l['statut'] == 'refusee');
  final (statut, ton) = switch (s) {
    'en_attente' => ('En attente de la pharmacie', Teintes.ambre),
    'confirmee' => ('À retirer', _vert),
    'retiree' => ('Retirée', _vert),
    'refusee' => ('Refusée', Teintes.urgence),
    'expiree' => ('Expirée', Teintes.encreDouce),
    'annulee' => ('Annulée', Teintes.encreDouce),
    _ => (s.replaceAll('_', ' '), Teintes.encreDouce),
  };
  final total = gardees.fold<num>(0, (t, l) => t + ((l['prix_unitaire'] as num?) ?? 0) * ((l['quantite_retiree'] as num?) ?? (l['quantite'] as num?) ?? 0));
  final enCours = s == 'en_attente' || s == 'confirmee';
  final ordonnance = gardees.any((l) => l['sur_ordonnance'] == true);
  final limite = _quand(r['retrait_limite_le']), reponse = _quand(r['expire_le']);
  return Activite(
    genre: GenreActivite.reservation,
    source: r,
    titre: _t(p['nom']) ?? 'Pharmacie',
    statut: statut,
    ton: ton,
    enCours: enCours,
    quand: r['cree_le'] == null ? null : 'Demandée ${_quand(r['cree_le'])}',
    date: _d(r['cree_le']),
    lignes: [
      for (final l in lignes)
        '${_quantite(l)} × ${[?_t(l['nom']), ?_t(l['dosage'])].join(' ')}'
            '${switch (_etatLigne(l, s)) { final e? => ' ($e)', _ => '' }}',
      if (gardees.isNotEmpty && total > 0) 'Total indicatif : ${prixTnd(total)}',
    ],
    note: switch (s) {
      'confirmee' => '${limite == null ? 'La pharmacie vous attend.' : 'À retirer avant $limite.'}${ordonnance ? ' Apportez l’ordonnance originale.' : ''}',
      'en_attente' when reponse != null => 'Réponse attendue avant $reponse.',
      _ => switch (r['motif']) {
          _ when disponibles.isNotEmpty && manquants => 'La pharmacie n’a pas tout. Vous pouvez réserver ce qu’elle a et chercher le reste ailleurs.',
          'sans_reponse' => 'La pharmacie n’a pas répondu à temps.',
          'retrait_non_effectue' => 'Le retrait n’a pas été fait à temps.',
          'annulee_client' => 'Vous avez annulé cette réservation.',
          'stock_indisponible' || 'vendu_comptoir' || 'stock_manquant' => 'Le stock n’était plus disponible.',
          'annulation_pharmacie' => 'La pharmacie a annulé cette réservation${switch (r['motif_annulation']) {
                'fermeture_imprevue' => ' : fermeture imprévue',
                'incident' => ' à cause d’un incident',
                'produit_non_conforme' => ' : produit non conforme',
                _ => '',
              }}.',
          'refus_pharmacien' => 'La pharmacie a refusé cette réservation.',
          _ => null,
        },
    },
    telephone: _t(p['telephone']),
    position: _position(p),
    actions: [
      if (disponibles.isNotEmpty && manquants && _position(p) != null) ActionActivite.reserverDisponibles,
      if (const ['refusee', 'expiree'].contains(s) || (enCours && refusees) || (s == 'annulee' && r['motif'] != 'annulee_client')) ActionActivite.chercherAilleurs,
      if (enCours) ActionActivite.annuler,
    ],
  );
}

/// [visites] : toutes les visites du patient ; seules celles de la demande sont utilisées.
Activite lireSoin(Map<String, dynamic> d, List<dynamic> visites, DateTime maintenant) {
  final s = '${d['statut']}';
  final siennes = [for (final v in visites) if (v is Map && v['demande_id'] == d['id']) _m(v)]
    ..sort((a, b) => '${a['debut_prevu']}'.compareTo('${b['debut_prevu']}'));
  final prochaine = siennes.where((v) => const ['planifiee', 'en_route', 'en_cours'].contains(v['statut'])).firstOrNull;
  final propositions = (d['nb_contre_propositions'] as num?)?.toInt() ?? 0;
  final propose = s == 'en_attente' && propositions > 0;
  final infirmier = nomPersonne(d['infirmier']);
  final (statut, ton) = switch (s) {
    'en_attente' => propose ? ('Autre horaire proposé', Teintes.cobalt) : ('Recherche d’un infirmier', Teintes.ambre),
    'acceptee' => switch (prochaine?['statut']) {
        'en_route' => ('Infirmier en route', Teintes.cobalt),
        'en_cours' => ('Soin en cours', Teintes.cobalt),
        _ => ('Acceptée', _vert),
      },
    'terminee' => ('Terminée', _vert),
    'refusee' => ('Refusée', Teintes.urgence),
    'desistement_infirmier' => ('Infirmier indisponible', Teintes.urgence),
    'annulee' => ('Annulée', Teintes.encreDouce),
    'expiree' => ('Restée sans réponse', Teintes.encreDouce),
    _ => (s.replaceAll('_', ' '), Teintes.encreDouce),
  };
  final soins = [for (final n in (d['soins'] as List?) ?? const []) '$n'];
  final commence = siennes.any((v) => const ['en_route', 'en_cours', 'realisee'].contains(v['statut']));
  final n = (d['nb_occurrences'] as num?)?.toInt() ?? 1;
  final dateSoin = _d(prochaine?['debut_prevu']) ??
      _d(siennes.lastOrNull?['debut_prevu']) ??
      _d(d['date_souhaitee']) ??
      (s == 'en_attente' ? null : _d(d['cree_le']));
  return Activite(
    genre: GenreActivite.soin,
    source: d,
    titre: soins.isEmpty ? 'Soin à domicile' : majuscule(soins.join(', ')),
    statut: statut,
    ton: ton,
    enCours: s == 'en_attente' || s == 'acceptee',
    quand: _quand(prochaine?['debut_prevu']) ?? _quand(siennes.lastOrNull?['debut_prevu']) ?? _quand(d['date_souhaitee']) ?? (s == 'en_attente' ? 'Dès que possible' : _quand(d['cree_le'])),
    date: dateSoin,
    lignes: [
      if (infirmier.isNotEmpty) 'Infirmier : $infirmier',
      if (((prochaine?['nb_reports'] as num?) ?? 0) > 0) 'Visite reportée par l’infirmier',
      if (n > 1) '$n visites, ${d['recurrence'] == 'hebdomadaire' ? 'une par semaine' : 'une par jour'}',
    ],
    note: propose ? (propositions == 1 ? 'Un infirmier propose un autre horaire.' : '$propositions infirmiers proposent un autre horaire.') : null,
    telephone: siennes.isEmpty ? null : _t(_m(siennes.last['infirmier'])['telephone']),
    whatsapp: siennes.isEmpty ? null : _t(_m(siennes.last['infirmier'])['whatsapp']),
    actions: [
      if (propose) ActionActivite.voirHoraires,
      if (s == 'acceptee' && _m(d['infirmier'])['id'] != null) ActionActivite.partagerDossier,
      if (const ['refusee', 'desistement_infirmier', 'expiree'].contains(s)) ActionActivite.relancerSoin,
      if (s == 'en_attente' || (s == 'acceptee' && !commence)) ActionActivite.annuler,
    ],
  );
}

Activite lireAlerte(Map<String, dynamic> a, DateTime maintenant) {
  final m = _m(a['medicament']), s = '${a['statut']}', expire = _d(a['expire_le']);
  final active = s == 'active' && (expire == null || expire.isAfter(maintenant));
  final pharmacie = _t(_m(a['pharmacie'])['nom']);
  final (statut, ton) = active
      ? ('Active', Teintes.cobalt)
      : switch (s) {
          'notifiee' => ('Médicament revenu', _vert),
          'annulee' => ('Arrêtée', Teintes.encreDouce),
          _ => ('Expirée', Teintes.encreDouce),
        };
  return Activite(
    genre: GenreActivite.alerte,
    source: a,
    titre: [?_t(m['nom']), ?_t(m['dosage'])].join(' ').trim().isEmpty ? 'Médicament' : [?_t(m['nom']), ?_t(m['dosage'])].join(' '),
    statut: statut,
    ton: ton,
    enCours: active,
    quand: s == 'notifiee' ? _quand(a['notifiee_le']) : (a['cree_le'] == null ? null : 'Créée ${_quand(a['cree_le'])}'),
    date: _d(s == 'notifiee' ? a['notifiee_le'] : a['cree_le']),
    lignes: [pharmacie ?? (a['rayon_km'] == null ? 'Toutes les pharmacies' : 'Pharmacies à moins de ${a['rayon_km']} km')],
    note: active && expire != null ? 'Suivi jusqu’au ${dateCourte(expire)}.' : null,
    actions: [if (active) ActionActivite.annuler, if (s == 'notifiee') ActionActivite.chercherAilleurs],
  );
}

/// Médecin, infirmier ou pharmacie déjà rencontré (cahier §10.2).
class Contact {
  const Contact({required this.id, required this.genre, required this.nom, required this.derniere, this.detail, this.adresse, this.telephone, this.whatsapp, this.position});
  final String id, nom;
  final GenreActivite genre;
  final DateTime derniere;
  final String? detail, adresse, telephone, whatsapp;
  final (double, double)? position;
}

/// Un contact compte seulement après un échange réel : rendez-vous confirmé ou terminé,
/// visite non annulée, réservation confirmée ou retirée.
List<Contact> contactsConnus(List<dynamic> rdv, List<dynamic> visites, List<dynamic> reservations) {
  final trouves = <String, Contact>{};
  void ajouter(Contact c) {
    final deja = trouves[c.id];
    if (deja == null || c.derniere.isAfter(deja.derniere)) trouves[c.id] = c;
  }

  for (final r in rdv.whereType<Map<dynamic, dynamic>>()) {
    final m = _m(r['medecin']), d = _d(r['debut']);
    if (d == null || m['id'] == null || !const ['confirme', 'termine'].contains(r['statut'])) continue;
    ajouter(Contact(id: '${m['id']}', genre: GenreActivite.rendezVous, nom: 'Dr ${nomPersonne(m)}', derniere: d, detail: _t(m['specialite']), adresse: _t(m['adresse']), telephone: _t(m['telephone']), whatsapp: _t(m['whatsapp']), position: _position(m)));
  }
  for (final v in visites.whereType<Map<dynamic, dynamic>>()) {
    final i = _m(v['infirmier']), d = _d(v['debut_prevu']);
    if (d == null || i['id'] == null || v['statut'] == 'annulee') continue;
    ajouter(Contact(id: '${i['id']}', genre: GenreActivite.soin, nom: nomPersonne(i), derniere: d, detail: 'Soins à domicile', telephone: _t(i['telephone']), whatsapp: _t(i['whatsapp'])));
  }
  for (final r in reservations.whereType<Map<dynamic, dynamic>>()) {
    final p = _m(r['pharmacie']), d = _d(r['cree_le']);
    if (d == null || p['id'] == null || !const ['confirmee', 'retiree'].contains(r['statut'])) continue;
    ajouter(Contact(id: '${p['id']}', genre: GenreActivite.reservation, nom: '${p['nom']}', derniere: d, detail: 'Pharmacie', adresse: _t(p['adresse']), telephone: _t(p['telephone']), position: _position(p)));
  }
  return trouves.values.toList()..sort((a, b) => b.derniere.compareTo(a.derniere));
}
