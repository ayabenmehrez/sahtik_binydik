import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

/// Tout ce qui dépend des deux bibliothèques ajoutées (file_picker et
/// url_launcher) est ici : si leur API change, seul ce fichier est à adapter.
/// Écrit pour file_picker 13.x (FilePicker.pickFile, PlatformFile.readAsBytes).

/// Taille maximale d'un document (même limite que la base : 10 Mo).
const tailleMaxOctets = 10 * 1024 * 1024;

const _extensions = ['pdf', 'jpg', 'jpeg', 'png'];

class FichierChoisi {
  const FichierChoisi(this.nom, this.octets, this.mime);
  final String nom;
  final Uint8List octets;
  final String mime;
}

/// Type MIME accepté par la base (PDF, JPEG, PNG), ou null.
String? mimeDepuisNom(String nom) {
  final point = nom.lastIndexOf('.');
  if (point < 0) return null;
  switch (nom.substring(point + 1).toLowerCase()) {
    case 'pdf':
      return 'application/pdf';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
  }
  return null;
}

/// Ouvre le sélecteur de fichiers. Retourne null si la personne annule.
/// Lève une Exception avec un message lisible si le fichier est inutilisable.
Future<FichierChoisi?> choisirFichier() async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: _extensions,
  );
  if (f == null) return null; // annulation

  final mime = mimeDepuisNom(f.name);
  if (mime == null) {
    throw Exception('Format non accepté : PDF, JPG ou PNG uniquement.');
  }
  // On contrôle la taille avant de charger le fichier en mémoire.
  final taille = f.lengthSync() ?? await f.length();
  if (taille != null && taille > tailleMaxOctets) {
    throw Exception('Fichier trop volumineux (10 Mo maximum).');
  }
  final octets = await f.readAsBytes();
  return FichierChoisi(f.name, octets, mime);
}

/// Ouvre un lien dans le navigateur (lien signé de courte durée d'un document).
Future<bool> ouvrirLien(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);