import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../sante_rendez_vous/page_rendez_vous.dart';
import 'pages_profil.dart';
import '../pharmacies/explorer_style.dart' show lancer;
import 'theme_profil.dart';
import 'visuel_sante.dart';

class PageProfil extends StatefulWidget {
  const PageProfil({super.key, this.afficherBarre = true, this.onOnglet});

  /// Mettre false si la page qui contient le profil a déjà une barre du bas.
  final bool afficherBarre;

  /// 0 Accueil, 1 Santé IA, 2 Scanner, 3 Activités.
  final ValueChanged<int>? onOnglet;

  @override
  State<PageProfil> createState() => _PageProfilState();
}

class _PageProfilState extends State<PageProfil> {
  Map<String, dynamic>? _profil;
  int? _rendezVous;
  int? _alertes;
  int? _visites;
  bool _chargement = true;
  bool _envoiPhoto = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<int?> _compter(Future<List<dynamic>> futur) async {
    try {
      return (await futur).length;
    } catch (e) {
      debugPrint('Compteur : $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _lireProfil() async {
    try {
      return await db
          .from('profiles')
          .select('nom, prenom, telephone, avatar_url')
          .eq('id', db.auth.currentUser!.id)
          .maybeSingle();
    } catch (e) {
      debugPrint('Lecture du profil : $e');
      return null;
    }
  }

  Future<void> _charger() async {
    final profil = _lireProfil();
    final nombres = Future.wait([
      _compter(lireListe('lire_mes_rendez_vous')),
      _compter(lireListe('lire_mes_alertes_retour_stock')
          .then((l) => l.where(alerteActive).toList())),
      _compter(lireHistorique()),
    ]);
    final p = await profil;
    final n = await nombres;
    if (!mounted) return;
    setState(() {
      _profil = p;
      _rendezVous = n[0];
      _alertes = n[1];
      _visites = n[2];
      _chargement = false;
    });
  }

  Future<void> _ouvrir(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) await _charger();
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
      if (mounted) message(context, 'Photo mise à jour');
    } catch (e) {
      debugPrint('Photo : $e');
      if (mounted) message(context, "Impossible d'envoyer la photo.");
    } finally {
      if (mounted) setState(() => _envoiPhoto = false);
    }
  }

