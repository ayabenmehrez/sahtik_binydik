import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/depot_stock.dart';
import '../../models/donnees_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import 'ecran_reception_lot.dart';
import '../../widgets/message_pharmacie.dart';

String _prixTexte(double v) => '${v.toStringAsFixed(3).replaceAll('.', ',')} DT';

/// Détail d'un produit : quantités, lots en ordre FEFO, réception.
/// Chaque action est faite en base, puis le produit est relu.
class EcranDetailProduit extends StatefulWidget {
  const EcranDetailProduit(
      {super.key, required this.produit, required this.onChange});

  final ProduitStock produit;
  final void Function(ProduitStock) onChange;

  @override
  State<EcranDetailProduit> createState() => _EtatDetailProduit();
}

class _EtatDetailProduit extends State<EcranDetailProduit> {
  late ProduitStock _p = widget.produit;

  void _appliquer(ProduitStock maj) {
    setState(() => _p = maj);
    widget.onChange(maj);
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  /// Relit le produit depuis la base (les identifiants viennent du chargement).
  Future<void> _recharger() async {
    await rechargerCatalogueStock();
    final frais = catalogueStock.where((x) => x.codeBarres == _p.codeBarres);
    if (frais.isNotEmpty && mounted) _appliquer(frais.first);
  }

  Future<void> _receptionner() async {
    final maj = await Navigator.of(context).push<ProduitStock>(
        MaterialPageRoute(builder: (_) => EcranReceptionLot(produit: _p)));
    if (maj == null || !mounted) return;
    await _recharger();
  }

  Future<void> _basculerBlocage(Lot lot) async {
    final id = lot.id;
    if (id == null) return;
    final bloquer = !lot.bloqueManuel;
    final apres = _p.copyWith(lots: [
      for (final l in _p.lots)
        identical(l, lot) ? l.copyWith(bloqueManuel: bloquer) : l
    ]);

    // RG54 : avertissement, mais l'action reste autorisée.
    if (bloquer && apres.physique < _p.reserve) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => DialoguePharmacie(
          title: const Text('Des boîtes sont réservées'),
          content: Text(
              '${_p.reserve} boîte${_p.reserve > 1 ? 's sont réservées' : ' est réservée'}. '
              'Après ce blocage, il ne restera que ${apres.physique} boîte${apres.physique > 1 ? 's' : ''} vendable${apres.physique > 1 ? 's' : ''}. '
              'Une alerte « réservation à risque » sera ouverte.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Retour')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Bloquer quand même')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    try {
      await bloquerLotDb(id, bloquer);
      await _recharger();
      _message(bloquer ? 'Lot bloqué.' : 'Lot débloqué.');
    } on PostgrestException catch (e) {
      _message(e.message == 'blocage_auto_non_levable'
          ? 'Le blocage automatique n\'est pas levable.'
          : 'Refusé : ${e.message}');
    } catch (e) {
      _message('Erreur : $e');
    }
  }

  Future<void> _modifierTarif() async {
    final res = await showDialog<(double, int)>(
        context: context, builder: (_) => _DialogueTarif(produit: _p));
    if (res == null || !mounted) return;
    final sid = idStock[_p];
    if (sid == null) {
      _message('Produit sans ligne de stock : réceptionnez-le d\'abord.');
      return;
    }
    try {
      await modifierTarifDb(sid, res.$1, res.$2);
      await _recharger();
      _message('Prix et seuil enregistrés.');
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    } catch (e) {
      _message('Erreur : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lots = _p.lotsTries;
    final premier = _p.premierLotFefo;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Produit'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _entete(),
                const SizedBox(height: 14),
                _quantites(),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: CouleursPharmacie.bordure),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Lots (ordre de sortie FEFO)',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      const Text(
                          'Le lot qui expire en premier sort en premier. Les lots bloqués ou expirés ne sont jamais vendus.',
                          style: TextStyle(
                              fontSize: 12, color: CouleursPharmacie.texteDoux)),
                      const SizedBox(height: 8),
                      if (lots.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                              child: Text('Aucun lot : réceptionnez du stock.',
                                  style: TextStyle(
                                      color: CouleursPharmacie.texteDoux))),
                        ),
                      for (final l in lots)
                        _CarteLot(
                          lot: l,
                          sortEnPremier: identical(l, premier),
                          onBloquer: () => _basculerBlocage(l),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Pastel.menthe.accent,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _receptionner,
            icon: const Icon(Icons.add_box_rounded),
            label: const Text('Réceptionner un lot',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  Widget _entete() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Pastel.bleu.fond.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_p.nom,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Pastel.bleu.texte)),
          const SizedBox(height: 2),
          Text('${_p.dci} · ${_p.dosage} · ${_p.forme}',
              style: TextStyle(color: Pastel.bleu.texte)),
          const SizedBox(height: 4),
          Text('Code-barres : ${_p.codeBarres}',
              style: TextStyle(fontSize: 12, color: Pastel.bleu.texte)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (_p.surOrdonnance) const Pastille('Ordonnance requise', Pastel.rose),
              if (_p.rupture) const Pastille('Rupture', Pastel.rose),
              if (_p.stockBas) const Pastille('Stock bas', Pastel.jaune),
              if (_p.expireBientot) const Pastille('Expire bientôt', Pastel.orange),
              if (_p.aLotBloque) const Pastille('Lot bloqué', Pastel.violet),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quantites() {
    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth >= 520 ? 4 : 2;
      const ecart = 10.0;
      final w = (c.maxWidth - ecart * (n - 1)) / n;
      Widget mini(String l, String v, Pastel p) =>
          SizedBox(width: w, child: _Mini(l, v, p));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: ecart,
            runSpacing: ecart,
            children: [
              mini('Physique vendable', '${_p.physique}', Pastel.menthe),
              mini('Réservé', '${_p.reserve}', Pastel.orange),
              mini('Disponible', '${_p.disponible}', Pastel.bleu),
              mini('Prix', _p.prix == null ? 'Aucun' : _prixTexte(_p.prix!),
                  Pastel.violet),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('Seuil d\'alerte : ${_p.seuilAlerte} boîtes',
                    style: const TextStyle(color: CouleursPharmacie.texteDoux)),
              ),
              if (_p.enStock)
                TextButton.icon(
                  onPressed: _modifierTarif,
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('Prix et seuil'),
                ),
            ],
          ),
        ],
      );
    });
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.libelle, this.valeur, this.couleur);

  final String libelle;
  final String valeur;
  final Pastel couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: couleur.fond, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(valeur,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: couleur.texte)),
          ),
          const SizedBox(height: 2),
          Text(libelle, style: TextStyle(fontSize: 11, color: couleur.texte)),
        ],
      ),
    );
  }
}

