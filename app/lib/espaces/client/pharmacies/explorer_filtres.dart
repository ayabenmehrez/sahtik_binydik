import 'package:material_ui/material_ui.dart';
import '../authentification/composants_auth.dart' show authBleu;
import 'explorer_modeles.dart';

const _bleu = authBleu;

/// Feuille de filtres (cahier §4.2). Retourne les nouveaux filtres, ou null si fermée.
Future<ExplorerFiltres?> ouvrirFiltres(
  BuildContext context, {
  required ExplorerFiltres actuels,
  required List<String> specialites,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<ExplorerFiltres>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _Feuille(actuels: actuels.copie(), specialites: specialites),
  );
}

class _Feuille extends StatefulWidget {
  const _Feuille({required this.actuels, required this.specialites});
  final ExplorerFiltres actuels;
  final List<String> specialites;
  @override
  State<_Feuille> createState() => _FeuilleState();
}

class _FeuilleState extends State<_Feuille> {
  late final ExplorerFiltres f = widget.actuels;

  Widget _puce(String label, IconData icone, bool val, ValueChanged<bool> on) => FilterChip(
        avatar: Icon(icone, size: 18, color: val ? Colors.white : _bleu),
        label: Text(label),
        selected: val,
        showCheckmark: false,
        selectedColor: _bleu,
        backgroundColor: const Color(0xFFEFF3FF),
        labelStyle: TextStyle(color: val ? Colors.white : const Color(0xFF1B2A55), fontWeight: FontWeight.w600),
        side: BorderSide.none,
        shape: const StadiumBorder(),
        onSelected: (v) => setState(() => on(v)),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(3))),
            ),
            const SizedBox(height: 16),
            Row(children: [
              const Expanded(child: Text('Filtres', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
              TextButton(onPressed: () => Navigator.pop(context, ExplorerFiltres()), child: const Text('Réinitialiser')),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _puce('À proximité', Icons.near_me, f.proximite, (v) => f.proximite = v),
              _puce('De garde', Icons.nightlight_round, f.deGarde, (v) => f.deGarde = v),
              _puce('Disponible maintenant', Icons.bolt, f.dispoMaintenant, (v) => f.dispoMaintenant = v),
              _puce('CNAM', Icons.verified_user, f.cnam, (v) => f.cnam = v),
              _puce('TPE', Icons.credit_card, f.tpe, (v) => f.tpe = v),
              _puce('PMR', Icons.accessible, f.pmr, (v) => f.pmr = v),
              _puce('Sans RDV', Icons.event_available, f.sansRdv, (v) => f.sansRdv = v),
            ]),
            const SizedBox(height: 18),
            const Text('Spécialité médicale', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in widget.specialites)
                ChoiceChip(
                  label: Text(s),
                  selected: f.specialite == s,
                  showCheckmark: false,
                  selectedColor: _bleu,
                  backgroundColor: const Color(0xFFEFF3FF),
                  labelStyle: TextStyle(color: f.specialite == s ? Colors.white : const Color(0xFF1B2A55), fontWeight: FontWeight.w600),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onSelected: (v) => setState(() => f.specialite = v ? s : null),
                ),
            ]),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _bleu, shape: const StadiumBorder()),
                onPressed: () => Navigator.pop(context, f),
                child: const Text('Appliquer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}