import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../compte/pages_profil.dart' show PageActivites;
import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/explorer_style.dart' show Etapes, TracePouls, lancer;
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
        final large = c.maxWidth >= 940, etroit = c.maxWidth < 720;
        // Peu de hauteur (petit téléphone, clavier ouvert) : la bannière se réduit
        final bas = c.maxHeight < 620;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 24 : 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: EdgeInsets.only(top: etroit ? 10 : 4, bottom: 14),
                  child: _banniere(context, etroit: etroit, bas: bas),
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

  Widget _banniere(BuildContext context, {required bool etroit, required bool bas}) {
    void demandes() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageActivites(onglet: _soins ? 2 : 0)));
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Teintes.cobaltFonce, Teintes.cobalt, Color(0xFF2F6BE0)]),
        boxShadow: const [BoxShadow(color: Color(0x331548B8), blurRadius: 30, offset: Offset(0, 14))],
      ),
      child: CustomPaint(
        painter: const TracePouls(opacite: .16),
        child: Padding(
          padding: EdgeInsets.all(etroit ? 14 : 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Rendez-vous et soins', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: etroit ? 21 : 28, color: Colors.white, fontWeight: FontWeight.w800)),
                  if (!bas)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('De quoi avez-vous besoin aujourd’hui ?', style: TextStyle(fontSize: etroit ? 13 : 15, color: Colors.white.withValues(alpha: .85))),
                    ),
                ]),
              ),
              const SizedBox(width: 10),
              if (etroit)
                IconButton(
                  tooltip: 'Mes demandes',
                  onPressed: demandes,
                  style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .18)),
                  icon: const Icon(Icons.event_note_outlined, color: Colors.white),
                )
              else
                OutlinedButton.icon(onPressed: demandes, icon: const Icon(Icons.event_note_outlined, size: 19), label: const Text('Mes demandes')),
            ]),
            SizedBox(height: bas ? 10 : 16),
            Row(children: [
              Expanded(child: _service(false, Icons.medical_services_rounded, 'Voir un médecin', 'Choisissez un créneau libre au cabinet', compact: etroit || bas)),
              const SizedBox(width: 12),
              Expanded(child: _service(true, Icons.home_work_rounded, 'Soins à domicile', 'Un infirmier se déplace chez vous', compact: etroit || bas)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _service(bool v, IconData icone, String titre, String texte, {required bool compact}) {
    final on = v == _soins;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? Colors.white : Colors.white.withValues(alpha: .14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.white.withValues(alpha: on ? 1 : .3))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _choisir(v),
          child: Padding(
            padding: EdgeInsets.all(compact ? 10 : 14),
            child: Row(children: [
              CircleAvatar(radius: compact ? 17 : 24, backgroundColor: v ? Teintes.sarcelle : const Color(0xFF6B4FD8), child: Icon(icone, color: Colors.white, size: compact ? 18 : 24)),
              SizedBox(width: compact ? 8 : 14),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 13 : 16.5, height: 1.2, fontWeight: FontWeight.w800, color: on ? Teintes.encre : Colors.white)),
                  if (!compact) Text(texte, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: on ? Teintes.encreDouce : Colors.white.withValues(alpha: .85))),
                ]),
              ),
              if (on && !compact) const Icon(Icons.check_circle_rounded, color: Teintes.cobalt),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Spécialité présentée en tuile avec le nombre de médecins.
class _Specialite extends StatelessWidget {
  const _Specialite({required this.nom, required this.nombre, required this.actif, required this.onTap});
  final String nom;
  final int nombre;
  final bool actif;
  final VoidCallback onTap;

  static IconData _icone(String nom) {
    final n = sansAccents(nom);
    if (n.contains('cardio')) return Icons.favorite_outline_rounded;
    if (n.contains('pediat')) return Icons.child_care_rounded;
    if (n.contains('dent')) return Icons.sentiment_satisfied_alt_rounded;
    if (n.contains('ophtal')) return Icons.visibility_outlined;
    if (n.contains('gyne')) return Icons.pregnant_woman_rounded;
    if (n.contains('dermat')) return Icons.spa_outlined;
    if (n.contains('psy') || n.contains('neuro')) return Icons.psychology_outlined;
    if (n.contains('general')) return Icons.medical_services_outlined;
    return Icons.local_hospital_outlined;
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: actif,
        child: Material(
          color: actif ? Teintes.cobalt : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: actif ? Teintes.cobalt : Teintes.filet)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_icone(nom), size: 20, color: actif ? Colors.white : Teintes.sarcelle),
                const SizedBox(width: 8),
                Text('$nom ($nombre)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: actif ? Colors.white : Teintes.encre)),
              ]),
            ),
          ),
        ),
      );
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
                ? const SingleChildScrollView(
                    padding: EdgeInsets.only(bottom: 24),
                    child: BlocClient(
                      icone: Icons.touch_app_outlined,
                      titre: 'Comment ça marche',
                      aide: 'Choisissez un médecin pour voir ses créneaux libres.',
                      child: Etapes([
                        'Choisissez un médecin dans la liste',
                        'Sélectionnez un jour puis une heure',
                        'Envoyez votre demande',
                        'Le médecin vous répond : suivez-la dans « Mes demandes »',
                      ]),
                    ),
                  )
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
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Teintes.filet)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Trouvez votre médecin', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Teintes.encre)),
        const SizedBox(height: 10),
        TextField(
          onChanged: (t) => setState(() => _recherche = t),
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Nom, spécialité ou ville', prefixIcon: Icon(Icons.search, color: Teintes.cobalt)),
        ),
        if (specialites.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Spécialité', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Teintes.encre)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final s in specialites)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _Specialite(
                    nom: s,
                    nombre: _tous!.where((e) => e.sousTitre == s).length,
                    actif: s == _specialite,
                    onTap: () => setState(() => _specialite = s == _specialite ? null : s),
                  ),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        const Text('Filtres', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Teintes.encre)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          PastilleChoix(texte: 'CNAM', icone: Icons.verified_user_outlined, actif: _cnam, onTap: () => setState(() => _cnam = !_cnam)),
          PastilleChoix(texte: 'Sans rendez-vous', icone: Icons.directions_walk, actif: _sansRdv, onTap: () => setState(() => _sansRdv = !_sansRdv)),
        ]),
          ]),
        ),
        const SizedBox(height: 16),
        if (v.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text('${v.length} médecin${v.length > 1 ? 's' : ''} à choisir', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Teintes.encre)),
          ),
        if (v.isEmpty) const EtatVide(icone: Icons.search_off, texte: 'Aucun médecin inscrit ne correspond. Retirez un filtre ou changez la recherche.'),
        for (final e in v)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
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
