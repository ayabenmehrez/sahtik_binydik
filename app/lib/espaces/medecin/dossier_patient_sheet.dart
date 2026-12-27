import 'package:material_ui/material_ui.dart';
import '../commun_pro/acces_dossier.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/appel_fonction.dart';
import '../commun_pro/messages_rdv.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/regles_metier.dart';
import '../commun_pro/ui_auth.dart';

/// Ouvre le dossier d'un patient en lecture seule (cahier §5).
void showDossierPatient(BuildContext context,
    {required String clientId, required String nom}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: _DossierSheet(clientId: clientId, nom: nom),
      ),
    ),
  );
}

String _libelleType(String t) {
  switch (t) {
    case 'allergie':
      return 'Allergie';
    case 'traitement_en_cours':
      return 'Traitement en cours';
    case 'maladie_chronique':
      return 'Maladie chronique';
  }
  final s = t.replaceAll('_', ' ');
  return s.isEmpty ? 'Autre' : s[0].toUpperCase() + s.substring(1);
}

String? _age(String? iso) {
  if (iso == null || iso.length < 10) return null;
  final n = DateTime.tryParse(iso.substring(0, 10));
  if (n == null) return null;
  final now = DateTime.now();
  var a = now.year - n.year;
  if (now.month < n.month || (now.month == n.month && now.day < n.day)) a--;
  return '$a ans';
}

class _DossierSheet extends StatefulWidget {
  const _DossierSheet({required this.clientId, required this.nom});
  final String clientId;
  final String nom;

  @override
  State<_DossierSheet> createState() => _EtatDossier();
}

class _EtatDossier extends State<_DossierSheet> {
  late final Future<Map<String, dynamic>> _f = _charger();
  DateTime? _expire;

  Future<Map<String, dynamic>> _charger() async {
    final rep = await appelerFonction('lire_dossier_patient', {'p_client_id': widget.clientId});
    if (rep['code'] == 'erreur') throw Exception(messageRdv(rep));
    try {
      _expire = await expirationAccesDossier(widget.clientId, forcer: true);
    } catch (_) {
      _expire = null;
    }
    return rep;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      height: MediaQuery.of(context).size.height * 0.85,
      decoration:
          BoxDecoration(color: Pal.fond, borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        const SizedBox(height: 12),
        Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: Pal.b1, borderRadius: BorderRadius.circular(4))),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _f,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(color: Pal.b4));
              }
              if (snap.hasError) {
                final msg = '${snap.error}'.replaceFirst('Exception: ', '');
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                            color: Pal.b0, shape: BoxShape.circle),
                        child: const Icon(Icons.lock_outline, color: Pal.b5, size: 30),
                      ),
                      const SizedBox(height: 16),
                      Text('Dossier de ${widget.nom}',
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Pal.b8)),
                      const SizedBox(height: 10),
                      Bandeau(msg, erreur: true),
                    ]),
                  ),
                );
              }
              return _contenu(snap.data!);
            },
          ),
        ),
      ]),
    );
  }

  Widget _bloc(String titre, IconData icone, List<Widget> enfants, int rang) {
    return Apparition(
      rang: rang,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Pal.b0)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icone, size: 20, color: Pal.b4),
            const SizedBox(width: 8),
            Text(titre,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: Pal.b8)),
          ]),
          const SizedBox(height: 12),
          ...enfants,
        ]),
      ),
    );
  }

  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 130,
              child: Text(label,
                  style: const TextStyle(color: Pal.gris, fontSize: 13))),
          Expanded(
              child: Text(valeur,
                  style: const TextStyle(
                      color: Pal.b8, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _contenu(Map<String, dynamic> d) {
    final patient = (d['patient'] as Map?) ?? {};
    final dossier = d['dossier'] as Map?;
    final antecedents = (d['antecedents'] as List?) ?? [];
    final documents = (d['documents'] as List?) ?? [];
    final complet = d['niveau'] == 'dossier_complet';
    final nom = '${patient['prenom'] ?? ''} ${patient['nom'] ?? ''}'.trim();
    final age = _age(patient['date_naissance']?.toString());
    final sexe = patient['sexe']?.toString();
    final sexeTxt = sexe == 'F' ? 'Femme' : (sexe == 'M' ? 'Homme' : sexe);

    String? val(dynamic v, [String suffixe = '']) =>
        (v == null || v.toString().isEmpty) ? null : '$v$suffixe';

    final texteAcces = _expire != null
        ? "Accès valable jusqu'au ${dateAcces(_expire!)} ($joursAccesDossierApresVisite jours après votre dernier rendez-vous avec ce patient)."
        : "Accès valable $joursAccesDossierApresVisite jours après votre dernier rendez-vous avec ce patient.";

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Apparition(
          rang: 0,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nom.isEmpty ? widget.nom : nom,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800, color: Pal.b8)),
              const SizedBox(height: 4),
              Text([?age, ?sexeTxt].join(' · '),
                  style: const TextStyle(color: Pal.gris)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: Pal.b0, borderRadius: BorderRadius.circular(10)),
                  child: Text(complet ? 'Dossier complet' : 'Instructions de soin',
                      style: const TextStyle(
                          color: Pal.b5, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE8EEF2),
                      borderRadius: BorderRadius.circular(10)),
                  child: const Text('Lecture seule',
                      style: TextStyle(
                          color: Pal.gris, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ]),
            ]),
          ),
        ),
        Apparition(
          rang: 1,
          child: Bandeau(
              '$texteAcces Le patient peut le révoquer. Chaque consultation du dossier est tracée.'),
        ),
        if (dossier != null)
          _bloc('Informations médicales', Icons.monitor_heart_outlined, [
            _ligne('Groupe sanguin', val(dossier['groupe_sanguin']) ?? '—'),
            _ligne('Taille', val(dossier['taille_cm'], ' cm') ?? '—'),
            _ligne('Poids', val(dossier['poids_kg'], ' kg') ?? '—'),
            if (val(dossier['notes']) != null) _ligne('Notes', val(dossier['notes'])!),
          ], 2),
        _bloc('Antécédents', Icons.history_edu_outlined, [
          if (antecedents.isEmpty)
            const Text('Aucun antécédent renseigné.',
                style: TextStyle(color: Pal.gris)),
          for (final a in antecedents)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: Pal.b0, borderRadius: BorderRadius.circular(8)),
                  child: Text(_libelleType('${(a as Map)['type'] ?? ''}'),
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700, color: Pal.b5)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      '${a['libelle'] ?? ''}${a['notes'] != null && '${a['notes']}'.isNotEmpty ? '\n${a['notes']}' : ''}',
                      style: const TextStyle(color: Pal.b8)),
                ),
              ]),
            ),
        ], 3),
        if (complet)
          _bloc('Documents', Icons.folder_open_outlined, [
            Text(
                documents.isEmpty
                    ? 'Aucun document partagé.'
                    : '${documents.length} document(s) partagé(s). Ouverture des documents : bientôt disponible.',
                style: const TextStyle(color: Pal.gris)),
          ], 4),
      ],
    );
  }
}