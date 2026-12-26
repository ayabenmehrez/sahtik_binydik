import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/depot_stock.dart';
import '../../models/donnees_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import '../../widgets/scanner_camera.dart';
import '../../widgets/message_pharmacie.dart';

/// delai_annulation_vente_s (cahier V16, annexe B) : seule l'affichage du
/// bouton dépend de ce délai ; la base refuse l'annulation si elle est tardive.
const _delaiAnnulation = Duration(seconds: 10);

const _vert = Color(0xFF0B8A6F);
const _fonce = Color(0xFF0B3B32);
const _clair = Color(0xFFDDF5EC);

String _dt(double v) => '${v.toStringAsFixed(3).replaceAll('.', ',')} DT';

/// Vente rapide ou multiple, enregistrée en base (vente_comptoir).
class EcranVente extends StatefulWidget {
  const EcranVente({super.key});

  @override
  State<EcranVente> createState() => _EtatVente();
}

class _EtatVente extends State<EcranVente> {
  final _saisie = TextEditingController();
  final _focus = FocusNode();

  /// Code-barres -> quantité.
  final Map<String, int> _panier = {};

  /// Dernière vente enregistrée, annulable pendant quelques secondes.
  String? _operation;
  Timer? _minuteur;
  bool _enCours = false;

  @override
  void dispose() {
    _minuteur?.cancel();
    _saisie.dispose();
    _focus.dispose();
    super.dispose();
  }

  ProduitStock _produit(String code) =>
      catalogueStock.firstWhere((p) => p.codeBarres == code);

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  void _ajouter(ProduitStock p) {
    final q = (_panier[p.codeBarres] ?? 0) + 1;
    if (q > p.disponible) {
      _message('${p.nom} : disponible ${p.disponible}.');
    } else {
      setState(() => _panier[p.codeBarres] = q);
    }
    _saisie.clear();
    setState(() {});
    _focus.requestFocus();
  }

  void _retirer(String code) => setState(() {
        final q = _panier[code]! - 1;
        q == 0 ? _panier.remove(code) : _panier[code] = q;
      });

  /// Entrée clavier, douchette USB ou caméra.
  void _soumettre(String texte) {
    final code = texte.trim();
    final trouves =
        catalogueStock.where((p) => p.enStock && p.codeBarres == code);
    if (trouves.isEmpty) {
      _message('Code-barres $code introuvable dans le stock.');
      _saisie.clear();
      setState(() {});
      _focus.requestFocus();
    } else {
      _message('Code détecté : ${trouves.first.nom}');
      _ajouter(trouves.first);
    }
  }

  Future<void> _scanner() async {
    final code = await scannerAvecCamera(context);
    if (code != null && mounted) _soumettre(code);
  }

