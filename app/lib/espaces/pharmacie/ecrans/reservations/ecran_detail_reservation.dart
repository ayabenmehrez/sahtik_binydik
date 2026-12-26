import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/depot_reservations.dart';
import '../../models/donnees_accueil.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import '../../widgets/message_pharmacie.dart';

/// Motifs d'annulation par le pharmacien (RG71).
const _motifsAnnulation = [
  ('fermeture_imprevue', 'Fermeture imprévue'),
  ('incident', 'Incident'),
  ('produit_non_conforme', 'Produit non conforme'),
];

String _libelleMotifAnnulation(String? cle) {
  for (final m in _motifsAnnulation) {
    if (m.$1 == cle) return m.$2;
  }
  return '';
}

String _texteErreur(String code) => switch (code) {
      'reponse_tardive' => 'Réponse tardive : la réservation a expiré.',
      'pharmacie_inactive' => 'Aucun horaire d\'ouverture : action impossible.',
      'non_confirmable' || 'non_refusable' || 'non_annulable' || 'non_retirable' =>
        'Cette réservation a déjà changé d\'état.',
      _ => 'Action refusée ($code).',
    };

/// Détail d'une réservation ; chaque action appelle une fonction SQL.
/// Renvoie la réservation via Navigator.pop si une action a réussi :
/// l'appelant recharge alors la liste depuis la base.
class EcranDetailReservation extends StatefulWidget {
  const EcranDetailReservation({super.key, required this.reservation});

  final ReservationResume reservation;

  @override
  State<EcranDetailReservation> createState() => _EtatDetail();
}

class _EtatDetail extends State<EcranDetailReservation> {
  late final List<LigneResa> _lignes = List.of(widget.reservation.lignes);

  /// Écran « à retirer » : case « Remis » (cochée par défaut, RG77).
  late final List<bool> _remis = List.filled(_lignes.length, true);

  /// Écran « à retirer » : produit introuvable → action `perte` (RG67).
  late final List<bool> _manquante = List.filled(_lignes.length, false);

  bool _enCours = false;

  ReservationResume get _r => widget.reservation;
  String get _id => idReservation[_r]!;

  /// Identifiant de la ligne i (lu sur l'objet d'origine, pas sur la copie).
  String _idLigne(int i) => idLigne[_r.lignes[i]]!;

  Pastel get _couleur => switch (_r.statut) {
        StatutResa.enAttente => Pastel.orange,
        StatutResa.confirmee => Pastel.bleu,
        StatutResa.retiree => Pastel.menthe,
        _ => Pastel.rose,
      };

  String get _libelleStatut => switch (_r.statut) {
        StatutResa.enAttente => 'En attente',
        StatutResa.confirmee => 'À retirer',
        StatutResa.retiree => 'Terminée',
        _ => libelleCloture(_r),
      };

  // ------------------------------------------------------------- calculs

  bool _retirable(int i) => _remis[i] && !_manquante[i];

  bool get _toutManquant => _manquante.every((m) => m);

  bool get _auMoinsUneRetiree =>
      List.generate(_lignes.length, (i) => i).any(_retirable);

  /// RG60 : une ligne sur ordonnance ne peut être remise que si
  /// `ordonnance_verifiee` est coché.
  bool get _ordonnanceOk => List.generate(_lignes.length, (i) => i)
      .where(_retirable)
      .every((i) => !_lignes[i].surOrdonnance || _lignes[i].ordonnanceVerifiee);

  bool get _retraitPossible =>
      _toutManquant || (_auMoinsUneRetiree && _ordonnanceOk);

  double get _total {
    var somme = 0.0;
    for (var i = 0; i < _lignes.length; i++) {
      final l = _lignes[i];
      final compte = switch (_r.statut) {
        StatutResa.confirmee => _retirable(i),
        StatutResa.retiree => l.statut == StatutLigne.retiree,
        _ => true,
      };
      if (compte) somme += l.prix * l.quantite;
    }
    return somme;
  }

  String get _libelleTotal => switch (_r.statut) {
        StatutResa.enAttente ||
        StatutResa.confirmee ||
        StatutResa.retiree =>
          'Total',
        _ => 'Total initial',
      };

