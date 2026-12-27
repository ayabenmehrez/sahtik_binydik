import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/appel_fonction.dart';
import '../commun_pro/fichiers_service.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/ui_auth.dart';

const _jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _mois = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];

String _date(DateTime d) => '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]} ${d.year}';
String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _dateHeure(DateTime d) => '${_date(d)} · ${_hm(d)}';

const _bucket = 'documents-patients';

/// (clé en base, libellé, icône)
const _champs = [
  ('motif', 'Motif de consultation', Icons.help_outline),
  ('symptomes', 'Symptômes', Icons.thermostat),
  ('diagnostic', 'Diagnostic', Icons.medical_services_outlined),
  ('traitement', 'Traitement', Icons.medication_outlined),
  ('recommandations', 'Recommandations', Icons.lightbulb_outline),
];

/// Ouvre le compte rendu d'une consultation terminée (cahier §6).
/// [consultationId] est null tant qu'aucun compte rendu n'a été enregistré.
Future<void> showCompteRendu(
  BuildContext context, {
  required String rdvId,
  required String clientId,
  required String patient,
  required DateTime debut,
  String? consultationId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false, // évite de perdre une saisie par un geste involontaire
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: _CompteRenduSheet(
          rdvId: rdvId,
          clientId: clientId,
          patient: patient,
          debut: debut,
          consultationId: consultationId,
        ),
      ),
    ),
  );
}

class _Doc {
  _Doc(this.id, this.chemin, this.mime, this.taille, this.cree);
  final String id;
  final String chemin;
  final String mime;
  final int taille;
  final DateTime cree;

  String get nom {
    final dernier = chemin.split('/').last;
    return dernier.replaceFirst(RegExp(r'^\d+_'), '');
  }

  bool get pdf => mime == 'application/pdf';
}

class _Version {
  _Version(this.numero, this.contenu, this.date, this.resume,
      {this.actuelle = false});
  final int numero;
  final Map<String, String> contenu;
  final DateTime date;
  final String resume;
  final bool actuelle;
}

String _taille(int o) {
  if (o < 1024) return '$o o';
  if (o < 1024 * 1024) return '${(o / 1024).round()} Ko';
  return '${(o / (1024 * 1024)).toStringAsFixed(1)} Mo';
}

String _resume(Map<String, String> avant, Map<String, String> apres) {
  final ajouts = <String>[], modifs = <String>[], retraits = <String>[];
  for (final c in _champs) {
    final a = (avant[c.$1] ?? '').trim();
    final b = (apres[c.$1] ?? '').trim();
    if (a == b) continue;
    if (a.isEmpty) {
      ajouts.add(c.$2);
    } else if (b.isEmpty) {
      retraits.add(c.$2);
    } else {
      modifs.add(c.$2);
    }
  }
  final p = <String>[];
  if (ajouts.isNotEmpty) p.add('Ajout : ${ajouts.join(', ')}');
  if (modifs.isNotEmpty) p.add('Modifié : ${modifs.join(', ')}');
  if (retraits.isNotEmpty) p.add('Retiré : ${retraits.join(', ')}');
  return p.isEmpty ? 'Aucun changement de contenu' : p.join(' · ');
}

String _messageErreur(Object e) {
  if (e is PostgrestException) {
    final m = e.message;
    if (m.contains('rendez_vous_invalide')) {
      return "Ce rendez-vous n'est pas une consultation terminée.";
    }
    if (e.code == '23505') {
      return 'Un compte rendu existe déjà pour ce rendez-vous. Fermez puis rouvrez cette fenêtre.';
    }
    if (e.code == '42501' || m.contains('row-level security')) {
      return 'Enregistrement refusé : ce compte rendu est finalisé. Utilisez « Modifier ».';
    }
    return m;
  }
  if (e is StorageException) return e.message;
  return 'Erreur réseau, réessayez.';
}

String _messageDocument(String code) {
  switch (code) {
    case 'chemin_invalide':
      return 'Chemin de fichier invalide.';
    case 'consultation_introuvable':
      return 'Compte rendu introuvable : enregistrez-le d\'abord.';
    case 'fichier_introuvable':
      return "Le fichier n'a pas été reçu par le serveur. Réessayez.";
    case 'type_invalide':
      return 'Format non accepté : PDF, JPG ou PNG uniquement.';
    case 'taille_invalide':
      return 'Fichier trop volumineux (10 Mo maximum).';
    case 'deja_enregistre':
      return 'Ce fichier est déjà joint.';
  }
  return 'Ajout refusé par le serveur (code : $code).';
}

