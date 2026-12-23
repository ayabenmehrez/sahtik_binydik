import 'package:material_ui/material_ui.dart';

import '../accueil/style_accueil.dart';
import '../compte/pages_profil.dart' show PageActivites;
import '../pharmacies/explorer_modeles.dart';
import '../pharmacies/explorer_style.dart' show chiffres, lancer;
import 'cadre.dart';
import 'choix_jour.dart';
import 'depot_sante.dart';

/// Prise de rendez-vous chez un médecin (cahier §7). Donner [medecin], ou seulement [medecinId].
class PagePriseRdv extends StatefulWidget {
  const PagePriseRdv({super.key, this.medecin, this.medecinId, this.depot = const DepotSante()}) : assert(medecin != null || medecinId != null);
  final Etablissement? medecin;
  final String? medecinId;
  final DepotSante depot;

  @override
  State<PagePriseRdv> createState() => _PagePriseRdvState();
}

class _PagePriseRdvState extends State<PagePriseRdv> {
  late Future<Etablissement?> _medecin = _lire();

  Future<Etablissement?> _lire() async => widget.medecin ?? await widget.depot.medecin(widget.medecinId!);

  @override
  Widget build(BuildContext context) => CadreClient(
        titre: 'Prendre rendez-vous',
        child: FutureBuilder<Etablissement?>(
          future: _medecin,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EtatVide(icone: Icons.cloud_off_outlined, texte: 'Ce médecin n’a pas pu être chargé.', action: 'Réessayer', onAction: () => setState(() => _medecin = _lire()));
            final m = s.data;
            if (m == null) return const EtatVide(icone: Icons.person_off_outlined, texte: 'Ce médecin ne prend plus de rendez-vous dans l’application.');
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: PriseRdv(m, key: ValueKey(m.id), depot: widget.depot))),
            );
          },
        ),
      );
}

/// Médecin, jours, créneaux libres et envoi de la demande.
class PriseRdv extends StatefulWidget {
  const PriseRdv(this.medecin, {super.key, this.depot = const DepotSante()});
  final Etablissement medecin;
  final DepotSante depot;

  @override
  State<PriseRdv> createState() => _PriseRdvState();
}

class _PriseRdvState extends State<PriseRdv> {
  /// La base propose des créneaux jusqu'à 60 jours.
  static const _semaines = 9, _semainesCherchees = 4;

  final _creneaux = <DateTime, List<DateTime>>{};
  int _semaine = 0;
  DateTime? _jour, _heure;
  bool _chargement = true, _panne = false, _envoi = false, _aucun = false;
  String? _erreur;
  DateTime? _reponseAvant;
  int _demande = 0;

  Etablissement get m => widget.medecin;

  @override
  void initState() {
    super.initState();
    _chercherPremier();
  }

  Future<void> _lireSemaine(int s) async {
    final jours = [for (var i = 0; i < 7; i++) ChoixJour.premier(s).add(Duration(days: i))];
    final r = await Future.wait([for (final j in jours) widget.depot.creneaux(m.id, j)]);
    for (var i = 0; i < 7; i++) {
      _creneaux[jours[i]] = r[i];
    }
  }

  List<DateTime> _de(DateTime j) => _creneaux[j] ?? const [];
  DateTime? _premierJour(int s) => [for (var i = 0; i < 7; i++) ChoixJour.premier(s).add(Duration(days: i))].where((j) => _de(j).isNotEmpty).firstOrNull;

  /// Ouvre directement la première semaine qui a un créneau libre.
  Future<void> _chercherPremier() async {
    final n = ++_demande;
    setState(() {
      _chargement = true;
      _panne = false;
    });
    try {
      for (var s = 0; s < _semainesCherchees; s++) {
        await _lireSemaine(s);
        if (!mounted || n != _demande) return;
        final j = _premierJour(s);
        if (j != null) {
          setState(() {
            _semaine = s;
            _jour = j;
            _chargement = false;
            _aucun = false;
          });
          return;
        }
      }
      setState(() {
        _aucun = true;
        _chargement = false;
      });
    } catch (e) {
      debugPrint('Créneaux : $e');
      if (mounted && n == _demande) {
        setState(() {
          _panne = true;
          _chargement = false;
        });
      }
    }
  }

  Future<void> _allerSemaine(int s) async {
    final n = ++_demande;
    setState(() {
      _semaine = s;
      _jour = null;
      _heure = null;
      _erreur = null;
      _chargement = true;
      _panne = false;
    });
    try {
      await _lireSemaine(s);
    } catch (e) {
      debugPrint('Créneaux : $e');
      if (mounted && n == _demande) _panne = true;
    }
    if (!mounted || n != _demande) return;
    setState(() {
      _jour = _premierJour(s);
      _chargement = false;
    });
  }

  final _bouton = GlobalKey();

