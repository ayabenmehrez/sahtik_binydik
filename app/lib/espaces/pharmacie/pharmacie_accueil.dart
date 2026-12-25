import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ecrans/accueil/ecran_tableau_bord.dart';
import 'ecrans/auth/ecran_bienvenue.dart';
import 'ecrans/auth/ecran_creation_pharmacie.dart';

/// Porte d'entrée du pharmacien : sans pharmacie, on la crée d'abord ;
/// sinon on ouvre le tableau de bord.
class PharmacieAccueil extends StatefulWidget {
  const PharmacieAccueil({super.key});

  @override
  State<PharmacieAccueil> createState() => _EtatPharmacieAccueil();
}

class _EtatPharmacieAccueil extends State<PharmacieAccueil> {
  late Future<bool> _aUnePharmacie = _verifier();

  Future<bool> _verifier() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) throw Exception('Session expirée');
    final ligne = await db
        .from('pharmacien')
        .select('pharmacie_id')
        .eq('id', uid)
        .maybeSingle();
    return ligne?['pharmacie_id'] != null;
  }

  void _recharger() => setState(() {
        _aUnePharmacie = _verifier();
      });

  Future<void> _deconnecter() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Déconnexion : $e');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EcranBienvenue()),
        (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _aUnePharmacie,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (s.hasError) {
          debugPrint('Accueil pharmacie : ${s.error}');
          return Scaffold(
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Impossible de charger votre pharmacie.'),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: _recharger, child: const Text('Réessayer')),
                TextButton(
                    onPressed: _deconnecter,
                    child: const Text('Se déconnecter')),
              ]),
            ),
          );
        }
        return s.data == true
            ? const EcranTableauBord()
            : EcranCreationPharmacie(onCreee: _recharger);
      },
    );
  }
}