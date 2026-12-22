import 'package:flutter/material.dart';
import 'animations.dart';
import 'ecran_se_connecter.dart';
import 'inscription_medecin.dart';
import 'palette.dart';
import 'ui_auth.dart';

/// Premier écran de l'espace médecin : se connecter ou créer un compte.
class EcranAcces extends StatelessWidget {
  const EcranAcces({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Pal.b4, Pal.b6, Pal.b8],
              ),
            ),
          ),
        ),
        const Positioned(
            top: -70,
            right: -70,
            child: Flottant(taille: 260, couleur: Color(0x1465B6E4), secondes: 9)),
        const Positioned(
            bottom: -60,
            left: -60,
            child: Flottant(taille: 220, couleur: Color(0x14FFFFFF), secondes: 11)),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Apparition(
                    rang: 0,
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: Pal.b8.withValues(alpha: 0.3),
                              blurRadius: 30,
                              offset: const Offset(0, 12)),
                        ],
                      ),
                      child: const Icon(Icons.medical_services_outlined,
                          color: Pal.b4, size: 44),
                    ),
                  ),
                  const SizedBox(height: 26),
                  const Apparition(
                    rang: 1,
                    child: Text('HealthConnect',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5)),
                  ),
                  const SizedBox(height: 10),
                  Apparition(
                    rang: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('ESPACE MÉDECIN',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              letterSpacing: 2,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Apparition(
                    rang: 3,
                    child: Text('Gérez vos rendez-vous et vos consultations.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Pal.b0, fontSize: 16)),
                  ),
                  const SizedBox(height: 44),
                  Apparition(
                    rang: 4,
                    child: BoutonPlein(
                      texte: 'Se connecter',
                      style: StyleBouton.blanc,
                      onTap: () => Navigator.of(context)
                          .push(routeDouce(const EcranSeConnecter())),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Apparition(
                    rang: 5,
                    child: BoutonPlein(
                      texte: 'Créer un compte',
                      style: StyleBouton.contour,
                      onTap: () => Navigator.of(context)
                          .push(routeDouce(const InscriptionMedecin())),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}