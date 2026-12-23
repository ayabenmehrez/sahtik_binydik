import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../accueil/donnees_accueil.dart';
import '../accueil/mascotte.dart';
import '../accueil/passeport_sante.dart' show AvatarProgression;
import '../accueil/style_accueil.dart';
import '../pharmacies/explorer_style.dart' show lancer;
import 'dossier/dossier_depot.dart';
import 'dossier/dossier_medical.dart';
import 'pages_profil.dart';
import 'theme_profil.dart';

/// Dernière page du menu : identité du compte et dossier médical personnel.
class PageProfil extends StatefulWidget {
  const PageProfil({super.key, this.donnees = const DonneesAccueil(), this.onModifie, this.depot = const DossierDepot()});

  /// Données de l'accueil : avancement, rendez-vous et alertes.
  final DonneesAccueil donnees;

  /// Appelé quand le profil ou le dossier change.
  final VoidCallback? onModifie;
  final DossierDepot depot;

  @override
  State<PageProfil> createState() => _PageProfilState();
}

class _PageProfilState extends State<PageProfil> {
  final _dossier = GlobalKey<DossierMedicalState>();
  Map<String, dynamic>? _profil;
  bool _envoiPhoto = false;

  /// Sur téléphone : false = dossier médical, true = compte et activités.
  bool _compte = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final p = await db.from('profiles').select('nom, prenom, telephone, avatar_url').eq('id', db.auth.currentUser!.id).maybeSingle();
      if (mounted) setState(() => _profil = p);
    } catch (e) {
      debugPrint('Lecture du profil : $e');
    }
  }

  Future<void> _ouvrir(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    await _charger();
    widget.onModifie?.call();
  }

  Future<void> _changerPhoto() async {
    if (_envoiPhoto) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 80,
      );
      if (image == null || !mounted) return;
      setState(() => _envoiPhoto = true);

      final octets = await image.readAsBytes();
      final type = image.mimeType ??
          (image.name.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg');
      final extension = type == 'image/png' ? 'png' : 'jpg';
      final uid = db.auth.currentUser!.id;
      final nom = '${DateTime.now().microsecondsSinceEpoch}.$extension';
      final stockage = db.storage.from('avatars');

      await stockage.uploadBinary(
        '$uid/$nom',
        octets,
        fileOptions: FileOptions(contentType: type),
      );
      await db
          .from('profiles')
          .update({'avatar_url': stockage.getPublicUrl('$uid/$nom')})
          .eq('id', uid);

      // Supprime les anciennes photos.
      try {
        final anciennes = (await stockage.list(path: uid))
            .where((f) => f.name != nom)
            .map((f) => '$uid/${f.name}')
            .toList();
        if (anciennes.isNotEmpty) await stockage.remove(anciennes);
      } catch (e) {
        debugPrint('Nettoyage des photos : $e');
      }

      await _charger();
      widget.onModifie?.call();
      if (mounted) message(context, 'Photo mise à jour');
    } catch (e) {
      debugPrint('Photo : $e');
      if (mounted) message(context, "Impossible d'envoyer la photo.");
    } finally {
      if (mounted) setState(() => _envoiPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 940;
        final dossier = DossierMedical(key: _dossier, depot: widget.depot, nom: _nomComplet, onModifie: widget.onModifie);
        final Widget contenu;
        if (large) {
          contenu = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 340, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_identite(vertical: true), const SizedBox(height: 16), ..._menu()])),
            const SizedBox(width: 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Mon dossier médical', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.4, color: Teintes.encre)),
                const SizedBox(height: 4),
                const Text('Vos informations de santé, rangées par rubrique.', style: TextStyle(fontSize: 14, color: Teintes.encreDouce)),
                const SizedBox(height: 16),
                dossier,
              ]),
            ),
          ]);
        } else {
          contenu = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _identite(),
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(0, 46),
                backgroundColor: Colors.white,
                foregroundColor: Teintes.encre,
                selectedBackgroundColor: Teintes.cobalt,
                selectedForegroundColor: Colors.white,
                side: const BorderSide(color: Teintes.filet),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: Theme.of(context).textTheme.titleSmall?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('Dossier médical')),
                ButtonSegment(value: true, label: Text('Mon compte')),
              ],
              selected: {_compte},
              onSelectionChanged: (s) => setState(() => _compte = s.first),
            ),
            const SizedBox(height: 14),
            // Le dossier reste en place : une saisie en cours survit au changement d'onglet
            Offstage(offstage: _compte, child: ExcludeFocus(excluding: _compte, child: dossier)),
            if (_compte) ..._menu(),
          ]);
        }
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: large ? 1240 : 760),
            child: RefreshIndicator(
              onRefresh: () async {
                await (_charger(), _dossier.currentState?.recharger() ?? Future<void>.value()).wait;
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(large ? 24 : 14, large ? 4 : 12, large ? 24 : 14, 28),
                child: contenu,
              ),
            ),
          ),
        );
      });

  String get _nomComplet => '${_profil?['prenom'] ?? ''} ${_profil?['nom'] ?? ''}'.trim();

  /// Carte d'identité bleue, avec le robot en compagnon.
  Widget _identite({bool vertical = false}) {
    final telephone = '${_profil?['telephone'] ?? ''}'.trim();
    final sansPhoto = _profil != null && '${_profil?['avatar_url'] ?? ''}'.isEmpty;
    final progression = widget.donnees.progression;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Teintes.cobalt, Teintes.cobaltFonce]),
        boxShadow: const [BoxShadow(color: Color(0x400A2A66), blurRadius: 28, offset: Offset(0, 14))],
      ),
      child: Stack(children: [
        const Positioned(right: -50, top: -50, child: CircleAvatar(radius: 95, backgroundColor: Color(0x14FFFFFF))),
        const Positioned(right: 6, top: 10, child: MascotteSa7tik(pose: PoseSa7tik.salut, hauteur: 104)),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: _avatar(vertical ? 104 : 80),
            ),
            const SizedBox(height: 14),
            Text(_nomComplet.isEmpty ? 'Mon compte' : _nomComplet, style: const TextStyle(fontSize: 23, height: 1.15, fontWeight: FontWeight.w800, color: Colors.white)),
            if (telephone.isNotEmpty) Text(telephone, style: const TextStyle(fontSize: 14, color: Color(0xFFCFDDF8))),
            if (db.auth.currentUser?.email case final email?) Text(email, style: const TextStyle(fontSize: 13, color: Color(0xFFCFDDF8))),
            if (progression != null) ...[
              const SizedBox(height: 14),
              Text('Passeport santé rempli à $progression %', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: progression / 100, minHeight: 7, borderRadius: BorderRadius.circular(8), backgroundColor: const Color(0x33FFFFFF), color: const Color(0xFF6FE3F0)),
            ],
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Teintes.cobalt),
                onPressed: _modifier,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Modifier mes informations'),
              ),
              if (sansPhoto) TextButton(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: _changerPhoto, child: const Text('Ajouter une photo')),
            ]),
          ]),
        ),
      ]),
    );
  }

  void _modifier() => _ouvrir(const PageModifierProfil());

  Widget _tuile(IconData icone, Color couleur, String titre, String detail, VoidCallback onTap) => Material(
        color: Color.alphaBlend(couleur.withValues(alpha: .06), Colors.white),
        elevation: 2,
        shadowColor: couleur.withValues(alpha: .25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: couleur.withValues(alpha: .22))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 20, backgroundColor: couleur, child: Icon(icone, color: Colors.white, size: 21)),
              const SizedBox(height: 12),
              Text(titre, style: const TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w800, color: Teintes.encre)),
              const SizedBox(height: 4),
              Text(detail, style: const TextStyle(fontSize: 12, height: 1.3, color: Teintes.encreDouce)),
            ]),
          ),
        ),
      );

  Widget _paire(Widget a, Widget b) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]),
      );

  List<Widget> _menu() {
    final rdv = widget.donnees.rendezVous, alertes = widget.donnees.alertes, visites = widget.donnees.visites;
    String compte(int n, String un, String plusieurs) => n == 1 ? '1 $un' : '$n $plusieurs';
    return [
      const Padding(
        padding: EdgeInsets.fromLTRB(4, 0, 0, 10),
        child: Text('Mon suivi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Teintes.encre)),
      ),
      _paire(
        _tuile(Icons.event_note_outlined, Teintes.cobalt, 'Mes activités', rdv == null || rdv.isEmpty ? 'Rendez-vous, réservations et soins' : 'Prochain rendez-vous ${dateCourte(DateTime.parse('${rdv.first['debut']}'))}', () => _ouvrir(const PageActivites())),
        _tuile(Icons.notifications_active_outlined, Teintes.ambre, 'Alertes de stock', alertes == null || alertes.isEmpty ? 'Être prévenu du retour d’un médicament' : compte(alertes.length, 'alerte active', 'alertes actives'), () => _ouvrir(const PageAlertes())),
      ),
      const SizedBox(height: 10),
      _paire(
        _tuile(Icons.history, Teintes.sarcelle, 'Historique des visites', visites == null || visites.isEmpty ? 'Consultations et soins terminés' : compte(visites.length, 'visite terminée', 'visites terminées'), () => _ouvrir(const PageHistorique())),
        _tuile(Icons.groups_outlined, const Color(0xFF6B4FD8), 'Mes soignants et pharmacies', 'Les retrouver et les appeler', () => _ouvrir(const PageContacts())),
      ),
      const SizedBox(height: 14),
      Material(
        color: Color.alphaBlend(Teintes.urgence.withValues(alpha: .07), Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Teintes.urgence.withValues(alpha: .25))),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => lancer(context, 'tel:190'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: const CircleAvatar(backgroundColor: Teintes.urgence, child: Icon(Icons.call, color: Colors.white, size: 20)),
          title: const Text('Urgence médicale', style: TextStyle(fontWeight: FontWeight.w800, color: Teintes.urgence)),
          subtitle: const Text('Appeler le SAMU au 190', style: TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
          trailing: const Icon(Icons.chevron_right, color: Teintes.urgence),
        ),
      ),
    ];
  }

  /// Le portrait vient du profil lu ici, l'anneau de l'avancement calculé par l'accueil.
  Widget _avatar(double taille) => Semantics(
        button: true,
        label: 'Changer ma photo',
        child: GestureDetector(
          onTap: _changerPhoto,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Stack(children: [
              AvatarProgression(
                donnees: DonneesAccueil(profil: _profil ?? widget.donnees.profil, fiche: widget.donnees.fiche, dossier: widget.donnees.dossier),
                taille: taille,
              ),
              Positioned(
                right: 0,
                top: 0,
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.white,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: bleuNuit,
                    child: _envoiPhoto
                        ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.photo_camera, size: 13, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}