  void _choisirHeure(DateTime h) {
    setState(() {
      _heure = h;
      _erreur = null;
    });
    // Sur téléphone le bouton est sous la liste des heures : on l'amène à l'écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _bouton.currentContext;
      if (c == null || !c.mounted) return;
      Scrollable.ensureVisible(
        c,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: MediaQuery.disableAnimationsOf(c) ? Duration.zero : const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  Future<void> _envoyer() async {
    final h = _heure;
    if (h == null || _envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final r = await widget.depot.demanderRendezVous(m.id, h);
      if (!mounted) return;
      if (r['code'] == 'ok') {
        setState(() {
          _envoi = false;
          _reponseAvant = DateTime.tryParse('${r['expire_le']}') ?? h;
        });
        return;
      }
      setState(() {
        _envoi = false;
        _erreur = messageCode(r['code']);
      });
      if (r['code'] == 'creneau_indisponible') {
        final s = _semaine;
        final message = _erreur;
        await _allerSemaine(s);
        if (mounted) setState(() => _erreur = message);
      }
    } catch (e) {
      debugPrint('Demande de rendez-vous : $e');
      if (mounted) {
        setState(() {
          _envoi = false;
          // L'envoi a pu aboutir malgré la coupure : on invite à vérifier avant de recommencer
          _erreur = 'La réponse du serveur n’est pas arrivée. Vérifiez « Mes demandes » avant de recommencer.';
        });
      }
    }
  }

  Widget _contacts() {
    final tel = m.telephone?.replaceAll(' ', '') ?? '';
    var wa = chiffres(m.whatsapp);
    if (wa.length == 8) wa = '216$wa';
    if (tel.isEmpty && wa.isEmpty && !m.surCarte) return const SizedBox.shrink();
    Widget b(IconData i, String t, String url) => OutlinedButton.icon(onPressed: () => lancer(context, url), icon: Icon(i, size: 18), label: Text(t));
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        if (tel.isNotEmpty) b(Icons.call_outlined, 'Appeler', 'tel:$tel'),
        if (wa.isNotEmpty) b(Icons.chat_outlined, 'WhatsApp', 'https://wa.me/$wa'),
        if (m.surCarte) b(Icons.directions_outlined, 'Itinéraire', 'https://www.google.com/maps/dir/?api=1&destination=${m.lat},${m.lng}'),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reponse = _reponseAvant;
    if (reponse != null) {
      final t = aTunis(_heure!);
      return Envoye(
        titre: 'Demande envoyée à ${m.nom}',
        lignes: [
          '${jourLong(t)} à ${heureTunis(_heure!)}',
          'Le rendez-vous n’est pas encore confirmé. Le médecin peut répondre jusqu’au ${jourLong(aTunis(reponse)).toLowerCase()} à ${heureTunis(reponse)}, sinon la demande expire. Vous recevrez une notification.',
        ],
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PageActivites())), child: const Text('Voir mes demandes')),
          if (Navigator.of(context).canPop()) TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
        ],
      );
    }
    final jour = _jour;
    final libres = jour == null ? const <DateTime>[] : _de(jour);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BlocClient(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LigneSoignant(
            m,
            detail: [m.sousTitre ?? 'Médecin', if (m.adresse != null) m.adresse!, if (m.distanceKm != null) 'à ${formatDistance(m.distanceKm)}'].join(', '),
            etiquettes: [if (m.dureeConsultationMin != null) '${m.dureeConsultationMin} min', if (m.cnam) 'CNAM', if (m.tpe) 'Carte bancaire', if (m.pmr) 'Accès PMR', if (m.sansRdv) 'Aussi sans rendez-vous'],
          ),
          _contacts(),
        ]),
      ),
      BlocClient(
        titre: 'Choisissez un créneau',
        aide: 'Créneaux libres du médecin, au moins 2 heures à l’avance.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_aucun)
            Avis('Aucun créneau libre dans les 4 prochaines semaines. ${chiffres(m.telephone).isEmpty ? 'Choisissez un autre médecin.' : 'Appelez le cabinet ou choisissez un autre médecin.'}',
                icone: Icons.event_busy_outlined, action: 'Actualiser', onAction: _chercherPremier)
          else ...[
            ChoixJour(
              semaine: _semaine,
              semaines: _semaines,
              jour: jour,
              onSemaine: _envoi ? (_) {} : _allerSemaine,
              onJour: (j) => setState(() {
                _jour = j;
                _heure = null;
                _erreur = null;
              }),
              libre: (j) => _de(j).isNotEmpty,
            ),
            const SizedBox(height: 14),
            if (_chargement)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_panne)
              Avis.erreur('Les créneaux n’ont pas pu être chargés.', action: 'Réessayer', onAction: () => _allerSemaine(_semaine))
            else if (jour == null)
              const Avis('Aucun créneau libre cette semaine. Regardez la semaine suivante.', icone: Icons.event_busy_outlined)
            else
              for (final (titre, matin) in const [('Matin', true), ('Après-midi', false)])
                if (libres.any((h) => (aTunis(h).hour < 12) == matin)) ...[
                  Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text(titre, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Teintes.encreDouce))),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final h in libres)
                      if ((aTunis(h).hour < 12) == matin)
                        PastilleChoix(texte: heureTunis(h), actif: h == _heure, largeur: 74, onTap: _envoi ? null : () => _choisirHeure(h)),
                  ]),
                ],
          ],
          if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 14), child: Avis.erreur(_erreur!)),
          if (!_aucun) ...[
            const SizedBox(height: 18),
            FilledButton(
              key: _bouton,
              onPressed: _heure == null || _envoi ? null : _envoyer,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              child: Text(_envoi ? 'Envoi…' : (_heure == null ? 'Choisissez une heure' : 'Demander le ${jourLong(aTunis(_heure!)).toLowerCase()} à ${heureTunis(_heure!)}'), textAlign: TextAlign.center),
            ),
          ],
        ]),
      ),
    ]);
  }
}
