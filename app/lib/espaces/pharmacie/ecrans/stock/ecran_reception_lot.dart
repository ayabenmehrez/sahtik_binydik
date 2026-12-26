import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/depot_stock.dart';
import '../../models/donnees_stock.dart';
import '../../theme/theme_pharmacie.dart';
import '../../widgets/bouton_pharmacie.dart';
import '../../widgets/champ_pharmacie.dart';
import '../../widgets/elements_pastel.dart';
import '../../widgets/scanner_camera.dart';
import '../../widgets/message_pharmacie.dart';

/// Demande le code-barres avant la réception (douchette, clavier ou caméra).
Future<String?> demanderCodeBarres(BuildContext context) => showDialog<String>(
    context: context, builder: (_) => const _DialogueCodeBarres());

/// Réception d'un lot, enregistrée en base (fonction receptionner_lot).
/// Renvoie le produit via Navigator.pop ; l'appelant relit la base.
class EcranReceptionLot extends StatefulWidget {
  const EcranReceptionLot({super.key, required this.produit});

  final ProduitStock produit;

  @override
  State<EcranReceptionLot> createState() => _EtatReception();
}

class _EtatReception extends State<EcranReceptionLot> {
  final _cle = GlobalKey<FormState>();
  late final _prix = TextEditingController(
      text: widget.produit.prix?.toStringAsFixed(3).replaceAll('.', ',') ?? '');
  late final _seuil =
      TextEditingController(text: '${widget.produit.seuilAlerte}');
  final _numero = TextEditingController();
  final _expiration = TextEditingController();
  final _quantite = TextEditingController();
  bool _enCours = false;

  ProduitStock get _p => widget.produit;

  @override
  void initState() {
    super.initState();
    _expiration.addListener(_formaterExpiration);
  }

  /// Ajoute les « / » tout seul : le clavier numérique du téléphone n'en a pas.
  /// 032027 devient 03/2027 et 15032027 devient 15/03/2027.
  void _formaterExpiration() {
    var c = _expiration.text.replaceAll(RegExp(r'\D'), '');
    var texte = c;
    if (c.length > 2) {
      // Un mois commence par 0 ou 1, une année par 2 :
      // le 3e chiffre indique donc le format saisi.
      final avecJour = c[2] == '0' || c[2] == '1';
      final max = avecJour ? 8 : 6;
      if (c.length > max) c = c.substring(0, max);
      texte = '${c.substring(0, 2)}/';
      if (!avecJour) {
        texte += c.substring(2);
      } else if (c.length <= 4) {
        texte += c.substring(2);
      } else {
        texte += '${c.substring(2, 4)}/${c.substring(4)}';
      }
    }
    if (texte != _expiration.text) {
      _expiration.value = TextEditingValue(
          text: texte,
          selection: TextSelection.collapsed(offset: texte.length));
    }
  }

  @override
  void dispose() {
    _prix.dispose();
    _seuil.dispose();
    _numero.dispose();
    _expiration.dispose();
    _quantite.dispose();
    super.dispose();
  }

  /// numeric(10,3) : 7 chiffres avant la virgule, 3 après.
  double? _lirePrix(String texte) {
    final t = texte.trim();
    if (!RegExp(r'^\d{1,7}([.,]\d{1,3})?$').hasMatch(t)) return null;
    return double.parse(t.replaceAll(',', '.'));
  }

