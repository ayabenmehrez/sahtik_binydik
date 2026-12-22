import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../compte/pages_profil.dart' show PageActivites;
import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/explorer_style.dart' show lancer;
import 'cadre.dart';
import 'depot_sante.dart';
import 'page_demande_soin.dart';
import 'page_prise_rdv.dart';

/// Onglet « Rendez-vous » : médecin (cahier §7) ou soins à domicile (cahier §8), sur les vraies données.
class PageRendezVous extends StatefulWidget {
  const PageRendezVous({super.key, this.depot = const DepotSante()});
  final DepotSante depot;

  @override
  State<PageRendezVous> createState() => _PageRendezVousState();
}

class _PageRendezVousState extends State<PageRendezVous> {
  bool _soins = false, _soinsOuverts = false;

  void _choisir(bool soins) => setState(() {
        _soins = soins;
        _soinsOuverts |= soins;
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 940, etroit = c.maxWidth < 880, tresEtroit = c.maxWidth < 360;
        final titre = Text('Rendez-vous et soins', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: etroit ? 25 : 30, color: Teintes.encre));
        final demandes = OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageActivites())),
          icon: const Icon(Icons.event_note_outlined, size: 19),
          label: const Text('Mes demandes'),
        );
        final choix = Verre(
          rayon: 18,
          marge: const EdgeInsets.all(5),
          child: Row(mainAxisSize: etroit ? MainAxisSize.max : MainAxisSize.min, children: [
            for (final (v, icone, texte) in const [(false, Icons.medical_services_outlined, 'Voir un médecin'), (true, Icons.home_work_outlined, 'Soins à domicile')])
              if (etroit) Expanded(child: _segment(v, tresEtroit ? null : icone, texte)) else _segment(v, icone, texte),
          ]),
        );
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 24 : 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: EdgeInsets.only(top: etroit ? 14 : 4, bottom: 12),
                  child: etroit
                      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [Expanded(child: titre), if (c.maxWidth >= 600) demandes else IconButton.outlined(tooltip: 'Mes demandes', onPressed: demandes.onPressed, icon: const Icon(Icons.event_note_outlined, color: Teintes.cobalt))]),
                          const SizedBox(height: 10),
                          choix,
                        ])
                      : Wrap(spacing: 16, runSpacing: 10, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [titre, choix, demandes]),
                ),
                Expanded(
                  // Les deux parties gardent leur saisie quand on passe de l'une à l'autre
                  child: IndexedStack(index: _soins ? 1 : 0, sizing: StackFit.expand, children: [
                    ExcludeFocus(excluding: _soins, child: _Medecins(depot: widget.depot)),
                    if (_soinsOuverts) ExcludeFocus(excluding: !_soins, child: FormulaireSoin(depot: widget.depot)) else const SizedBox.shrink(),
                  ]),
                ),
              ]),
            ),
          ),
        );
      });

  Widget _segment(bool v, IconData? icone, String texte) {
    final on = v == _soins;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _choisir(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsets.symmetric(horizontal: icone == null ? 6 : 12),
          decoration: BoxDecoration(color: on ? Teintes.cobalt : Teintes.cobalt.withValues(alpha: 0), borderRadius: BorderRadius.circular(14)),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icone != null) ...[Icon(icone, size: 18, color: on ? Colors.white : Teintes.cobalt), const SizedBox(width: 7)],
            Flexible(child: Text(texte, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: on ? Colors.white : Teintes.encre))),
          ]),
        ),
      ),
    );
  }
}

/// Recherche d'un médecin. Grand écran : la prise de rendez-vous s'ouvre à côté de la liste.
class _Medecins extends StatefulWidget {
  const _Medecins({required this.depot});
  final DepotSante depot;

  @override
  State<_Medecins> createState() => _MedecinsState();
}

