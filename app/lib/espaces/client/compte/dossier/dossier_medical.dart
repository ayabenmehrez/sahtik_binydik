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
  const DossierMedical({super.key, this.depot = const DossierDepot(), this.onModifie});

  final DossierDepot depot;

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
    final oui = await showDialog<bool>(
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.reperes != null || d.antecedents != null) ...[
        FicheUrgence(reperes: d.reperes, antecedents: d.antecedents),
        const SizedBox(height: 16),
      ],
      _Panneau(
        titre: 'Repères médicaux',
        aide: 'Ce qu’un soignant demande en premier. Tout est facultatif et modifiable.',
        onReessayer: recharger,
        child: d.reperes == null
            ? null
            : SectionReperes(reperes: d.reperes!, onEnregistrer: (r) => _ecrire(() => depot.enregistrerReperes(r), 'Repères enregistrés')),
      ),
      const SizedBox(height: 16),
      _Panneau(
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
      ),
      const SizedBox(height: 16),
      _Panneau(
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
      ),
      const SizedBox(height: 16),
      _Panneau(
        titre: 'Qui peut lire mon dossier',
        aide: 'Un médecin lit le dossier complet, un infirmier seulement l’essentiel pour le soin. Un pharmacien n’y a jamais accès.',
        onReessayer: recharger,
        child: d.acces == null
            ? null
            : SectionAcces(
                acces: d.acces!,
                soignants: _soignants,
                onRecharger: _chargerSoignants,
                onAccorder: (s, j) => _ecrire(() => depot.accorder(s, j), 'Accès ouvert à ${s.nom}'),
                onRevoquer: (a) => _ecrire(() => depot.revoquer(a.id), 'Accès retiré', sante: false),
              ),
      ),
    ]);
  }
}

class _Panneau extends StatelessWidget {
  const _Panneau({required this.titre, required this.aide, required this.child, required this.onReessayer});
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
