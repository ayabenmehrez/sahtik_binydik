import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pages_profil.dart';
import 'theme_profil.dart';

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
      backgroundColor: fond,
      body: FondElegant(
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: largeurMax),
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
    final complet = '$prenom $nom'.trim();
    final utilisateur = db.auth.currentUser;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: BoutonRond(
            icone: Icons.settings,
            aide: 'Paramètres',
            onPressed: () => _ouvrir(const PageParametres()),
          ),
        ),
        _avatar(prenom, nom),
        const SizedBox(height: 12),
        Text(
          complet.isEmpty ? 'Mon compte' : complet,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w900,
            color: bleuNuit,
          ),
        ),
        Text(
          telephone.isNotEmpty ? telephone : utilisateur?.email ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(color: bleuNuit, fontSize: 14),
        ),
        if (utilisateur?.emailConfirmedAt != null)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFE7B0), Color(0xFFFFD27A)],
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified, size: 16, color: Color(0xFF9A6200)),
                  SizedBox(width: 6),
                  Text(
                    'E-mail vérifié',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF6B4300),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: carte(),
          child: Row(
            children: [
              _stat(_rendezVous, 'Rendez-vous', const PageActivites()),
              _trait(),
              _stat(_alertes, 'Alertes', const PageAlertes()),
              _trait(),
              _stat(_visites, 'Visites', const PageHistorique()),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Mon espace',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: bleuNuit,
          ),
        ),
        const SizedBox(height: 10),
        LigneMenu(
          icone: Icons.calendar_month,
          titre: 'Mes rendez-vous & réservations',
          onTap: () => _ouvrir(const PageActivites()),
        ),
        LigneMenu(
          icone: Icons.notifications,
          titre: 'Mes alertes stock',
          onTap: () => _ouvrir(const PageAlertes()),
        ),
        LigneMenu(
          icone: Icons.history,
          titre: 'Historique des visites',
          onTap: () => _ouvrir(const PageHistorique()),
        ),
        LigneMenu(
          icone: Icons.people,
          titre: 'Mon profil',
          onTap: () => _ouvrir(const PageModifierProfil()),
        ),
        LigneMenu(
          icone: Icons.settings,
          titre: 'Paramètres',
          onTap: () => _ouvrir(const PageParametres()),
        ),
      ],
    );
  }

  Widget _avatar(String prenom, String nom) {
    final url = (_profil?['avatar_url'] ?? '') as String;
    final initiales = [prenom, nom]
        .where((t) => t.isNotEmpty)
        .map((t) => t[0].toUpperCase())
        .join();

    return Center(
      child: Semantics(
        button: true,
        label: 'Changer ma photo',
        child: GestureDetector(
          onTap: _changerPhoto,
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: carte(rayon: 70),
                child: CircleAvatar(
                  radius: 52,
                  backgroundColor: const Color(0xFFDCE5FF),
                  foregroundImage:
                      url.startsWith('http') ? NetworkImage(url) : null,
                  child: Text(
                    initiales,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: bleu,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 2,
                child: CircleAvatar(
                  radius: 17,
                  backgroundColor: bleu,
                  child: _envoiPhoto
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.photo_camera,
                          size: 17,
                          color: Colors.white,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(int? valeur, String libelle, Widget page) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _ouvrir(page),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(
                valeur?.toString() ?? '–',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: bleuNuit,
                ),
              ),
              Text(libelle, style: const TextStyle(color: gris, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trait() =>
      Container(width: 1, height: 32, color: const Color(0xFFDDE3F5));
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