  void _onglet(int i) {
    if (widget.onOnglet != null) {
      widget.onOnglet!(i);
    } else if (i == 3) {
      _ouvrir(const PageActivites());
    } else {
      message(context, 'Bientôt disponible');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      body: DecoratedBox(
        decoration: const BoxDecoration(color: Color(0xFFF3F6FC)),
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: _chargement
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(onRefresh: _charger, child: _contenu()),
            ),
          ),
        ),
      ),
      bottomNavigationBar:
          widget.afficherBarre ? _Barre(onTap: _onglet) : null,
    );
  }

  Widget _contenu() {
    final prenom = (_profil?['prenom'] ?? '') as String;
    final nom = (_profil?['nom'] ?? '') as String;
    final telephone = (_profil?['telephone'] ?? '') as String;
    final photo = (_profil?['avatar_url'] ?? '') as String;
    final faits = [prenom, nom, telephone, photo].where((t) => t.isNotEmpty).length;
    final complet = '$prenom $nom'.trim();

    Widget ligne(String img, String titre, Widget page) => ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          leading: image3d(img, 34),
          title: Text(titre, style: const TextStyle(color: bleuNuit, fontWeight: FontWeight.w700)),
          trailing: const Icon(Icons.chevron_right, color: gris),
          onTap: () => _ouvrir(page),
        );

    final identite = _panneau(Column(children: [
      _avatar(prenom, nom),
      const SizedBox(height: 14),
      Text(complet.isEmpty ? 'Mon compte' : complet, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: bleuNuit)),
      Text(telephone.isNotEmpty ? telephone : db.auth.currentUser?.email ?? '', style: const TextStyle(color: gris)),
      const SizedBox(height: 18),
      LinearProgressIndicator(value: faits / 4, minHeight: 8, borderRadius: BorderRadius.circular(8), color: const Color(0xFF16B8A6), backgroundColor: const Color(0xFFE6ECF7)),
      const SizedBox(height: 6),
      Text('Profil complété à ${faits * 25} %', style: const TextStyle(color: gris, fontSize: 12)),
      const Divider(height: 30, color: Color(0xFFEAEFF8)),
      ligne('calendar', 'Mes activités', const PageActivites()),
      ligne('stethoscope', 'Modifier mon profil', const PageModifierProfil()),
      ligne('bell', 'Paramètres', const PageParametres()),
    ]));

    Widget principal(double l) {
      final colonnes = l >= 520 ? 3 : 1;
      final w = (l - 16 * (colonnes - 1)) / colonnes;
      Widget stat(String img, String titre, int? n, Widget page) => SizedBox(
            width: w,
            child: _panneau(
              Row(children: [
                image3d(img, 62),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(n?.toString() ?? '–', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: bleuNuit, height: 1.1)),
                    Text(titre, style: const TextStyle(color: gris, fontSize: 13)),
                  ]),
                ),
              ]),
              onTap: () => _ouvrir(page),
            ),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: VisuelSante(
            scene: Scene.coeur,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 26, 150, 26),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(prenom.isEmpty ? 'Bonjour' : 'Bonjour $prenom', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('Prenez soin de vous, un rendez-vous à la fois.', style: TextStyle(color: Colors.white, fontSize: 15)),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => _ouvrir(const PageRendezVous()),
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0B3FC4), minimumSize: const Size(0, 48)),
                  child: const Text('Prendre un rendez-vous', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 16, runSpacing: 16, children: [
          stat('calendar', 'Rendez-vous', _rendezVous, const PageActivites()),
          stat('bell', 'Alertes stock', _alertes, const PageAlertes()),
          stat('hospital', 'Visites', _visites, const PageHistorique()),
        ]),
        const SizedBox(height: 16),
        _panneau(
          Row(children: [
            image3d('ambulance', 76),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Urgence médicale', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: bleuNuit)),
                Text('SAMU, en Tunisie', style: TextStyle(color: gris)),
              ]),
            ),
            FilledButton.icon(
              onPressed: () => lancer(context, 'tel:190'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD92D3A), foregroundColor: Colors.white),
              icon: const Icon(Icons.call),
              label: const Text('190'),
            ),
          ]),
        ),
      ]);
    }

    return LayoutBuilder(builder: (context, box) {
      final large = box.maxWidth >= 860;
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(large ? 28 : 16),
        children: [
          if (large)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 320, child: identite),
              const SizedBox(width: 20),
              Expanded(child: principal(box.maxWidth - 56 - 340)),
            ])
          else ...[principal(box.maxWidth - 32), const SizedBox(height: 16), identite],
        ],
      );
    });
  }

  Widget _panneau(Widget child, {VoidCallback? onTap}) => Material(
        color: Colors.white,
        elevation: 3,
        shadowColor: const Color(0x261B3FA8),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(borderRadius: BorderRadius.circular(24), onTap: onTap, child: Padding(padding: const EdgeInsets.all(20), child: child)),
      );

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
            radius: 47,
            backgroundColor: Colors.white,
            child: CircleAvatar(
              radius: 43,
              backgroundColor: const Color(0xFFDCE5FF),
              foregroundImage: url.startsWith('http') ? NetworkImage(url) : null,
              child: Text(initiales, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: bleu)),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: CircleAvatar(
              radius: 15,
              backgroundColor: bleuNuit,
              child: _envoiPhoto
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.photo_camera, size: 15, color: Colors.white),
            ),
          ),
        ]),
      ),
    );
  }

}

class _Barre extends StatelessWidget {
  const _Barre({required this.onTap});

  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    Widget element(int i, IconData icone, String libelle) {
      final couleur = i == 4 ? bleu : gris;
      return Expanded(
        child: InkWell(
          onTap: i == 4 ? null : () => onTap(i),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, color: couleur),
              Text(
                libelle,
                style: TextStyle(
                  color: couleur,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: largeurMax),
          child: Container(
            height: 76,
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            decoration: carte(rayon: 28),
            child: Material(
              type: MaterialType.transparency,
              child: Row(
                children: [
                  element(0, Icons.home, 'Accueil'),
                  element(1, Icons.auto_awesome, 'Santé IA'),
                  Expanded(
                    child: Center(
                      child: FloatingActionButton(
                        heroTag: 'scanner',
                        tooltip: 'Scanner',
                        backgroundColor: bleu,
                        foregroundColor: Colors.white,
                        shape: const CircleBorder(),
                        onPressed: () => onTap(2),
                        child: const Icon(Icons.document_scanner),
                      ),
                    ),
                  ),
                  element(3, Icons.assignment, 'Activités'),
                  element(4, Icons.person, 'Profil'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}