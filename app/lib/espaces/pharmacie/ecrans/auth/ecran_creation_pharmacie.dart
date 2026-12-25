import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/page_auth.dart';
import 'ecran_bienvenue.dart';
import 'validateurs.dart';

/// Première connexion d'un pharmacien : création de sa pharmacie
/// (fonction SQL creer_pharmacie).
class EcranCreationPharmacie extends StatefulWidget {
  const EcranCreationPharmacie({super.key, required this.onCreee});

  /// Appelé quand le compte est rattaché à une pharmacie.
  final VoidCallback onCreee;

  @override
  State<EcranCreationPharmacie> createState() => _EtatCreationPharmacie();
}

class _EtatCreationPharmacie extends State<EcranCreationPharmacie> {
  final _cle = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _adresse = TextEditingController();
  final _telephone = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  bool _enCours = false;
  bool _localisation = false;

  @override
  void dispose() {
    for (final c in [_nom, _adresse, _telephone, _latitude, _longitude]) {
      c.dispose();
    }
    super.dispose();
  }

  void _message(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  double? _nombre(String? v) =>
      double.tryParse((v ?? '').trim().replaceAll(',', '.'));

  String? _coordonnee(String? v, double max) {
    final n = _nombre(v);
    return (n == null || n.abs() > max) ? 'Valeur invalide' : null;
  }

  Future<void> _maPosition() async {
    setState(() => _localisation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _message('Activez la localisation de l\'appareil.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _message('Autorisez la localisation, ou saisissez les coordonnées.');
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      _latitude.text = p.latitude.toStringAsFixed(6);
      _longitude.text = p.longitude.toStringAsFixed(6);
    } on TimeoutException {
      _message('Position trop longue à obtenir. Réessayez.');
    } catch (e) {
      debugPrint('Position : $e');
      _message('Position indisponible. Saisissez les coordonnées.');
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  Future<void> _creer() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      await Supabase.instance.client.rpc('creer_pharmacie', params: {
        'p_nom': _nom.text.trim(),
        'p_adresse': _adresse.text.trim(),
        'p_latitude': _nombre(_latitude.text),
        'p_longitude': _nombre(_longitude.text),
        'p_telephone': _telephone.text.trim(),
      });
      if (mounted) widget.onCreee();
    } on PostgrestException catch (e) {
      if (e.message.contains('pharmacie_deja_rattachee')) {
        if (mounted) widget.onCreee();
      } else if (e.message.contains('pharmacie_en_double')) {
        _message('Une pharmacie du même nom existe déjà à cet endroit.');
      } else if (e.message.contains('non_pharmacien')) {
        _message('Votre identité de pharmacien n\'est pas encore vérifiée.');
      } else {
        _message('Création impossible. Vérifiez les champs.');
        debugPrint('creer_pharmacie : ${e.message}');
      }
    } catch (e) {
      debugPrint('creer_pharmacie : $e');
      _message('Connexion impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _deconnecter() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      _message('Déconnexion impossible : $e');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EcranBienvenue()),
        (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return PageAuth(
      child: Form(
        key: _cle,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Créez votre pharmacie',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Ces informations permettront aux clients de vous trouver.',
                textAlign: TextAlign.center,
                style: TextStyle(color: CouleursPharmacie.texteDoux)),
            const SizedBox(height: 24),
            ChampPharmacie(
              hint: 'Nom de la pharmacie',
              icone: Icons.local_pharmacy_outlined,
              controller: _nom,
              validator: (v) => validerObligatoire(v, 'Saisissez le nom'),
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
              hint: 'Adresse',
              icone: Icons.place_outlined,
              controller: _adresse,
              validator: (v) => validerObligatoire(v, 'Saisissez l\'adresse'),
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
              hint: 'Téléphone',
              icone: Icons.phone_outlined,
              controller: _telephone,
              type: TextInputType.phone,
              validator: validerTelephone,
            ),
            const SizedBox(height: 18),
            const Text(
                'Position : appuyez sur le bouton quand vous êtes dans la pharmacie.',
                style: TextStyle(color: CouleursPharmacie.texteDoux)),
            const SizedBox(height: 10),
            BoutonPharmacie(
              texte: 'Utiliser ma position',
              icone: Icons.my_location_rounded,
              contour: true,
              enCours: _localisation,
              onPressed: _maPosition,
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
              hint: 'Latitude (ex. 36.8065)',
              icone: Icons.explore_outlined,
              controller: _latitude,
              type: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              validator: (v) => _coordonnee(v, 90),
            ),
            const SizedBox(height: 12),
            ChampPharmacie(
              hint: 'Longitude (ex. 10.1815)',
              icone: Icons.explore_outlined,
              controller: _longitude,
              type: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              action: TextInputAction.done,
              validator: (v) => _coordonnee(v, 180),
            ),
            const SizedBox(height: 24),
            BoutonPharmacie(
                texte: 'Créer ma pharmacie',
                enCours: _enCours,
                onPressed: _creer),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _enCours ? null : _deconnecter,
              child: const Text('Se déconnecter'),
            ),
          ],
        ),
      ),
    );
  }
}