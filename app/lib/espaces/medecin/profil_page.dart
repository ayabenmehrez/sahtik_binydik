import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/profil_medecin_service.dart';
import '../commun_pro/ui_auth.dart';

import '../commun_pro/avatar_service.dart';

final _reTel = RegExp(r'^(\+216)?\d{8}$');

String _telNormalise(String s) {
  final t = s.replaceAll(RegExp(r'\s'), '');
  return t.startsWith('+216') ? t : '+216$t';
}

String _sansIndicatif(String? s) => (s ?? '').replaceFirst('+216', '');

String _initiales(String prenom, String nom) {
  final a = prenom.isEmpty ? '' : prenom[0];
  final b = nom.isEmpty ? '' : nom[0];
  final r = (a + b).toUpperCase();
  return r.isEmpty ? '?' : r;
}

const _durees = [10, 15, 20, 30, 45, 60];

/// Page « Profil » du médecin (cahier §3.1 et §2.2).
class PageProfil extends StatefulWidget {
  const PageProfil({super.key});

  @override
  State<PageProfil> createState() => _EtatProfil();
}

class _EtatProfil extends State<PageProfil> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _cle = GlobalKey<FormState>();
  final _tel = TextEditingController();
  final _wa = TextEditingController();
  final _adresse = TextEditingController();
  final _lat = TextEditingController();
  final _lon = TextEditingController();
  final _presentation = TextEditingController();

  ProfilMedecin? _p;
  List<Specialite> _specialites = [];
  List<Qualification> _quals = [];
  String? _specialiteId;
  int _duree = 30;
  bool _cnam = false;
  bool _tpe = false;
  bool _pmr = false;
  bool _waIdentique = true;
  bool _recoit = true;

  bool _chargement = true;
  String? _erreurChargement;
  bool _enregistrement = false;
  String? _erreurForm;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    for (final c in [_tel, _wa, _adresse, _lat, _lon, _presentation]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreurChargement = null;
    });
    try {
      final r = await Future.wait([
        lireProfilMedecin(),
        lireSpecialites(),
        lireQualifications(),
      ]);
      final p = r[0] as ProfilMedecin;
      if (!mounted) return;
      setState(() {
        _p = p;
        _specialites = r[1] as List<Specialite>;
        _quals = r[2] as List<Qualification>;
        _remplir(p);
        _chargement = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _chargement = false;
          _erreurChargement = '$e';
        });
      }
    }
  }

  void _remplir(ProfilMedecin p) {
    _tel.text = _sansIndicatif(p.telephone);
    _waIdentique = p.whatsapp == null || p.whatsapp == p.telephone;
    _wa.text = _waIdentique ? '' : _sansIndicatif(p.whatsapp);
    _recoit = p.adresse != null;
    _adresse.text = p.adresse ?? '';
    _lat.text = p.latitude?.toString() ?? '';
    _lon.text = p.longitude?.toString() ?? '';
    _presentation.text = p.presentation ?? '';
    _specialiteId = p.specialiteId;
    _duree = p.dureeMin;
    _cnam = p.cnam;
    _tpe = p.tpe;
    _pmr = p.pmr;
  }

  void _message(String t, {bool erreur = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t),
      behavior: SnackBarBehavior.floating,
      backgroundColor: erreur ? Pal.rouge : null,
    ));
  }

  double? _nombre(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  String? _validerCoord(String? v, {required bool latitude}) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final n = _nombre(t);
    if (n == null) return 'Nombre invalide';
    final max = latitude ? 90 : 180;
    if (n < -max || n > max) return 'Entre -$max et $max';
    return null;
  }

  Future<void> _enregistrer() async {
    if (!_cle.currentState!.validate()) return;
    final latTxt = _lat.text.trim();
    final lonTxt = _lon.text.trim();
    if (_recoit && (latTxt.isEmpty != lonTxt.isEmpty)) {
      setState(() => _erreurForm =
          'Renseignez la latitude et la longitude ensemble, ou aucune des deux.');
      return;
    }
    setState(() {
      _enregistrement = true;
      _erreurForm = null;
    });
    try {
      final tel = _telNormalise(_tel.text);
      await enregistrerProfilMedecin(
        telephone: tel,
        whatsapp: _waIdentique ? tel : _telNormalise(_wa.text),
        specialiteId: _specialiteId,
        adresse: _recoit ? _adresse.text.trim() : null,
        latitude: (_recoit && latTxt.isNotEmpty) ? _nombre(latTxt) : null,
        longitude: (_recoit && lonTxt.isNotEmpty) ? _nombre(lonTxt) : null,
        presentation:
            _presentation.text.trim().isEmpty ? null : _presentation.text.trim(),
        dureeMin: _duree,
        cnam: _cnam,
        tpe: _tpe,
        pmr: _pmr,
      );
      final p = await lireProfilMedecin();
      if (!mounted) return;
      setState(() {
        _p = p;
        _remplir(p);
      });
      _message('Profil enregistré.');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _erreurForm = e.message);
    } catch (_) {
      if (mounted) setState(() => _erreurForm = 'Erreur réseau, réessayez.');
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  // ---------- Qualifications ----------

  void _ouvrirQualification({Qualification? q}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: _FormQualification(
              existante: q,
              onSave: (intitule, etab, annee) async {
                try {
                  if (q == null) {
                    await ajouterQualification(intitule, etab, annee);
                  } else {
                    await modifierQualification(q.id, intitule, etab, annee);
                  }
                  final l = await lireQualifications();
                  if (mounted) setState(() => _quals = l);
                  return null;
                } on PostgrestException catch (e) {
                  return e.message;
                } catch (_) {
                  return 'Erreur réseau, réessayez.';
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _supprimerQualification(Qualification q) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette qualification ?'),
        content: Text(q.intitule),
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
    try {
      await supprimerQualification(q.id);
      final l = await lireQualifications();
      if (mounted) setState(() => _quals = l);
    } on PostgrestException catch (e) {
      if (mounted) _message(e.message, erreur: true);
    } catch (_) {
      if (mounted) _message('Erreur réseau, réessayez.', erreur: true);
    }
  }

  // ---------- Compte ----------

  void _ouvrirMotDePasse() {
    showDialog<void>(
      context: context,
      builder: (ctx) => const _DialogMotDePasse(),
    );
  }

  Future<void> _deconnecter() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await supabase.auth.signOut();
  }

  // ---------- Affichage ----------

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(color: Pal.fond, child: _corps());
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator(color: Pal.b4));
    }
    final p = _p;
    if (_erreurChargement != null || p == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44, color: Pal.b5),
            const SizedBox(height: 12),
            const Text('Impossible de charger votre profil.',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Pal.b8)),
            const SizedBox(height: 8),
            Text(_erreurChargement ?? 'Profil introuvable.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.gris)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _charger, child: const Text('Réessayer')),
          ]),
        ),
      );
    }

    return RefreshIndicator(
      color: Pal.b4,
      onRefresh: _charger,
      child: ListView(
        physics:
            const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _cle,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Apparition(rang: 0, child: _entete(p)),
                  const SizedBox(height: 16),
                  Apparition(rang: 1, child: _blocInfos()),
                  Apparition(rang: 2, child: _blocCabinet()),
                  Apparition(rang: 3, child: _blocComplement(p)),
                  if (_erreurForm != null) Bandeau(_erreurForm!, erreur: true),
                  Apparition(
                    rang: 4,
                    child: BoutonPlein(
                        texte: 'Enregistrer les modifications',
                        chargement: _enregistrement,
                        onTap: _enregistrer),
                  ),
                  const SizedBox(height: 22),
                  Apparition(rang: 5, child: _blocQualifications()),
                  Apparition(rang: 6, child: _blocCompte()),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entete(ProfilMedecin p) {
    final spec = _specialites
        .where((s) => s.id == _specialiteId)
        .map((s) => s.nom)
        .firstOrNull;
    Widget badge(IconData i, String t) => Container(
          margin: const EdgeInsets.only(right: 8, top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 15, color: Colors.white),
            const SizedBox(width: 5),
            Text(t,
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Pal.b4, Pal.b6],
          ),
        ),
        child: Stack(children: [
          const Positioned(
              right: -30,
              top: -30,
              child: Flottant(taille: 130, couleur: Color(0x14FFFFFF))),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AvatarProfil(
  initiales: _initiales(p.prenom, p.nom),
  rayon: 34,
  fond: Colors.white,
  couleurTexte: Pal.b5,
),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dr ${p.prenom} ${p.nom}'.trim(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800)),
                if (p.email != null)
                  Text(p.email!, style: const TextStyle(color: Pal.b0)),
                Wrap(children: [
                  if (spec != null) badge(Icons.medical_services_outlined, spec),
                  if (p.identiteVerifiee) badge(Icons.verified_outlined, 'Identité vérifiée'),
                ]),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _bloc(String titre, IconData icone, List<Widget> enfants) {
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
          Text(titre,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: Pal.b8)),
        ]),
        const SizedBox(height: 14),
        ...enfants,
      ]),
    );
  }

  Widget _interrupteur(String titre, String? sous, bool valeur,
      ValueChanged<bool> onChanged, IconData icone) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
          color: Pal.fond,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Pal.b0)),
      child: Row(children: [
        Icon(icone, color: Pal.b4, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.b8)),
            if (sous != null)
              Text(sous, style: const TextStyle(fontSize: 12, color: Pal.gris)),
          ]),
        ),
        Switch(
          value: valeur,
          onChanged: onChanged,
          activeTrackColor: Pal.b4,
          activeThumbColor: Colors.white,
        ),
      ]),
    );
  }

  String? _validerTel(String? v) =>
      _reTel.hasMatch((v ?? '').replaceAll(RegExp(r'\s'), ''))
          ? null
          : 'Numéro tunisien invalide (8 chiffres)';

  Widget _blocInfos() {
    return _bloc('Informations professionnelles', Icons.person_outline, [
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Pal.fond,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Pal.b0)),
        child: const Row(children: [
          Icon(Icons.lock_outline, color: Pal.gris, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
                'Nom et prénom vérifiés : non modifiables ici. Changement par l\'équipe, sur justificatif.',
                style: TextStyle(fontSize: 12.5, color: Pal.gris)),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: DropdownButtonFormField<String>(
          initialValue: _specialites.any((s) => s.id == _specialiteId)
              ? _specialiteId
              : null,
          isExpanded: true,
          decoration:
              decorationPro('Spécialité médicale', Icons.medical_services_outlined),
          items: [
            for (final s in _specialites)
              DropdownMenuItem(value: s.id, child: Text(s.nom)),
          ],
          onChanged: (v) => setState(() => _specialiteId = v),
          validator: (v) => v == null ? 'Choisissez une spécialité' : null,
        ),
      ),
      ChampPro(
        controleur: _tel,
        libelle: 'Numéro de téléphone (+216)',
        icone: Icons.phone_outlined,
        type: TextInputType.phone,
        validateur: _validerTel,
      ),
      _interrupteur('WhatsApp identique au téléphone', null, _waIdentique,
          (v) => setState(() => _waIdentique = v), Icons.chat_outlined),
      if (!_waIdentique)
        ChampPro(
          controleur: _wa,
          libelle: 'Numéro WhatsApp (+216)',
          icone: Icons.chat_outlined,
          type: TextInputType.phone,
          validateur: _validerTel,
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: _presentation,
          maxLines: 4,
          maxLength: 600,
          style: const TextStyle(color: Pal.b8),
          decoration: decorationPro('Présentation (facultatif)', Icons.notes,
              aide: 'Visible par les patients.'),
        ),
      ),
      const Text('Durée d\'une consultation',
          style: TextStyle(fontWeight: FontWeight.w700, color: Pal.b7)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in {..._durees, _duree}.toList()..sort())
          ChoiceChip(
            label: Text('$d min'),
            selected: _duree == d,
            selectedColor: Pal.b4,
            labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: _duree == d ? Colors.white : Pal.b6),
            showCheckmark: false,
            onSelected: (_) => setState(() => _duree = d),
          ),
      ]),
      const SizedBox(height: 8),
      const Text(
          'Cette durée fixe vos créneaux de rendez-vous. Les rendez-vous déjà pris ne changent pas.',
          style: TextStyle(fontSize: 12, color: Pal.gris)),
    ]);
  }

  Widget _blocCabinet() {
    return _bloc('Cabinet', Icons.local_hospital_outlined, [
      _interrupteur('Je reçois des patients au cabinet', null, _recoit,
          (v) => setState(() => _recoit = v), Icons.meeting_room_outlined),
      if (_recoit) ...[
        ChampPro(
          controleur: _adresse,
          libelle: 'Adresse du cabinet',
          icone: Icons.place_outlined,
          validateur: (v) =>
              (v == null || v.trim().isEmpty) ? 'Adresse obligatoire' : null,
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: ChampPro(
              controleur: _lat,
              libelle: 'Latitude',
              icone: Icons.my_location,
              type: const TextInputType.numberWithOptions(decimal: true, signed: true),
              formats: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
              validateur: (v) => _validerCoord(v, latitude: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChampPro(
              controleur: _lon,
              libelle: 'Longitude',
              icone: Icons.explore_outlined,
              type: const TextInputType.numberWithOptions(decimal: true, signed: true),
              formats: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
              validateur: (v) => _validerCoord(v, latitude: false),
            ),
          ),
        ]),
        const Text(
            'Position GPS facultative : elle permet d\'afficher votre cabinet sur la carte. Saisie manuelle pour l\'instant (clic droit sur votre cabinet dans une carte en ligne pour copier les coordonnées). La sélection sur carte viendra plus tard.',
            style: TextStyle(fontSize: 12, color: Pal.gris)),
      ] else
        const Text(
            'Sans cabinet, votre adresse et votre position sont effacées de votre profil à l\'enregistrement.',
            style: TextStyle(fontSize: 12, color: Pal.gris)),
    ]);
  }

  Widget _blocComplement(ProfilMedecin p) {
    return _bloc('Informations complémentaires', Icons.tune, [
      _interrupteur('Accepte la CNAM', null, _cnam,
          (v) => setState(() => _cnam = v), Icons.verified_user_outlined),
      _interrupteur('Dispose d\'un TPE', 'Paiement par carte', _tpe,
          (v) => setState(() => _tpe = v), Icons.credit_card),
      _interrupteur('Cabinet accessible PMR', 'Personnes à mobilité réduite', _pmr,
          (v) => setState(() => _pmr = v), Icons.accessible),
      Bandeau(
          'Patients sans rendez-vous : ${p.sansRdv ? 'acceptés' : 'non acceptés'}. Cette information est déduite de vos plages « sans rendez-vous » dans Disponibilités.'),
    ]);
  }

  Widget _blocQualifications() {
    return _bloc('Qualifications', Icons.workspace_premium_outlined, [
      if (_quals.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('Aucune qualification renseignée.',
              style: TextStyle(color: Pal.gris)),
        ),
      for (final q in _quals)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
              color: Pal.fond, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.school_outlined, color: Pal.b4),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(q.intitule,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Pal.b8)),
                Text(
                    [
                      if (q.etablissement != null) q.etablissement!,
                      if (q.annee != null) '${q.annee}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12.5, color: Pal.gris)),
              ]),
            ),
            IconButton(
              tooltip: 'Modifier',
              icon: const Icon(Icons.edit_outlined, color: Pal.b5, size: 20),
              onPressed: () => _ouvrirQualification(q: q),
            ),
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline, color: Pal.gris, size: 20),
              onPressed: () => _supprimerQualification(q),
            ),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _ouvrirQualification(),
          icon: const Icon(Icons.add),
          label: const Text('Ajouter une qualification',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
    ]);
  }

  Widget _blocCompte() {
    return _bloc('Compte', Icons.manage_accounts_outlined, [
    ListTile(
  contentPadding: EdgeInsets.zero,
  leading: const Icon(
    Icons.photo_camera_outlined,
    color: Pal.gris,
  ),
  title: const Text('Photo de profil'),
  subtitle: const Text(
    'Ajouter, modifier ou supprimer votre photo.',
  ),
  trailing: const Icon(
    Icons.chevron_right,
    color: Pal.gris,
  ),
  onTap: () => ouvrirChoixPhoto(context),
),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.lock_reset, color: Pal.b4),
        title: const Text('Changer le mot de passe'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _ouvrirMotDePasse,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.logout, color: Pal.rouge),
        title: const Text('Se déconnecter',
            style: TextStyle(color: Pal.rouge, fontWeight: FontWeight.w700)),
        onTap: _deconnecter,
      ),
    ]);
  }
}

