import 'package:material_ui/material_ui.dart';
import '../../core/role.dart';
import '../../core/supabase.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/inscription_medecin.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/ui_auth.dart';
import 'medecin_accueil.dart';

/// Porte d'entrée de l'espace médecin : lit le rôle du compte.
/// - médecin  -> espace médecin
/// - sinon    -> écran pour terminer l'inscription professionnelle
/// (l'espace client n'est jamais ouvert depuis cette application)
class PorteMedecin extends StatefulWidget {
  const PorteMedecin({super.key});

  @override
  State<PorteMedecin> createState() => _EtatPorte();
}

class _EtatPorte extends State<PorteMedecin> {
  late Future<String?> _role = _lireRole();

  Future<String?> _lireRole() async {
    final id = supabase.auth.currentUser!.id;
    final ligne = await supabase
        .from('profiles')
        .select(colonneRole)
        .eq('id', id)
        .maybeSingle();
    return ligne?[colonneRole] as String?;
  }

  void _actualiser() => setState(() => _role = _lireRole());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _role,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Pal.fond,
            body: Center(child: CircularProgressIndicator(color: Pal.b4)),
          );
        }
        if (snap.hasError) {
          return _ecran(
            icone: Icons.cloud_off_outlined,
            titre: 'Impossible de lire votre compte',
            texte: '${snap.error}',
            boutons: [
              BoutonPlein(texte: 'Réessayer', onTap: _actualiser),
            ],
          );
        }
        final role = RoleUtilisateur.depuis(snap.data);
        if (role == RoleUtilisateur.medecin) return const MedecinAccueil();

        final client = role == RoleUtilisateur.client;
        return _ecran(
          icone: client ? Icons.verified_user_outlined : Icons.block,
          titre: client
              ? "Votre compte n'est pas encore validé comme médecin"
              : "Ce compte n'est pas un compte médecin",
          texte: client
              ? "Terminez votre inscription professionnelle : vos pièces d'identité sont contrôlées avant l'ouverture de l'espace médecin."
              : "Cette application est réservée aux médecins. Connectez-vous avec un compte médecin.",
          info: 'Rôle actuel du compte : ${snap.data ?? 'inconnu'}',
          boutons: [
            if (client)
              BoutonPlein(
                texte: 'Compléter mon inscription',
                onTap: () => Navigator.of(context).push(
                    routeDouce(const InscriptionMedecin(compteExistant: true))),
              ),
            if (client) const SizedBox(height: 12),
            BoutonPlein(
              texte: client ? "J'ai terminé : actualiser" : 'Actualiser',
              style: client ? StyleBouton.blanc : StyleBouton.bleu,
              onTap: _actualiser,
            ),
          ],
        );
      },
    );
  }

  Widget _ecran({
    required IconData icone,
    required String titre,
    required String texte,
    String? info,
    required List<Widget> boutons,
  }) {
    return Scaffold(
      backgroundColor: Pal.fond,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Apparition(
                  rang: 0,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration:
                        const BoxDecoration(color: Pal.b0, shape: BoxShape.circle),
                    child: Icon(icone, color: Pal.b5, size: 40),
                  ),
                ),
                const SizedBox(height: 22),
                Apparition(
                  rang: 1,
                  child: Text(titre,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800, color: Pal.b8)),
                ),
                const SizedBox(height: 10),
                Apparition(
                  rang: 2,
                  child: Text(texte,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Pal.gris)),
                ),
                const SizedBox(height: 18),
                if (info != null) Bandeau(info),
                const SizedBox(height: 6),
                Apparition(rang: 3, child: Column(children: boutons)),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => supabase.auth.signOut(),
                  child: const Text('Se déconnecter',
                      style: TextStyle(color: Pal.b4)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}