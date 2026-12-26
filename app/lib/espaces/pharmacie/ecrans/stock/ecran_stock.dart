import 'package:material_ui/material_ui.dart';

import '../../models/donnees_stock.dart';
import '../../models/depot_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import 'ecran_detail_produit.dart';
import 'ecran_reception_lot.dart';
import 'ecran_lots.dart';
import '../catalogue/ecran_catalogue.dart';
import '../../widgets/message_pharmacie.dart';

enum FiltreStock { tous, rupture, stockBas, expireBientot, bloque }

String _libelleFiltre(FiltreStock f) => switch (f) {
      FiltreStock.tous => 'Tous',
      FiltreStock.rupture => 'Rupture',
      FiltreStock.stockBas => 'Stock bas',
      FiltreStock.expireBientot => 'Expire bientôt',
      FiltreStock.bloque => 'Bloqués',
    };

bool _correspond(ProduitStock p, FiltreStock f) => switch (f) {
      FiltreStock.tous => true,
      FiltreStock.rupture => p.rupture,
      FiltreStock.stockBas => p.stockBas,
      FiltreStock.expireBientot => p.expireBientot,
      FiltreStock.bloque => p.aLotBloque,
    };

/// Page Stock (données factices pour l'instant).
class EcranStock extends StatefulWidget {
  const EcranStock({super.key});

  @override
  State<EcranStock> createState() => _EtatStock();
}

class _EtatStock extends State<EcranStock> {
  final List<ProduitStock> _catalogue = catalogueStock;
  final _recherche = TextEditingController();
  FiltreStock _filtre = FiltreStock.tous;

  bool _charge = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      await rechargerCatalogueStock();
      if (mounted) setState(() { _charge = false; _erreur = null; });
    } catch (e) {
      if (mounted) setState(() { _charge = false; _erreur = '$e'; });
    }
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  List<ProduitStock> get _enStock => _catalogue.where((p) => p.enStock).toList();

  void _maj(ProduitStock p) {
    setState(() {
      final i = _catalogue.indexWhere((x) => x.codeBarres == p.codeBarres);
      if (i >= 0) _catalogue[i] = p;
    });
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  Future<void> _receptionner() async {
    // Dialogue avec saisie clavier, douchette ou caméra.
    final code = await demanderCodeBarres(context);
    if (!mounted) return;
    if (code == null || code.isEmpty) {
      _message('Aucun code reçu.');
      return;
    }

    final trouves = _catalogue.where((p) => p.codeBarres == code);
    if (trouves.isEmpty) {
      final ajouter = await showDialog<bool>(
        context: context,
        builder: (ctx) => DialoguePharmacie(
          title: const Text('Code détecté, produit inconnu'),
          content: Text(code),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Fermer')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ajouter au catalogue')),
          ],
        ),
      );
      if (ajouter == true && mounted) await ajouterMedicament(context, code);
      return;
    }
    _message('Code détecté : ${trouves.first.nom}');
    final maj = await Navigator.of(context).push<ProduitStock>(MaterialPageRoute(
        builder: (_) => EcranReceptionLot(produit: trouves.first)));
    if (maj != null && mounted) await _charger();
  }

  Future<void> _ouvrir(ProduitStock p) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => EcranDetailProduit(produit: p, onChange: _maj)));
    if (mounted) setState(() {});
  }

  Future<void> _voirLots() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => EcranLots(produits: _catalogue, onChange: _maj)));
  }

  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_erreur != null) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Lecture impossible : $_erreur')));
    }
    final requete = _recherche.text.trim().toLowerCase();
    final visibles = _enStock.where((p) {
      if (!_correspond(p, _filtre)) return false;
      if (requete.isEmpty) return true;
      return p.nom.toLowerCase().contains(requete) ||
          p.dci.toLowerCase().contains(requete) ||
          p.codeBarres.contains(requete);
    }).toList();

    return LayoutBuilder(builder: (context, c) {
      final colonnes = c.maxWidth >= 760 ? 2 : 1;
      const ecart = 12.0;
      final largeur = (c.maxWidth - 40 - ecart * (colonnes - 1)) / colonnes;

      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Stock',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          // Wrap : les boutons passent à la ligne sur un petit téléphone.
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _voirLots,
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Voir les lots'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: Pastel.menthe.accent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                onPressed: _receptionner,
                icon: const Icon(Icons.add_box_rounded),
                label: const Text('Réceptionner'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Rechercher par nom, DCI ou code-barres',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in FiltreStock.values)
                FilterChip(
                  label: Text(
                      '${_libelleFiltre(f)} (${_enStock.where((p) => _correspond(p, f)).length})'),
                  selected: _filtre == f,
                  selectedColor: Pastel.menthe.fond,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _filtre = f),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (visibles.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text('Aucun produit ne correspond.',
                    style: TextStyle(color: CouleursPharmacie.texteDoux)),
              ),
            )
          else
            Wrap(
              spacing: ecart,
              runSpacing: ecart,
              children: [
                for (final p in visibles)
                  SizedBox(
                      width: largeur,
                      child: _CarteProduit(p, () => _ouvrir(p))),
              ],
            ),
        ],
      );
    });
  }
}

class _CarteProduit extends StatelessWidget {
  const _CarteProduit(this.p, this.onTap);

  final ProduitStock p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final couleur =
        p.rupture ? Pastel.rose : (p.stockBas ? Pastel.jaune : Pastel.menthe);
    final niveau = (p.disponible / (p.seuilAlerte * 3 == 0 ? 1 : p.seuilAlerte * 3))
        .clamp(0.0, 1.0);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CouleursPharmacie.bordure),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.nom,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('${p.dci} · ${p.forme}',
                  style: const TextStyle(
                      fontSize: 12, color: CouleursPharmacie.texteDoux)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (p.rupture) const Pastille('Rupture', Pastel.rose),
                  if (p.stockBas) const Pastille('Stock bas', Pastel.jaune),
                  if (p.expireBientot)
                    const Pastille('Expire bientôt', Pastel.orange),
                  if (p.aLotBloque) const Pastille('Lot bloqué', Pastel.violet),
                  if (p.surOrdonnance) const Pastille('Ordonnance', Pastel.bleu),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: niveau,
                  minHeight: 8,
                  backgroundColor: couleur.fond,
                  valueColor: AlwaysStoppedAnimation(couleur.accent),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                  'Physique ${p.physique} · Réservé ${p.reserve} · Disponible ${p.disponible}',
                  style: const TextStyle(
                      fontSize: 12, color: CouleursPharmacie.texteDoux)),
            ],
          ),
        ),
      ),
    );
  }
}