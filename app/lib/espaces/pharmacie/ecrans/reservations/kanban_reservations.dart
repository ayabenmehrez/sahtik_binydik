import 'package:material_ui/material_ui.dart';

import '../../models/donnees_accueil.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';

/// Tableau Kanban des réservations.
/// Colonnes : En attente / À retirer (confirmée) / Terminées (retirée) /
/// Refusées-annulées (refusée, expirée, annulée) : les 6 statuts du cahier.
class KanbanReservations extends StatelessWidget {
  const KanbanReservations({
    super.key,
    required this.reservations,
    required this.onOuvrir,
  });

  final List<ReservationResume> reservations;
  final void Function(ReservationResume) onOuvrir;

  @override
  Widget build(BuildContext context) {
    List<ReservationResume> de(List<StatutResa> s) =>
        reservations.where((r) => s.contains(r.statut)).toList();

    final colonnes = [
      _Colonne('En attente', Pastel.orange, de([StatutResa.enAttente]), onOuvrir),
      _Colonne('À retirer', Pastel.bleu, de([StatutResa.confirmee]), onOuvrir),
      _Colonne('Terminées', Pastel.menthe, de([StatutResa.retiree]), onOuvrir),
      _Colonne(
          'Refusées / annulées',
          Pastel.rose,
          de([StatutResa.refusee, StatutResa.expiree, StatutResa.annulee]),
          onOuvrir),
    ];

    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 620 ? 2 : 1);
      const ecart = 12.0;
      final largeur = (c.maxWidth - ecart * (n - 1)) / n;
      return Wrap(
        spacing: ecart,
        runSpacing: ecart,
        children: [
          for (final col in colonnes) SizedBox(width: largeur, child: col),
        ],
      );
    });
  }
}

/// Une colonne : titre, compteur, puis ses cartes.
class _Colonne extends StatelessWidget {
  const _Colonne(this.titre, this.couleur, this.items, this.onOuvrir);

  final String titre;
  final Pastel couleur;
  final List<ReservationResume> items;
  final void Function(ReservationResume) onOuvrir;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: couleur.fond.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(titre,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: couleur.texte)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(12)),
                child: Text('${items.length}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: couleur.texte)),
              ),
            ],
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text('Rien ici pour le moment',
                    style: TextStyle(
                        color: couleur.texte.withValues(alpha: 0.7))),
              ),
            ),
          for (final r in items) _CarteResa(r, couleur, onOuvrir),
        ],
      ),
    );
  }
}

/// Une carte de réservation (liseré coloré à gauche + badges).
class _CarteResa extends StatelessWidget {
  const _CarteResa(this.r, this.couleur, this.onOuvrir);

  final ReservationResume r;
  final Pastel couleur;
  final void Function(ReservationResume) onOuvrir;

  @override
  Widget build(BuildContext context) {
    final styleBadge = TextStyle(
        fontSize: 11, fontWeight: FontWeight.w600, color: couleur.texte);

    final badges = <Widget>[];
    switch (r.statut) {
      case StatutResa.enAttente:
        badges.add(Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: couleur.fond, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Expire dans ', style: styleBadge),
              CompteARebours(limite: r.limite, style: styleBadge),
            ],
          ),
        ));
      case StatutResa.confirmee:
        badges.add(Pastille('Retrait avant ${heureMinute(r.limite)}', couleur));
      case StatutResa.retiree:
        badges.add(Pastille('Retirée à ${heureMinute(r.limite)}', couleur));
      case StatutResa.refusee:
      case StatutResa.expiree:
      case StatutResa.annulee:
        badges.add(Pastille(libelleCloture(r), couleur));
    }
    // RG60 : « Ordonnance requise » tant que la réservation est active.
    if (r.ordonnance &&
        (r.statut == StatutResa.enAttente ||
            r.statut == StatutResa.confirmee)) {
      badges.add(const Pastille('Ordonnance requise', Pastel.rose));
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOuvrir(r),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 5, color: couleur.accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.client,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                            '${r.nbProduits} produit${r.nbProduits > 1 ? 's' : ''}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: CouleursPharmacie.texteDoux)),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: badges),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}