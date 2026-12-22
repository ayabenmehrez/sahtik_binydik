import 'package:flutter/material.dart';
import '../../core/ecran_espace.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/palette.dart';
import 'accueil_page.dart';
import 'disponibilites_page.dart';

class _Onglet {
  const _Onglet(this.titre, this.icone, this.iconeActive);
  final String titre;
  final IconData icone;
  final IconData iconeActive;
}

const _onglets = [
  _Onglet('Accueil', Icons.space_dashboard_outlined, Icons.space_dashboard),
  _Onglet('Rendez-vous', Icons.calendar_month_outlined, Icons.calendar_month),
  _Onglet('Disponibilités', Icons.event_available_outlined, Icons.event_available),
  _Onglet('Notifications', Icons.notifications_none, Icons.notifications),
  _Onglet('Profil', Icons.person_outline, Icons.person),
];

/// Cadre de l'espace médecin : navigation + pages.
/// (Le nom MedecinAccueil est conservé car PorteRole l'utilise.)
class MedecinAccueil extends StatefulWidget {
  const MedecinAccueil({super.key});

  @override
  State<MedecinAccueil> createState() => _MedecinAccueilState();
}

class _MedecinAccueilState extends State<MedecinAccueil> {
  int _i = 0;
  final _pc = PageController();

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _aller(int i) {
    setState(() => _i = i);
    _pc.animateToPage(i,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return EcranEspace(
      titre: _onglets[_i].titre,
      corps: LayoutBuilder(builder: (context, box) {
        final large = box.maxWidth >= 900;
        final pages = PageView(
          controller: _pc,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            PageAccueilMedecin(onAller: _aller),
            const _PageBientot(
              icone: Icons.calendar_month,
              titre: 'Rendez-vous',
              intro: 'Toute la vie de vos rendez-vous au même endroit.',
              points: [
                'Accepter, refuser ou proposer un autre créneau',
                'Rendez-vous à venir et passés',
                'Clôturer : consultation effectuée ou patient absent',
                'Dossier patient en lecture seule et compte rendu',
              ],
            ),
            const PageDisponibilites(),
            const _PageBientot(
              icone: Icons.notifications,
              titre: 'Notifications',
              intro: 'Ce qui demande votre attention.',
              points: [
                'Nouvelles demandes et annulations',
                'Rappel 24 h avant un rendez-vous',
                'Expirations et réponses aux contre-propositions',
              ],
            ),
            const _PageBientot(
              icone: Icons.person,
              titre: 'Profil',
              intro: 'Vos informations professionnelles.',
              points: [
                'Spécialité, téléphone, WhatsApp',
                'Cabinet, position GPS, durée de consultation',
                'CNAM, TPE, PMR et qualifications',
                'Mot de passe et déconnexion',
              ],
            ),
          ],
        );

        if (large) {
          return Row(children: [
            NavigationRail(
              selectedIndex: _i,
              onDestinationSelected: _aller,
              labelType: NavigationRailLabelType.all,
              backgroundColor: Colors.white,
              indicatorColor: Pal.b0,
              minWidth: 92,
              leading: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 16),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Pal.b4, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Text('HC',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
              selectedLabelTextStyle: const TextStyle(
                  color: Pal.b6, fontWeight: FontWeight.w700, fontSize: 12),
              unselectedLabelTextStyle:
                  const TextStyle(color: Pal.gris, fontSize: 12),
              destinations: [
                for (final o in _onglets)
                  NavigationRailDestination(
                    icon: Icon(o.icone, color: Pal.gris),
                    selectedIcon: Icon(o.iconeActive, color: Pal.b5),
                    label: Text(o.titre),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, color: Pal.b0),
            Expanded(child: pages),
          ]);
        }
        return Column(children: [
          Expanded(child: pages),
          NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: _aller,
            height: 68,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            indicatorColor: Pal.b0,
            labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
                fontSize: 12,
                fontWeight: s.contains(WidgetState.selected)
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: s.contains(WidgetState.selected) ? Pal.b6 : Pal.gris)),
            destinations: [
              for (final o in _onglets)
                NavigationDestination(
                  icon: Icon(o.icone, color: Pal.gris),
                  selectedIcon: Icon(o.iconeActive, color: Pal.b5),
                  label: o.titre,
                ),
            ],
          ),
        ]);
      }),
    );
  }
}

/// Page provisoire : annonce ce que contiendra l'onglet.
class _PageBientot extends StatelessWidget {
  const _PageBientot({
    required this.icone,
    required this.titre,
    required this.intro,
    required this.points,
  });
  final IconData icone;
  final String titre;
  final String intro;
  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Pal.fond,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Apparition(
                rang: 0,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(24)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration:
                            const BoxDecoration(color: Pal.b0, shape: BoxShape.circle),
                        child: Icon(icone, color: Pal.b5, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(titre,
                              style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: Pal.b8)),
                          Text(intro, style: const TextStyle(color: Pal.gris)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: const Color(0xFFFBF1DC),
                          borderRadius: BorderRadius.circular(10)),
                      child: const Text('En construction',
                          style: TextStyle(
                              color: Pal.orange,
                              fontWeight: FontWeight.w600,
                              fontSize: 12)),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < points.length; i++)
                      Apparition(
                        rang: i + 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.check_circle_outline,
                                size: 20, color: Pal.b3),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(points[i],
                                    style: const TextStyle(color: Pal.b7))),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}