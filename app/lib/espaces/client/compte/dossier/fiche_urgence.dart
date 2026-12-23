import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../accueil/donnees_accueil.dart' show agePour;
import '../../accueil/style_accueil.dart';
import '../../pharmacies/explorer_style.dart' show lancer;
import '../theme_profil.dart' show message;
import 'dossier_modeles.dart';

/// Lignes de la fiche, titre puis valeur. Rien n'est supposé : un champ vide est dit vide.
List<(String, String)> lignesUrgence(Reperes? r, List<Antecedent>? antecedents, DateTime jour) {
  const illisible = 'Lecture impossible';
  String liste(String type, String vide) {
    if (antecedents == null) return illisible;
    // Un traitement terminé n'est plus un traitement en cours
    final l = [for (final x in antecedents) if (x.type == type && (type != 'traitement_en_cours' || x.enCours(jour))) x.libelle];
    return l.isEmpty ? vide : l.join(', ');
  }

  final age = agePour(r?.naissance, jour);
  return [
    ('Groupe sanguin', r == null ? illisible : r.groupe ?? 'Non renseigné'),
    ('Allergies', liste('allergie', 'Non renseignées')),
    ('Âge', r == null ? illisible : (age == null ? 'Non renseigné' : '$age ans')),
    ('Traitements', liste('traitement_en_cours', 'Non renseignés')),
    ('Maladies chroniques', liste('maladie_chronique', 'Non renseignées')),
    ('Contact d’urgence', r == null ? illisible : r.contactNom ?? r.contactTelephone ?? 'Non renseigné'),
  ];
}

/// L'essentiel à montrer à un secouriste, tiré du dossier.
class FicheUrgence extends StatelessWidget {
  const FicheUrgence({super.key, required this.reperes, required this.antecedents, this.nom});

  final String? nom;

  /// null = lecture impossible.
  final Reperes? reperes;
  final List<Antecedent>? antecedents;

  @override
  Widget build(BuildContext context) {
    final lignes = lignesUrgence(reperes, antecedents, DateTime.now());
    final contact = reperes?.contactTelephone;
    final patient = nom == null || nom!.isEmpty ? null : nom;

    Future<void> copier() async {
      try {
        await Clipboard.setData(ClipboardData(
          text: [
            'Fiche d’urgence${patient == null ? '' : ' de $patient'}',
            for (final (titre, valeur) in lignes) '$titre : $valeur',
            if (contact != null) 'Téléphone du contact : $contact',
          ].join('\n'),
        ));
        if (context.mounted) message(context, 'Fiche copiée. Collez-la dans un message à un proche.');
      } catch (e) {
        debugPrint('Copie : $e');
        if (context.mounted) message(context, 'La copie n’a pas fonctionné.');
      }
    }

    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Teintes.cobalt, Teintes.cobaltFonce]),
        ),
        child: LayoutBuilder(builder: (context, c) {
          final colonnes = c.maxWidth >= 560 ? 3 : 2;
          final l = (c.maxWidth - 18 * (colonnes - 1)) / colonnes;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(header: true, child: const Text('Fiche d’urgence', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -.3, color: Colors.white))),
                  const SizedBox(height: 2),
                  Text(patient == null ? 'À montrer à un secouriste ou à un médecin.' : '$patient. À montrer à un secouriste ou à un médecin.',
                      style: const TextStyle(fontSize: 13.5, height: 1.35, color: Color(0xFFD6E2FB))),
                ]),
              ),
              IconButton(tooltip: 'Copier la fiche', onPressed: copier, icon: const Icon(Icons.copy_outlined, size: 20, color: Colors.white)),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 18, runSpacing: 14, children: [
              for (final (titre, valeur) in lignes)
                SizedBox(
                  width: l,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titre, style: const TextStyle(fontSize: 13, color: Color(0xFFC5D6F8))),
                    const SizedBox(height: 2),
                    Text(valeur, style: const TextStyle(fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w700, color: Colors.white)),
                  ]),
                ),
            ]),
            if (contact != null) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Teintes.cobaltFonce),
                  onPressed: () => lancer(context, 'tel:${contact.replaceAll(' ', '')}'),
                  icon: const Icon(Icons.call_outlined, size: 19),
                  label: Text('Appeler ${reperes?.contactNom ?? contact}', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ]);
        }),
      ),
    );
  }
}
