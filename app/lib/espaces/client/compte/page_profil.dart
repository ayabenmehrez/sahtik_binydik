import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../accueil/style_accueil.dart';
import '../pharmacies/explorer_style.dart' show lancer;
import 'dossier/dossier_depot.dart';
import 'dossier/dossier_medical.dart';
import 'pages_profil.dart';
import 'theme_profil.dart';

/// Dernière page du menu : identité du compte et dossier médical personnel.
class PageProfil extends StatefulWidget {
  const PageProfil({super.key, this.onModifie, this.depot = const DossierDepot()});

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
        final dossier = DossierMedical(key: _dossier, depot: widget.depot, onModifie: widget.onModifie);
        final Widget contenu;
        if (large) {
          contenu = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 320, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_identite(), const SizedBox(height: 16), ..._menu()])),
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

  Widget _identite() {
    final prenom = '${_profil?['prenom'] ?? ''}'.trim();
    final nom = '${_profil?['nom'] ?? ''}'.trim();
    final telephone = '${_profil?['telephone'] ?? ''}'.trim();
    final complet = '$prenom $nom'.trim();
    return Verre(
      marge: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Row(children: [
        _avatar(prenom, nom),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              complet.isEmpty ? 'Mon compte' : complet,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 20, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.3, color: Teintes.encre),
            ),
            if (telephone.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(telephone, style: const TextStyle(fontSize: 14, color: Teintes.encreDouce)),
            ],
          ]),
        ),
        IconButton(tooltip: 'Modifier mes informations', onPressed: () => _ouvrir(const PageModifierProfil()), icon: const Icon(Icons.edit_outlined, color: Teintes.cobalt)),
      ]),
    );
  }

  List<Widget> _menu() => [
        GroupeMenu(titre: 'Mon suivi', lignes: [
          LigneMenu(icone: Icons.event_note_outlined, titre: 'Mes activités', detail: 'Rendez-vous, réservations et soins', onTap: () => _ouvrir(const PageActivites())),
          LigneMenu(icone: Icons.notifications_active_outlined, titre: 'Alertes de stock', onTap: () => _ouvrir(const PageAlertes())),
          LigneMenu(icone: Icons.history, titre: 'Historique des visites', onTap: () => _ouvrir(const PageHistorique())),
          LigneMenu(icone: Icons.groups_outlined, titre: 'Mes soignants et pharmacies', onTap: () => _ouvrir(const PageContacts())),
        ]),
        const SizedBox(height: 18),
        GroupeMenu(lignes: [
          LigneMenu(icone: Icons.settings_outlined, titre: 'Paramètres', detail: 'Mot de passe, confidentialité, déconnexion', onTap: () => _ouvrir(const PageParametres())),
          LigneMenu(icone: Icons.call_outlined, titre: 'Urgence : appeler le 190', couleur: Teintes.urgence, onTap: () => lancer(context, 'tel:190')),
        ]),
      ];

  Widget _avatar(String prenom, String nom) {
    final url = (_profil?['avatar_url'] ?? '') as String;
    final initiales = [prenom, nom].where((t) => t.isNotEmpty).map((t) => t[0].toUpperCase()).join();
    return Semantics(
      button: true,
      label: 'Changer ma photo',
      child: GestureDetector(
        onTap: _changerPhoto,
        child: Stack(children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: Colors.white,
            child: CircleAvatar(
              radius: 34,
              backgroundColor: const Color(0xFFDCE5FF),
              foregroundImage: url.startsWith('http') ? NetworkImage(url) : null,
              child: Text(initiales, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: bleu)),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: CircleAvatar(
              radius: 13,
              backgroundColor: bleuNuit,
              child: _envoiPhoto
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.photo_camera, size: 13, color: Colors.white),
            ),
          ),
        ]),
      ),
    );
  }

}
