import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ecran_parametres_profil.dart';
import '../../widgets/message_pharmacie.dart';

SupabaseClient get _db => Supabase.instance.client;
const _vert = Color(0xFF0B8A6F);
const _clair = Color(0xFFE3F4EF);
const _jours = [
  'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'
];

class EcranProfil extends StatefulWidget {
  const EcranProfil({super.key});
  @override
  State<EcranProfil> createState() => _EcranProfilState();
}

class _EcranProfilState extends State<EcranProfil> {
  Map<String, dynamic>? _p;
  List<Map<String, dynamic>> _horaires = [];
  String? _erreur;
  List<Map<String, dynamic>> _gardes = []; // en cours et à venir
  String? _envoi; // colonne de l'image en cours d'envoi

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final p = await _db
          .from('pharmacie')
          .select('id, nom, adresse, telephone, conventionnee_cnam, '
              'accepte_tpe, acces_pmr, latitude, longitude, '
              'logo_url, couverture_url')
          .single();
      final h = await _db
          .from('horaire_pharmacie')
          .select('jour, heure_debut, heure_fin, ferme')
          .eq('pharmacie_id', p['id'])
          .order('jour')
          .order('heure_debut');
      final maintenant = DateTime.now().toUtc().toIso8601String();
      final g = await _db
          .from('garde_pharmacie')
          .select('id, debut, fin')
          .eq('pharmacie_id', p['id'])
          .gt('fin', maintenant)
          .order('debut');
      if (mounted) {
        setState(() {
          _p = p;
          _horaires = h;
          _gardes = g;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  void _message(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(messagePharmacie(t));

  Future<void> _modifier(Map<String, Object> valeurs) async {
    try {
      await _db.from('pharmacie').update(valeurs).eq('id', _p!['id']);
      if (!mounted) return;
      setState(() => _p!.addAll(valeurs));
      _message('Profil mis à jour.');
    } catch (e) {
      if (mounted) _message('Échec : $e');
    }
  }

  Future<void> _editer(String cle, String label) async {
    var texte = _p![cle] as String;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => DialoguePharmacie(
        title: Text('Modifier : $label'),
        content: TextFormField(
            initialValue: texte, autofocus: true, onChanged: (v) => texte = v),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok == true && texte.trim().isNotEmpty) {
      await _modifier({cle: texte.trim()});
    }
  }

  String _heures(int jour) {
    final l = _horaires.where((h) => h['jour'] == jour).toList();
    if (l.isEmpty) return 'Non renseigné';
    String court(Object? v) => '$v'.substring(0, 5);
    final plages = [
      for (final h in l)
        if (h['ferme'] != true)
          '${court(h['heure_debut'])} à ${court(h['heure_fin'])}'
    ];
    return plages.isEmpty ? 'Fermé' : plages.join(', ');
  }

  DateTime _date(Object? v) => DateTime.parse('$v').toLocal();

  bool get _deGarde =>
      _gardes.any((g) => !_date(g['debut']).isAfter(DateTime.now()));

  bool get _ouverte {
    if (_deGarde) return true; // une pharmacie de garde est ouverte
    final d = DateTime.now();
    String n(int x) => x.toString().padLeft(2, '0');
    final t = '${n(d.hour)}:${n(d.minute)}';
    return _horaires.any((h) =>
        h['jour'] == d.weekday &&
        h['ferme'] != true &&
        t.compareTo('${h['heure_debut']}'.substring(0, 5)) >= 0 &&
        t.compareTo('${h['heure_fin']}'.substring(0, 5)) <= 0);
  }

  Widget _etiquette(String texte, Color c) => Chip(
      avatar: Icon(Icons.circle, size: 12, color: c),
      label: Text(texte),
      backgroundColor: Colors.white);

  Widget _carte(IconData i, String titre, Widget enfant, [Widget? action]) =>
      Card(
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
              if (action != null) action,
            ]),
            const SizedBox(height: 12),
            enfant,
          ]),
        ),
      );

  Widget _tuile(IconData i, String titre, String sous,
          {bool actif = true, VoidCallback? onTap}) =>
      SizedBox(
        width: 230,
        child: ListTile(
          onTap: onTap,
          tileColor: actif ? _clair : Colors.grey.shade100,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          leading: Icon(i, color: actif ? _vert : Colors.grey),
          title: Text(titre),
          subtitle: Text(sous),
        ),
      );

  Widget _service(IconData i, String cle, String titre) {
    final actif = _p![cle] as bool;
    return _tuile(i, titre, actif ? 'Disponible' : 'Non proposé',
        actif: actif, onTap: () => _modifier({cle: !actif}));
  }

  /// Type de l'image, reconnu à ses premiers octets.
  (String, String)? _format(List<int> o) {
    if (o.length < 12) return null;
    if (o[0] == 0xFF && o[1] == 0xD8) return ('jpg', 'image/jpeg');
    if (o[0] == 0x89 && o[1] == 0x50) return ('png', 'image/png');
    if (String.fromCharCodes(o.sublist(8, 12)) == 'WEBP') {
      return ('webp', 'image/webp');
    }
    return null;
  }

  /// Choisir une image, l'envoyer dans Supabase puis enregistrer son lien.
  /// [colonne] : 'logo_url' ou 'couverture_url'.
  Future<void> _changerPhoto(String colonne) async {
    if (_envoi != null) return;
    try {
      final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: colonne == 'logo_url' ? 512 : 1600,
          imageQuality: 85);
      if (image == null || !mounted) return;
      final octets = await image.readAsBytes();
      if (!mounted) return;
      final format = _format(octets);
      if (format == null) return _message('Choisissez une image JPG, PNG ou WebP.');
      if (octets.length > 5 * 1024 * 1024) {
        return _message('Image trop lourde (5 Mo maximum).');
      }
      setState(() => _envoi = colonne);

      final stockage = _db.storage.from('photos-pharmacie');
      final chemin = '${_p!['id']}/${colonne}_'
          '${DateTime.now().millisecondsSinceEpoch}.${format.$1}';
      await stockage.uploadBinary(chemin, octets,
          fileOptions: FileOptions(contentType: format.$2));
      final lien = stockage.getPublicUrl(chemin);
      final ligne = await _db
          .from('pharmacie')
          .update({colonne: lien})
          .eq('id', _p!['id'])
          .select('id');
      if (ligne.isEmpty) throw Exception('Modification refusée');

      final ancien = _p![colonne] as String?;
      if (!mounted) return;
      setState(() => _p![colonne] = lien);
      _message('Image enregistrée.');

      // L'ancienne image ne sert plus : on la supprime.
      if (ancien != null && ancien.contains('/photos-pharmacie/')) {
        try {
          await stockage.remove([ancien.split('/photos-pharmacie/').last]);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) _message('Échec : $e');
    } finally {
      if (mounted) setState(() => _envoi = null);
    }
  }

  Widget _crayon(String colonne, String bulle) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        child: IconButton(
          tooltip: bulle,
          visualDensity: VisualDensity.compact,
          onPressed: () => _changerPhoto(colonne),
          icon: _envoi == colonne
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.edit_rounded, size: 18, color: _vert),
        ),
      );

  Future<void> _ouvrirParametres() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const EcranParametresProfil()));
    if (mounted) await _charger(); // relit les valeurs modifiées
  }

  Widget _entete() {
    final logo = _p!['logo_url'] as String?;
    final couverture = _p!['couverture_url'] as String?;
    const fond = DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(colors: [_clair, Color(0xFFA8DFCF)])));
    const iconeLogo =
        Icon(Icons.local_pharmacy_rounded, size: 48, color: _vert);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 220,
          child: Stack(children: [
            // Photo de couverture
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 170,
              child: couverture == null
                  ? fond
                  : Image.network(couverture,
                      fit: BoxFit.cover, errorBuilder: (_, __, ___) => fond),
            ),
            Positioned(
                right: 10,
                top: 10,
                child: _crayon('couverture_url', 'Changer la photo')),
            // Logo, à cheval sur la photo
            Positioned(
              left: 20,
              bottom: 0,
              child: Container(
                width: 100,
                height: 100,
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: ClipOval(
                  child: ColoredBox(
                    color: _clair,
                    child: logo == null
                        ? iconeLogo
                        : Image.network(logo,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => iconeLogo),
                  ),
                ),
              ),
            ),
            Positioned(
                left: 90,
                bottom: 0,
                child: _crayon('logo_url', 'Changer le logo')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(_p!['nom'] as String,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
              ),
              IconButton.filledTonal(
                tooltip: 'Paramètres du profil',
                style: IconButton.styleFrom(
                    backgroundColor: _clair, foregroundColor: _vert),
                icon: const Icon(Icons.manage_accounts_rounded),
                onPressed: _ouvrirParametres,
              ),
            ]),
            const Text('Soigner aujourd’hui, prendre soin demain ♡',
                style: TextStyle(fontStyle: FontStyle.italic)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _ouverte
                  ? _etiquette('Ouverte maintenant', _vert)
                  : _etiquette('Fermée', Colors.red),
              _deGarde
                  ? _etiquette('De garde', Colors.orange)
                  : _etiquette('Pas de garde', Colors.grey),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copier les coordonnées'),
              onPressed: () {
                Clipboard.setData(ClipboardData(
                    text: '${_p!['nom']}\n${_p!['adresse']}\n'
                        '${_p!['telephone']}'));
                _message('Coordonnées copiées.');
              },
            ),
          ]),
        ),
      ]),
    );
  }

  /// Carte OpenStreetMap centrée sur la pharmacie, sans paquet en plus.
  Future<void> _ouvrirCarte(double lat, double lng) async {
    final url = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _message('Impossible d’ouvrir la carte.');
  }

  Widget _plan() {
    final lat = (_p!['latitude'] as num).toDouble();
    final lng = (_p!['longitude'] as num).toDouble();
    const zoom = 16;
    final taille = 256.0 * (1 << zoom);
    final x = (lng + 180) / 360 * taille;
    final r = lat * math.pi / 180;
    final y =
        (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * taille;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 240,
        child: LayoutBuilder(builder: (context, c) {
          final gauche = x - c.maxWidth / 2, haut = y - 120;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _ouvrirCarte(lat, lng),
              child: Stack(children: [
            for (var i = gauche ~/ 256; i <= (gauche + c.maxWidth) ~/ 256; i++)
              for (var j = haut ~/ 256; j <= (haut + 240) ~/ 256; j++)
                Positioned(
                  left: i * 256 - gauche,
                  top: j * 256 - haut,
                  width: 256,
                  height: 256,
                  child: Image.network(
                      'https://tile.openstreetmap.org/$zoom/$i/$j.png',
                      errorBuilder: (_, __, ___) =>
                          const ColoredBox(color: _clair)),
                ),
            Positioned(
                left: c.maxWidth / 2 - 22,
                top: 120 - 44,
                child: const Icon(Icons.location_on,
                    size: 44, color: Colors.red)),
            const Positioned(
                right: 4,
                bottom: 2,
                child: Text('© OpenStreetMap',
                    style: TextStyle(fontSize: 11, color: Colors.black87))),
          ]),
            ),
          );
        }),
      ),
    );
  }

  Future<void> _changerJour(int jour) async {
    final debut = await showTimePicker(
        context: context,
        helpText: 'Ouverture du ${_jours[jour - 1]}',
        initialTime: const TimeOfDay(hour: 8, minute: 0));
    if (debut == null || !mounted) return;
    final fin = await showTimePicker(
        context: context,
        helpText: 'Fermeture',
        initialTime: const TimeOfDay(hour: 19, minute: 0));
    if (fin == null || !mounted) return;
    if (fin.hour * 60 + fin.minute <= debut.hour * 60 + debut.minute) {
      return _message('La fermeture doit suivre l’ouverture.');
    }
    String h(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    try {
      final anciens =
          await _db
          .from('horaire_pharmacie')
          .select('id').eq('pharmacie_id', _p!['id']).eq('jour', jour);
      await _db.from('horaire_pharmacie').insert({
        'pharmacie_id': _p!['id'],
        'jour': jour,
        'heure_debut': h(debut),
        'heure_fin': h(fin),
      });
      if (anciens.isNotEmpty) {
        await _db
            .from('horaire_pharmacie')
            .delete()
            .inFilter('id', [for (final a in anciens) a['id']]);
      }
      await _charger();
    } catch (e) {
      if (mounted) _message('Échec : $e');
    }
  }

  String _affiche(DateTime d) {
    String n(int x) => x.toString().padLeft(2, '0');
    return '${_jours[d.weekday - 1]} ${n(d.day)}/${n(d.month)} '
        'à ${n(d.hour)}:${n(d.minute)}';
  }

  Future<DateTime?> _choisirMoment(String titre, DateTime propose) async {
    final maintenant = DateTime.now();
    final jour = await showDatePicker(
        context: context,
        helpText: '$titre : le jour',
        initialDate: propose,
        firstDate:
            DateTime(maintenant.year, maintenant.month, maintenant.day),
        lastDate: maintenant.add(const Duration(days: 365)));
    if (jour == null || !mounted) return null;
    final heure = await showTimePicker(
        context: context,
        helpText: '$titre : l’heure',
        initialTime: TimeOfDay.fromDateTime(propose));
    if (heure == null || !mounted) return null;
    return DateTime(jour.year, jour.month, jour.day, heure.hour, heure.minute);
  }

  Future<void> _ajouterGarde() async {
    final maintenant = DateTime.now();
    final debut = await _choisirMoment('Début de la garde', maintenant);
    if (debut == null) return;
    final fin = await _choisirMoment(
        'Fin de la garde', debut.add(const Duration(hours: 12)));
    if (fin == null) return;
    if (!fin.isAfter(debut) || !fin.isAfter(DateTime.now())) {
      return _message('La fin doit être après le début et après maintenant.');
    }
    if (_gardes.any((g) =>
        debut.isBefore(_date(g['fin'])) && fin.isAfter(_date(g['debut'])))) {
      return _message('Une garde existe déjà sur cette période.');
    }
    try {
      await _db.from('garde_pharmacie').insert({
        'pharmacie_id': _p!['id'],
        'debut': debut.toUtc().toIso8601String(),
        'fin': fin.toUtc().toIso8601String(),
      });
      await _charger();
      if (mounted) _message('Garde enregistrée.');
    } catch (e) {
      if (mounted) _message('Échec : $e');
    }
  }

  Future<void> _supprimerGarde(Map<String, dynamic> garde) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => DialoguePharmacie(
        title: const Text('Supprimer cette garde ?'),
        content: Text('Du ${_affiche(_date(garde['debut']))}\n'
            'au ${_affiche(_date(garde['fin']))}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.from('garde_pharmacie').delete().eq('id', garde['id']);
      await _charger();
    } catch (e) {
      if (mounted) _message('Échec : $e');
    }
  }

  Widget _carteGarde() => _carte(
        Icons.nightlight_round,
        'Garde',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              _deGarde
                  ? 'La pharmacie est de garde en ce moment.'
                  : 'La pharmacie n’est pas de garde en ce moment.',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          for (final g in _gardes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_rounded,
                  color: _date(g['debut']).isAfter(DateTime.now())
                      ? _vert
                      : Colors.orange),
              title: Text('Du ${_affiche(_date(g['debut']))}'),
              subtitle: Text('au ${_affiche(_date(g['fin']))}'),
              trailing: IconButton(
                  tooltip: 'Supprimer',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _supprimerGarde(g)),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _vert),
              onPressed: _ajouterGarde,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Ajouter une garde')),
        ]),
      );

  List<Widget> _semaine() => [
        for (var j = 1; j <= 7; j++)
          ListTile(
            dense: true,
            onTap: () => _changerJour(j),
            leading: const Icon(Icons.calendar_month_rounded, color: _vert),
            title: Text(_jours[j - 1]),
            subtitle: Text(_heures(j)),
            trailing: const Icon(Icons.edit_rounded, size: 18),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    if (_erreur != null) return Center(child: Text('Lecture : $_erreur'));
    if (_p == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: LayoutBuilder(builder: (context, c) {
          // Deux colonnes sur grand écran, une seule sur téléphone.
          final gauche = <Widget>[
          _carte(
            Icons.info_rounded,
            'À propos',
            Wrap(spacing: 12, runSpacing: 8, children: [
              _tuile(Icons.location_on_rounded, _p!['adresse'] as String,
                  'Adresse'),
              _tuile(
                  Icons.phone_rounded, _p!['telephone'] as String, 'Téléphone'),
            ]),
            PopupMenuButton<String>(
              tooltip: 'Modifier',
              icon: const Icon(Icons.edit_rounded, color: _vert),
              onSelected: (cle) => _editer(
                  cle, cle == 'adresse' ? 'Adresse' : 'Téléphone'),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'adresse', child: Text('Adresse')),
                PopupMenuItem(value: 'telephone', child: Text('Téléphone')),
              ],
            ),
          ),
          _carte(
            Icons.medical_services_rounded,
            'Nos services',
            Wrap(spacing: 12, runSpacing: 8, children: [
              _service(Icons.medication_rounded, 'conventionnee_cnam', 'CNAM'),
              _service(
                  Icons.credit_card_rounded, 'accepte_tpe', 'Paiement par carte'),
              _service(
                  Icons.accessible_rounded, 'acces_pmr', 'Accès handicapés'),
            ]),
          ),
          ];
          final droite = <Widget>[
          _carte(Icons.schedule_rounded, 'Horaires',
              Column(children: _semaine())),
          _carteGarde(),
          _carte(Icons.map_rounded, 'Notre position', _plan()),
          ];
          return ListView(padding: const EdgeInsets.all(16), children: [
            _entete(),
            if (c.maxWidth >= 850)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(children: gauche)),
                const SizedBox(width: 16),
                Expanded(child: Column(children: droite)),
              ])
            else ...[...gauche, ...droite],
          ]);
        }),
      ),
    );
  }
}