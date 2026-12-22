import 'package:material_ui/material_ui.dart';

import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_style.dart' show lancer;
import 'dossier_modeles.dart';

/// L'essentiel à montrer à un secouriste, tiré du dossier. Rien n'est supposé : un champ vide est dit vide.
class FicheUrgence extends StatelessWidget {
  const FicheUrgence({super.key, required this.reperes, required this.antecedents});

  /// null = lecture impossible.
  final Reperes? reperes;
  final List<Antecedent>? antecedents;

  @override
  Widget build(BuildContext context) {
    String liste(String type, String vide) {
      final a = antecedents;
      if (a == null) return 'Lecture impossible';
      final l = [for (final x in a) if (x.type == type) x.libelle];
      return l.isEmpty ? vide : l.join(', ');
    }

    final r = reperes;
    final contact = r?.contactTelephone;
    Widget info(String titre, String valeur) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre, style: const TextStyle(fontSize: 13, color: Color(0xFFC5D6F8))),
          const SizedBox(height: 2),
          Text(valeur, style: const TextStyle(fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white)),
        ]);
    final groupe = r == null ? 'Lecture impossible' : (r.groupe ?? 'Non renseigné');
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Teintes.cobalt, Teintes.cobaltFonce]),
        ),
        child: LayoutBuilder(builder: (context, c) {
          final colonnes = c.maxWidth >= 620 ? 4 : 2;
          final l = (c.maxWidth - 18 * (colonnes - 1)) / colonnes;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(header: true, child: const Text('Fiche d’urgence', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.3, color: Colors.white))),
            const SizedBox(height: 2),
            const Text('À montrer à un secouriste ou à un médecin.', style: TextStyle(fontSize: 13.5, color: Color(0xFFD6E2FB))),
            const SizedBox(height: 16),
            Wrap(spacing: 18, runSpacing: 14, children: [
              SizedBox(width: l, child: info('Groupe sanguin', groupe)),
              SizedBox(width: l, child: info('Allergies', liste('allergie', 'Non renseignées'))),
              SizedBox(width: l, child: info('Traitements', liste('traitement_en_cours', 'Non renseignés'))),
              SizedBox(width: l, child: info('Contact d’urgence', r == null ? 'Lecture impossible' : (r.contactNom ?? 'Non renseigné'))),
            ]),
            if (contact != null) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Teintes.cobaltFonce),
                  onPressed: () => lancer(context, 'tel:${contact.replaceAll(' ', '')}'),
                  icon: const Icon(Icons.call_outlined, size: 19),
                  label: Text('Appeler ${r?.contactNom ?? contact}', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ]);
        }),
      ),
    );
  }
}
