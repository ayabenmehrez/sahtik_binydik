import 'package:material_ui/material_ui.dart';
import '../../core/supabase.dart';
import 'palette.dart';

const _mois = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];

String dateAcces(DateTime d) => '${d.day} ${_mois[d.month - 1]} ${d.year}';

Future<Map<String, DateTime>>? _futur;
DateTime? _quand;

/// Lit une seule fois (puis garde 45 s) tous les accès actifs du professionnel :
/// l'accès s'ouvre à la confirmation d'un rendez-vous et dure 30 jours après
/// sa fin ; le patient peut le révoquer.
Future<Map<String, DateTime>> _acces({bool forcer = false}) {
  final n = DateTime.now();
  if (forcer || _futur == null || _quand == null || n.difference(_quand!).inSeconds > 45) {
    _quand = n;
    _futur = _lire();
  }
  return _futur!;
}

Future<Map<String, DateTime>> _lire() async {
  final uid = supabase.auth.currentUser!.id;
  final l = await supabase
      .from('autorisation_acces_dossier')
      .select('client_id, expire_le, revoque_le')
      .eq('professionnel_id', uid);
  final maintenant = DateTime.now();
  final m = <String, DateTime>{};
  for (final e in l) {
    final j = Map<String, dynamic>.from(e as Map);
    if (j['revoque_le'] != null) continue;
    final exp = j['expire_le'] == null
        ? DateTime(9999)
        : DateTime.parse(j['expire_le'].toString()).toLocal();
    if (!exp.isAfter(maintenant)) continue;
    final id = j['client_id'].toString();
    if (!m.containsKey(id) || exp.isAfter(m[id]!)) m[id] = exp;
  }
  return m;
}

/// Date d'expiration de l'accès au dossier d'un patient, ou null s'il n'y a
/// aucun accès valide (révoqué, expiré ou jamais ouvert).
Future<DateTime?> expirationAccesDossier(String clientId, {bool forcer = false}) async {
  final m = await _acces(forcer: forcer);
  return m[clientId];
}

/// Petite ligne « Accès au dossier jusqu'au … » pour une carte de rendez-vous.
class AccesDossierInfo extends StatefulWidget {
  const AccesDossierInfo({super.key, required this.clientId});
  final String clientId;

  @override
  State<AccesDossierInfo> createState() => _EtatAccesInfo();
}

class _EtatAccesInfo extends State<AccesDossierInfo> {
  late final Future<DateTime?> _f = expirationAccesDossier(widget.clientId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DateTime?>(
      future: _f,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done || s.hasError) {
          return const SizedBox.shrink();
        }
        final exp = s.data;
        final ouvert = exp != null;
        final couleur = ouvert ? Pal.b5 : Pal.orange;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ouvert ? Icons.lock_open_outlined : Icons.lock_outline,
                size: 16, color: couleur),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                  ouvert
                      ? "Accès au dossier jusqu'au ${dateAcces(exp)}"
                      : "Accès au dossier fermé (révoqué, expiré, ou rendez-vous confirmé avant l'accès automatique)",
                  style: TextStyle(fontSize: 12.5, color: couleur)),
            ),
          ]),
        );
      },
    );
  }
}