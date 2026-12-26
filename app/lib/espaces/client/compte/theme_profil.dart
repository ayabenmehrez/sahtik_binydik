// Style commun à la page Profil et à ses sous-pages.
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/message_elegant.dart';
import '../accueil/style_accueil.dart';

const bleu = Teintes.cobalt;
const bleuNuit = Teintes.encre;
const gris = Teintes.encreDouce;

SupabaseClient get db => Supabase.instance.client;

void message(BuildContext context, String texte) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(messageElegant(texte));
}

/// Gabarit des sous-pages du profil : retour, titre, contenu centré.
class PageElegante extends StatelessWidget {
  const PageElegante({super.key, required this.titre, required this.child, this.largeur = 1100});

  final String titre;
  final Widget child;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    final ecran = MediaQuery.sizeOf(context).width;
    return Theme(
      data: themeClient(Theme.of(context), largeur: ecran),
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: Teintes.fond,
          body: FondClient(
            child: Material(
              type: MaterialType.transparency,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: largeur),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                        padding: const EdgeInsets.fromLTRB(6, 14, 16, 14),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: LinearGradient(colors: titre.startsWith('Alertes') ? const [Color(0xFF7A4800), Color(0xFFB26A00)] : titre.startsWith('Historique') ? const [Color(0xFF085663), Color(0xFF0E7C8C)] : titre.startsWith('Paramètres') ? const [Color(0xFF45319A), Color(0xFF6B4FD8)] : const [Teintes.cobaltFonce, Teintes.cobalt])),
                        child: Row(children: [
                          IconButton(tooltip: 'Retour', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back, color: Colors.white)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                titre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: ecran >= 720 ? 28 : 22, height: 1.15, color: Colors.white),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      Expanded(child: child),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Groupe de lignes de menu dans une seule surface, séparées par un filet.
class GroupeMenu extends StatelessWidget {
  const GroupeMenu({super.key, required this.lignes, this.titre});
  final String? titre;
  final List<Widget> lignes;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (titre != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(titre!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Teintes.encreDouce)),
          ),
        Verre(
          rayon: 20,
          child: Column(children: [
            for (final (i, l) in lignes.indexed) ...[if (i > 0) const Divider(indent: 70), l],
          ]),
        ),
      ]);
}

class LigneMenu extends StatelessWidget {
  const LigneMenu({super.key, required this.icone, required this.titre, required this.onTap, this.detail, this.couleur = Teintes.cobalt});

  final IconData icone;
  final String titre;
  final String? detail;
  final VoidCallback? onTap;
  final Color couleur;

  Color get _teinte => couleur == Teintes.cobalt ? accentDe(icone) : couleur;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_teinte, _teinte])),
              child: Icon(icone, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: couleur == Teintes.urgence ? couleur : Teintes.encre)),
                if (detail != null) Text(detail!, style: const TextStyle(fontSize: 13, height: 1.35, color: Teintes.encreDouce)),
              ]),
            ),
            if (onTap != null) const Icon(Icons.chevron_right, size: 20, color: Color(0xFF8A9BB8)),
          ]),
        ),
      );
}
