import 'package:material_ui/material_ui.dart';
import '../../client/sante_rendez_vous/depot_sante.dart' show lirePosition;
import '../donnees/depot_infirmier.dart';
import '../theme/theme_infirmier.dart';
import '../widgets/composants.dart';
import 'apercu_carte.dart';
import 'detail.dart';

class Profil extends StatelessWidget {
  const Profil(this.depot, this.nom, {super.key, this.avatar, this.envoi = false, this.onPhoto});
  final String? avatar;
  final bool envoi;
  final VoidCallback? onPhoto;
  final DepotInfirmier depot;
  final String nom;

  Widget _champ(String t, IconData i, String v, void Function(String) f, [int lignes = 1]) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(initialValue: v, maxLines: lignes, onChanged: f, decoration: InputDecoration(labelText: t, prefixIcon: Icon(i, color: rouge))));

  void _rayon(double v) {
    depot.rayon = v.clamp(1, 30);
    depot.maj();
  }

  List<Widget> _informations(BuildContext c) => [
        carte(Column(children: [
          _champ('Téléphone', Icons.phone_outlined, depot.telephone, (v) => depot.telephone = v),
          _champ('Numéro WhatsApp', Icons.chat_outlined, depot.whatsapp, (v) => depot.whatsapp = v),
          _champ('Présentation et expérience', Icons.edit_note, depot.presentation, (v) => depot.presentation = v, 4),
        ])),
      ];

  List<Widget> _competences(BuildContext c) => [
        carte(Column(children: [
          for (final s in typesSoin)
            CheckboxListTile(secondary: Icon(iconeSoin(s), color: rouge), title: Text(s), value: depot.soins.contains(s), onChanged: (v) { v! ? depot.soins.add(s) : depot.soins.remove(s); depot.maj(); }),
        ])),
      ];

  List<Widget> zone(BuildContext c) => _zone(c);

  List<Widget> _zone(BuildContext c) => [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('Touchez la carte pour placer le centre de votre zone.')),
        CarteZone(
            latitude: depot.zoneLatitude,
            longitude: depot.zoneLongitude,
            rayon: depot.rayon,
            onCentre: (lat, lng) {
              depot.zoneLatitude = lat;
              depot.zoneLongitude = lng;
              depot.maj();
            }),
        carte(Column(children: [
          Text(depot.zoneDefinie ? 'Centre de la zone enregistré' : 'Centre de la zone non défini', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          OutlinedButton.icon(icon: const Icon(Icons.my_location), label: const Text('Utiliser ma position actuelle'), onPressed: () async {
            final p = await lirePosition();
            if (p == null) {
              if (c.mounted) annoncer(c, 'Position indisponible. Autorisez la localisation.', '');
              return;
            }
            depot.zoneLatitude = p.lat;
            depot.zoneLongitude = p.lng;
            depot.maj();
          }),
        ])),
        carte(Column(children: [
          Text('Rayon : ${depot.rayon.round()} km', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Row(children: [
            IconButton.outlined(onPressed: () => _rayon(depot.rayon - 1), icon: const Icon(Icons.remove)),
            Expanded(child: Slider(min: 1, max: 30, value: depot.rayon, onChanged: _rayon)),
            IconButton.outlined(onPressed: () => _rayon(depot.rayon + 1), icon: const Icon(Icons.add)),
          ]),
        ])),
      ];

  Widget _heure(BuildContext c, String t, TimeOfDay h, void Function(TimeOfDay) f) => ListTile(
      leading: const Icon(Icons.schedule, color: rouge),
      title: Text(t),
      trailing: Text(h.format(c), style: const TextStyle(fontWeight: FontWeight.w800)),
      onTap: () async {
        final r = await showTimePicker(context: c, initialTime: h);
        if (r != null) { f(r); depot.maj(); }
      });

  Future<void> _absence(BuildContext c, bool active) async {
    final n = DateTime.now();
    depot.absence = active ? await showDateRangePicker(context: c, firstDate: n, lastDate: n.add(const Duration(days: 365))) : null;
    depot.maj();
  }

  List<Widget> _horaires(BuildContext c) => [
        carte(Column(children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, j) in ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'].indexed)
              FilterChip(label: Text(j), selected: depot.jours.contains(i + 1), onSelected: (v) { v ? depot.jours.add(i + 1) : depot.jours.remove(i + 1); depot.maj(); }),
          ]),
          _heure(c, 'Début de journée', depot.ouverture, (h) => depot.ouverture = h),
          _heure(c, 'Fin de journée', depot.fermeture, (h) => depot.fermeture = h),
        ])),
        carte(SwitchListTile(
            title: const Text('Indisponibilité temporaire'),
            subtitle: Text(depot.absence == null ? 'Aucune' : 'Du ${dateHeure(depot.absence!.start).split(' ').first} au ${dateHeure(depot.absence!.end).split(' ').first}'),
            value: depot.absence != null,
            onChanged: (v) => _absence(c, v))),
      ];

  void _ouvrir(BuildContext c, String t, List<Widget> Function(BuildContext) contenu, Future<String?> Function() enregistrer) => Navigator.push(c, MaterialPageRoute(builder: (_) => Theme(
      data: themeInfirmier(),
      child: Scaffold(
          appBar: AppBar(title: Text(t)),
          body: ListenableBuilder(listenable: depot, builder: (x, _) => page([
            ...contenu(x),
            FilledButton(onPressed: () async {
              final erreur = await enregistrer();
              if (!x.mounted) return;
              annoncer(x, erreur, 'Enregistré.');
              if (erreur == null) Navigator.pop(x);
            }, child: const Text('Enregistrer')),
          ]))))));

  Widget _tuile(BuildContext c, IconData i, String t, String detail, List<Widget> Function(BuildContext) contenu, Future<String?> Function() enregistrer) => carte(InkWell(
      onTap: () => _ouvrir(c, t, contenu, enregistrer),
      child: Row(children: [
        Container(width: 52, height: 52, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF0506E), rougeFonce])), child: Icon(i, color: Colors.white)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6480))),
        ])),
        const Icon(Icons.arrow_forward_ios, size: 16, color: rouge),
      ])));

  Widget _couverture(double largeur, int pourcent) {
    final large = largeur > 620;
    return Container(
        height: large ? 230 : 250,
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [rougeFonce, rouge])),
        child: Stack(children: [
          const Positioned(left: 0, right: 0, bottom: 14, height: 60, child: CustomPaint(painter: Ecg(Colors.white24))),
          if (large) ...[
            Positioned(right: 30, top: 25, child: Container(width: 250, height: 250, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x22FFFFFF)))),
            Positioned(right: 40, top: 8, bottom: 0, width: 230, child: photo('infirmiere_detouree', cadrage: BoxFit.contain, fondu: false, repli: ClipRRect(borderRadius: BorderRadius.circular(24), child: photo('infirmiere', fondu: false)))),
          ],
          Positioned(left: 24, top: 0, bottom: 0, right: large ? 290 : 24, child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 82, height: 82, child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(child: CircularProgressIndicator(value: pourcent / 100, strokeWidth: 4, color: Colors.white, backgroundColor: Colors.white24)),
              CircleAvatar(radius: 33, backgroundColor: Colors.white, foregroundImage: avatar == null ? null : NetworkImage(avatar!), child: Text(nom.isEmpty ? 'I' : nom[0], style: const TextStyle(fontSize: 28, color: rouge, fontWeight: FontWeight.w800))),
              Positioned(right: 0, bottom: 0, child: Tooltip(message: 'Changer ma photo', child: InkWell(
                  onTap: onPhoto,
                  customBorder: const CircleBorder(),
                  child: CircleAvatar(radius: 15, backgroundColor: Colors.white, child: envoi ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_camera, size: 17, color: rouge))))),
            ])),
            const SizedBox(height: 12),
            FittedBox(child: Text(nom.isEmpty ? 'Mon compte' : nom, style: const TextStyle(fontSize: 27, color: Colors.white, fontWeight: FontWeight.w800))),
            Text('Infirmier(e) à domicile · profil $pourcent %', style: const TextStyle(color: Color(0xFFFFDCE3))),
          ])),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final faits = [depot.telephone, depot.whatsapp, depot.presentation].where((v) => v.trim().isNotEmpty).length + (depot.soins.isNotEmpty ? 1 : 0) + (depot.jours.isNotEmpty ? 1 : 0);
    final chiffres = [('${depot.soins.length}', 'soins proposés'), ('${depot.rayon.round()} km', 'de rayon'), ('${depot.jours.length}/7', 'jours ouverts')];
    return page([
      LayoutBuilder(builder: (_, t) => _couverture(t.maxWidth, faits * 20)),
      carte(Row(children: [
        for (final (i, (valeur, libelle)) in chiffres.indexed) ...[
          if (i > 0) Container(width: 1, height: 36, color: const Color(0xFFF2C4CC)),
          Expanded(child: Column(children: [
            Text(valeur, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: rougeFonce)),
            Text(libelle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
          ])),
        ],
      ])),
      LayoutBuilder(builder: (c, t) {
        final largeur = t.maxWidth > 640 ? (t.maxWidth - 14) / 2 : t.maxWidth;
        return Wrap(spacing: 14, children: [
          for (final tuile in [
            _tuile(c, Icons.person_outline, 'Mes informations', depot.telephone.isEmpty ? 'Téléphone, WhatsApp, présentation' : depot.telephone, _informations, depot.enregistrerInformations),
            _tuile(c, Icons.medical_services_outlined, 'Mes compétences', '${depot.soins.length} types de soins acceptés', _competences, depot.enregistrerSoins),
            _tuile(c, Icons.map_outlined, 'Ma zone d’intervention', '${depot.rayon.round()} km autour de vous', _zone, depot.enregistrerZone),
            _tuile(c, Icons.schedule, 'Mes horaires', 'De ${depot.ouverture.format(c)} à ${depot.fermeture.format(c)}', _horaires, depot.enregistrerHoraires),
          ])
            SizedBox(width: largeur, child: tuile),
        ]);
      }),
      if (faits < 5)
        carte(const Row(children: [
          Icon(Icons.tips_and_updates_outlined, color: rouge),
          SizedBox(width: 12),
          Expanded(child: Text('Complétez votre téléphone, WhatsApp et présentation pour un profil à 100 %.')),
        ])),
    ]);
  }
}