  String? get _aide {
    switch (_r.statut) {
      case StatutResa.enAttente:
        return 'La réservation se confirme ou se refuse en entier.';
      case StatutResa.confirmee:
        if (_toutManquant) return null;
        if (!_auMoinsUneRetiree) {
          return 'Cochez au moins un produit remis au client.';
        }
        if (!_ordonnanceOk) {
          return 'Cochez « Ordonnance vérifiée » pour chaque produit sur ordonnance remis.';
        }
        return null;
      default:
        return null;
    }
  }

  // ------------------------------------------------------------- actions

  /// Appelle une fonction SQL ; en cas de succès, ferme l'écran.
  Future<void> _executer(
      Future<Map<String, dynamic>> Function() appel, String succes) async {
    if (_enCours) return;
    setState(() => _enCours = true);
    final messager = ScaffoldMessenger.of(context);
    try {
      final res = await appel();
      if (!mounted) return;
      if (res['code'] == 'ok') {
        Navigator.of(context).pop(_r);
        messager.showSnackBar(messagePharmacie(succes));
      } else {
        messager.showSnackBar(
            messagePharmacie(_texteErreur('${res['code']}')));
      }
    } on PostgrestException catch (e) {
      messager.showSnackBar(messagePharmacie('Refusé : ${e.message}'));
    } catch (e) {
      messager.showSnackBar(messagePharmacie('Erreur : $e'));
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  void _confirmer() => _executer(() => confirmerDb(_id),
      'Réservation confirmée : le client est prévenu.');

  Future<void> _refuser() async {
    final choix = await showModalBottomSheet<List<(MotifLigne, String)>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FeuilleRefus(lignes: _lignes),
    );
    if (choix == null || !mounted) return;

    // RG48 : « stock_indisponible » met le stock à zéro → confirmation explicite.
    final aZero = [
      for (var i = 0; i < _lignes.length; i++)
        if (choix[i].$1 == MotifLigne.stockIndisponible) _lignes[i]
    ];
    if (aZero.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => DialoguePharmacie(
          title: const Text('Mettre le stock à zéro ?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Le stock vendable de ces produits sera mis à zéro :'),
              const SizedBox(height: 8),
              for (final l in aZero)
                Text(
                    '• ${l.nom} : ${l.stockVendable} boîte${l.stockVendable > 1 ? 's' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Retour')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Confirmer')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    final motifs = [
      for (var i = 0; i < _lignes.length; i++)
        {
          'ligne_id': _idLigne(i),
          'motif': switch (choix[i].$1) {
            MotifLigne.stockIndisponible => 'stock_indisponible',
            MotifLigne.autre => 'autre',
            _ => 'refus_global',
          },
          if (choix[i].$1 == MotifLigne.autre) 'motif_autre': choix[i].$2,
        }
    ];
    _executer(() => refuserDb(_id, motifs),
        'Réservation refusée : le client est prévenu.');
  }

  void _validerRetrait() {
    final lignes = [
      for (var i = 0; i < _lignes.length; i++)
        {
          'ligne_id': _idLigne(i),
          'action': _manquante[i]
              ? 'perte'
              : (_remis[i] ? 'retirer' : 'non_retiree'),
          'ordonnance_verifiee': _lignes[i].ordonnanceVerifiee,
        }
    ];
    _executer(() => retirerDb(_id, lignes), 'Retrait enregistré.');
  }

  Future<void> _annuler() async {
    final motif = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogueAnnulation(),
    );
    if (motif == null || !mounted) return;
    _executer(() => annulerPharmacienDb(_id, motif),
        'Réservation annulée : stock libéré, le client est prévenu.');
  }

  // ------------------------------------------------------------------ UI

  Widget _carte({required Widget child, Color? fond}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: fond ?? Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: CouleursPharmacie.bordure),
        ),
        child: child,
      );

  Widget _entete() {
    final c = _couleur;
    final styleBadge =
        TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.texte);

    final badges = <Widget>[];
    switch (_r.statut) {
      case StatutResa.enAttente:
        badges.add(Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Expire dans ', style: styleBadge),
              CompteARebours(limite: _r.limite, style: styleBadge),
            ],
          ),
        ));
      case StatutResa.confirmee:
        badges.add(Pastille('Retrait avant ${heureMinute(_r.limite)}', c));
      case StatutResa.retiree:
        badges.add(Pastille('Retirée à ${heureMinute(_r.limite)}', c));
      case StatutResa.refusee:
      case StatutResa.expiree:
      case StatutResa.annulee:
        if (_r.motifAnnulation != null) {
          badges.add(Pastille(_libelleMotifAnnulation(_r.motifAnnulation), c));
        }
    }
    if (_r.ordonnance &&
        (_r.statut == StatutResa.enAttente ||
            _r.statut == StatutResa.confirmee)) {
      badges.add(const Pastille('Ordonnance requise', Pastel.rose));
    }

    return _carte(
      fond: c.fond.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: c.accent,
                child: Text(_r.client[0],
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_r.client,
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: c.texte)),
                    Text(
                        '${_r.nbProduits} produit${_r.nbProduits > 1 ? 's' : ''}',
                        style: TextStyle(fontSize: 12, color: c.texte)),
                  ],
                ),
              ),
              Pastille(_libelleStatut, c),
            ],
          ),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: badges),
          ],
        ],
      ),
    );
  }

  Widget _texteLigne(LigneResa l, {bool barre = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.nom,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                decoration: barre ? TextDecoration.lineThrough : null)),
        Text('Qté ${l.quantite} · ${formaterPrix(l.prix)}',
            style: const TextStyle(
                fontSize: 12, color: CouleursPharmacie.texteDoux)),
        if (l.surOrdonnance) ...[
          const SizedBox(height: 4),
          const Pastille('Ordonnance requise', Pastel.rose),
        ],
      ],
    );
  }

  Widget? _pastilleLigne(LigneResa l) => switch (l.statut) {
        StatutLigne.retiree => const Pastille('Remis', Pastel.menthe),
        StatutLigne.refusee => Pastille(libelleMotifLigne(l), Pastel.rose),
        StatutLigne.annulee => Pastille(libelleMotifLigne(l), Pastel.jaune),
        _ => null,
      };

  Widget _ligneRetrait(int i, LigneResa l) {
    final manque = _manquante[i];
    final remis = _retirable(i);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: remis,
                onChanged: manque
                    ? null
                    : (v) => setState(() => _remis[i] = v ?? false),
              ),
              Expanded(child: _texteLigne(l, barre: !remis)),
              if (manque) ...[
                const Pastille('Stock manquant', Pastel.rose),
                TextButton(
                    onPressed: () => setState(() => _manquante[i] = false),
                    child: const Text('Annuler')),
              ] else
                TextButton(
                    onPressed: () => setState(() => _manquante[i] = true),
                    child: const Text('Introuvable')),
            ],
          ),
          if (l.surOrdonnance && remis)
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 40),
              controlAffinity: ListTileControlAffinity.leading,
              value: l.ordonnanceVerifiee,
              onChanged: (v) => setState(
                  () => _lignes[i] = l.copyWith(ordonnanceVerifiee: v ?? false)),
              title: const Text('Ordonnance vérifiée'),
            ),
        ],
      ),
    );
  }

  Widget _tuileLigne(int i) {
    final l = _lignes[i];
    if (_r.statut == StatutResa.confirmee) return _ligneRetrait(i, l);
    final fin = _pastilleLigne(l);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: _texteLigne(l)),
          if (fin != null) fin,
        ],
      ),
    );
  }

  Widget _listeProduits() {
    final aide = _aide;
    return _carte(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Produits',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (var i = 0; i < _lignes.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _tuileLigne(i),
          ],
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                  child: Text(_libelleTotal,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(formaterPrix(_total),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          if (aide != null) ...[
            const SizedBox(height: 10),
            Text(aide,
                style: TextStyle(fontSize: 12, color: Pastel.orange.texte)),
          ],
        ],
      ),
    );
  }

  Widget _barre(Widget child) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: child,
        ),
      );

  Widget? _barreAction() {
    final forme = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const marge = EdgeInsets.symmetric(vertical: 16);

    switch (_r.statut) {
      case StatutResa.enAttente:
        return _barre(Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Pastel.rose.texte,
                  side: BorderSide(color: Pastel.rose.accent),
                  padding: marge,
                  shape: forme,
                ),
                onPressed: _enCours ? null : _refuser,
                child: const Text('Refuser'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Pastel.menthe.accent,
                  padding: marge,
                  shape: forme,
                ),
                onPressed: _enCours ? null : _confirmer,
                child: const Text('Confirmer la réservation',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ));
      case StatutResa.confirmee:
        return _barre(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _toutManquant ? Pastel.rose.accent : Pastel.bleu.accent,
                  padding: marge,
                  shape: forme,
                ),
                onPressed: (_retraitPossible && !_enCours) ? _validerRetrait : null,
                child: Text(
                    _toutManquant
                        ? 'Refuser (produits introuvables)'
                        : 'Valider le retrait',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Pastel.rose.texte),
              onPressed: _enCours ? null : _annuler,
              child: const Text('Annuler la réservation'),
            ),
          ],
        ));
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Réservation'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _entete(),
                const SizedBox(height: 14),
                _listeProduits(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _barreAction(),
    );
  }
}

