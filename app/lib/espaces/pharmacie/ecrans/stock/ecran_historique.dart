import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/nom_medicament.dart';
import '../../theme/theme_pharmacie.dart';

const _types = {
  'entree': 'Entrée',
  'vente': 'Vente',
  'annulation_vente': 'Vente annulée',
  'reservation_retiree': 'Réservation retirée',
  'correction': 'Correction',
  'perte': 'Perte',
  'retour_fournisseur': 'Retour fournisseur',
};
const _sources = {
  'scan': 'Scan',
  'import': 'Import',
  'caisse': 'Caisse',
  'manuel': 'Saisie manuelle',
};

const _motifs = {
  'stock_indisponible': 'Stock indisponible',
  'vendu_comptoir': 'Vendu au comptoir',
  'stock_manquant': 'Stock manquant',
  'autre': 'Autre',
};

/// Historique des mouvements de stock (EF4.4), en lecture seule.
class EcranHistorique extends StatefulWidget {
  const EcranHistorique({super.key});

  @override
  State<EcranHistorique> createState() => _EcranHistoriqueState();
}

class _EcranHistoriqueState extends State<EcranHistorique> {
  int? _jours = 30; // null = tout
  String _recherche = '';
  late Future<List<Map<String, dynamic>>> _futur = _charger();

  Future<List<Map<String, dynamic>>> _charger() async {
    var q = Supabase.instance.client.from('mouvement_stock').select(
        'type, quantite, source, motif, auteur_id, cree_le, '
        'lot(numero_lot), '
        'stock_pharmacie(medicament(nom_commercial, dosage))');
    if (_jours != null) {
      final debut = DateTime.now().subtract(Duration(days: _jours!));
      q = q.gte('cree_le', debut.toUtc().toIso8601String());
    }
    // La RLS limite la lecture à ma pharmacie.
    return q.order('cree_le', ascending: false).limit(500);
  }

  String _produit(Map<String, dynamic> m) {
    final med = m['stock_pharmacie']?['medicament'];
    return nomMedicament(med?['nom_commercial'] ?? 'Produit', med?['dosage']);
  }

  String _date(String v) {
    final d = DateTime.parse(v).toLocal();
    String n(int x) => x.toString().padLeft(2, '0');
    return '${n(d.day)}/${n(d.month)}/${d.year} ${n(d.hour)}:${n(d.minute)}';
  }

  Widget _ligne(Map<String, dynamic> m) {
    final q = (m['quantite'] as num).toInt();
    final uid = Supabase.instance.client.auth.currentUser?.id;
    final auteur = m['auteur_id'] == null
        ? 'Automatique'
        : (m['auteur_id'] == uid ? 'Vous' : 'Autre utilisateur');
    final details = [
      _types[m['type']] ?? '${m['type']}',
      if (m['lot'] != null) 'Lot ${m['lot']['numero_lot']}',
      _sources[m['source']] ?? '${m['source']}',
      auteur,
      _date(m['cree_le'] as String),
      if (m['motif'] != null) 'Motif : ${_motifs[m['motif']] ?? m['motif']}',
    ];
    return Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        title: Text(_produit(m),
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(details.join(', ')),
        trailing: Text(q > 0 ? '+$q' : '$q',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: q > 0 ? Colors.green.shade700 : Colors.red.shade700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(children: [
          const Expanded(
            child: Text('Historique des mouvements',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => setState(() {
              _futur = _charger();
            }),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Chercher un produit'),
          onChanged: (v) => setState(() => _recherche = v.toLowerCase()),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final p in <(String, int?)>[
            ('7 jours', 7),
            ('30 jours', 30),
            ('90 jours', 90),
            ('Tout', null),
          ])
            ChoiceChip(
              label: Text(p.$1),
              selected: _jours == p.$2,
              onSelected: (_) => setState(() {
                _jours = p.$2;
                _futur = _charger();
              }),
            ),
        ]),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _futur,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) {
              return Text('Lecture impossible : ${s.error}');
            }
            final liste = s.data!
                .where((m) => _produit(m).toLowerCase().contains(_recherche))
                .toList();
            if (liste.isEmpty) {
              return const Text('Aucun mouvement pour ce filtre.',
                  style: TextStyle(color: CouleursPharmacie.texteDoux));
            }
            return Column(children: [
              for (final m in liste) _ligne(m),
              if (s.data!.length == 500)
                const Text('Seuls les 500 derniers mouvements sont affichés.'),
            ]);
          },
        ),
      ],
    );
  }
}