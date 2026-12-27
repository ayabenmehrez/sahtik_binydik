
import 'package:material_ui/material_ui.dart';
import '../commun_pro/animations.dart';
import '../commun_pro/palette.dart';
import '../commun_pro/appel_fonction.dart';
import '../commun_pro/profil_service.dart';

enum _Periode { jour, semaine, mois }

class _RendezVous {
  final String id;
  final String statut;
  final String motif;
  final DateTime debut;
  final DateTime fin;
  final String patient;
  final String? consultationId;

  const _RendezVous({
    required this.id,
    required this.statut,
    required this.motif,
    required this.debut,
    required this.fin,
    required this.patient,
    this.consultationId,
  });

  factory _RendezVous.fromJson(Map<String, dynamic> json) {
    final patient = json['patient'] as Map? ?? {};

    return _RendezVous(
      id: json['id'].toString(),
      statut: json['statut']?.toString() ?? '',
      motif: json['motif']?.toString() ?? '',
      debut: DateTime.parse(json['debut'].toString()).toLocal(),
      fin: DateTime.parse(json['fin'].toString()).toLocal(),
      patient:
          '${patient['prenom'] ?? ''} ${patient['nom'] ?? ''}'.trim(),
      consultationId: json['consultation_id']?.toString(),
    );
  }
}

class _AccueilDonnees {
  final ProfilBase profil;
  final List<_RendezVous> rendezVous;

  const _AccueilDonnees(this.profil, this.rendezVous);
}

Future<_AccueilDonnees> _chargerAccueil() async {
  final profil = await lireMonProfil();
  final resultat = await appelerFonction('lire_mes_rendez_vous');

  if (resultat['code'] == 'erreur') {
    throw Exception(resultat['message']);
  }

  final donnees = resultat['data'];

  if (donnees is! List) {
    throw Exception('Format des rendez-vous incorrect.');
  }

  final rdv = donnees
      .map((e) => _RendezVous.fromJson(
          Map<String, dynamic>.from(e as Map)))
      .toList();

  return _AccueilDonnees(profil, rdv);
}

String _heure(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

const _jours = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];

const _mois = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
];

class PageAccueilMedecin extends StatefulWidget {
  const PageAccueilMedecin({
    super.key,
    required this.onAller,
  });

  final ValueChanged<int> onAller;

  @override
  State<PageAccueilMedecin> createState() => _PageAccueilMedecinState();
}

class _PageAccueilMedecinState extends State<PageAccueilMedecin> {
  late Future<_AccueilDonnees> _futur;
  _Periode _periode = _Periode.jour;
  DateTime _jourSelectionne = DateTime.now();

  @override
  void initState() {
    super.initState();
    _futur = _chargerAccueil();
  }

  void _recharger() {
    setState(() {
      _futur = _chargerAccueil();
    });
  }

  bool _memeJour(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _dansPeriode(DateTime date) {
    final maintenant = DateTime.now();

    switch (_periode) {
      case _Periode.jour:
        return _memeJour(date, maintenant);

      case _Periode.semaine:
        final lundi = DateTime(
          maintenant.year,
          maintenant.month,
          maintenant.day,
        ).subtract(Duration(days: maintenant.weekday - 1));

        return !date.isBefore(lundi) &&
            date.isBefore(lundi.add(const Duration(days: 7)));

      case _Periode.mois:
        return date.year == maintenant.year &&
            date.month == maintenant.month;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AccueilDonnees>(
      future: _futur,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: Pal.b4),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined,
                      size: 45, color: Pal.b5),
                  const SizedBox(height: 12),
                  const Text(
                    'Impossible de charger votre accueil.',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Pal.b8),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Pal.gris),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _recharger,
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          );
        }

        return _contenu(snapshot.data!);
      },
    );
  }

  Widget _contenu(_AccueilDonnees donnees) {
    final maintenant = DateTime.now();

    final prochains = donnees.rendezVous
        .where((r) =>
            r.statut == 'confirme' &&
            r.fin.isAfter(maintenant))
        .toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));

    final prochain = prochains.isEmpty ? null : prochains.first;

    final rdvPeriode = donnees.rendezVous
        .where((r) => _dansPeriode(r.debut))
        .toList();

    final rdvJour = donnees.rendezVous
        .where((r) => _memeJour(r.debut, _jourSelectionne))
        .where((r) => !r.statut.startsWith('annule'))
        .toList()
      ..sort((a, b) => a.debut.compareTo(b.debut));

    final demandes = donnees.rendezVous
        .where((r) => r.statut == 'en_attente')
        .length;

    final confirmes = rdvPeriode
        .where((r) => r.statut == 'confirme')
        .length;

    final termines = rdvPeriode
        .where((r) => r.statut == 'termine')
        .length;

    