class _MedecinsState extends State<_Medecins> {
  List<Etablissement>? _tous;
  bool _panne = false, _cnam = false, _sansRdv = false;
  String _recherche = '';
  String? _specialite;
  Etablissement? _choisi;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (_panne) setState(() => _panne = false);
    try {
      final l = await widget.depot.medecins();
      if (!mounted) return;
      setState(() {
        _tous = l;
        _choisi = l.where((e) => e.id == _choisi?.id).firstOrNull;
      });
      // La position sert seulement à trier : la liste ne l'attend pas, et elle n'est jamais demandée ici
      final moi = await lirePosition(demander: false);
      if (moi != null && mounted && identical(l, _tous)) setState(() => trierParDistance(l, moi));
    } catch (e) {
      debugPrint('Médecins : $e');
      if (mounted) setState(() => _panne = true);
    }
  }

  List<Etablissement> get _visibles {
    final q = sansAccents(_recherche.trim());
    return [
      for (final e in _tous ?? const <Etablissement>[])
        if ((_specialite == null || e.sousTitre == _specialite) &&
            (!_cnam || e.cnam) &&
            (!_sansRdv || e.sansRdv) &&
            sansAccents('${e.nom} ${e.sousTitre ?? ''} ${e.adresse ?? ''}').contains(q))
          e,
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 900;
        if (_panne) return EtatVide(icone: Icons.cloud_off_outlined, texte: 'Les médecins n’ont pas pu être chargés. Vérifiez votre connexion.', action: 'Réessayer', onAction: _charger);
        if (_tous == null) return const Center(child: CircularProgressIndicator());
        if (_tous!.isEmpty) return EtatVide(icone: Icons.medical_services_outlined, texte: 'Aucun médecin n’est encore inscrit dans l’application.', action: 'Actualiser', onAction: _charger);
        final liste = _liste(large);
        if (!large) return liste;
        final choisi = _choisi;
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 5, child: liste),
          const SizedBox(width: 20),
          Expanded(
            flex: 6,
            child: choisi == null
                ? const Align(alignment: Alignment.topCenter, child: EtatVide(icone: Icons.touch_app_outlined, texte: 'Choisissez un médecin pour voir ses créneaux libres.'))
                : SingleChildScrollView(padding: const EdgeInsets.only(bottom: 24), child: PriseRdv(choisi, key: ValueKey(choisi.id), depot: widget.depot)),
          ),
        ]);
      });

  Widget _liste(bool large) {
    final v = _visibles;
    final specialites = {for (final e in _tous!) if (e.sousTitre != null) e.sousTitre!}.toList()..sort((a, b) => sansAccents(a).compareTo(sansAccents(b)));
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), physics: const AlwaysScrollableScrollPhysics(), children: [
        TextField(
          onChanged: (t) => setState(() => _recherche = t),
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Nom, spécialité ou ville', prefixIcon: Icon(Icons.search, color: Teintes.cobalt)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in specialites) PastilleChoix(texte: s, actif: s == _specialite, onTap: () => setState(() => _specialite = s == _specialite ? null : s)),
          PastilleChoix(texte: 'CNAM', icone: Icons.verified_user_outlined, actif: _cnam, onTap: () => setState(() => _cnam = !_cnam)),
          PastilleChoix(texte: 'Sans rendez-vous', icone: Icons.directions_walk, actif: _sansRdv, onTap: () => setState(() => _sansRdv = !_sansRdv)),
        ]),
        const SizedBox(height: 14),
        if (v.isEmpty) const EtatVide(icone: Icons.search_off, texte: 'Aucun médecin inscrit ne correspond. Retirez un filtre ou changez la recherche.'),
        for (final e in v)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: LigneSoignant(
              e,
              actif: large && e.id == _choisi?.id,
              detail: [e.sousTitre ?? 'Médecin', if (e.adresse != null) e.adresse!].join(', '),
              etiquettes: [if (e.distanceKm != null) formatDistance(e.distanceKm), if (e.cnam) 'CNAM', if (e.sansRdv) 'Sans rendez-vous'],
              onTap: () => large ? setState(() => _choisi = e) : Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PagePriseRdv(medecin: e, depot: widget.depot))),
            ),
          ),
        const SizedBox(height: 6),
        Avis('Une urgence n’attend pas un rendez-vous.', icone: Icons.emergency_outlined, couleur: Teintes.urgence, action: 'Appeler le 190', onAction: () => lancer(context, 'tel:190')),
      ]),
    );
  }
}