/// Formulaire d'ajout / modification d'une qualification.
class _FormQualification extends StatefulWidget {
  const _FormQualification({required this.existante, required this.onSave});
  final Qualification? existante;
  final Future<String?> Function(String intitule, String? etablissement, int? annee)
      onSave;

  @override
  State<_FormQualification> createState() => _EtatFormQualification();
}

class _EtatFormQualification extends State<_FormQualification> {
  final _cle = GlobalKey<FormState>();
  late final _intitule = TextEditingController(text: widget.existante?.intitule);
  late final _etab = TextEditingController(text: widget.existante?.etablissement);
  late final _annee =
      TextEditingController(text: widget.existante?.annee?.toString() ?? '');
  String? _erreur;
  bool _enCours = false;

  @override
  void dispose() {
    _intitule.dispose();
    _etab.dispose();
    _annee.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    final etab = _etab.text.trim();
    final e = await widget.onSave(_intitule.text.trim(), etab.isEmpty ? null : etab,
        _annee.text.trim().isEmpty ? null : int.parse(_annee.text.trim()));
    if (!mounted) return;
    if (e == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _erreur = e;
        _enCours = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.existante != null;
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration:
          BoxDecoration(color: Pal.fond, borderRadius: BorderRadius.circular(28)),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Form(
            key: _cle,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                            color: Pal.b1, borderRadius: BorderRadius.circular(4))),
                  ),
                  const SizedBox(height: 16),
                  Text(edition ? 'Modifier la qualification' : 'Nouvelle qualification',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
                  const SizedBox(height: 16),
                  ChampPro(
                    controleur: _intitule,
                    libelle: 'Intitulé (diplôme, DU, formation…)',
                    icone: Icons.school_outlined,
                    validateur: (v) => (v == null || v.trim().isEmpty)
                        ? 'Intitulé obligatoire'
                        : null,
                  ),
                  ChampPro(
                    controleur: _etab,
                    libelle: 'Établissement (facultatif)',
                    icone: Icons.account_balance_outlined,
                  ),
                  ChampPro(
                    controleur: _annee,
                    libelle: 'Année (facultatif)',
                    icone: Icons.event_outlined,
                    type: TextInputType.number,
                    maxLongueur: 4,
                    formats: [FilteringTextInputFormatter.digitsOnly],
                    validateur: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return null;
                      final n = int.tryParse(t);
                      if (n == null || n < 1950 || n > DateTime.now().year) {
                        return 'Année entre 1950 et ${DateTime.now().year}';
                      }
                      return null;
                    },
                  ),
                  if (_erreur != null) Bandeau(_erreur!, erreur: true),
                  BoutonPlein(
                      texte: 'Enregistrer', chargement: _enCours, onTap: _valider),
                ]),
          ),
        ),
      ),
    );
  }
}

