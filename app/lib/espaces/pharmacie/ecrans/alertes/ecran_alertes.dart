import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/nom_medicament.dart';
import '../../models/donnees_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import '../../widgets/message_pharmacie.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Étiquette et couleur de chaque type d'alerte (alerte.type, cahier V16 §3.8).
(String, Pastel) _style(String type) => switch (type) {
      'rupture' => ('Rupture', Pastel.rose),
      'stock_bas' => ('Stock bas', Pastel.jaune),
      'expiration_90' => ('Expire sous 90 jours', Pastel.orange),
      'expiration_30' => ('Expire sous 30 jours', Pastel.rose),
      'lot_bloque_expiration' => ('Lot bloqué (expiration)', Pastel.violet),
      'lot_expire' => ('Lot expiré', Pastel.rose),
      'rappel_faible_stock' => ('Rappel stock faible', Pastel.jaune),
      'reservation_a_risque' => ('Réservation à risque', Pastel.orange),
      _ => (type, Pastel.turquoise),
    };

String _libelleEvenement(String type) => switch (type) {
      'code_barres_inconnu' => 'Code-barres inconnu',
      'stock_insuffisant' => 'Stock insuffisant',
      'retrait_a_confirmer' => 'Retrait à confirmer',
      _ => type,
    };

/// Alertes de la pharmacie (table alerte) et ventes de caisse à corriger.
class EcranAlertes extends StatefulWidget {
  const EcranAlertes({super.key});

  @override
  State<EcranAlertes> createState() => _EtatAlertes();
}

class _EtatAlertes extends State<EcranAlertes> {
  List<Map<String, dynamic>> _alertes = [];
  List<Map<String, dynamic>> _evenements = [];
  bool _charge = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final uid = _db.auth.currentUser!.id;
      final ph = await _db
          .from('pharmacien')
          .select('pharmacie_id')
          .eq('id', uid)
          .maybeSingle();
      final pid = ph?['pharmacie_id'] as String?;
      if (pid == null) {
        setState(() {
          _charge = false;
          _erreur = 'Aucune pharmacie rattachée à ce compte.';
        });
        return;
      }
      final al = await _db
          .from('alerte')
          .select('id, type, cree_le, '
              'stock_pharmacie(medicament(nom_commercial, dosage)), '
              'lot(numero_lot, date_expiration)')
          .eq('pharmacie_id', pid)
          .neq('etat', 'resolue')
          .order('cree_le', ascending: false);
      final ev = await _db
          .from('evenement_integration')
          .select('id, type, code_barres, quantite, cree_le')
          .eq('pharmacie_id', pid)
          .eq('statut', 'a_corriger')
          .order('cree_le', ascending: false);
      if (!mounted) return;
      setState(() {
        _alertes = List<Map<String, dynamic>>.from(al);
        _evenements = List<Map<String, dynamic>>.from(ev);
        _charge = false;
        _erreur = null;
      });
    } catch (e) {
      if (mounted) setState(() { _charge = false; _erreur = '$e'; });
    }
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  Future<void> _corriger(String id, String action) async {
    try {
      final res = Map<String, dynamic>.from(await _db.rpc('corriger_evenement',
          params: {'p_evenement_id': id, 'p_action': action}) as Map);
      _message(switch (res['code']) {
        'ok' => 'Vente de caisse corrigée.',
        'toujours_a_corriger' =>
          'Toujours impossible : ajoutez d\'abord le produit ou le stock.',
        'reservation_non_confirmee' => 'La réservation n\'est plus confirmée.',
        'deja_traite' => 'Déjà traité.',
        _ => 'Action impossible (${res['code']}).',
      });
      await _charger();
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    }
  }

  String _produit(Map<String, dynamic> a) {
    final m = (a['stock_pharmacie'] as Map?)?['medicament'] as Map?;
    if (m == null) return '';
    return nomMedicament(m['nom_commercial'], m['dosage']);
  }

  String _lot(Map<String, dynamic> a) {
    final l = a['lot'] as Map?;
    if (l == null) return '';
    final d = DateTime.parse(l['date_expiration'] as String);
    return 'Lot ${l['numero_lot']} · expire le ${formaterDate(d)}';
  }

  Widget _carteEvenement(Map<String, dynamic> e) {
    final type = e['type'] as String? ?? '';
    final id = e['id'] as String;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Pastille(_libelleEvenement(type), Pastel.violet),
            const SizedBox(height: 6),
            Text('Code ${e['code_barres']} · quantité ${e['quantite']}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Wrap(spacing: 8, children: [
              if (type == 'retrait_a_confirmer')
                FilledButton(
                    onPressed: () => _corriger(id, 'valider_retrait'),
                    child: const Text('Valider le retrait'))
              else
                OutlinedButton(
                    onPressed: () => _corriger(id, 'reappliquer'),
                    child: const Text('Réappliquer')),
              TextButton(
                  onPressed: () => _corriger(id, 'ignorer'),
                  child: const Text('Ignorer')),
            ]),
          ],
        ),
      ),
    );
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
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            const Expanded(
                child: Text('Alertes',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
            IconButton(
                tooltip: 'Actualiser',
                onPressed: _charger,
                icon: const Icon(Icons.refresh_rounded)),
          ]),
          if (_evenements.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Ventes de caisse à corriger (${_evenements.length})',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final e in _evenements) _carteEvenement(e),
            const SizedBox(height: 16),
          ],
          Text('Alertes de stock (${_alertes.length})',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (_alertes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                  child: Text('Aucune alerte en cours.',
                      style: TextStyle(color: CouleursPharmacie.texteDoux))),
            ),
          for (final a in _alertes)
            Card(
              color: Colors.white,
              child: ListTile(
                title: Align(
                    alignment: Alignment.centerLeft,
                    child: Pastille(_style(a['type'] as String).$1,
                        _style(a['type'] as String).$2)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_produit(a).isEmpty ? 'Produit' : _produit(a),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: CouleursPharmacie.texte)),
                      if (_lot(a).isNotEmpty) Text(_lot(a)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}