// ---------------------------------------------------- feuille « Refuser »

// « Stock manquant » n'existe pas dans refuser_reservation : retiré.
const _optionsMotif = [
  (MotifLigne.refusGlobal, 'Disponible, refusé avec le reste'),
  (MotifLigne.stockIndisponible, 'Plus disponible'),
  (MotifLigne.autre, 'Autre'),
];

/// Choix du motif pour chaque ligne avant de refuser la réservation en entier.
class _FeuilleRefus extends StatefulWidget {
  const _FeuilleRefus({required this.lignes});

  final List<LigneResa> lignes;

  @override
  State<_FeuilleRefus> createState() => _EtatFeuilleRefus();
}

class _EtatFeuilleRefus extends State<_FeuilleRefus> {
  late final List<MotifLigne> _motifs =
      List.filled(widget.lignes.length, MotifLigne.refusGlobal);
  late final List<TextEditingController> _textes =
      [for (final _ in widget.lignes) TextEditingController()];

  @override
  void dispose() {
    for (final t in _textes) {
      t.dispose();
    }
    super.dispose();
  }

  bool get _valide {
    for (var i = 0; i < _motifs.length; i++) {
      if (_motifs[i] == MotifLigne.autre && _textes[i].text.trim().isEmpty) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Refuser la réservation',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
              'La réservation est refusée en entier. Indiquez un motif pour chaque produit.',
              style: TextStyle(color: CouleursPharmacie.texteDoux)),
          const SizedBox(height: 14),
          for (var i = 0; i < widget.lignes.length; i++) ...[
            Text(widget.lignes[i].nom,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final o in _optionsMotif)
                  ChoiceChip(
                    label: Text(o.$2),
                    selected: _motifs[i] == o.$1,
                    selectedColor: Pastel.rose.fond,
                    onSelected: (_) => setState(() => _motifs[i] = o.$1),
                  ),
              ],
            ),
            if (_motifs[i] == MotifLigne.autre)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _textes[i],
                  maxLength: 100,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Motif (obligatoire)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            const SizedBox(height: 14),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Pastel.rose.accent,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _valide
                  ? () => Navigator.pop(context, [
                        for (var i = 0; i < _motifs.length; i++)
                          (_motifs[i], _textes[i].text.trim())
                      ])
                  : null,
              child: const Text('Refuser la réservation',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------ dialogue « Annuler »

class _DialogueAnnulation extends StatefulWidget {
  const _DialogueAnnulation();

  @override
  State<_DialogueAnnulation> createState() => _EtatDialogueAnnulation();
}

class _EtatDialogueAnnulation extends State<_DialogueAnnulation> {
  String? _choix;

  @override
  Widget build(BuildContext context) {
    return DialoguePharmacie(
      title: const Text('Annuler la réservation'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'Le stock sera libéré et le client prévenu. Le motif est obligatoire.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in _motifsAnnulation)
                ChoiceChip(
                  label: Text(m.$2),
                  selected: _choix == m.$1,
                  selectedColor: Pastel.rose.fond,
                  onSelected: (_) => setState(() => _choix = m.$1),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retour')),
        FilledButton(
          onPressed: _choix == null ? null : () => Navigator.pop(context, _choix),
          child: const Text('Annuler la réservation'),
        ),
      ],
    );
  }
}