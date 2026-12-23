import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../accueil/donnees_accueil.dart';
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
            SizedBox(width: 320, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_identite(vertical: true), const SizedBox(height: 16), ..._menu()])),
            const SizedBox(width: 20),
            Expanded(child: dossier),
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

  /// Carte centrée dans la colonne du grand écran, ligne compacte ailleurs.
  Widget _identite({bool vertical = false}) {
    final telephone = '${_profil?['telephone'] ?? ''}'.trim();
    final sansPhoto = _profil != null && '${_profil?['avatar_url'] ?? ''}'.isEmpty;
    final progression = widget.donnees.progression;
    final cote = vertical ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textes = Column(crossAxisAlignment: cote, children: [
      Text(
        _nomComplet.isEmpty ? 'Mon compte' : _nomComplet,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: vertical ? TextAlign.center : null,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: vertical ? 23 : 20, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.3, color: Teintes.encre),
      ),
      if (telephone.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(telephone, style: const TextStyle(fontSize: 14, color: Teintes.encreDouce)),
      ],
      if (!vertical && progression != null) ...[
        const SizedBox(height: 4),
        Text('Passeport rempli à $progression %', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Teintes.cobalt)),
      ],
    ]);
    if (!vertical) {
      return Verre(
        marge: const EdgeInsets.fromLTRB(14, 14, 8, 14),
        child: Row(children: [
          _avatar(84),
          const SizedBox(width: 14),
          Expanded(child: textes),
          IconButton(tooltip: 'Modifier mes informations', onPressed: _modifier, icon: const Icon(Icons.edit_outlined, color: Teintes.cobalt)),
        ]),
      );
    }
    return Verre(
      marge: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: _avatar(124)),
        const SizedBox(height: 12),
        textes,
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: _modifier, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Modifier mes informations')),
        if (sansPhoto) TextButton(onPressed: _changerPhoto, child: const Text('Ajouter une photo')),
      ]),
    );
  }

  void _modifier() => _ouvrir(const PageModifierProfil());

  List<Widget> _menu() {
    final rdv = widget.donnees.rendezVous, alertes = widget.donnees.alertes, visites = widget.donnees.visites;
    String compte(int n, String un, String plusieurs) => n == 1 ? '1 $un' : '$n $plusieurs';
    return [
      GroupeMenu(titre: 'Mon suivi', lignes: [
        LigneMenu(
          icone: Icons.event_note_outlined,
          titre: 'Mes activités',
          detail: rdv == null || rdv.isEmpty ? 'Rendez-vous, réservations et soins' : 'Prochain rendez-vous ${dateCourte(DateTime.parse('${rdv.first['debut']}'))}',
          onTap: () => _ouvrir(const PageActivites()),
        ),
        LigneMenu(
          icone: Icons.notifications_active_outlined,
          titre: 'Alertes de stock',
          detail: alertes == null || alertes.isEmpty ? 'Être prévenu du retour d’un médicament' : compte(alertes.length, 'alerte active', 'alertes actives'),
          onTap: () => _ouvrir(const PageAlertes()),
        ),
        LigneMenu(
          icone: Icons.history,
          titre: 'Historique des visites',
          detail: visites == null || visites.isEmpty ? 'Consultations et soins terminés' : compte(visites.length, 'visite terminée', 'visites terminées'),
          onTap: () => _ouvrir(const PageHistorique()),
        ),
        LigneMenu(icone: Icons.groups_outlined, titre: 'Mes soignants et pharmacies', detail: 'Les retrouver et les appeler', onTap: () => _ouvrir(const PageContacts())),
      ]),
      const SizedBox(height: 18),
      GroupeMenu(titre: 'Compte', lignes: [
        LigneMenu(icone: Icons.settings_outlined, titre: 'Paramètres', detail: 'Mot de passe, confidentialité, déconnexion', onTap: () => _ouvrir(const PageParametres())),
        LigneMenu(icone: Icons.call_outlined, titre: 'Urgence : appeler le 190', couleur: Teintes.urgence, onTap: () => lancer(context, 'tel:190')),
      ]),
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
