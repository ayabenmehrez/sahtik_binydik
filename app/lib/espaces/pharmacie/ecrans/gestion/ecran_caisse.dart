import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/message_pharmacie.dart';

SupabaseClient get _db => Supabase.instance.client;

const _colonnes = 'id, nom, adresse, telephone, conventionnee_cnam, accepte_tpe, '
    'acces_pmr, api_key_prefixe, derniere_synchro_caisse, caisse_active';

Future<Map<String, dynamic>?> _pharmacie() =>
    _db.from('pharmacie').select(_colonnes).maybeSingle();

void _message(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(messagePharmacie(t));

const _vert = Color(0xFF0B8A6F);
const _clair = Color(0xFFE3F4EF);
const _fonce = Color(0xFF0B3138);
const _adresse =
    'https://fggotphftdskexawqkkk.supabase.co/functions/v1/integration';

class EcranCaisse extends StatefulWidget {
  const EcranCaisse({super.key});
  @override
  State<EcranCaisse> createState() => _EcranCaisseState();
}

class _EcranCaisseState extends State<EcranCaisse> {
  late Future<Map<String, dynamic>?> _futur = _pharmacie();

  Future<void> _generer() async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => DialoguePharmacie(
        title: const Text('Générer une nouvelle clé ?'),
        content: const Text('L’ancienne clé cessera de fonctionner.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Générer')),
        ],
      ),
    );
    if (oui != true) return;
    try {
      final r = await _db.rpc('regenerer_cle_api') as Map;
      if (!mounted) return;
      if (r['code'] != 'ok') return _message(context, 'Refusé : ${r['code']}');
      final cle = r['cle'] as String;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => DialoguePharmacie(
          title: const Text('Copiez la clé maintenant'),
          content: SelectableText('$cle\n\nElle ne sera plus affichée.'),
          actions: [
            TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: cle)),
                child: const Text('Copier')),
            FilledButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Fermer')),
          ],
        ),
      );
      if (mounted) {
        setState(() {
          _futur = _pharmacie();
        });
      }
    } catch (e) {
      if (mounted) _message(context, 'Échec : $e');
    }
  }

  Future<void> _basculer(bool active) async {
    try {
      await _db.rpc('basculer_caisse', params: {'p_active': active});
      if (!mounted) return;
      setState(() {
        _futur = _pharmacie();
      });
    } catch (e) {
      if (mounted) _message(context, 'Échec : $e');
    }
  }

  Widget _rond(IconData i) => CircleAvatar(
      radius: 28,
      backgroundColor: _clair,
      child: Icon(i, color: _vert, size: 30));

  Widget _puce(Widget enfant) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
          color: _clair, borderRadius: BorderRadius.circular(30)),
      child: enfant);

  Widget _bloc(IconData i, String titre, String valeur) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 18, color: _vert),
          const SizedBox(width: 8),
          Text(titre),
        ]),
        const SizedBox(height: 8),
        _puce(Text(valeur, style: const TextStyle(fontSize: 16))),
      ]);

  String _date(String? v) {
    if (v == null) return 'Jamais';
    return DateTime.parse(v).toLocal().toString().substring(0, 16);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4FBFA),
      body: SafeArea(
        child: FutureBuilder(
          future: _futur,
          builder: (context, s) {
            final p = s.data;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  Row(children: [
                    IconButton.filledTonal(
                        tooltip: 'Retour',
                        style: IconButton.styleFrom(backgroundColor: _clair),
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.pop(context)),
                    const SizedBox(width: 16),
                    const Expanded(
                        child: Text('Caisse',
                            style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: _fonce))),
                    const Icon(Icons.point_of_sale_rounded,
                        size: 80, color: _vert),
                  ]),
                  const SizedBox(height: 20),
                  if (s.hasError)
                    Text('Lecture impossible : ${s.error}')
                  else if (p == null)
                    const Center(child: CircularProgressIndicator())
                  else
                    ..._contenu(p),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _contenu(Map<String, dynamic> p) {
    final ouverte = p['caisse_active'] == true;
    final prefixe = p['api_key_prefixe'] as String?;
    return [
      Card(
        color: Colors.white,
        elevation: 2,
        shadowColor: Colors.black26,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _rond(Icons.sync_rounded),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'Synchronisation ${ouverte ? 'ouverte' : 'fermée'}',
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _fonce)),
                      Text(ouverte
                          ? 'Les ventes de la caisse sont acceptées.'
                          : 'Les ventes de la caisse sont refusées.'),
                    ]),
              ),
              Switch(
                  value: ouverte,
                  activeTrackColor: _vert,
                  onChanged: _basculer),
            ]),
            const Divider(height: 32),
            Wrap(spacing: 48, runSpacing: 16, children: [
              _bloc(Icons.vpn_key_rounded,
                  prefixe == null ? 'Aucune clé' : 'Clé active',
                  prefixe == null ? 'À générer' : '$prefixe…'),
              _bloc(Icons.calendar_month_rounded, 'Dernière synchronisation',
                  _date(p['derniere_synchro_caisse'] as String?)),
            ]),
            const SizedBox(height: 20),
            const Row(children: [
              Icon(Icons.link_rounded, color: _vert),
              SizedBox(width: 8),
              Text('Adresse à configurer dans la caisse'),
            ]),
            const SizedBox(height: 8),
            _puce(Row(children: [
              const Expanded(child: SelectableText(_adresse)),
              IconButton(
                  tooltip: 'Copier l’adresse',
                  icon: const Icon(Icons.copy_rounded, color: _vert),
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: _adresse));
                    _message(context, 'Adresse copiée.');
                  }),
            ])),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(
            backgroundColor: _vert,
            padding: const EdgeInsets.symmetric(vertical: 22)),
        icon: const Icon(Icons.vpn_key_rounded),
        label: const Text('Générer une clé',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        onPressed: _generer,
      ),
      const SizedBox(height: 16),
      Card(
        elevation: 0,
        color: _clair,
        child: const ListTile(
          leading: Icon(Icons.info_rounded, color: _vert),
          title: Text(
              'Les ventes à corriger se traitent dans les alertes (cloche).'),
          trailing: Icon(Icons.notifications_rounded, color: _vert),
        ),
      ),
    ];
  }
}