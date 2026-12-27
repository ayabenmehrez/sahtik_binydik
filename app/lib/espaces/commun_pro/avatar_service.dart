import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';
import 'animations.dart';
import 'palette.dart';

/// Photo de profil (stockage Supabase « avatars » + colonne profiles.avatar_url).

/// URL publique de la photo de l'utilisateur connecté (null = aucune photo).
final ValueNotifier<String?> avatarMedecin = ValueNotifier<String?>(null);
String? _uidCharge;

const _typesAutorises = ['image/jpeg', 'image/png', 'image/webp'];
const _tailleMax = 2 * 1024 * 1024; // 2 Mo, comme le bucket

class AvatarException implements Exception {
  AvatarException(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<void> rechargerAvatar() async {
  try {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      avatarMedecin.value = null;
      return;
    }
    final p =
        await supabase.from('profiles').select('avatar_url').eq('id', uid).single();
    final u = p['avatar_url']?.toString();
    avatarMedecin.value = (u == null || u.isEmpty) ? null : u;
  } catch (_) {
    // On garde l'état actuel : les initiales s'affichent.
  }
}

/// Charge la photo une seule fois par utilisateur connecté.
Future<void> assurerAvatarCharge() async {
  final uid = supabase.auth.currentUser?.id;
  if (uid == null) {
    _uidCharge = null;
    avatarMedecin.value = null;
    return;
  }
  if (_uidCharge == uid) return;
  _uidCharge = uid;
  avatarMedecin.value = null;
  await rechargerAvatar();
}

String _typeImage(XFile f) {
  final m = f.mimeType;
  if (m != null && m.isNotEmpty) return m;
  final n = f.name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

String _messageStockage(StorageException e) {
  final m = e.message.toLowerCase();
  if (m.contains('bucket not found') || e.statusCode == '404') {
    return "L'espace de stockage des photos n'est pas encore activé sur la base (bucket « avatars »). Demandez à la responsable du backend d'appliquer la migration.";
  }
  if (m.contains('row-level security') || e.statusCode == '403') {
    return 'Envoi refusé : droits insuffisants sur le stockage des photos.';
  }
  if (m.contains('mime') || m.contains('not supported')) {
    return 'Format non pris en charge : choisissez une image JPEG, PNG ou WebP.';
  }
  if (m.contains('too large') || m.contains('size')) {
    return 'Photo trop lourde. Maximum : 2 Mo.';
  }
  return e.message;
}

/// Choisit une image (caméra ou galerie), l'envoie puis l'enregistre dans le
/// profil. Retourne false si l'utilisateur annule. Lève AvatarException sinon.
Future<bool> changerAvatar({required bool camera}) async {
  XFile? f;
  try {
    f = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
  } catch (_) {
    throw AvatarException(
        "Impossible d'ouvrir ${camera ? 'la caméra' : 'la galerie'}.");
  }
  if (f == null) return false;

  final Uint8List octets = await f.readAsBytes();
  final type = _typeImage(f);
  if (!_typesAutorises.contains(type)) {
    throw AvatarException(
        'Format non pris en charge : choisissez une image JPEG, PNG ou WebP.');
  }
  if (octets.length > _tailleMax) {
    throw AvatarException(
        'Photo trop lourde (${(octets.length / 1048576).toStringAsFixed(1)} Mo). Maximum : 2 Mo.');
  }

  final uid = supabase.auth.currentUser!.id;
  final chemin = '$uid/avatar';
  try {
    await supabase.storage.from('avatars').uploadBinary(
          chemin,
          octets,
          fileOptions: FileOptions(contentType: type, upsert: true),
        );
    // Le paramètre ?v= force le rafraîchissement du cache du navigateur.
    final url =
        '${supabase.storage.from('avatars').getPublicUrl(chemin)}?v=${DateTime.now().millisecondsSinceEpoch}';
    await supabase.from('profiles').update({'avatar_url': url}).eq('id', uid);
    avatarMedecin.value = url;
    return true;
  } on StorageException catch (e) {
    throw AvatarException(_messageStockage(e));
  } on PostgrestException catch (e) {
    throw AvatarException(e.message);
  }
}

Future<void> supprimerAvatar() async {
  final uid = supabase.auth.currentUser!.id;
  try {
    await supabase.storage.from('avatars').remove(['$uid/avatar']);
    await supabase.from('profiles').update({'avatar_url': null}).eq('id', uid);
    avatarMedecin.value = null;
  } on StorageException catch (e) {
    throw AvatarException(_messageStockage(e));
  } on PostgrestException catch (e) {
    throw AvatarException(e.message);
  }
}

/// Cercle de profil : la photo si elle existe, sinon les initiales.
class AvatarProfil extends StatefulWidget {
  const AvatarProfil({
    super.key,
    required this.initiales,
    this.rayon = 20,
    this.fond = Pal.b0,
    this.couleurTexte = Pal.b5,
  });
  final String initiales;
  final double rayon;
  final Color fond;
  final Color couleurTexte;

  @override
  State<AvatarProfil> createState() => _EtatAvatar();
}

class _EtatAvatar extends State<AvatarProfil> {
  @override
  void initState() {
    super.initState();
    assurerAvatarCharge();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: avatarMedecin,
      builder: (context, url, _) => CircleAvatar(
        radius: widget.rayon,
        backgroundColor: widget.fond,
        foregroundImage: url == null ? null : NetworkImage(url),
        child: Text(widget.initiales,
            style: TextStyle(
                color: widget.couleurTexte,
                fontWeight: FontWeight.w800,
                fontSize: widget.rayon * 0.72)),
      ),
    );
  }
}

/// Feuille « Photo de profil » : prendre une photo, galerie, supprimer.
Future<void> ouvrirChoixPhoto(BuildContext context) async {
  final messager = ScaffoldMessenger.of(context);

  Widget option(BuildContext ctx, IconData i, String t, String valeur,
      {bool danger = false}) {
    final c = danger ? Pal.rouge : Pal.b5;
    return Presse(
      onTap: () => Navigator.pop(ctx, valeur),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Pal.b0),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: danger ? const Color(0xFFFAE7E4) : Pal.b0,
                shape: BoxShape.circle),
            child: Icon(i, color: c, size: 20),
          ),
          const SizedBox(width: 14),
          Text(t,
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: danger ? Pal.rouge : Pal.b8)),
        ]),
      ),
    );
  }

  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            decoration: BoxDecoration(
                color: Pal.fond, borderRadius: BorderRadius.circular(28)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: Pal.b1, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Photo de profil',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: Pal.b8)),
              ),
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('JPEG, PNG ou WebP · 2 Mo maximum',
                    style: TextStyle(color: Pal.gris, fontSize: 12)),
              ),
              const SizedBox(height: 14),
              if (!kIsWeb)
                option(ctx, Icons.photo_camera_outlined, 'Prendre une photo', 'camera'),
              option(ctx, Icons.photo_library_outlined, 'Choisir dans la galerie',
                  'galerie'),
              if (avatarMedecin.value != null)
                option(ctx, Icons.delete_outline, 'Supprimer la photo', 'supprimer',
                    danger: true),
            ]),
          ),
        ),
      ),
    ),
  );
  if (action == null) return;

  try {
    if (action == 'supprimer') {
      await supprimerAvatar();
      messager.showSnackBar(const SnackBar(content: Text('Photo supprimée.')));
    } else {
      final ok = await changerAvatar(camera: action == 'camera');
      if (ok) {
        messager.showSnackBar(
            const SnackBar(content: Text('Photo de profil mise à jour.')));
      }
    }
  } on AvatarException catch (e) {
    messager.showSnackBar(SnackBar(content: Text(e.message), backgroundColor: Pal.rouge));
  } catch (e) {
    messager.showSnackBar(SnackBar(content: Text('Erreur : $e'), backgroundColor: Pal.rouge));
  }
}