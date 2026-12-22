import 'package:material_ui/material_ui.dart';

import 'donnees_accueil.dart';
import 'style_accueil.dart';

/// Trois cartes sous la carte : rendez-vous, alertes de stock, visites. Chiffres réels du compte.
class CartesInfos extends StatelessWidget {
  const CartesInfos({
    super.key,
    required this.donnees,
    required this.chargement,
    required this.onRendezVous,
    required this.onAlertes,
    required this.onVisites,
  });

  final DonneesAccueil donnees;
  final bool chargement;
  final VoidCallback onRendezVous, onAlertes, onVisites;

  String _detail(List<dynamic>? l, String Function(List<dynamic>) texte) =>
      l == null ? (chargement ? 'Chargement…' : 'Lecture impossible') : texte(l);

  @override
  Widget build(BuildContext context) {
    final rdv = donnees.rendezVous, alertes = donnees.alertes, visites = donnees.visites;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: _Carte(
          icone: Icons.calendar_month_outlined,
          couleur: Teintes.cobalt,
          titre: 'Rendez-vous',
          nombre: rdv?.length,
          detail: _detail(rdv, (l) {
            if (l.isEmpty) return 'Aucun à venir';
            final m = l.first['medecin'];
            final nom = m is Map ? '${m['nom'] ?? ''}'.trim() : '';
            return '${nom.isEmpty ? 'Prochain' : 'Dr $nom'}, ${dateCourte(DateTime.parse('${l.first['debut']}'))}';
          }),
          onTap: onRendezVous,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _Carte(
          icone: Icons.notifications_active_outlined,
          couleur: Teintes.ambre,
          titre: 'Alertes',
          nombre: alertes?.length,
          detail: _detail(alertes, (l) {
            if (l.isEmpty) return 'Aucun médicament suivi';
            final m = l.first is Map ? (l.first as Map)['medicament'] : null;
            final nom = m is Map ? '${m['nom'] ?? ''}'.trim() : '';
            return nom.isEmpty ? 'Retour en stock suivi' : 'Retour en stock : $nom';
          }),
          onTap: onAlertes,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _Carte(
          icone: Icons.medical_services_outlined,
          couleur: Teintes.sarcelle,
          titre: 'Visites',
          nombre: visites?.length,
          detail: _detail(visites, (l) => l.isEmpty ? 'Historique vide' : 'Consultations et soins terminés'),
          onTap: onVisites,
        ),
      ),
    ]);
  }
}

class _Carte extends StatelessWidget {
  const _Carte({required this.icone, required this.couleur, required this.titre, required this.nombre, required this.detail, required this.onTap});

  final IconData icone;
  final Color couleur;
  final String titre, detail;
  final int? nombre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Verre(
        rayon: 20,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(builder: (context, c) {
            final petit = c.maxWidth < 132 || c.maxHeight < 110;
            final chiffre = Text(nombre?.toString() ?? '–', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: petit ? 24 : 32, height: 1, color: Teintes.encre));
            final nom = Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: petit ? 12.5 : 14, fontWeight: FontWeight.w700, color: Teintes.encre));
            if (petit) {
              return Tooltip(
                message: detail,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [chiffre, const Spacer(), Icon(icone, color: couleur, size: 20)]),
                    const SizedBox(height: 6),
                    nom,
                  ]),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [chiffre, const Spacer(), Icon(icone, color: couleur, size: 24)]),
                const Spacer(),
                nom,
                const SizedBox(height: 2),
                Text(detail, maxLines: c.maxHeight >= 150 ? 2 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.3, color: Teintes.encreDouce)),
              ]),
            );
          }),
        ),
      );
}
