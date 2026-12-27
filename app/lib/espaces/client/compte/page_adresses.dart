import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../sante_rendez_vous/cadre.dart';
import '../sante_rendez_vous/depot_sante.dart';
import 'dossier/dossier_modeles.dart' show texteOuNull;
import 'theme_profil.dart' show message;

/// Adresses du client, utilisées pour les soins à domicile.
class PageAdresses extends StatefulWidget {
  const PageAdresses({super.key, this.depot = const DepotSante()});
  final DepotSante depot;

  @override
  State<PageAdresses> createState() => _PageAdressesState();
}

class _PageAdressesState extends State<PageAdresses> {
  List<AdresseClient>? _liste;
  bool _panne = false, _occupe = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (_panne) setState(() => _panne = false);
    try {
      final l = await widget.depot.adresses();
      if (mounted) setState(() => _liste = l);
    } catch (e) {
      debugPrint('Adresses : $e');
      if (mounted) setState(() => _panne = true);
    }
  }

  Future<void> _faire(Future<void> Function() f, String succes) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    var texte = succes;
    try {
      await f();
    } catch (e) {
      debugPrint('Adresse : $e');
      texte = 'Action impossible. Vérifiez votre connexion.';
    }
    await _charger();
    if (!mounted) return;
    setState(() => _occupe = false);
    message(context, texte);
  }

  Future<void> _modifier([AdresseClient? a]) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PageModifierAdresse(adresse: a, depot: widget.depot)));
    if (ok != true || !mounted) return;
    message(context, 'Adresse enregistrée');
    await _charger();
  }

  Future<void> _supprimer(AdresseClient a) async {
    final oui = await dialogueClient<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer cette adresse ?'),
        content: Text(a.libelle ?? a.adresse),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (oui == true) await _faire(() => widget.depot.supprimerAdresse(a.id), 'Adresse supprimée');
  }

  @override
  Widget build(BuildContext context) {
    final l = _liste;
    return CadreClient(
      titre: 'Mes adresses',
      child: _panne && l == null
          ? EtatVide(icone: Icons.cloud_off_outlined, texte: 'Vos adresses n’ont pas pu être chargées.', action: 'Réessayer', onAction: _charger)
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : l.isEmpty
                  ? EtatVide(icone: Icons.home_outlined, texte: 'Aucune adresse enregistrée. Ajoutez-en une pour demander un soin à domicile plus vite.', action: 'Ajouter une adresse', onAction: _modifier)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (final a in l) _carte(a),
                            if (l.length < 10) FilledButton.icon(onPressed: _occupe ? null : _modifier, icon: const Icon(Icons.add), label: const Text('Ajouter une adresse')),
                          ]),
                        ),
                      ),
                    ),
    );
  }

  Widget _carte(AdresseClient a) => BlocClient(
        titre: a.libelle ?? a.adresse,
        aide: [if (a.libelle != null) a.adresse, ?a.acces].join('\n'),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (a.principale)
            const Chip(avatar: Icon(Icons.check, size: 18, color: Teintes.cobalt), label: Text('Principale'), backgroundColor: Teintes.glace, side: BorderSide.none)
          else
            OutlinedButton(onPressed: _occupe ? null : () => _faire(() => widget.depot.choisirPrincipale(a.id), 'Adresse principale changée'), child: const Text('Choisir comme principale')),
          OutlinedButton(onPressed: _occupe ? null : () => _modifier(a), child: const Text('Modifier')),
          TextButton(style: TextButton.styleFrom(foregroundColor: Teintes.urgence), onPressed: _occupe ? null : () => _supprimer(a), child: const Text('Supprimer')),
        ]),
      );
}

class PageModifierAdresse extends StatefulWidget {
  const PageModifierAdresse({super.key, this.adresse, this.depot = const DepotSante()});
  final AdresseClient? adresse;
  final DepotSante depot;

  @override
  State<PageModifierAdresse> createState() => _PageModifierAdresseState();
}

class _PageModifierAdresseState extends State<PageModifierAdresse> {
  late final _libelle = TextEditingController(text: widget.adresse?.libelle);
  late final _adresse = TextEditingController(text: widget.adresse?.adresse);
  late final _acces = TextEditingController(text: widget.adresse?.acces);
  late Position2? _lieu = widget.adresse?.position;
  bool _occupe = false;
  String? _erreur;

  @override
  void dispose() {
    for (final c in [_libelle, _adresse, _acces]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _situer(Future<Position2?> Function() f, String echec) async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    Position2? p;
    try {
      p = await f();
    } catch (e) {
      debugPrint('Localisation : $e');
    }
    if (!mounted) return;
    setState(() {
      _occupe = false;
      p == null ? _erreur = echec : _lieu = p;
    });
  }

  Future<void> _enregistrer() async {
    final adresse = _adresse.text.trim(), lieu = _lieu;
    if (adresse.isEmpty || lieu == null) {
      setState(() => _erreur = adresse.isEmpty ? 'Indiquez l’adresse.' : 'Situez l’adresse avec un des boutons sous le champ.');
      return;
    }
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      await widget.depot.garderAdresse(adresse, lieu, texteOuNull(_acces.text), id: widget.adresse?.id, libelle: texteOuNull(_libelle.text));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Adresse : $e');
      if (mounted) {
        setState(() {
          _occupe = false;
          _erreur = 'Enregistrement impossible. Vérifiez votre connexion.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CadreClient(
        titre: widget.adresse == null ? 'Nouvelle adresse' : 'Modifier l’adresse',
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: BlocClient(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(controller: _libelle, maxLength: 40, decoration: const InputDecoration(labelText: 'Nom (facultatif)', hintText: 'Maison, chez mes parents…', counterText: '')),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _adresse,
                    decoration: const InputDecoration(labelText: 'Adresse complète', prefixIcon: Icon(Icons.place_outlined, color: Teintes.cobalt)),
                    // Un autre texte peut désigner un autre endroit : la position est à refaire
                    onChanged: (_) => setState(() => _lieu = null),
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: _occupe ? null : () => _situer(lirePosition, 'Position introuvable. Autorisez la localisation, ou cherchez l’adresse.'),
                      icon: const Icon(Icons.my_location, size: 18),
                      label: const Text('Je suis à cette adresse'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _occupe || _adresse.text.trim().length < 4 ? null : () => _situer(() => widget.depot.localiser(_adresse.text.trim()), 'Adresse introuvable. Ajoutez la ville.'),
                      icon: const Icon(Icons.travel_explore, size: 18),
                      label: const Text('Trouver l’adresse'),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  if (_occupe)
                    const LinearProgressIndicator()
                  else if (_lieu != null)
                    const Avis('Adresse située.', icone: Icons.check_circle_outline, couleur: Color(0xFF12794A))
                  else
                    const Avis('La position sert à trouver les infirmiers proches.'),
                  const SizedBox(height: 14),
                  TextField(controller: _acces, decoration: const InputDecoration(labelText: 'Repères d’accès (facultatif)', hintText: 'Étage, code, couleur de la porte…')),
                  if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 14), child: Avis.erreur(_erreur!)),
                  const SizedBox(height: 18),
                  FilledButton(onPressed: _occupe ? null : _enregistrer, style: FilledButton.styleFrom(minimumSize: const Size(0, 50)), child: const Text('Enregistrer')),
                ]),
              ),
            ),
          ),
        ),
      );
}