class _CompteRenduSheet extends StatefulWidget {
  const _CompteRenduSheet({
    required this.rdvId,
    required this.clientId,
    required this.patient,
    required this.debut,
    required this.consultationId,
  });
  final String rdvId;
  final String clientId;
  final String patient;
  final DateTime debut;
  final String? consultationId;

  @override
  State<_CompteRenduSheet> createState() => _EtatCompteRendu();
}

class _EtatCompteRendu extends State<_CompteRenduSheet> {
  final _ctrl = {for (final c in _champs) c.$1: TextEditingController()};

  String? _id;
  String _statut = ''; // '' = pas encore enregistré, 'brouillon', 'finalisee'
  Map<String, String> _charge = {}; // contenu tel qu'enregistré en base
  List<Map<String, dynamic>> _historique = [];
  DateTime? _cree;
  List<_Doc> _docs = [];

  bool _edition = false; // modification d'un compte rendu finalisé
  bool _chargement = true;
  bool _enCours = false;
  bool _envoi = false;
  String? _erreur;
  String? _info;
  String? _erreurChargement;

  bool get _finalise => _statut == 'finalisee';
  bool get _editable => !_finalise || _edition;

  @override
  void initState() {
    super.initState();
    _id = widget.consultationId;
    _charger();
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String cle) => _ctrl[cle]!.text.trim();
  String? _tOuNull(String cle) => _t(cle).isEmpty ? null : _t(cle);

  bool get _modifie {
    for (final c in _champs) {
      if (_t(c.$1) != (_charge[c.$1] ?? '').trim()) return true;
    }
    return false;
  }

  Future<void> _charger() async {
    if (_id == null) {
      setState(() => _chargement = false);
      return;
    }
    try {
      final c = await supabase
          .from('consultation')
          .select('id, statut, motif, symptomes, diagnostic, traitement, '
              'recommandations, historique, cree_le')
          .eq('id', _id!)
          .single();
      final h = c['historique'];
      _statut = '${c['statut']}';
      _charge = {
        for (final ch in _champs) ch.$1: '${c[ch.$1] ?? ''}'.trim()
      };
      for (final ch in _champs) {
        _ctrl[ch.$1]!.text = _charge[ch.$1]!;
      }
      _historique = h is List
          ? [for (final e in h) Map<String, dynamic>.from(e as Map)]
          : [];
      _cree = DateTime.tryParse('${c['cree_le']}')?.toLocal();
      await _chargerDocs();
      if (mounted) {
        setState(() {
          _chargement = false;
          _edition = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          _erreurChargement = _messageErreur(e);
        });
      }
    }
  }

  Future<void> _chargerDocs() async {
    if (_id == null) return;
    final l = await supabase
        .from('document_patient')
        .select('id, chemin_storage, type_mime, taille_octets, cree_le')
        .eq('consultation_id', _id!)
        .order('cree_le');
    _docs = [
      for (final e in l)
        _Doc(
          '${e['id']}',
          '${e['chemin_storage']}',
          '${e['type_mime']}',
          (e['taille_octets'] as num).toInt(),
          DateTime.parse('${e['cree_le']}').toLocal(),
        )
    ];
  }

  Map<String, dynamic> get _donnees =>
      {for (final c in _champs) c.$1: _tOuNull(c.$1)};

  /// Enregistre le brouillon (création ou mise à jour). Lève en cas d'erreur.
  Future<void> _sauverBrouillon() async {
    final uid = supabase.auth.currentUser!.id;
    if (_id == null) {
      final r = await supabase
          .from('consultation')
          .insert({
            'medecin_id': uid,
            'client_id': widget.clientId,
            'rendez_vous_id': widget.rdvId,
            ..._donnees,
            'statut': 'brouillon',
          })
          .select('id')
          .single();
      _id = '${r['id']}';
      _statut = 'brouillon';
    } else {
      await supabase.from('consultation').update(_donnees).eq('id', _id!);
    }
    _charge = {for (final c in _champs) c.$1: _t(c.$1)};
  }

