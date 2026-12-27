import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/message_app.dart';
import '../../../core/supabase.dart';
import '../../commun_pro/deconnexion.dart';
import '../../commun_pro/formulaire_identite.dart';
import '../theme/theme_infirmier.dart';
import '../widgets/composants.dart';

/// Les 4 étapes de l'inscription (cahier infirmier §2). [actuelle] commence à 0.
Widget etapesInscription(int actuelle) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) Expanded(child: Container(height: 2, color: i <= actuelle ? rouge : const Color(0xFFF3D5DA))),
          CircleAvatar(radius: 16, backgroundColor: i <= actuelle ? rouge : const Color(0xFFFBE3E8), child: i < actuelle ? const Icon(Icons.check, size: 17, color: Colors.white) : Text('${i + 1}', style: TextStyle(color: i == actuelle ? Colors.white : rougeFonce, fontWeight: FontWeight.w800))),
        ],
      ]),
      const SizedBox(height: 10),
      Text(const ['Vos informations', 'Sécurité du compte', 'Code reçu par e-mail', 'Vérification d’identité'][actuelle], style: const TextStyle(fontWeight: FontWeight.w800)),
    ]));

/// CIN et diplôme, contrôlés par la fonction serveur `inscrire-professionnel`.
class EcranIdentiteInfirmier extends StatefulWidget {
  const EcranIdentiteInfirmier({super.key, required this.onTermine});

  /// Le rôle a changé : il faut le relire.
  final VoidCallback onTermine;

  @override
  State<EcranIdentiteInfirmier> createState() => _Etat();
}

class _Etat extends State<EcranIdentiteInfirmier> {
  Future<void> _resterClient() async {
    try {
      await supabase.auth.updateUser(UserAttributes(data: {'role_demande': null}));
      widget.onTermine();
    } catch (_) {
      if (mounted) MessageApp.erreur(context, 'Connexion impossible. Réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Cahier §2.1 : la vérification se fait sur mobile. Permise sur le web en développement pour tester.
    const bloqueSurWeb = kIsWeb && kReleaseMode;
    return Theme(
        data: themeInfirmier(),
        child: Builder(builder: (context) => Scaffold(
            body: SafeArea(child: Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: carte(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Center(child: LogoSa7tik(taille: 64, clair: false)),
                          const SizedBox(height: 8),
                          const Text('Vérification d’identité', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          const Text('Aucune image n’est envoyée ni conservée.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF6B6480))),
                          const SizedBox(height: 18),
                          etapesInscription(3),
                          if (bloqueSurWeb)
                            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Terminez votre inscription sur l’application mobile (Android ou iOS) avec le même e-mail.', textAlign: TextAlign.center))
                          else
                            FormulaireIdentite(
                                profession: ProfessionVerifiee.infirmier,
                                onVerifie: () {
                                  MessageApp.succes(context, 'Identité vérifiée. Complétez maintenant votre profil.');
                                  widget.onTermine();
                                }),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _resterClient, child: const Text('Utiliser ce compte comme client')),
                          TextButton.icon(onPressed: deconnecterCompte, icon: const Icon(Icons.logout, size: 18), label: const Text('Se déconnecter')),
                        ])))))))));
  }
}
