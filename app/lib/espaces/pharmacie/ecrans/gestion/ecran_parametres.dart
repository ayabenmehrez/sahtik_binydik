import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/message_pharmacie.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Un réglage de la table parametre_pharmacie (cahier V16, annexe B).
class _Reglage {
  const _Reglage(this.cle, this.libelle, this.unite, this.defaut,
      {this.min = 1, this.max = 10000});
  final String cle, libelle, unite;
  final int defaut, min, max;
}

class _Groupe {
  const _Groupe(this.titre, this.icone, this.couleur, this.reglages);
  final String titre;
  final IconData icone;
  final MaterialColor couleur;
  final List<_Reglage> reglages;
}

const _groupes = [
  _Groupe('Réservations', Icons.shopping_bag_rounded, Colors.orange, [
    _Reglage('delai_reponse_max_min', 'Expiration sans réponse', 'minutes', 60,
        max: 180),
    _Reglage('delai_rappel_min', 'Rappel au pharmacien', 'minutes', 30),
    _Reglage('delai_retrait_min', 'Délai de retrait', 'minutes', 60),
    _Reglage('rappel_retrait_avant_min', 'Rappel au client avant la limite',
        'minutes', 15),
    _Reglage('fenetre_avant_fermeture_min', 'Marge avant la fermeture',
        'minutes', 30),
  ]),
  _Groupe('Limites par client', Icons.person_rounded, Colors.pink, [
    _Reglage('max_quantite_reservee_client', 'Maximum sans ordonnance',
        'boîtes', 5,
        max: 20),
    _Reglage('max_quantite_reservee_ordonnance', 'Maximum sur ordonnance',
        'boîtes', 9,
        max: 20),
    _Reglage('fenetre_limite_reservation_j', 'Période de calcul', 'jours', 90),
  ]),
  _Groupe('Ventes', Icons.point_of_sale_rounded, Colors.deepPurple, [
    _Reglage('delai_annulation_vente_s', 'Annulation d’une vente', 'secondes',
        10),
  ]),
  _Groupe('Stock et expiration', Icons.inventory_2_rounded, Colors.teal, [
    _Reglage('seuil_quantite_limitee', 'Seuil « quantité limitée »', 'boîtes', 2),
    _Reglage('delai_stock_a_confirmer_h', 'Stock « à confirmer » après',
        'heures ouvrées', 24),
    _Reglage('seuil_expiration_info_j', 'Alerte d’expiration', 'jours', 90),
    _Reglage('seuil_expiration_urgent_j', 'Alerte urgente', 'jours', 30),
    _Reglage('delai_blocage_auto_j', 'Blocage automatique du lot', 'jours', 15),
  ]),
  _Groupe('Statistiques', Icons.insights_rounded, Colors.blue, [
    _Reglage('fenetre_ventes_j', 'Période des ventes', 'jours', 30),
    _Reglage('jours_couverture_souhaites', 'Couverture souhaitée', 'jours', 14),
    _Reglage('seuil_dormant_j', 'Produit dormant après', 'jours', 60),
    _Reglage('rayon_demande_km', 'Rayon de la demande', 'km', 5),
    _Reglage('fenetre_demande_j', 'Période de la demande', 'jours', 30),
  ]),
];

final _tous = [for (final g in _groupes) ...g.reglages];

class EcranParametres extends StatefulWidget {
  const EcranParametres({super.key});
  @override
  State<EcranParametres> createState() => _EcranParametresState();
}

class _EcranParametresState extends State<EcranParametres> {
  final _c = {for (final r in _tous) r.cle: TextEditingController()};
  String? _id;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  Future<void> _charger() async {
    try {
      final p = await _db.from('parametre_pharmacie').select().maybeSingle();
      if (!mounted || p == null) return;
      for (final r in _tous) {
        _c[r.cle]!.text = '${p[r.cle]}';
      }
      setState(() => _id = p['pharmacie_id'] as String);
    } catch (e) {
      if (mounted) _message('Lecture impossible : $e');
    }
  }