class _CarteLot extends StatelessWidget {
  const _CarteLot(
      {required this.lot, required this.sortEnPremier, required this.onBloquer});

  final Lot lot;
  final bool sortEnPremier;
  final VoidCallback onBloquer;

  @override
  Widget build(BuildContext context) {
    final etat = lot.etat;
    final couleur = switch (etat) {
      EtatLot.vendable => Pastel.menthe,
      EtatLot.bloque => Pastel.violet,
      EtatLot.expire => Pastel.rose,
    };
    final libelleEtat = switch (etat) {
      EtatLot.vendable => 'Vendable',
      EtatLot.bloque => lot.bloqueAuto && !lot.bloqueManuel
          ? 'Bloqué automatiquement'
          : 'Bloqué (manuel)',
      EtatLot.expire => 'Expiré',
    };

    Widget? action;
    if (etat == EtatLot.expire) {
      action = null;
    } else if (lot.bloqueAuto) {
      action = const Text('Blocage automatique J-15 : non levable',
          style: TextStyle(fontSize: 12, color: CouleursPharmacie.texteDoux));
    } else {
      action = TextButton(
        onPressed: onBloquer,
        child: Text(lot.bloqueManuel ? 'Débloquer le lot' : 'Bloquer le lot'),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: couleur.fond.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: couleur.accent,
                borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(14)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Lot ${lot.numero}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                        ),
                        Text('${lot.quantite} boîte${lot.quantite > 1 ? 's' : ''}',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                        lot.expire
                            ? 'Expiré le ${formaterDate(lot.expiration)}'
                            : 'Expire le ${formaterDate(lot.expiration)} (dans ${lot.joursRestants} j)',
                        style: const TextStyle(
                            fontSize: 12, color: CouleursPharmacie.texteDoux)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Pastille(libelleEtat, couleur),
                        if (sortEnPremier)
                          const Pastille('Sort en premier', Pastel.bleu),
                        if (!lot.expire &&
                            lot.joursRestants <= seuilExpirationUrgentJ)
                          const Pastille('Expiration urgente', Pastel.orange),
                      ],
                    ),
                    if (action != null) ...[
                      const SizedBox(height: 4),
                      Align(alignment: Alignment.centerLeft, child: action),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogueTarif extends StatefulWidget {
  const _DialogueTarif({required this.produit});

  final ProduitStock produit;

  @override
  State<_DialogueTarif> createState() => _EtatDialogueTarif();
}

class _EtatDialogueTarif extends State<_DialogueTarif> {
  late final _prix = TextEditingController(
      text: widget.produit.prix?.toStringAsFixed(3).replaceAll('.', ',') ?? '');
  late final _seuil =
      TextEditingController(text: '${widget.produit.seuilAlerte}');
  String? _erreur;

  @override
  void dispose() {
    _prix.dispose();
    _seuil.dispose();
    super.dispose();
  }

  void _valider() {
    final prix = double.tryParse(_prix.text.trim().replaceAll(',', '.'));
    final seuil = int.tryParse(_seuil.text.trim());
    if (prix == null || prix <= 0) {
      setState(() => _erreur = 'Le prix doit être supérieur à 0.');
      return;
    }
    if (seuil == null || seuil < 0) {
      setState(() => _erreur = 'Le seuil doit être un entier positif.');
      return;
    }
    Navigator.pop(context, (prix, seuil));
  }

  @override
  Widget build(BuildContext context) {
    return DialoguePharmacie(
      title: const Text('Prix et seuil d\'alerte'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _prix,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(hintText: 'Prix en DT (ex. 2,300)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _seuil,
            keyboardType: TextInputType.number,
            decoration:
                const InputDecoration(hintText: 'Seuil d\'alerte (boîtes)'),
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 8),
            Text(_erreur!,
                style: const TextStyle(color: CouleursPharmacie.erreur)),
          ],
          const SizedBox(height: 8),
          const Text(
              'Les réservations existantes gardent leur prix figé.',
              style: TextStyle(
                  fontSize: 12, color: CouleursPharmacie.texteDoux)),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(onPressed: _valider, child: const Text('Enregistrer')),
      ],
    );
  }
}