/// Fenêtre de changement de mot de passe (Supabase Auth).
class _DialogMotDePasse extends StatefulWidget {
  const _DialogMotDePasse();

  @override
  State<_DialogMotDePasse> createState() => _EtatDialogMdp();
}

class _EtatDialogMdp extends State<_DialogMotDePasse> {
  final _cle = GlobalKey<FormState>();
  final _mdp = TextEditingController();
  final _mdp2 = TextEditingController();
  bool _voir = false;
  bool _enCours = false;
  String? _erreur;

  @override
  void dispose() {
    _mdp.dispose();
    _mdp2.dispose();
    super.dispose();
  }

  String _traduire(String m) {
    final t = m.toLowerCase();
    if (t.contains('different')) {
      return 'Le nouveau mot de passe doit être différent de l\'ancien.';
    }
    if (t.contains('at least') || t.contains('weak')) {
      return 'Mot de passe trop faible : utilisez au moins 8 caractères variés.';
    }
    if (t.contains('reauth')) {
      return 'Reconnectez-vous puis réessayez (sécurité).';
    }
    return m;
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await supabase.auth.updateUser(UserAttributes(password: _mdp.text));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Mot de passe modifié.'),
          behavior: SnackBarBehavior.floating));
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _erreur = _traduire(e.message);
          _enCours = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _erreur = 'Erreur réseau, réessayez.';
          _enCours = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Changer le mot de passe'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _cle,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ChampPro(
              controleur: _mdp,
              libelle: 'Nouveau mot de passe',
              icone: Icons.lock_outline,
              cache: !_voir,
              suffixe: IconButton(
                icon: Icon(_voir ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _voir = !_voir),
              ),
              validateur: (v) => (v ?? '').length < 8 ? 'Au moins 8 caractères' : null,
            ),
            ChampPro(
              controleur: _mdp2,
              libelle: 'Confirmer le mot de passe',
              icone: Icons.lock_outline,
              cache: !_voir,
              validateur: (v) => v != _mdp.text ? 'Les mots de passe diffèrent' : null,
            ),
            if (_erreur != null) Bandeau(_erreur!, erreur: true),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _enCours ? null : () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
          onPressed: _enCours ? null : _valider,
          child: _enCours
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Modifier'),
        ),
      ],
    );
  }
}