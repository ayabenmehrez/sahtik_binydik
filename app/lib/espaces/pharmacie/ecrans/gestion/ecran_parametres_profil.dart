import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/ecran_bienvenue.dart';
import '../auth/validateurs.dart';

SupabaseClient get _db => Supabase.instance.client;
const _vert = Color(0xFF0B8A6F);

/// Paramètres du profil : coordonnées de la pharmacie (adresse, téléphone),
/// informations du compte et suppression du compte.
class EcranParametresProfil extends StatefulWidget {
  const EcranParametresProfil({super.key});

  @override
  State<EcranParametresProfil> createState() => _EtatParametres();
}

class _EtatParametres extends State<EcranParametresProfil> {
  final _cle = GlobalKey<FormState>();
  final _adresse = TextEditingController();
  final _telephone = TextEditingController();
  String? _pharmacieId;
  String _nomPharmacie = '';
  String _nomComplet = '';
  String _email = '';
  String? _erreur;
  bool _charge = true;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _adresse.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final p = await _db
          .from('pharmacie')
          .select('id, nom, adresse, telephone')
          .single();
      var nom = '';
      try {
        final uid = _db.auth.currentUser!.id;
        final pr = await _db
            .from('profiles')
            .select('prenom, nom')
            .eq('id', uid)
            .maybeSingle();
        nom = '${pr?['prenom'] ?? ''} ${pr?['nom'] ?? ''}'.trim();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _pharmacieId = p['id'] as String;
        _nomPharmacie = p['nom'] as String;
        _adresse.text = p['adresse'] as String;
        _telephone.text = p['telephone'] as String;
        _nomComplet = nom;
        _email = _db.auth.currentUser?.email ?? '';
        _charge = false;
      });
    } catch (e) {
      if (mounted) setState(() { _charge = false; _erreur = '$e'; });
    }
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  Future<void> _enregistrer() async {
    if (_enCours || !_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      final r = await _db
          .from('pharmacie')
          .update({
            'adresse': _adresse.text.trim(),
            'telephone': _telephone.text.trim(),
          })
          .eq('id', _pharmacieId!)
          .select('id');
      if (r.isEmpty) throw Exception('Modification refusée');
      _message('Coordonnées enregistrées.');
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    } catch (e) {
      _message('Échec : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _carte(IconData i, String titre, Widget enfant) => Card(
        elevation: 1,
        color: Colors.white,
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(i, color: _vert),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(titre,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 12),
            enfant,
          ]),
        ),
      );

  Widget _ligne(String libelle, String valeur) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(libelle,
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          Text(valeur.isEmpty ? '—' : valeur,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres du profil')),
      body: _charge
          ? const Center(child: CircularProgressIndicator())
          : _erreur != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('Lecture impossible : $_erreur')))
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _carte(
                          Icons.storefront_rounded,
                          'Coordonnées de la pharmacie',
                          Form(
                            key: _cle,
                            child: Column(children: [
                              _ligne('Pharmacie', _nomPharmacie),
                              TextFormField(
                                controller: _adresse,
                                decoration: const InputDecoration(
                                    labelText: 'Adresse',
                                    prefixIcon:
                                        Icon(Icons.location_on_outlined)),
                                validator: (v) =>
                                    (v == null || v.trim().length < 5)
                                        ? 'Saisissez l\'adresse'
                                        : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _telephone,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(
                                    labelText: 'Téléphone',
                                    prefixIcon: Icon(Icons.phone_outlined)),
                                validator: validerTelephone,
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: _vert),
                                  onPressed: _enCours ? null : _enregistrer,
                                  icon: _enCours
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white))
                                      : const Icon(Icons.save_rounded),
                                  label: const Text('Enregistrer'),
                                ),
                              ),
                            ]),
                          ),
                        ),
                        _carte(
                          Icons.person_outline_rounded,
                          'Mon compte',
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ligne('Nom', _nomComplet),
                                _ligne('Adresse e-mail', _email),
                                const Text(
                                    'Le nom ne peut plus être modifié après la '
                                    'vérification d\'identité. Pour le changer, '
                                    'contactez l\'équipe.',
                                    style: TextStyle(
                                        fontSize: 12, color: Colors.black54)),
                              ]),
                        ),
                        const CarteSuppressionCompte(),
                      ],
                    ),
                  ),
                ),
    );
  }
}

/// Carte « Zone sensible » avec le bouton « Supprimer mon compte ».
/// Demande une confirmation, appelle l'Edge Function `supprimer-compte`,
/// puis revient à l'écran de bienvenue.
class CarteSuppressionCompte extends StatefulWidget {
  const CarteSuppressionCompte({super.key});

  @override
  State<CarteSuppressionCompte> createState() => _EtatSuppression();
}

class _EtatSuppression extends State<CarteSuppressionCompte> {
  bool _enCours = false;

  String _traduire(String code) => switch (code) {
        'obligations_en_cours' =>
          'Suppression impossible : des réservations ou opérations sont encore '
              'en cours. Traitez-les d\'abord.',
        'non_authentifie' => 'Session expirée : reconnectez-vous.',
        _ => 'Suppression refusée ($code).',
      };

  Future<void> _supprimer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer votre compte ?'),
        content: const Text('Êtes-vous sûr(e) ? Cette action est définitive.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Non')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui, supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _enCours = true);
    final messager = ScaffoldMessenger.of(context);
    void message(String t) => messager.showSnackBar(SnackBar(content: Text(t)));

    try {
      final res = await Supabase.instance.client.functions
          .invoke('supprimer-compte', body: {'confirmation': 'SUPPRIMER'});
      final code = (res.data is Map ? res.data['code'] : null) as String?;
      if (code != null && code != 'ok') {
        message(_traduire(code));
        return;
      }
      try {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EcranBienvenue()),
          (route) => false);
      message('Votre compte a été supprimé.');
    } on FunctionException catch (e) {
      final d = e.details;
      final code = d is Map ? d['code'] as String? : null;
      message(e.status == 404
          ? 'La fonction de suppression n\'est pas déployée sur le serveur.'
          : _traduire(code ?? 'erreur_serveur'));
    } catch (e) {
      message('Erreur inattendue : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Zone sensible',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 12),
          const Text(
              'La suppression du compte est définitive : vous ne pourrez plus '
              'vous connecter. Elle est refusée tant que des réservations ou '
              'opérations sont en cours.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade700,
              side: BorderSide(color: Colors.red.shade300),
            ),
            onPressed: _enCours ? null : _supprimer,
            icon: _enCours
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.delete_forever_rounded),
            label: const Text('Supprimer mon compte'),
          ),
        ]),
      ),
    );
  }
}