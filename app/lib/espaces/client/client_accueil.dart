import 'package:material_ui/material_ui.dart';

import 'authentification/composants_auth.dart';
import 'compte/page_profil.dart';
import 'pharmacies/page_explorer.dart';
import 'sante_ia/page_scanner.dart';
import 'sante_ia/page_sante_ia.dart';
import 'sante_rendez_vous/page_rendez_vous.dart';

/// Espace client : 4 onglets + bouton central « Scanner ».
/// 0 Explorer · 1 IA Santé · 2 RDV · 3 Profil
class ClientAccueil extends StatefulWidget {
  const ClientAccueil({super.key});

  @override
  State<ClientAccueil> createState() => _ClientAccueilState();
}

class _ClientAccueilState extends State<ClientAccueil> {
  int _index = 0;
  final _santeIa = GlobalKey<PageSanteIaState>();

  List<Widget> get _pages => [
        PageExplorer(
          onProfil: () => setState(() => _index = 3),
          onNotifications: () {
            // page notifications : à créer plus tard
          },
        ),
        PageSanteIa(key: _santeIa, onRechercheDirecte: () => setState(() => _index = 0)),
        const PageRendezVous(),
        // La barre du bas est déjà fournie par cet écran.
        const PageProfil(afficherBarre: false),
      ];

  void _ouvrirScanner() {
    // L'ordonnance vérifiée est transmise à l'assistant, qui cherche dans les pharmacies
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => PageScanner(onConfirmer: (lignes) {
        Navigator.of(ctx).pop();
        setState(() => _index = 1);
        _santeIa.currentState?.traiterOrdonnance(lignes);
      }),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: _barre())),
    );
  }

  Widget _barre() {
    Widget onglet(int i, IconData icone, String texte) {
      final actif = _index == i;
      final couleur = actif ? authBleu : const Color(0xFF8FA3C4);
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _index = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, color: couleur),
                const SizedBox(height: 2),
                Text(texte,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
                        color: couleur)),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SizedBox(
        height: 84,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 68,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x260B3A8C),
                      blurRadius: 18,
                      offset: Offset(0, 6))
                ],
              ),
              child: Row(
                children: [
                  onglet(0, Icons.location_on, 'Explorer'),
                  onglet(1, Icons.psychology_alt_outlined, 'IA Santé'),
                  const Expanded(child: SizedBox()), // place du bouton central
                  onglet(2, Icons.calendar_month_outlined, 'RDV'),
                  onglet(3, Icons.person, 'Profil'),
                ],
              ),
            ),
            Positioned(
              top: 0,
              child: GestureDetector(
                onTap: _ouvrirScanner,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: authBleu,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x660B3A8C),
                              blurRadius: 14,
                              offset: Offset(0, 4))
                        ],
                      ),
                      child: const Icon(Icons.qr_code_scanner,
                          color: Colors.white, size: 30),
                    ),
                    const SizedBox(height: 2),
                    const Text('Scanner',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: authBleu)),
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
