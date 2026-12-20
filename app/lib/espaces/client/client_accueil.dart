import 'package:material_ui/material_ui.dart';

import 'authentification/composants_auth.dart';
import 'compte/page_profil.dart';
import 'pharmacies/page_explorer.dart';
import 'sante_ia/page_scanner.dart';
import 'sante_ia/page_sante_ia.dart';
import 'sante_rendez_vous/page_rendez_vous.dart';

/// Espace client : 5 onglets + bouton central « Scanner ».
/// 0 Explorer · 1 Médicaments (partie A) · 2 IA Santé · 3 RDV · 4 Profil
class ClientAccueil extends StatefulWidget {
  const ClientAccueil({super.key});

  @override
  State<ClientAccueil> createState() => _ClientAccueilState();
}

class _ClientAccueilState extends State<ClientAccueil> {
  int _index = 0;

  List<Widget> get _pages => [
        PageExplorer(
          onProfil: () => setState(() => _index = 4),
          onNotifications: () {
            // page notifications : à créer plus tard
          },
          onOuvrirEtablissement: (e) {
            // fiche détail : prochaine étape
          },
        ),
        const SizedBox(),
        const PageSanteIa(),
        const PageRendezVous(),
        const PageProfil(),
      ];

  void _ouvrirScanner() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PageScanner()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: _barre(),
    );
  }

  Widget _barre() {
    const espaceCentre = 70.0; // place laissée au bouton Scanner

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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(texte,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
                          color: couleur)),
                ),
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
        child: LayoutBuilder(builder: (context, c) {
          // 2 onglets à gauche, le bouton Scanner, 3 onglets à droite.
          final largeurBarre = c.maxWidth - 24; // marges de 12 de chaque côté
          final largeurOnglet = (largeurBarre - espaceCentre) / 5;
          final centreScanner = 12 + 2 * largeurOnglet + espaceCentre / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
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
                      onglet(1, Icons.medication_outlined, 'Médicaments'),
                      const SizedBox(width: espaceCentre),
                      onglet(2, Icons.psychology_alt_outlined, 'IA Santé'),
                      onglet(3, Icons.calendar_month_outlined, 'RDV'),
                      onglet(4, Icons.person, 'Profil'),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: centreScanner - 31,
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
          );
        }),
      ),
    );
  }
}