  /// EF2.5 : si le rappel n'est plus inférieur à l'expiration,
  /// proposer la moitié de l'expiration.
  Future<bool> _proposerRappel(int rappel) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => DialoguePharmacie(
          title: const Text('Ajuster le rappel ?'),
          content: Text('Le rappel doit arriver avant l’expiration. '
              'Le mettre à $rappel minutes ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Oui')),
          ],
        ),
      ) ??
      false;

  Future<void> _enregistrer() async {
    final v = <String, int>{};
    for (final r in _tous) {
      final n = int.tryParse(_c[r.cle]!.text.trim());
      if (n == null || n < r.min || n > r.max) {
        return _message('${r.libelle} : entre ${r.min} et ${r.max}.');
      }
      v[r.cle] = n;
    }

    if (v['delai_rappel_min']! >= v['delai_reponse_max_min']!) {
      final moitie = v['delai_reponse_max_min']! ~/ 2;
      if (!await _proposerRappel(moitie) || !mounted) return;
      v['delai_rappel_min'] = moitie;
      _c['delai_rappel_min']!.text = '$moitie';
    }
    if (v['rappel_retrait_avant_min']! >= v['delai_retrait_min']!) {
      return _message('Le rappel au client doit être plus court que le retrait.');
    }
    if (v['seuil_expiration_urgent_j']! >= v['seuil_expiration_info_j']!) {
      return _message('L’alerte urgente doit venir après la première alerte.');
    }
    if (v['delai_blocage_auto_j']! >= v['seuil_expiration_urgent_j']!) {
      return _message('Le blocage doit venir après l’alerte urgente.');
    }

    setState(() => _enCours = true);
    try {
      final r = await _db
          .from('parametre_pharmacie')
          .update(v)
          .eq('pharmacie_id', _id!)
          .select('pharmacie_id');
      if (mounted) {
        _message(r.isEmpty
            ? 'Modification refusée.'
            : 'Paramètres enregistrés.');
      }
    } catch (e) {
      if (mounted) _message('Échec : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  /// Ajoute ou retire 1, sans sortir des limites.
  void _changer(_Reglage r, int pas) {
    final v = int.tryParse(_c[r.cle]!.text.trim()) ?? r.defaut;
    _c[r.cle]!.text = '${(v + pas).clamp(r.min, r.max)}';
  }

  Widget _bouton(IconData i, MaterialColor c, VoidCallback action) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: action,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
              color: c.shade50, borderRadius: BorderRadius.circular(10)),
          child: Icon(i, size: 18, color: c.shade800),
        ),
      );

  Widget _ligne(_Reglage r, MaterialColor c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.libelle,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(r.unite,
                      style: const TextStyle(
                          fontSize: 12, color: CouleursPharmacie.texteDoux)),
                ]),
          ),
          _bouton(Icons.remove_rounded, c, () => _changer(r, -1)),
          SizedBox(
            width: 56,
            child: TextField(
              controller: _c[r.cle],
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none),
            ),
          ),
          _bouton(Icons.add_rounded, c, () => _changer(r, 1)),
        ]),
      );

  Widget _carte(_Groupe g) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CouleursPharmacie.bordure)),
        child: Column(children: [
          Row(children: [
            Icon(g.icone, size: 18, color: g.couleur.shade700),
            const SizedBox(width: 8),
            Text(g.titre,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: g.couleur.shade800)),
          ]),
          const SizedBox(height: 4),
          for (var k = 0; k < g.reglages.length; k++) ...[
            if (k > 0) const Divider(height: 1, color: Color(0xFFEDF2F1)),
            _ligne(g.reglages[k], g.couleur),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (_id == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Paramètres',
                    style:
                        TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                for (final g in _groupes) _carte(g),
                FilledButton.icon(
                  onPressed: _enCours ? null : _enregistrer,
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Enregistrer'),
                ),
              ]),
        ),
      ),
    ]);
  }
}