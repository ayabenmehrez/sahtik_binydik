import 'package:material_ui/material_ui.dart';

import '../espaces/client/client_accueil.dart';
import '../espaces/infirmier/authentification/ecran_identite_infirmier.dart';
import '../espaces/infirmier/infirmier_accueil.dart';
import '../espaces/medecin/medecin_accueil.dart';
import '../espaces/pharmacie/pharmacie_accueil.dart';
import 'ecran_espace.dart';
import 'role.dart';
import 'supabase.dart';
import 'notifications/proposition_push.dart';
import 'notifications/push_service.dart';

class PorteRole extends StatefulWidget {
  const PorteRole({super.key});

  @override
  State<PorteRole> createState() => _PorteRoleState();
}

class _PorteRoleState extends State<PorteRole> {
  late Future<RoleUtilisateur?> _role = _lireRole();
bool _pushDemarrageLance = false;

void _demarrerNotifications() {
  if (_pushDemarrageLance) return;
  _pushDemarrageLance = true;

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (!mounted) return;

    final proposer = await ServicePush.instance.demarrer();

    if (!mounted || !proposer) return;

    await proposerPush(context);
  });
}

  Future<RoleUtilisateur?> _lireRole() async {
    final id = supabase.auth.currentUser!.id;
    final ligne = await supabase
        .from('profiles')
        .select(colonneRole)
        .eq('id', id)
        .maybeSingle();
    return RoleUtilisateur.depuis(ligne?[colonneRole] as String?);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RoleUtilisateur?>(
      future: _role,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
if (snap.connectionState == ConnectionState.done &&
    !snap.hasError &&
    snap.data != null) {
  _demarrerNotifications();
}
        if (snap.hasError) {
          return EcranEspace(
            titre: 'Sa7tik binydik',
            corps: Center(child: Text('Erreur : ${snap.error}')),
          );
        }
        switch (snap.data) {
          case RoleUtilisateur.client:
            // Inscription infirmier commencée : le rôle reste « client » tant que l'identité n'est pas vérifiée
            if (supabase.auth.currentUser?.userMetadata?['role_demande'] == 'infirmier') {
              return EcranIdentiteInfirmier(onTermine: () => setState(() {
                    _role = _lireRole();
                  }));
            }
            return const ClientAccueil();
          case RoleUtilisateur.pharmacien:
            return const PharmacieAccueil();
          case RoleUtilisateur.medecin:
            return const MedecinAccueil();
          case RoleUtilisateur.infirmier:
            return const InfirmierAccueil();
          case null:
            return const EcranEspace(
              titre: 'Sa7tik binydik',
              corps: Center(child: Text('Rôle inconnu pour ce compte.')),
            );
        }
      },
    );
  }
}