  Future<void> _enregistrerBrouillon() async {
    setState(() {
      _enCours = true;
      _erreur = null;
      _info = null;
    });
    try {
      await _sauverBrouillon();
      if (mounted) setState(() => _info = 'Brouillon enregistré.');
    } catch (e) {
      if (mounted) setState(() => _erreur = _messageErreur(e));
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _finaliser() async {
    if (_t('motif').isEmpty && _t('diagnostic').isEmpty && _t('traitement').isEmpty) {
      setState(() => _erreur =
          'Renseignez au moins le motif, le diagnostic ou le traitement.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finaliser le compte rendu ?'),
        content: const Text(
            'Vous pourrez encore le corriger ensuite : chaque version précédente est conservée dans l\'historique.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Finaliser'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _enCours = true;
      _erreur = null;
      _info = null;
    });
    try {
      await _sauverBrouillon();
      final rep = await appelerFonction(
          'finaliser_consultation', {'p_consultation_id': _id});
      final code = rep['code']?.toString();
      if (code == 'ok' || code == 'deja_finalisee') {
        await _charger();
        if (mounted) setState(() => _info = 'Compte rendu finalisé.');
      } else if (code == 'contenu_vide') {
        if (mounted) {
          setState(() => _erreur =
              'Renseignez au moins le motif, le diagnostic ou le traitement.');
        }
      } else if (mounted) {
        setState(() => _erreur = 'Finalisation refusée (code : $code).');
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = _messageErreur(e));
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _enregistrerModification() async {
    if (!_modifie) {
      setState(() {
        _erreur = null;
        _info = null;
        _edition = false;
      });
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
      _info = null;
    });
    final rep = await appelerFonction('modifier_consultation', {
      'p_consultation_id': _id,
      'p_motif': _tOuNull('motif'),
      'p_symptomes': _tOuNull('symptomes'),
      'p_diagnostic': _tOuNull('diagnostic'),
      'p_traitement': _tOuNull('traitement'),
      'p_recommandations': _tOuNull('recommandations'),
    });
    if (!mounted) return;
    if (rep['code'] == 'ok') {
      await _charger();
      if (mounted) setState(() => _info = 'Modification enregistrée. L\'ancienne version est conservée.');
    } else {
      setState(() => _erreur = rep['code'] == 'erreur'
          ? '${rep['message']}'
          : 'Modification refusée (code : ${rep['code']}).');
    }
    if (mounted) setState(() => _enCours = false);
  }

  void _annulerModification() {
    for (final c in _champs) {
      _ctrl[c.$1]!.text = _charge[c.$1] ?? '';
    }
    setState(() {
      _edition = false;
      _erreur = null;
      _info = null;
    });
  }

  Future<void> _fermer() async {
    if (_editable && _modifie) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Fermer sans enregistrer ?'),
          content: const Text('Vos dernières saisies seront perdues.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Continuer')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Pal.rouge),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  // ---------- Documents ----------

  String _nomSur(String nom) {
    var s = nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (s.length > 80) s = s.substring(s.length - 80);
    return s;
  }

  Future<void> _ajouterDocument() async {
    if (_id == null) {
      setState(() {
        _info = null;
        _erreur = "Enregistrez d'abord le brouillon pour pouvoir joindre un document.";
      });
      return;
    }
    FichierChoisi? f;
    try {
      f = await choisirFichier();
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e'.replaceFirst('Exception: ', ''));
      return;
    }
    if (f == null) return;
    if (f.octets.length > tailleMaxOctets) {
      setState(() => _erreur = 'Fichier trop volumineux (10 Mo maximum).');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
      _info = null;
    });
    final uid = supabase.auth.currentUser!.id;
    final chemin = '$uid/$_id/${DateTime.now().millisecondsSinceEpoch}_${_nomSur(f.nom)}';
    try {
      await supabase.storage.from(_bucket).uploadBinary(chemin, f.octets,
          fileOptions: FileOptions(contentType: f.mime));
      final rep = await appelerFonction('enregistrer_document',
          {'p_chemin': chemin, 'p_consultation_id': _id});
      if (rep['code'] == 'ok') {
        await _chargerDocs();
        if (mounted) setState(() => _info = 'Document ajouté.');
      } else {
        try {
          await supabase.storage.from(_bucket).remove([chemin]);
        } catch (_) {}
        if (mounted) {
          setState(() => _erreur = rep['code'] == 'erreur'
              ? '${rep['message']}'
              : _messageDocument('${rep['code']}'));
        }
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = _messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _ouvrirDocument(_Doc d) async {
    try {
      final r = await supabase.functions.invoke('lire-document', body: {'document_id': d.id});
      final data = r.data;
      final url = data is Map ? data['url']?.toString() : null;
      if (url == null) throw Exception('lien');
      final ok = await ouvrirLien(url);
      if (!ok && mounted) setState(() => _erreur = "Impossible d'ouvrir le document.");
    } on FunctionException catch (e) {
      final det = e.details;
      final code = det is Map ? '${det['code']}' : '';
      if (mounted) {
        setState(() => _erreur = code == 'acces_refuse'
            ? "Vous n'avez pas accès à ce document."
            : code == 'document_introuvable'
                ? 'Document introuvable.'
                : "Impossible d'ouvrir le document.");
      }
    } catch (_) {
      if (mounted) setState(() => _erreur = "Impossible d'ouvrir le document.");
    }
  }

  Future<void> _supprimerDocument(_Doc d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce document ?'),
        content: Text(d.nom),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Pal.rouge),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final rep = await appelerFonction('supprimer_document', {'p_document_id': d.id});
    if (!mounted) return;
    if (rep['code'] == 'ok') {
      final chemin = rep['chemin']?.toString();
      if (chemin != null) {
        try {
          await supabase.storage.from(_bucket).remove([chemin]);
        } catch (_) {}
      }
      try {
        await _chargerDocs();
      } catch (_) {}
      if (mounted) setState(() => _info = 'Document supprimé.');
    } else {
      setState(() => _erreur = 'Suppression impossible (code : ${rep['code']}).');
    }
  }

  // ---------- Versions ----------

  List<_Version> _versions() {
    if (_historique.isEmpty) return [];
    final contenus = <Map<String, String>>[
      for (final h in _historique)
        {for (final c in _champs) c.$1: '${h[c.$1] ?? ''}'.trim()},
      _charge,
    ];
    final dates = <DateTime>[
      _cree ?? DateTime.now(),
      for (final h in _historique)
        DateTime.tryParse('${h['modifie_le']}')?.toLocal() ?? DateTime.now(),
    ];
    final liste = <_Version>[];
    for (var k = 0; k < contenus.length; k++) {
      liste.add(_Version(
        k + 1,
        contenus[k],
        dates[k],
        k == 0 ? 'Version initiale' : _resume(contenus[k - 1], contenus[k]),
        actuelle: k == contenus.length - 1,
      ));
    }
    return liste.reversed.toList();
  }

  // ---------- Affichage ----------

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      height: MediaQuery.of(context).size.height * 0.92,
      decoration:
          BoxDecoration(color: Pal.fond, borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        const SizedBox(height: 12),
        Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: Pal.b1, borderRadius: BorderRadius.circular(4))),
        Expanded(child: _corps()),
      ]),
    );
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator(color: Pal.b4));
    }
    if (_erreurChargement != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44, color: Pal.b5),
            const SizedBox(height: 12),
            const Text('Impossible de charger le compte rendu.',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Pal.b8)),
            const SizedBox(height: 8),
            Text(_erreurChargement!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.gris)),
            const SizedBox(height: 16),
            Row(mainAxisSize: MainAxisSize.min, children: [
              OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
              const SizedBox(width: 10),
              FilledButton(
                  onPressed: () {
                    setState(() {
                      _chargement = true;
                      _erreurChargement = null;
                    });
                    _charger();
                  },
                  child: const Text('Réessayer')),
            ]),
          ]),
        ),
      );
    }

    final versions = _versions();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Apparition(rang: 0, child: _entete()),
        const SizedBox(height: 14),
        Apparition(
          rang: 1,
          child: const Bandeau(
              'Ce compte rendu est visible uniquement par vous. Le patient ne peut le consulter ni depuis HealthConnect ni via ses documents.'),
        ),
        if (_erreur != null) Bandeau(_erreur!, erreur: true),
        if (_info != null) Bandeau(_info!),
        Apparition(rang: 2, child: _formulaire()),
        Apparition(rang: 3, child: _actions()),
        const SizedBox(height: 18),
        Apparition(rang: 4, child: _blocDocuments()),
        if (versions.isNotEmpty) Apparition(rang: 5, child: _blocHistorique(versions)),
      ],
    );
  }

  Widget _entete() {
    final (texte, couleur, fond) = _statut == 'finalisee'
        ? ('Finalisé', Pal.b4, Pal.b0)
        : _statut == 'brouillon'
            ? ('Brouillon', Pal.orange, const Color(0xFFFBF1DC))
            : ('Nouveau', Pal.gris, const Color(0xFFE8EEF2));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Compte rendu de consultation',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
          const SizedBox(height: 4),
          Text('${widget.patient} · ${_dateHeure(widget.debut)}',
              style: const TextStyle(color: Pal.gris)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration:
                BoxDecoration(color: fond, borderRadius: BorderRadius.circular(10)),
            child: Text(texte,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: couleur)),
          ),
        ]),
      ),
      IconButton(
        tooltip: 'Fermer',
        icon: const Icon(Icons.close, color: Pal.gris),
        onPressed: _fermer,
      ),
    ]);
  }

  Widget _formulaire() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Pal.b0)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final c in _champs)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TextField(
              controller: _ctrl[c.$1],
              enabled: _editable && !_enCours,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(color: Pal.b8),
              onChanged: (_) => setState(() {}),
              decoration: decorationPro(c.$2, c.$3),
            ),
          ),
        Text(
            _cree == null
                ? 'La date et l\'heure sont enregistrées automatiquement à la première sauvegarde.'
                : 'Créé le ${_dateHeure(_cree!)}',
            style: const TextStyle(fontSize: 12, color: Pal.gris)),
      ]),
    );
  }

  Widget _actions() {
    if (_finalise && !_edition) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: OutlinedButton.icon(
          onPressed: () => setState(() {
            _edition = true;
            _erreur = null;
            _info = null;
          }),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Modifier le compte rendu'),
        ),
      );
    }
    if (_finalise && _edition) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(children: [
          BoutonPlein(
              texte: 'Enregistrer les modifications',
              chargement: _enCours,
              onTap: _enregistrerModification),
          const SizedBox(height: 8),
          TextButton(
              onPressed: _enCours ? null : _annulerModification,
              child: const Text('Annuler les modifications')),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(children: [
        BoutonPlein(
            texte: 'Finaliser le compte rendu',
            chargement: _enCours,
            onTap: _finaliser),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _enCours ? null : _enregistrerBrouillon,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Enregistrer le brouillon'),
        ),
      ]),
    );
  }

  Widget _bloc(String titre, IconData icone, List<Widget> enfants,
      {Widget? action}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Pal.b0)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icone, size: 20, color: Pal.b4),
          const SizedBox(width: 8),
          Expanded(
            child: Text(titre,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: Pal.b8)),
          ),
          if (action != null) action,
        ]),
        const SizedBox(height: 12),
        ...enfants,
      ]),
    );
  }

  Widget _blocDocuments() {
    return _bloc(
      'Documents joints',
      Icons.attach_file,
      [
        if (_docs.isEmpty)
          const Text(
              'Aucun document. Joignez des analyses, comptes rendus d\'examens ou radiographies (PDF, JPG ou PNG, 10 Mo maximum). Aucune ordonnance n\'est conservée.',
              style: TextStyle(color: Pal.gris, fontSize: 13)),
        for (final d in _docs)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
                color: Pal.fond, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Icon(d.pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                  color: d.pdf ? Pal.rouge : Pal.b4),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.nom,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, color: Pal.b8)),
                  Text('${_taille(d.taille)} · ${_dateHeure(d.cree)}',
                      style: const TextStyle(fontSize: 12, color: Pal.gris)),
                ]),
              ),
              IconButton(
                tooltip: 'Ouvrir',
                icon: const Icon(Icons.open_in_new, color: Pal.b5, size: 20),
                onPressed: () => _ouvrirDocument(d),
              ),
              IconButton(
                tooltip: 'Supprimer',
                icon: const Icon(Icons.delete_outline, color: Pal.gris, size: 20),
                onPressed: () => _supprimerDocument(d),
              ),
            ]),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: _envoi
              ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Pal.b4)),
                )
              : TextButton.icon(
                  onPressed: _ajouterDocument,
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter un document',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
        ),
        if (_id == null)
          const Text('Enregistrez d\'abord le brouillon pour joindre un document.',
              style: TextStyle(fontSize: 12, color: Pal.gris)),
      ],
    );
  }

  Widget _blocHistorique(List<_Version> versions) {
    return _bloc('Historique des versions', Icons.history, [
      for (final v in versions)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
              color: Pal.fond, borderRadius: BorderRadius.circular(14)),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: v.actuelle ? Pal.b4 : Pal.b0,
                child: Text('${v.numero}',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: v.actuelle ? Colors.white : Pal.b5)),
              ),
              title: Text(
                  v.actuelle ? 'Version ${v.numero} (actuelle)' : 'Version ${v.numero}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: Pal.b8)),
              subtitle: Text('${_dateHeure(v.date)}\n${v.resume}',
                  style: const TextStyle(fontSize: 12.5, color: Pal.gris)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final c in _champs)
                      if ((v.contenu[c.$1] ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.$2,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Pal.b5)),
                            Text(v.contenu[c.$1]!,
                                style: const TextStyle(color: Pal.b8)),
                          ]),
                        ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      const Text(
          'Chaque correction conserve l\'ancienne version, avec la date et l\'heure de modification.',
          style: TextStyle(fontSize: 12, color: Pal.gris)),
    ]);
  }
}