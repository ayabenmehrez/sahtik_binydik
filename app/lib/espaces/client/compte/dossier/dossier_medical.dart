import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../theme_profil.dart' show message;
import 'dossier_depot.dart';
import 'dossier_modeles.dart';
import 'fiche_urgence.dart';
import 'section_acces.dart';
import 'section_antecedents.dart';
import 'section_documents.dart';
import 'section_reperes.dart';

/// Dossier médical personnel : repères, antécédents, documents et accès des soignants.
class DossierMedical extends StatefulWidget {
  const DossierMedical({super.key, this.depot = const DossierDepot(), this.onModifie, this.nom});

  final DossierDepot depot;

  /// Nom du patient, repris sur la fiche d'urgence.
  final String? nom;

  /// Appelé après chaque enregistrement (l'accueil actualise le passeport).
  final VoidCallback? onModifie;

  @override
  State<DossierMedical> createState() => DossierMedicalState();
}

class DossierMedicalState extends State<DossierMedical> {
  DossierPatient? _dossier;
  List<Soignant>? _soignants;
  bool _consentement = false;
  int _lecture = 0;
  final _reperes = GlobalKey<SectionReperesState>();
  final _panneaux = List.generate(4, (_) => GlobalKey());

  /// Rubrique affichée : repères, antécédents, documents ou accès.
  int _onglet = 0;

  void _aller(int i) {
    setState(() => _onglet = i);
  }

  void _completer(ChampRepere c) {
    _aller(0);
    _reperes.currentState?.modifier(c);
  }

  @override
  void initState() {
    super.initState();
    recharger();
    _chargerSoignants();
  }

  Future<void> recharger() async {
    final n = ++_lecture;
    DossierPatient d;
    try {
      d = await widget.depot.lire();
    } catch (e) {
      debugPrint('Dossier : $e');
      d = const DossierPatient();
    }
    if (!mounted || n != _lecture) return;
    setState(() {
      _dossier = d;
      _consentement = _consentement || d.consentement;
    });
  }

  Future<void> _chargerSoignants() async {
    try {
      final l = await widget.depot.soignants();
      if (mounted) setState(() => _soignants = l);
    } catch (e) {
      debugPrint('Soignants : $e');
    }
  }

