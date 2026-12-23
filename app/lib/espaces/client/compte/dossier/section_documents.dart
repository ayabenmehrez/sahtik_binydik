import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../accueil/style_accueil.dart';
import 'dossier_modeles.dart';

/// Documents déposés par le patient : dépôt, consultation, suppression.
class SectionDocuments extends StatefulWidget {
  const SectionDocuments({super.key, required this.documents, required this.onDeposer, required this.onSupprimer, required this.onLien, required this.onMessage});

  final List<DocumentPatient> documents;
  final Future<bool> Function(Uint8List octets, String categorie) onDeposer;
  final Future<bool> Function(DocumentPatient) onSupprimer;
  final Future<Uri> Function(DocumentPatient) onLien;
  final ValueChanged<String> onMessage;

  @override
  State<SectionDocuments> createState() => _SectionDocumentsState();
}

class _SectionDocumentsState extends State<SectionDocuments> {
  bool _envoi = false;
  String? _filtre;

  Future<void> _deposer() async {
    final XFile? f;
    try {
      f = await openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF, JPEG ou PNG',
          extensions: ['pdf', 'jpg', 'jpeg', 'png'],
          mimeTypes: ['application/pdf', 'image/jpeg', 'image/png'],
          uniformTypeIdentifiers: ['com.adobe.pdf', 'public.jpeg', 'public.png'],
        ),
      ]);
      if (f == null || !mounted) return;
      if (await f.length() > tailleMaxDocument) return widget.onMessage('Ce fichier dépasse 10 Mo.');
      final octets = await f.readAsBytes();
      if (!mounted) return;
      if (typeFichier(octets) == null) return widget.onMessage('Format non accepté. Choisissez un PDF, un JPEG ou un PNG.');
      final categorie = await dialogueClient<String>(
        context: context,
        builder: (c) => SimpleDialog(
            title: const Text('Quel est ce document ?'),
          children: [
            for (final e in categoriesDocument.entries)
              SimpleDialogOption(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14), onPressed: () => Navigator.of(c).pop(e.key), child: Text(e.value, style: const TextStyle(fontSize: 15.5))),
          ],
        ),
      );
      if (categorie == null || !mounted) return;
      setState(() => _envoi = true);
      await widget.onDeposer(octets, categorie);
    } catch (e) {
      debugPrint('Choix du document : $e');
      if (mounted) widget.onMessage('Ce fichier n’a pas pu être lu.');
    } finally {
      if (mounted && _envoi) setState(() => _envoi = false);
    }
  }

  void _ouvrir(DocumentPatient d) => dialogueClient<void>(context: context, builder: (_) => _Apercu(document: d, lien: () => widget.onLien(d)));

  Future<void> _supprimer(DocumentPatient d) async {
    final oui = await dialogueClient<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer ce document ?'),
        content: Text('${d.titre} (${d.detail}). Cette action est définitive.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Garder')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Teintes.urgence), onPressed: () => Navigator.of(c).pop(true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (oui == true && mounted) await widget.onSupprimer(d);
  }

  @override
  Widget build(BuildContext context) {
    final presentes = {for (final d in widget.documents) d.categorie};
    final filtre = presentes.contains(_filtre) ? _filtre : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (presentes.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in <String?>[null, ...categoriesDocument.keys.where(presentes.contains)])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(c == null ? 'Tous (${widget.documents.length})' : '${categoriesDocument[c]} (${widget.documents.where((d) => d.categorie == c).length})'),
                  labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: filtre == c ? Colors.white : Teintes.encre),
                  selected: filtre == c,
                  selectedColor: Teintes.cobalt,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: filtre == c ? Teintes.cobalt : Teintes.filet),
                  shape: const StadiumBorder(),
                  onSelected: (_) => setState(() => _filtre = c),
                ),
            ]),
          ),
        if (widget.documents.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text('Aucun document. Déposez vos analyses, imageries ou comptes rendus.', style: TextStyle(fontSize: 13.5, color: Teintes.encreDouce)),
          ),
        for (final d in widget.documents)
          if (filtre == null || d.categorie == filtre)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => _ouvrir(d),
            leading: Icon(d.estPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: Teintes.cobalt),
            title: Text(d.titre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: Teintes.encre)),
            subtitle: Text(d.detail, style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
            trailing: IconButton(tooltip: 'Supprimer', onPressed: () => _supprimer(d), icon: const Icon(Icons.delete_outline, color: Teintes.encreDouce)),
          ),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: _envoi ? null : _deposer,
            icon: _envoi ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file_outlined, size: 19),
            label: Text(_envoi ? 'Envoi…' : 'Déposer un document'),
          ),
          const Text('PDF, JPEG ou PNG, 10 Mo au plus', style: TextStyle(fontSize: 12.5, color: Teintes.encreDouce)),
        ]),
      ]);
  }
}

/// Le lien ne vit que 60 secondes : il est demandé à l'ouverture. Le PDF s'ouvre sur un second appui,
/// sinon le navigateur bloque la fenêtre.
class _Apercu extends StatefulWidget {
  const _Apercu({required this.document, required this.lien});
  final DocumentPatient document;
  final Future<Uri> Function() lien;

  @override
  State<_Apercu> createState() => _ApercuState();
}

class _ApercuState extends State<_Apercu> {
  late Future<Uri> _lien = widget.lien();

  void _relancer() => setState(() => _lien = widget.lien());

  Widget _echec() => Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Ce document ne peut pas être ouvert pour le moment.', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _relancer, child: const Text('Réessayer')),
      ]);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.document.titre),
        content: SizedBox(
          width: 520,
          child: FutureBuilder<Uri>(
            future: _lien,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
              if (s.hasError) return _echec();
              final uri = s.data!;
              if (!widget.document.estPdf) {
                return ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .65),
                  child: InteractiveViewer(child: Image.network('$uri', fit: BoxFit.contain, errorBuilder: (_, _, _) => _echec())),
                );
              }
              return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Le lien sécurisé est prêt. Il expire dans une minute.'),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => launchUrl(uri, mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Ouvrir le PDF'),
                ),
              ]);
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer'))],
      );
}