  void _message(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(messagePharmacie(t));

  Future<void> _valider() async {
    if (_enCours || !_cle.currentState!.validate()) return;

    final numero = _numero.text.trim().toUpperCase();
    final exp = parserExpiration(_expiration.text)!;
    final qte = int.parse(_quantite.text.trim());
    final prix = _lirePrix(_prix.text)!;

    Future<Map<String, dynamic>> appeler(bool forcer) => receptionnerLot(
        code: _p.codeBarres,
        numero: numero,
        expiration: exp,
        quantite: qte,
        prix: prix,
        forcer: forcer);

    setState(() => _enCours = true);
    try {
      var res = await appeler(false);

      // RG31 : même numéro de lot, autre date d'expiration.
      if (res['code'] == 'date_differente') {
        if (!mounted) return;
        final existante = formaterDate(DateTime.parse(res['date_existante']));
        final distinct = await showDialog<bool>(
          context: context,
          builder: (ctx) => DialoguePharmacie(
            title: const Text('Même numéro de lot, autre date'),
            content: Text('Le lot « $numero » existe déjà avec expiration le '
                '$existante. Vous avez saisi le ${formaterDate(exp)}.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Corriger la date')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Créer un lot distinct')),
            ],
          ),
        );
        if (distinct != true || !mounted) return;
        res = await appeler(true);
      }
      if (!mounted) return;

      if (res['code'] != 'ok') {
        _message(switch (res['code']) {
          'prix_requis' => 'Le prix est obligatoire à la première réception.',
          'code_barres_inconnu' => 'Code-barres inconnu dans le catalogue.',
          _ => 'Réception refusée : ${res['code']}',
        });
        return;
      }

      // Première réception : le seuil saisi est enregistré à part
      // (receptionner_lot ne le reçoit pas).
      if (_p.premiereReception) {
        try {
          await rechargerCatalogueStock();
          final f = catalogueStock.where((x) => x.codeBarres == _p.codeBarres);
          final sid = f.isEmpty ? null : idStock[f.first];
          if (sid != null) {
            await modifierTarifDb(sid, prix, int.parse(_seuil.text.trim()));
          }
        } catch (_) {
          // Le lot est enregistré ; le seuil restera à 5 jusqu'à modification.
        }
      }

      var texte = 'Réception enregistrée : $qte boîte${qte > 1 ? 's' : ''}.';
      if (res['lot_bloque'] == true) {
        texte += ' Attention : ce lot est bloqué, il n\'est pas vendable.';
      }
      if (!mounted) return;
      final messager = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(_p); // l'appelant recharge depuis la base
      messager.showSnackBar(messagePharmacie(texte));
    } on PostgrestException catch (e) {
      _message('Refusé : ${e.message}');
    } catch (e) {
      _message('Erreur : $e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Réception d\'un lot'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Form(
              key: _cle,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Pastel.bleu.fond.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_p.nom,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Pastel.bleu.texte)),
                        Text('Code-barres : ${_p.codeBarres}',
                            style: TextStyle(
                                fontSize: 12, color: Pastel.bleu.texte)),
                        if (_p.premiereReception) ...[
                          const SizedBox(height: 8),
                          const Pastille(
                              'Première réception : prix obligatoire',
                              Pastel.orange),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ChampPharmacie(
                    hint: 'Prix de vente en DT',
                    icone: Icons.sell_outlined,
                    controller: _prix,
                    type: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      final x = _lirePrix(v ?? '');
                      return (x == null || x <= 0)
                          ? 'Prix supérieur à 0, 3 décimales au plus'
                          : null;
                    },
                  ),
                  // RG66 : seuil proposé à la création de la ligne de stock.
                  if (_p.premiereReception) ...[
                    const SizedBox(height: 12),
                    ChampPharmacie(
                      hint: 'Seuil d\'alerte (boîtes)',
                      icone: Icons.notifications_outlined,
                      controller: _seuil,
                      type: TextInputType.number,
                      validator: (v) {
                        final s = int.tryParse((v ?? '').trim());
                        return (s == null || s < 0)
                            ? 'Entier égal ou supérieur à 0'
                            : null;
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  ChampPharmacie(
                    hint: 'Numéro de lot',
                    icone: Icons.qr_code_2_rounded,
                    controller: _numero,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Numéro de lot obligatoire'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  ChampPharmacie(
                    hint: 'Expiration : mois et année, ou date complète',
                    icone: Icons.event_outlined,
                    controller: _expiration,
                    type: TextInputType.number,
                    validator: (v) {
                      final d = parserExpiration(v ?? '');
                      if (d == null) return 'Format MM/AAAA ou JJ/MM/AAAA';
                      if (d.isBefore(aujourdhui())) {
                        return 'Date d\'expiration déjà passée';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  ChampPharmacie(
                    hint: 'Quantité reçue (boîtes)',
                    icone: Icons.numbers_rounded,
                    controller: _quantite,
                    type: TextInputType.number,
                    action: TextInputAction.done,
                    validator: (v) {
                      final q = int.tryParse((v ?? '').trim());
                      return (q == null || q <= 0)
                          ? 'Entier supérieur à 0'
                          : null;
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                      'Tapez seulement les chiffres (ex. 032027). '
                      'Une date saisie en MM/AAAA vaut le dernier jour du mois. '
                      'Un lot reçu à $delaiBlocageAutoJ jours ou moins de son '
                      'expiration est créé mais bloqué.',
                      style: TextStyle(
                          fontSize: 12, color: CouleursPharmacie.texteDoux)),
                  const SizedBox(height: 20),
                  BoutonPharmacie(
                      texte: 'Enregistrer la réception',
                      enCours: _enCours,
                      onPressed: _valider),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogueCodeBarres extends StatefulWidget {
  const _DialogueCodeBarres();

  @override
  State<_DialogueCodeBarres> createState() => _EtatDialogueCode();
}

class _EtatDialogueCode extends State<_DialogueCodeBarres> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _scanner() async {
    final code = await scannerAvecCamera(context);
    if (code != null && mounted) Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return DialoguePharmacie(
      title: const Text('Réceptionner un produit'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
        decoration: InputDecoration(
          hintText: 'Code-barres',
          suffixIcon: cameraDisponible
              ? IconButton(
                  tooltip: 'Scanner avec la caméra',
                  icon: const Icon(Icons.photo_camera_outlined),
                  onPressed: _scanner,
                )
              : null,
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
            child: const Text('Continuer')),
      ],
    );
  }
}