  /// Aucune donnée de santé n'est écrite avant l'accord du patient (cahier §2).
  Future<bool> _accord() async {
    if (_consentement) return true;
    final oui = await dialogueClient<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Vos données de santé'),
        content: const Text(
          'Pour enregistrer votre dossier, HealthConnect a besoin de votre accord pour traiter vos données de santé '
          '(loi tunisienne n° 2004-63). Seuls vous et les soignants que vous autorisez peuvent les lire.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Pas maintenant')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('J’accepte')),
        ],
      ),
    );
    if (oui != true) return false;
    await widget.depot.donnerConsentement();
    _consentement = true;
    return true;
  }

  Future<bool> _ecrire(Future<void> Function() action, String succes, {bool sante = true}) async {
    try {
      if (sante && !await _accord()) return false;
      await action();
      await recharger();
      widget.onModifie?.call();
      if (mounted) message(context, succes);
      return true;
    } catch (e) {
      debugPrint('Dossier : $e');
      if (mounted) message(context, e is DossierErreur ? e.message : 'Enregistrement impossible. Vérifiez votre connexion puis réessayez.');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _dossier;
    if (d == null) return const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()));
    final depot = widget.depot;
    final manquants = d.reperes?.manquants ?? const <ChampRepere>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.reperes != null || d.antecedents != null) ...[
        FicheUrgence(nom: widget.nom, reperes: d.reperes, antecedents: d.antecedents),
        const SizedBox(height: 16),
        if (manquants.isNotEmpty) ...[
          _Avancement(manquants: manquants, onChoisir: _completer),
          const SizedBox(height: 16),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (final (i, (icone, titre, nombre)) in [
              (Icons.monitor_heart_outlined, 'Repères', null),
              (Icons.history_edu_outlined, 'Antécédents', d.antecedents?.length),
              (Icons.folder_outlined, 'Documents', d.documents?.length),
              (Icons.lock_outline, 'Accès', d.acces?.length),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              ChoiceChip(
                selected: _onglet == i,
                showCheckmark: false,
                selectedColor: Teintes.glace,
                avatar: Icon(icone, size: 18, color: Teintes.cobalt),
                label: Text(nombre == null || nombre == 0 ? titre : '$titre ($nombre)', overflow: TextOverflow.visible),
                labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Teintes.encre),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                backgroundColor: Colors.white,
                side: const BorderSide(color: Teintes.filet),
                shape: const StadiumBorder(),
                onSelected: (_) => _aller(i),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 16),
      ],
      Offstage(offstage: _onglet != 0, child: _Panneau(
        key: _panneaux[0],
        titre: 'Repères médicaux',
        aide: 'Ce qu’un soignant demande en premier. Tout est facultatif et modifiable.',
        onReessayer: recharger,
        child: d.reperes == null
            ? null
            : SectionReperes(key: _reperes, reperes: d.reperes!, onEnregistrer: (r) => _ecrire(() => depot.enregistrerReperes(r), 'Repères enregistrés')),
      )),
      Offstage(offstage: _onglet != 1, child: _Panneau(
        key: _panneaux[1],
        titre: 'Antécédents',
        aide: 'Vos allergies sont aussi transmises à Sa7tik, sans votre identité, pour qu’il en tienne compte.',
        onReessayer: recharger,
        child: d.antecedents == null
            ? null
            : SectionAntecedents(
                antecedents: d.antecedents!,
                onEnregistrer: (a) => _ecrire(() => depot.enregistrerAntecedent(a), a.id == null ? 'Ajouté au dossier' : 'Dossier mis à jour'),
                onSupprimer: (a) => _ecrire(() => depot.supprimerAntecedent(a.id!), 'Supprimé du dossier', sante: false),
              ),
      )),
      Offstage(offstage: _onglet != 2, child: _Panneau(
        key: _panneaux[2],
        titre: 'Mes documents',
        aide: 'Stockage privé. Chaque lecture par un soignant est tracée.',
        onReessayer: recharger,
        child: d.documents == null
            ? null
            : SectionDocuments(
                documents: d.documents!,
                onDeposer: (o, c) => _ecrire(() => depot.deposer(o, c), 'Document déposé'),
                onSupprimer: (x) => _ecrire(() => depot.supprimerDocument(x.id), 'Document supprimé', sante: false),
                onLien: (x) => depot.lien(x.id),
                onMessage: (t) => message(context, t),
              ),
      )),
      Offstage(offstage: _onglet != 3, child: _Panneau(
        key: _panneaux[3],
        titre: 'Qui peut lire mon dossier',
        aide: 'Un médecin lit le dossier complet, un infirmier seulement l’essentiel pour le soin. Un pharmacien n’y a jamais accès.',
        onReessayer: recharger,
        child: d.acces == null
            ? null
            : SectionAcces(
                acces: d.acces!,
                lectures: d.lectures,
                soignants: _soignants,
                onRecharger: _chargerSoignants,
                onAccorder: (s, j) => _ecrire(() => depot.accorder(s, j), 'Accès ouvert à ${s.nom}'),
                onRevoquer: (a) => _ecrire(() => depot.revoquer(a.id), 'Accès retiré', sante: false),
              ),
      )),
    ]);
  }
}

/// Ce qui manque encore au dossier ; chaque élément ouvre sa saisie.
class _Avancement extends StatelessWidget {
  const _Avancement({required this.manquants, required this.onChoisir});
  final List<ChampRepere> manquants;
  final ValueChanged<ChampRepere> onChoisir;

  @override
  Widget build(BuildContext context) {
    final total = ChampRepere.values.length, faits = total - manquants.length;
    return Verre(
      marge: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(faits == 0 ? 'Commencez votre dossier' : 'Il reste ${manquants.length} repère${manquants.length > 1 ? 's' : ''} à remplir', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Teintes.encre))),
          Text('$faits sur $total', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.encreDouce)),
        ]),
        const SizedBox(height: 10),
        LinearProgressIndicator(value: faits / total, minHeight: 6, borderRadius: BorderRadius.circular(3), color: Teintes.cobalt, backgroundColor: const Color(0xFFDDE6F5)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in manquants)
            ActionChip(
              avatar: const Icon(Icons.add, size: 17, color: Teintes.cobalt),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              label: Text(m.titre, overflow: TextOverflow.visible),
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.cobalt),
              backgroundColor: Teintes.glace,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              onPressed: () => onChoisir(m),
            ),
        ]),
      ]),
    );
  }
}

class _Panneau extends StatelessWidget {
  const _Panneau({super.key, required this.titre, required this.aide, required this.child, required this.onReessayer});
  final String titre, aide;

  /// null = lecture impossible.
  final Widget? child;
  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) => Verre(
        marge: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 18 : 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(titre, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3, color: Teintes.encre))),
          const SizedBox(height: 4),
          Text(aide, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Teintes.encreDouce)),
          const SizedBox(height: 18),
          child ??
              Row(children: [
                const Expanded(child: Text('Lecture impossible pour le moment.')),
                OutlinedButton(onPressed: onReessayer, child: const Text('Réessayer')),
              ]),
        ]),
      );
}