return LayoutBuilder(
  builder: (context, constraints) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF0F7FF),
            Color(0xFFF8FBFF),
            Color(0xFFF3F8FD),
          ],
        ),
      ),
      child: RefreshIndicator(
        color: Pal.b4,
        onRefresh: () async {
          _recharger();
          await _futur;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 30),
          children: [
            // EN-TÊTE
            Apparition(
              rang: 0,
              child: _entete(donnees.profil),
            ),
            const SizedBox(height: 20),

            // PROCHAIN RENDEZ-VOUS
            Apparition(
              rang: 1,
              child: _carteProchain(prochain),
            ),
            const SizedBox(height: 22),

            // VUE D'ENSEMBLE
            Apparition(
              rang: 2,
              child: _titreSection(
                'Vue d’ensemble',
                'Votre activité',
              ),
            ),
            const SizedBox(height: 12),

            // FILTRES
            _filtres(),
            const SizedBox(height: 14),

            // STATISTIQUES RESPONSIVES
            Apparition(
              rang: 3,
              child: _statistiques(
                confirmes,
                demandes,
                termines,
              ),
            ),
            const SizedBox(height: 24),

            // AGENDA
            Apparition(
              rang: 4,
              child: _titreSection(
                'Votre agenda',
                'Sélectionnez un jour',
              ),
            ),
            const SizedBox(height: 14),

            _semaine(),
            const SizedBox(height: 22),

            // PROGRAMME DU JOUR
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    'Programme du jour',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: Pal.b8,
                    ),
                  ),
                ),
                Text(
                  '${rdvJour.length} rendez-vous',
                  style: const TextStyle(
                    color: Pal.gris,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (rdvJour.isEmpty)
              _jourLibre()
            else
              for (int i = 0; i < rdvJour.length; i++)
                Apparition(
                  rang: i + 5,
                  child: _carteRendezVous(rdvJour[i]),
                ),

            const SizedBox(height: 22),

            // ACCÈS RAPIDE
            _raccourcis(),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  },
);

  }

  Widget _entete(ProfilBase profil) {
    final maintenant = DateTime.now();
    final bonjour = maintenant.hour < 18 ? 'Bonjour' : 'Bonsoir';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [const Color(0xFF1689D4), const Color(0xFF07558D), const Color(0xFF063454)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF07558D).withValues(alpha: 0.20),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned(
            right: -18,
            top: -28,
            child: Flottant(
              taille: 150,
              couleur: Color(0x2265B6E4),
            ),
          ),
          Positioned(
            right: 38,
            bottom: -58,
            child: Container(
              width: 125,
              height: 125,
              decoration: const BoxDecoration(
                color: Color(0x12FFFFFF),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.medical_services_outlined,
                      color: Pal.b0, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'SA7TIK BINYDIK',
                    style: TextStyle(
                      color: Pal.b0,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  const CircleAvatar(
                    radius: 19,
                    backgroundColor: Pal.b2,
                    child: Icon(Icons.person, color: Pal.b8),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                '$bonjour, Dr ${profil.prenom}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_jours[maintenant.weekday - 1]} ${maintenant.day} ${_mois[maintenant.month - 1]} ${maintenant.year}',
                style: const TextStyle(
                  color: Pal.b0,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 18),
              const Row(
                children: [
                  Icon(Icons.wb_sunny_outlined,
                      color: Pal.b1, size: 17),
                  SizedBox(width: 7),
                  Text(
                    'Voici le résumé de votre activité.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _carteProchain(_RendezVous? rdv) {
    String compte = 'Votre agenda est libre';

    if (rdv != null) {
      final diff = rdv.debut.difference(DateTime.now());

      if (diff.isNegative) {
        compte = 'En cours';
      } else if (diff.inMinutes < 60) {
        compte = 'Dans ${diff.inMinutes} minutes';
      } else if (diff.inHours < 24) {
        compte = 'Dans ${diff.inHours} heures';
      } else {
        compte =
            '${rdv.debut.day} ${_mois[rdv.debut.month - 1]}';
      }
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFD9ECFC)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1769A6).withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F4FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.event_available_rounded,
                  color: Pal.b4,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'PROCHAIN RENDEZ-VOUS',
                style: TextStyle(
                  color: Pal.b5,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              if (rdv != null)
                const Pulse(couleur: Pal.b3),
            ],
          ),
          const SizedBox(height: 15),
          if (rdv == null) ...[
            const Text(
              'Aucun rendez-vous à venir',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: Pal.b8,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Profitez de ce moment pour organiser votre journée.',
              style: TextStyle(color: Pal.gris),
            ),
          ] else ...[
            Text(
              rdv.patient.isEmpty ? 'Patient' : rdv.patient,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Pal.b8,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_heure(rdv.debut)} – ${_heure(rdv.fin)}'
              '${rdv.motif.isEmpty ? '' : '  ·  ${rdv.motif}'}',
              style: const TextStyle(color: Pal.gris),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.schedule, color: Pal.b4, size: 18),
                const SizedBox(width: 7),
                Text(
                  compte,
                  style: const TextStyle(
                    color: Pal.b4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _titreSection(String titre, String sousTitre) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titre,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Pal.b8,
          ),
        ),
        const SizedBox(height: 3),
        Text(sousTitre, style: const TextStyle(color: Pal.gris)),
      ],
    );
  }

  Widget _filtres() {
    return Row(
      children: [
        _filtre('Jour', _Periode.jour),
        const SizedBox(width: 8),
        _filtre('Semaine', _Periode.semaine),
        const SizedBox(width: 8),
        _filtre('Mois', _Periode.mois),
      ],
    );
  }

  Widget _filtre(String texte, _Periode periode) {
    final actif = _periode == periode;

    return Expanded(
      child: Presse(
        onTap: () => setState(() => _periode = periode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            gradient: actif
                ? const LinearGradient(
                    colors: [Color(0xFF1689D4), Color(0xFF07558D)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: actif ? null : Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: actif ? const Color(0xFF1689D4) : const Color(0xFFDCEBFA),
            ),
            boxShadow: actif
                ? [
                    BoxShadow(
                      color: const Color(0xFF1689D4).withValues(alpha: 0.20),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: Text(
              texte,
              style: TextStyle(
                color: actif ? Colors.white : Pal.b6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

 Widget _statistiques(int confirmes, int demandes, int termines) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final largeur = constraints.maxWidth;

      final nombreColonnes = largeur >= 850
          ? 3
          : largeur >= 520
              ? 2
              : 1;

      final largeurCarte =
          (largeur - (nombreColonnes - 1) * 12) /
              nombreColonnes;

      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: largeurCarte,
            child: _stat(
              'Confirmés',
              confirmes,
              Icons.calendar_month_rounded,
              Pal.b4,
            ),
          ),
          SizedBox(
            width: largeurCarte,
            child: _stat(
              'À traiter',
              demandes,
              Icons.pending_actions_rounded,
              Pal.orange,
            ),
          ),
          SizedBox(
            width: largeurCarte,
            child: _stat(
              'Terminés',
              termines,
              Icons.task_alt_rounded,
              const Color(0xFF16A477),
            ),
          ),
        ],
      );
    },
  );
}
Widget _stat(
  String titre,
  int nombre,
  IconData icone,
  Color couleur,
) {
  return AnimatedContainer(
    duration: const Duration(milliseconds: 300),
    padding: const EdgeInsets.symmetric(
      vertical: 22,
      horizontal: 12,
    ),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(23),
      border: Border.all(
        color: couleur.withValues(alpha: 0.16),
      ),
      boxShadow: [
        BoxShadow(
          color: couleur.withValues(alpha: 0.09),
          blurRadius: 20,
          offset: const Offset(0, 7),
        ),
      ],
    ),
    child: Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: couleur.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icone,
            color: couleur,
            size: 26,
          ),
        ),
        const SizedBox(height: 13),
        Compteur(
          nombre,
          const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: Pal.b8,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          titre,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: couleur,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

  Widget _semaine() {
    final maintenant = DateTime.now();
    final lundi = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
    ).subtract(Duration(days: maintenant.weekday - 1));

    return Row(
      children: List.generate(7, (i) {
        final jour = lundi.add(Duration(days: i));
        final actif = _memeJour(jour, _jourSelectionne);
        final aujourdhui = _memeJour(jour, maintenant);

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Presse(
              onTap: () => setState(() => _jourSelectionne = jour),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  gradient: actif
                      ? const LinearGradient(
                          colors: [Color(0xFF1689D4), Color(0xFF07558D)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        )
                      : null,
                  color: actif ? null : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: actif ? const Color(0xFF1689D4) : const Color(0xFFDCEBFA),
                  ),
                  boxShadow: actif
                      ? [
                          BoxShadow(
                            color: const Color(0xFF1689D4).withValues(alpha: 0.18),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ]
                      : [],
                ),
                child: Column(
                  children: [
                    Text(
                      _jours[i],
                      style: TextStyle(
                        color: actif ? Pal.b0 : Pal.gris,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${jour.day}',
                      style: TextStyle(
                        color: actif ? Colors.white : Pal.b8,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: actif
                            ? Colors.white
                            : aujourdhui
                                ? Pal.b3
                                : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _jourLibre() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFDCEBFA)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1769A6).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: const Column(
        children: [
          CircleAvatar(
            radius: 27,
            backgroundColor: Color(0xFFE8F5FF),
            child: Icon(Icons.event_available_rounded, color: Pal.b4, size: 29),
          ),
          SizedBox(height: 10),
          Text(
            'Une journée sans rendez-vous',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Pal.b8,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Aucun rendez-vous prévu pour cette date.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Pal.gris),
          ),
        ],
      ),
    );
  }

  Widget _carteRendezVous(_RendezVous rdv) {
    Color couleur = Pal.b4;
    String statut = 'Confirmé';

    if (rdv.statut == 'en_attente') {
      couleur = Pal.orange;
      statut = 'En attente';
    } else if (rdv.statut == 'termine') {
      couleur = Pal.b5;
      statut = 'Terminé';
    } else if (rdv.statut == 'absent') {
      couleur = Pal.rouge;
      statut = 'Absent';
    } else if (rdv.statut != 'confirme') {
      statut = rdv.statut;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Pal.b0),
      ),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 55,
            decoration: BoxDecoration(
              color: couleur,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 13),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _heure(rdv.debut),
                style: const TextStyle(
                  color: Pal.b5,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              Text(
                _heure(rdv.fin),
                style: const TextStyle(
                  color: Pal.gris,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rdv.patient.isEmpty ? 'Patient' : rdv.patient,
                  style: const TextStyle(
                    color: Pal.b8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rdv.motif.isEmpty ? 'Consultation' : rdv.motif,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Pal.gris,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: couleur.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              statut,
              style: TextStyle(
                color: couleur,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _raccourcis() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Accès rapide',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: Pal.b8,
          ),
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            Expanded(
              child: _raccourci(
                'Demandes',
                'Consulter les demandes',
                Icons.inbox_outlined,
                1,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _raccourci(
                'Horaires',
                'Gérer vos disponibilités',
                Icons.schedule,
                2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _raccourci(
                'Notifications',
                'Voir les alertes',
                Icons.notifications_none,
                3,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _raccourci(
                'Mon profil',
                'Informations professionnelles',
                Icons.person_outline,
                4,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _raccourci(
    String titre,
    String description,
    IconData icone,
    int onglet,
  ) {
    return Presse(
      onTap: () => widget.onAller(onglet),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: const Color(0xFFDCEBFA)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1769A6).withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5FF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icone, color: Pal.b4, size: 23),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    style: const TextStyle(
                      color: Pal.b7,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    maxLines: 2,
                    style: const TextStyle(
                      color: Pal.gris,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
