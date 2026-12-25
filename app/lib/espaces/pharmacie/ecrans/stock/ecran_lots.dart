import 'package:material_ui/material_ui.dart';

import '../../models/donnees_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import 'ecran_detail_produit.dart';

enum _Filtre { disponibles, expireBientot, bloques, expires, tous }

const _libelles = {
  _Filtre.disponibles: 'Disponibles',
  _Filtre.expireBientot: 'Expire bientôt',
  _Filtre.bloques: 'Bloqués',
  _Filtre.expires: 'Expirés',
  _Filtre.tous: 'Tous',
};

bool _correspond(Lot l, _Filtre f) => switch (f) {
      _Filtre.disponibles => l.etat == EtatLot.vendable,
      _Filtre.expireBientot =>
        !l.expire && l.joursRestants <= seuilExpirationInfoJ,
      _Filtre.bloques => l.etat == EtatLot.bloque,
      _Filtre.expires => l.expire,
      _Filtre.tous => true,
    };

/// Tous les lots de la pharmacie, triés par date d'expiration.
class EcranLots extends StatefulWidget {
  const EcranLots({super.key, required this.produits, required this.onChange});

  /// Liste partagée avec la page Stock.
  final List<ProduitStock> produits;
  final ValueChanged<ProduitStock> onChange;

  @override
  State<EcranLots> createState() => _EtatLots();
}

class _EtatLots extends State<EcranLots> {
  String _requete = '';
  _Filtre _filtre = _Filtre.disponibles;

  Future<void> _ouvrir(ProduitStock p) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            EcranDetailProduit(produit: p, onChange: widget.onChange)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final q = _requete.trim().toLowerCase();
    // Les lots vides sont masqués.
    final trouves = [
      for (final p in widget.produits)
        for (final l in p.lots)
          if (l.quantite > 0 &&
              (l.numero.toLowerCase().contains(q) ||
                  p.nom.toLowerCase().contains(q) ||
                  p.dci.toLowerCase().contains(q) ||
                  p.codeBarres.contains(q)))
            (p: p, l: l)
    ]..sort((a, b) => a.l.expiration.compareTo(b.l.expiration));
    final visibles =
        trouves.where((e) => _correspond(e.l, _filtre)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lots'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                onChanged: (v) => setState(() => _requete = v),
                decoration: const InputDecoration(
                  hintText: 'Numéro de lot, médicament ou code-barres',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _Filtre.values)
                    FilterChip(
                      label: Text(
                          '${_libelles[f]} (${trouves.where((e) => _correspond(e.l, f)).length})'),
                      selected: _filtre == f,
                      selectedColor: Pastel.menthe.fond,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filtre = f),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visibles.isEmpty
                  ? const Center(
                      child: Text('Aucun lot dans ce filtre.',
                          style:
                              TextStyle(color: CouleursPharmacie.texteDoux)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      itemCount: visibles.length,
                      itemBuilder: (_, i) {
                        final (:p, :l) = visibles[i];
                        final (texte, couleur) = switch (l.etat) {
                          EtatLot.vendable => ('Vendable', Pastel.menthe),
                          EtatLot.bloque => ('Bloqué', Pastel.violet),
                          EtatLot.expire => ('Expiré', Pastel.rose),
                        };
                        return Card(
                          color: Colors.white,
                          child: ListTile(
                            onTap: () => _ouvrir(p),
                            title: Text('Lot ${l.numero} · ${p.nom}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                '${l.quantite} boîte${l.quantite > 1 ? 's' : ''} · expire le ${formaterDate(l.expiration)}'),
                            trailing: Pastille(texte, couleur),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}