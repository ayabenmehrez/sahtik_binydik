import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../pharmacies/explorer_style.dart' show lancer;
import 'donnees_accueil.dart';
import 'style_accueil.dart';

/// Raccourci du passeport.
typedef Acces = ({IconData icone, String titre, VoidCallback onTap});

/// Colonne gauche : identité, repères utiles à un soignant, avancement, accès rapides et urgence.
class PasseportSante extends StatelessWidget {
  const PasseportSante({
    super.key,
    required this.donnees,
    required this.chargement,
    required this.acces,
    required this.onDossier,
    this.compact = false,
  });

  final DonneesAccueil donnees;
  final bool chargement;
  final List<Acces> acces;
  final VoidCallback onDossier;

  /// Bandeau horizontal (tablette et téléphone).
  final bool compact;

  String get _nom => donnees.nomComplet.isNotEmpty ? donnees.nomComplet : (chargement ? 'Chargement…' : 'Mon compte');

  @override
  Widget build(BuildContext context) => Verre(child: compact ? _bandeau(context) : _colonne(context));

  Widget _bandeau(BuildContext context) => InkWell(
        onTap: onDossier,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            AvatarProgression(donnees: donnees, taille: 68),
            const SizedBox(width: 14),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.3)),
                const SizedBox(height: 2),
                Text(
                  donnees.progression == null ? 'Passeport santé' : 'Passeport : ${donnees.progression} %',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Teintes.encreDouce, fontSize: 13),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            const Flexible(flex: 0, child: BoutonUrgence(court: true)),
          ]),
        ),
      );

  Widget _colonne(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: AvatarProgression(donnees: donnees, taille: 104)),
              const SizedBox(height: 12),
              Text(
                _nom,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 23, height: 1.1, color: Teintes.encre),
              ),
              if (donnees.telephone.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(donnees.telephone, textAlign: TextAlign.center, style: const TextStyle(color: Teintes.encreDouce, fontSize: 13.5)),
              ],
              const SizedBox(height: 16),
              _reperes(),
              const SizedBox(height: 12),
              _avancement(context),
              const SizedBox(height: 8),
              for (final a in acces) _ligne(a),
            ]),
          ),
        ),
        const _Urgence(),
      ]);

  /// Les trois informations demandées en premier par un soignant.
  Widget _reperes() {
    final allergies = donnees.allergies;
    Widget fait(String titre, String valeur, {bool alerte = false}) => Expanded(
          child: Column(children: [
            Text(valeur, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: alerte ? Teintes.urgence : Teintes.encre)),
            const SizedBox(height: 1),
            Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Teintes.encreDouce)),
          ]),
        );
    const trait = SizedBox(height: 28, child: VerticalDivider(width: 1, color: Teintes.filet));
    return Semantics(
      button: true,
      child: Tooltip(
        message: allergies == null || allergies.isEmpty ? 'Ouvrir le dossier médical' : 'Allergies : ${allergies.join(', ')}',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onDossier,
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            decoration: BoxDecoration(color: Teintes.glace.withValues(alpha: .7), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              fait('Groupe', donnees.groupe ?? '–'),
              trait,
              fait('Âge', donnees.age == null ? '–' : '${donnees.age} ans'),
              trait,
              fait('Allergies', allergies == null ? '–' : '${allergies.length}', alerte: (allergies?.length ?? 0) > 0),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _avancement(BuildContext context) {
    final profil = donnees.partProfil, dossier = donnees.partDossier;
    Widget barre(String titre, int? v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 58, child: Text(titre, style: const TextStyle(fontSize: 12.5, color: Teintes.encreDouce))),
            Expanded(
              child: LinearProgressIndicator(
                value: (v ?? 0) / 100,
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
                color: Teintes.cobalt,
                backgroundColor: const Color(0xFFDDE6F5),
              ),
            ),
            SizedBox(width: 44, child: Text(v == null ? '–' : '$v %', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Teintes.encre))),
          ]),
        );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onDossier,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(children: [barre('Dossier', dossier), barre('Profil', profil)]),
      ),
    );
  }

  Widget _ligne(Acces a) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: a.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(children: [
            Icon(a.icone, size: 20, color: Teintes.cobalt),
            const SizedBox(width: 12),
            Expanded(child: Text(a.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Teintes.encre))),
            const Icon(Icons.chevron_right, size: 18, color: Color(0xFF8A9BB8)),
          ]),
        ),
      );
}

/// Toujours visible en bas du passeport, même quand le reste défile.
class _Urgence extends StatelessWidget {
  const _Urgence();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Teintes.urgenceFond, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFF3CFCC))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Urgence', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF8E1B1B), fontSize: 13.5)),
          const SizedBox(height: 8),
          Row(children: [
            const Expanded(child: BoutonUrgence()),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Appeler la protection civile',
              child: OutlinedButton(
                onPressed: () => lancer(context, 'tel:198'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF8E1B1B), side: const BorderSide(color: Color(0xFFE5B5B2)), padding: const EdgeInsets.symmetric(horizontal: 12)),
                child: const Text('198'),
              ),
            ),
          ]),
        ]),
      );
}

class BoutonUrgence extends StatelessWidget {
  const BoutonUrgence({super.key, this.court = false});
  final bool court;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Appeler le SAMU',
        child: FilledButton.icon(
          onPressed: () => lancer(context, 'tel:190'),
          style: FilledButton.styleFrom(backgroundColor: Teintes.urgence, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 14), minimumSize: const Size(0, 44)),
          icon: const Icon(Icons.call, size: 18),
          label: Text(court ? '190' : 'SAMU 190', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      );
}

/// Portrait entouré de l'avancement du passeport.
class AvatarProgression extends StatelessWidget {
  const AvatarProgression({super.key, required this.donnees, required this.taille});
  final DonneesAccueil donnees;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final p = donnees.progression;
    final photo = donnees.photo;
    return Semantics(
      label: p == null ? null : 'Passeport santé rempli à $p %',
      child: SizedBox.square(
        dimension: taille,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (p ?? 0) / 100),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => CustomPaint(painter: _Anneau(v)),
            ),
          ),
          CircleAvatar(
            radius: taille / 2 - 9,
            backgroundColor: Teintes.glace,
            foregroundImage: photo == null ? null : NetworkImage(photo),
            onForegroundImageError: photo == null ? null : (_, _) {},
            child: donnees.initiales.isEmpty
                ? Icon(Icons.person_outline, color: Teintes.cobalt, size: taille * .36)
                : Text(donnees.initiales, style: TextStyle(fontSize: taille * .27, fontWeight: FontWeight.w800, color: Teintes.cobalt)),
          ),
          if (p != null && taille >= 100)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(color: Teintes.cobalt, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 2)),
                child: Text('$p %', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Anneau extends CustomPainter {
  const _Anneau(this.part);
  final double part;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(3, 3, s.width - 6, s.height - 6);
    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * math.pi, false, trait..color = const Color(0xFFDDE6F5));
    if (part > 0) canvas.drawArc(r, -math.pi / 2, 2 * math.pi * part, false, trait..color = Teintes.cobalt);
  }

  @override
  bool shouldRepaint(covariant _Anneau old) => old.part != part;
}