  Future<void> _valider() async {
    if (_enCours) return;
    if (_panier.keys.any((c) => _produit(c).surOrdonnance)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => DialoguePharmacie(
          title: const Text('Produit sur ordonnance'),
          content: const Text('Avez-vous vérifié l\'ordonnance ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Non')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Oui, vendre')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    setState(() => _enCours = true);
    try {
      final res = await venteComptoirDb(Map.of(_panier));
      if (!mounted) return;

      if (res['code'] != 'ok') {
        if (res['code'] == 'refuse') {
          final details = [
            for (final l in (res['lignes'] as List))
              '${(l as Map)['code_barres']} : '
                  '${l['statut'] == 'stock_insuffisant' ? 'stock insuffisant (${l['disponible'] ?? 0})' : 'code inconnu'}'
          ].join(' ; ');
          _message('Vente refusée : $details');
        } else {
          _message('Panier invalide.');
        }
        return;
      }

      _minuteur?.cancel();
      _minuteur = Timer(_delaiAnnulation, () {
        if (mounted) setState(() => _operation = null);
      });
      setState(() {
        _operation = res['operation_id'] as String;
        _panier.clear();
      });
      await rechargerCatalogueStock();
      if (mounted) setState(() {});
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    } catch (e) {
      _message('Erreur : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _annuler() async {
    final id = _operation;
    if (id == null) return;
    try {
      final res = await annulerVenteDb(id);
      if (!mounted) return;
      _minuteur?.cancel();
      setState(() => _operation = null);
      if (res['code'] == 'ok') {
        await rechargerCatalogueStock();
        if (mounted) setState(() {});
        _message('Vente annulée.');
      } else {
        _message(res['code'] == 'delai_depasse'
            ? 'Délai d\'annulation dépassé.'
            : 'Cette vente ne peut plus être annulée.');
      }
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _saisie.text.trim().toLowerCase();
    final suggestions = q.isEmpty
        ? <ProduitStock>[]
        : catalogueStock
            .where((p) =>
                p.enStock &&
                (p.nom.toLowerCase().contains(q) ||
                    p.dci.toLowerCase().contains(q)))
            .take(5)
            .toList();
    final total = _panier.entries
        .fold(0.0, (s, e) => s + _produit(e.key).prix! * e.value);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _entete(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Material(
          elevation: 6,
          shadowColor: const Color(0x330B8A6F),
          borderRadius: BorderRadius.circular(22),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: _clair, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.qr_code_scanner_rounded, color: _fonce),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _saisie,
                  focusNode: _focus,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _soumettre,
                  decoration: const InputDecoration(
                    hintText: 'Scanner un code-barres ou chercher un produit…',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              if (cameraDisponible)
                IconButton(
                  tooltip: 'Scanner avec la caméra',
                  icon: const Icon(Icons.photo_camera_rounded,
                      color: _fonce, size: 30),
                  onPressed: _scanner,
                ),
            ]),
          ),
        ),
        for (final p in suggestions)
          ListTile(
            title: Text(p.nom),
            subtitle: Text('${_dt(p.prix!)} · disponible ${p.disponible}'),
            trailing: const Icon(Icons.add_circle_outline),
            onTap: () => _ajouter(p),
          ),
        if (_operation != null)
          Card(
            color: Pastel.menthe.fond,
            child: ListTile(
              title: const Text('Vente enregistrée'),
              trailing: TextButton(
                  onPressed: _annuler, child: const Text('Annuler la vente')),
            ),
          ),
        const SizedBox(height: 12),
        if (_panier.isEmpty && suggestions.isEmpty) _panierVide(),
        for (final e in _panier.entries)
          Card(
            color: Colors.white,
            child: ListTile(
              title: Text(_produit(e.key).nom),
              subtitle: Text(_dt(_produit(e.key).prix! * e.value)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                      onPressed: () => _retirer(e.key),
                      icon: const Icon(Icons.remove)),
                  Text('${e.value}'),
                  IconButton(
                      onPressed: () => _ajouter(_produit(e.key)),
                      icon: const Icon(Icons.add)),
                ],
              ),
            ),
          ),
        if (_panier.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Total : ${_dt(total)}',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          BoutonPharmacie(
              texte: 'Valider la vente',
              enCours: _enCours,
              onPressed: _valider),
        ],
          ]),
        ),
      ],
    );
  }

  Widget _entete() => Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF1FCF8), Color(0xFFB9EBD9)]),
          borderRadius: BorderRadius.vertical(
              bottom: Radius.elliptical(400, 50)),
        ),
        child: const Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Vente rapide',
                  style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: _fonce)),
              SizedBox(height: 4),
              Text('Scannez un code-barres ou recherchez un produit'),
            ]),
          ),
          Icon(Icons.add_shopping_cart_rounded, size: 76, color: _vert),
        ]),
      );

  Widget _panierVide() => Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 36),
          child: Column(children: [
            Container(
              width: 210,
              height: 150,
              decoration: BoxDecoration(
                  color: _clair, borderRadius: BorderRadius.circular(70)),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code_scanner_rounded,
                        size: 68, color: _fonce),
                    const SizedBox(height: 10),
                    // Petit code-barres dessiné
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (final l in [3, 1, 2, 4, 1, 3, 1, 2, 4, 2, 1, 3])
                        Container(
                            width: l * 1.5,
                            height: 26,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            color: _fonce),
                    ]),
                  ]),
            ),
            const SizedBox(height: 20),
            const Text('Le panier est vide.',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _fonce)),
            const SizedBox(height: 8),
            const Text(
                'Commencez par scanner un produit\nou effectuer une recherche.',
                textAlign: TextAlign.center,
                style: TextStyle(color: CouleursPharmacie.texteDoux)),
            const SizedBox(height: 16),
            const Align(
                alignment: Alignment.centerLeft,
                child: Icon(Icons.eco_rounded,
                    size: 70, color: Color(0xFF9ED9C3))),
          ]),
        ),
      );
}