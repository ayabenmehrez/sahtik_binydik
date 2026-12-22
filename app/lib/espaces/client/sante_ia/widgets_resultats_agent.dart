import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../authentification/composants_auth.dart' show authBleu, authBleuFonce, authBleuVif, authOrange;
import 'agent_service.dart';
import 'langue.dart';
import 'urgence.dart';

/// Résultats interactifs affichés dans la conversation de l'IA Agent (cahier client §9.9).
/// Toutes les données viennent de l'Edge Function chat-agent (jamais du modèle) ;
/// aucune action importante n'est faite sans un appui du client.

const _gris = Color(0xFF5B6F94);
const _vert = Color(0xFF1E8E3E);
const _rouge = Color(0xFFC62828);

TextDirection? _sens(String t) => estArabe(t) ? TextDirection.rtl : null;

String _km(dynamic d) {
  final v = (d as num?)?.toDouble();
  if (v == null) return '';
  return v < 1 ? '${(v * 1000).round()} m' : '${v.toStringAsFixed(1).replaceAll('.', ',')} km';
}

String _prix(dynamic p) {
  final v = (p as num?)?.toDouble();
  return v == null ? '' : '${v.toStringAsFixed(3).replaceAll('.', ',')} DT';
}

Future<void> _ouvrir(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

void _appeler(String? tel) {
  if (tel != null && tel.trim().isNotEmpty) _ouvrir('tel:${tel.replaceAll(' ', '')}');
}

void _whatsapp(String? tel) {
  if (tel == null) return;
  var n = tel.replaceAll(RegExp(r'[^0-9]'), '');
  if (n.length == 8) n = '216$n';                     // numéro tunisien sans indicatif
  if (n.isNotEmpty) _ouvrir('https://wa.me/$n');
}

List<Map<String, dynamic>> _liste(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

// ---------- Bulles ----------

/// Avatar de Sa7tik (robot de la marque), avec pastille « en ligne » facultative.
class AvatarSa7tik extends StatelessWidget {
  const AvatarSa7tik({super.key, this.taille = 30, this.enLigne = false});
  final double taille;
  final bool enLigne;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: taille,
        height: taille,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: taille,
            height: taille,
            padding: EdgeInsets.all(taille * 0.08),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [BoxShadow(color: Color(0x220B3A8C), blurRadius: 8, offset: Offset(0, 2))],
            ),
            child: ClipOval(
              child: Image.asset('assets/images/robot_ia.png', fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(Icons.smart_toy_outlined, size: taille * 0.6, color: authBleu)),
            ),
          ),
          if (enLigne)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: taille * 0.28,
                height: taille * 0.28,
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ]),
      );
}

class BulleClient extends StatelessWidget {
  const BulleClient({super.key, required this.texte});
  final String texte;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          margin: const EdgeInsets.only(top: 8, bottom: 4, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [authBleu, authBleuVif], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20), topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6),
            ),
            boxShadow: [BoxShadow(color: Color(0x330B3A8C), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: Text(texte, textDirection: _sens(texte),
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35)),
        ),
      );
}

class BulleAgent extends StatelessWidget {
  const BulleAgent({
    super.key,
    required this.reponse,
    this.sauvegarde = false,
    this.onGarder,
    this.onRechercheDirecte,
    this.onReessayer,
    this.onRevele,
  });
  final ReponseAgent reponse;
  final bool sauvegarde;
  final VoidCallback? onGarder;
  final VoidCallback? onRechercheDirecte;
  final VoidCallback? onReessayer;

  /// Non null : le texte s'affiche au fil de la lecture, puis ce rappel montre la suite (points, question, fiches).
  final VoidCallback? onRevele;

  @override
  Widget build(BuildContext context) {
    final complet = onRevele == null;
    const styleTexte = TextStyle(fontSize: 15, color: authBleuFonce, height: 1.45);
    final erreur = reponse.code == 'erreur' || reponse.modeDegrade;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        const AvatarSa7tik(taille: 30),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 6),
            decoration: BoxDecoration(
              color: erreur ? const Color(0xFFFFF4F2) : Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20), topRight: Radius.circular(20),
                bottomLeft: Radius.circular(6), bottomRight: Radius.circular(20),
              ),
              border: Border.all(color: erreur ? const Color(0xFFFAD4CF) : const Color(0xFFE3EAF6)),
              boxShadow: const [BoxShadow(color: Color(0x0F0B3A8C), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (reponse.reformulation != null) _Reformulation(reponse.reformulation!),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: complet
                    ? SelectableText(reponse.message, textDirection: _sens(reponse.message), style: styleTexte)
                    : _TexteProgressif(reponse.message, style: styleTexte, onFin: onRevele!),
              ),
              if (complet && reponse.points.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final p in reponse.points) _Puce(p),
              ],
              if (complet && reponse.signesAlerte.isNotEmpty) _SignesAlerte(reponse.signesAlerte, reponse.parler),
              if (complet && reponse.question != null) _Question(reponse.question!),
              if (onReessayer != null)
                TextButton.icon(onPressed: onReessayer, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
              if (onRechercheDirecte != null)
                TextButton.icon(onPressed: onRechercheDirecte, icon: const Icon(Icons.search), label: const Text('Recherche directe')),
              if (complet && onGarder != null)
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Copier',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _texteComplet(reponse)));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Réponse copiée.')));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18, color: _gris),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Garder cette réponse sur l\'appareil',
                    onPressed: sauvegarde ? null : onGarder,
                    icon: Icon(sauvegarde ? Icons.bookmark : Icons.bookmark_border, size: 20, color: authBleuVif),
                  ),
                ])
              else
                const SizedBox(height: 6),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Affiche un texte déjà reçu mot après mot. Un lecteur d'écran l'entend en entier, une seule fois.
class _TexteProgressif extends StatelessWidget {
  const _TexteProgressif(this.texte, {required this.style, required this.onFin});
  final String texte;
  final TextStyle style;
  final VoidCallback onFin;

  @override
  Widget build(BuildContext context) {
    final lettres = texte.characters;
    final total = lettres.length;
    return Semantics(
      label: texte,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: (total * 9).clamp(250, 2200)),
        onEnd: onFin,
        builder: (_, v, _) => Text(lettres.take((total * v).ceil()).string, textDirection: _sens(texte), style: style),
      ),
    );
  }
}

/// Réponse en cours d'écriture. Chaque phrase reçue a déjà passé le contrôle du serveur.
class BulleEnDirect extends StatelessWidget {
  const BulleEnDirect({super.key, required this.texte, this.recherche = false});
  final String texte;
  final bool recherche;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 15, color: authBleuFonce, height: 1.45);
    final lettres = texte.characters;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        const AvatarSa7tik(taille: 30),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20), topRight: Radius.circular(20),
                bottomLeft: Radius.circular(6), bottomRight: Radius.circular(20),
              ),
              border: Border.all(color: const Color(0xFFE3EAF6)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                label: texte,
                liveRegion: true,
                excludeSemantics: true,
                child: MediaQuery.disableAnimationsOf(context)
                    ? Text(texte, textDirection: _sens(texte), style: style)
                    // La nouvelle phrase s'écrit à la suite, sans recommencer le début
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: lettres.length.toDouble()),
                        duration: const Duration(milliseconds: 600),
                        builder: (_, v, _) => Text(lettres.take(v.ceil()).string, textDirection: _sens(texte), style: style),
                      ),
              ),
              const SizedBox(height: 8),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: authBleuVif)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(recherche ? 'Je cherche dans l\'application…' : 'Sa7tik écrit…',
                      style: const TextStyle(fontSize: 12, color: _gris)),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Texte complet d'une réponse (copie, réponse gardée sur l'appareil).
String _texteComplet(ReponseAgent r) => [
      r.message,
      ...r.points.map((p) => '• $p'),
      if (r.signesAlerte.isNotEmpty) "${titreSignesAlerte(r.parler)} ${r.signesAlerte.join(' ; ')}",
      if (r.question != null) r.question!,
    ].join('\n');

String titreSignesAlerte(Parler p) => selon(p,
    fr: 'Consultez rapidement si…',
    ar: 'استشر الطبيب بسرعة إذا…',
    tn: 'امشي للطبيب فيسع كان…',
    az: 'Emchi lel tbib fisa3 ken…');

String texteCompletReponse(ReponseAgent r) => _texteComplet(r);

class _Reformulation extends StatelessWidget {
  const _Reformulation(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8, right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFF0F5FF), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.psychology_alt_outlined, size: 16, color: authBleuVif),
          const SizedBox(width: 6),
          Flexible(
            child: Text(texte, textDirection: _sens(texte),
                style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: _gris)),
          ),
        ]),
      );
}

class _Puce extends StatelessWidget {
  const _Puce(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, right: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, textDirection: _sens(texte), children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texte, textDirection: _sens(texte),
                style: const TextStyle(fontSize: 14, color: authBleuFonce, height: 1.4)),
          ),
        ]),
      );
}

class _SignesAlerte extends StatelessWidget {
  const _SignesAlerte(this.signes, this.parler);
  final List<String> signes;
  final Parler parler;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8, right: 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(textDirection: _sens(titreSignesAlerte(parler)), children: [
            const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFC2410C)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(titreSignesAlerte(parler),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF9A3412))),
            ),
          ]),
          const SizedBox(height: 6),
          for (final s in signes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('•  $s', textDirection: _sens(s),
                  style: const TextStyle(fontSize: 13.5, color: Color(0xFF7C2D12), height: 1.35)),
            ),
          GestureDetector(
            onTap: () => _ouvrir('tel:190'),
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: Text(
                  selon(parler,
                      fr: "En cas d'urgence : appelez le 190",
                      ar: 'في حالة الطوارئ: اتصل بالرقم 190',
                      tn: 'كان حاجة استعجالية: كلّم 190',
                      az: 'Ken 7aja esti3jeliya: kallem 190'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _rouge)),
            ),
          ),
        ]),
      );
}

class _Question extends StatelessWidget {
  const _Question(this.texte);
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10, right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(14),
          border: const Border(left: BorderSide(color: authBleuVif, width: 3)),
        ),
        child: Text(texte, textDirection: _sens(texte),
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: authBleuFonce, height: 1.35)),
      );
}

/// Réponses rapides proposées par l'agent (affichées sous le dernier message seulement).
class ReponsesRapides extends StatelessWidget {
  const ReponsesRapides({super.key, required this.choix, required this.onChoisir});
  final List<String> choix;
  final void Function(String) onChoisir;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 38, top: 4, bottom: 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in choix)
            ActionChip(
              label: Text(c, textDirection: _sens(c)),
              labelStyle: const TextStyle(color: authBleu, fontWeight: FontWeight.w600),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFC9D8F0)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              onPressed: () => onChoisir(c),
            ),
        ]),
      );
}

/// Indicateur « Sa7tik écrit… » (trois points animés).
class IndicateurEcriture extends StatefulWidget {
  const IndicateurEcriture({super.key});

  @override
  State<IndicateurEcriture> createState() => _IndicateurEcritureState();
}

class _IndicateurEcritureState extends State<IndicateurEcriture> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  /// Aux heures chargées, la réponse peut tarder : on le dit au lieu de laisser croire à un blocage.
  late final Timer _attente = Timer(const Duration(seconds: 12), () => setState(() => _long = true));
  bool _long = false;

  @override
  void initState() {
    super.initState();
    _attente;
  }

  @override
  void dispose() {
    _attente.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(children: [
          const AvatarSa7tik(taille: 30),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE3EAF6)),
            ),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: authBleuVif.withValues(
                          alpha: 0.3 + 0.7 * (((_c.value * 3 - i) % 3) < 1 ? 1 - ((_c.value * 3 - i) % 3) : 0)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
              child: Text(_long ? 'Beaucoup de demandes en ce moment, encore quelques secondes…' : 'Sa7tik rédige sa réponse…',
                  style: const TextStyle(color: _gris, fontSize: 12.5))),
        ]),
      );
}

class CarteUrgence extends StatelessWidget {
  const CarteUrgence({super.key, required this.message, this.parler = Parler.fr});
  final String message;
  final Parler parler;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEBEE),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _rouge, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.emergency, color: _rouge),
            const SizedBox(width: 8),
            Text(selon(parler, fr: 'Urgence possible', ar: 'حالة طارئة محتملة', tn: 'ينجم يكون استعجالي', az: 'Ynajem ykoun urgence'),
                style: const TextStyle(fontWeight: FontWeight.w800, color: _rouge, fontSize: 16)),
          ]),
          const SizedBox(height: 8),
          Text(message, textDirection: _sens(message), style: const TextStyle(fontSize: 15, color: Color(0xFF5D1010))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _rouge, padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: () => _ouvrir('tel:190'),
                icon: const Icon(Icons.call),
                label: Text(selon(parler, fr: 'Appeler le 190 (SAMU)', ar: 'اتصل بالرقم 190', tn: 'كلّم 190', az: 'Kallem 190 (SAMU)'),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: _rouge, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
              onPressed: () => _ouvrir('tel:198'),
              child: const Text('198'),
            ),
          ]),
        ]),
      );
}

class BoutonAction extends StatelessWidget {
  const BoutonAction({super.key, required this.icone, required this.texte, required this.onTap});
  final IconData icone;
  final String texte;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: authBleu,
            side: const BorderSide(color: authBleu),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: onTap,
          icon: Icon(icone),
          label: Text(texte),
        ),
      );
}

// ---------- Éléments communs ----------

class _Carte extends StatelessWidget {
  const _Carte({required this.child, this.largeur});
  final Widget child;
  final double? largeur;

  @override
  Widget build(BuildContext context) => Container(
        width: largeur,
        margin: const EdgeInsets.only(right: 10, bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE1E8F5)),
        ),
        child: child,
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.texte, {this.couleur = authBleuVif});
  final String texte;
  final Color couleur;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: couleur.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(texte, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: couleur)),
      );
}

Widget _vide(String texte) => Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(texte, style: const TextStyle(color: _gris, fontStyle: FontStyle.italic)),
    );

Widget _contacts(String? tel, String? whatsapp) => Row(mainAxisSize: MainAxisSize.min, children: [
      if (tel != null && tel.isNotEmpty)
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Appeler', onPressed: () => _appeler(tel),
            icon: const Icon(Icons.call_outlined, color: authBleu, size: 20)),
      if ((whatsapp ?? tel) != null && (whatsapp ?? tel)!.isNotEmpty)
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'WhatsApp', onPressed: () => _whatsapp(whatsapp ?? tel),
            icon: const Icon(Icons.chat_outlined, color: _vert, size: 20)),
    ]);

// ---------- Médecins (§9.5) ----------

/// Créneau réel renvoyé par la base, à l'heure de Tunis (UTC+1 toute l'année).
String? _creneau(dynamic iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '')?.toUtc().add(const Duration(hours: 1));
  if (d == null) return null;
  String n(int x) => x.toString().padLeft(2, '0');
  return '${n(d.day)}/${n(d.month)} à ${n(d.hour)}:${n(d.minute)}';
}

class ResultatsMedecins extends StatelessWidget {
  const ResultatsMedecins({super.key, required this.donnees, required this.onRendezVous});
  final Map<String, dynamic> donnees;
  final void Function(Map<String, dynamic> medecin) onRendezVous;

  @override
  Widget build(BuildContext context) {
    final medecins = _liste(donnees['medecins']);
    if (medecins.isEmpty) {
      return const SizedBox.shrink(); // le message de l'agent l'explique déjà
    }
    return SizedBox(
      height: 196,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final m in medecins)
            _Carte(
              largeur: 250,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFFE7EEFB),
                    backgroundImage: m['avatar_url'] != null ? NetworkImage(m['avatar_url'].toString()) : null,
                    child: m['avatar_url'] == null ? const Icon(Icons.medical_services_outlined, size: 18, color: authBleu) : null,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Dr ${m['prenom'] ?? ''} ${m['nom'] ?? ''}'.trim(), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
                      Text(m['specialite']?.toString() ?? 'Médecin', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: _gris)),
                    ]),
                  ),
                  const Icon(Icons.verified, size: 16, color: authBleuVif),
                ]),
                const SizedBox(height: 6),
                Text(
                  [if (m['distance_km'] != null) _km(m['distance_km']), if (m['adresse'] != null) m['adresse']].join(' · '),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _gris),
                ),
                if (_creneau(m['prochain_creneau']) case final c?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Premier créneau : $c',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _vert)),
                  ),
                const SizedBox(height: 6),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  if (m['sans_rendez_vous'] == true) const _Badge('Sans RDV', couleur: _vert),
                  if (m['cnam'] == true) const _Badge('CNAM'),
                  if (m['pmr'] == true) const _Badge('PMR'),
                ]),
                const Spacer(),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: authBleu, visualDensity: VisualDensity.compact),
                      onPressed: () => onRendezVous(m),
                      child: const Text('Profil et RDV'),
                    ),
                  ),
                  _contacts(m['telephone']?.toString(), m['whatsapp']?.toString()),
                ]),
              ]),
            ),
        ],
      ),
    );
  }
}

// ---------- Pharmacies proches et suivi du client ----------

class ResultatsPharmaciesProches extends StatelessWidget {
  const ResultatsPharmaciesProches({super.key, required this.donnees});
  final Map<String, dynamic> donnees;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final p in _liste(donnees['pharmacies']).take(5))
          _Carte(
            child: Row(children: [
              const Icon(Icons.local_pharmacy_outlined, color: _vert, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['nom'] ?? 'Pharmacie'}', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
                  Text([_km(p['distance_km']), if (p['adresse'] != null) '${p['adresse']}'].join(' · '),
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _gris)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    if (p['garde'] == true)
                      const _Badge('De garde', couleur: _vert)
                    else
                      _Badge(p['ouverte'] == true ? 'Ouverte' : 'Fermée', couleur: p['ouverte'] == true ? _vert : _gris),
                    if (p['cnam'] == true) const _Badge('CNAM'),
                  ]),
                ]),
              ),
              IconButton(
                tooltip: 'Itinéraire',
                onPressed: () => _ouvrir('https://www.google.com/maps/dir/?api=1&destination=${p['latitude']},${p['longitude']}'),
                icon: const Icon(Icons.directions_outlined, color: authBleu, size: 20),
              ),
              if (p['telephone'] != null)
                IconButton(
                  tooltip: 'Appeler',
                  onPressed: () => _appeler('${p['telephone']}'),
                  icon: const Icon(Icons.call_outlined, color: authBleu, size: 20),
                ),
            ]),
          ),
      ]);
}

/// Rendez-vous, réservations, demandes de soins ou alertes du client, lus dans la base.
class ResultatsSuivi extends StatelessWidget {
  const ResultatsSuivi({super.key, required this.donnees});
  final Map<String, dynamic> donnees;

  static const _statuts = {
    'en_attente': 'En attente', 'confirme': 'Confirmé', 'confirmee': 'Confirmée', 'contre_propose': 'Autre créneau proposé',
    'acceptee': 'Acceptée', 'active': 'Active',
  };

  String? _date(dynamic iso) {
    final c = _creneau(iso);
    if (c == null) return null;
    return switch (donnees['objet']) {
      'reservations' => 'À retirer avant le $c',
      'alertes' => 'Jusqu\'au ${c.split(' ').first}',
      _ => 'Le $c',
    };
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in _liste(donnees['elements']))
          _Carte(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${e['titre'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
                  if (_date(e['date']) case final d?)
                    Text(d, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: authBleu)),
                  if (e['detail'] != null)
                    Text('${e['detail']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _gris)),
                  const SizedBox(height: 4),
                  _Badge(_statuts[e['statut']] ?? '${e['statut']}',
                      couleur: e['statut'] == 'en_attente' || e['statut'] == 'contre_propose' ? const Color(0xFFB26A00) : _vert),
                ]),
              ),
              if (e['telephone'] != null)
                IconButton(
                  tooltip: 'Appeler',
                  onPressed: () => _appeler('${e['telephone']}'),
                  icon: const Icon(Icons.call_outlined, color: authBleu, size: 20),
                ),
            ]),
          ),
      ]);
}

// ---------- Infirmiers (§9.6) ----------

class ResultatsInfirmiers extends StatelessWidget {
  const ResultatsInfirmiers({super.key, required this.donnees, required this.onDiffuser, required this.onChoisir});
  final Map<String, dynamic> donnees;
  final VoidCallback onDiffuser;
  final void Function(Map<String, dynamic> infirmier) onChoisir;

  @override
  Widget build(BuildContext context) {
    final infirmiers = _liste(donnees['infirmiers']);
    final soin = donnees['type_soin']?.toString();
    final diffusion = donnees['diffusion_possible'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Carte(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(soin != null ? 'Soin à domicile : $soin' : 'Soin infirmier à domicile',
              style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
          const SizedBox(height: 4),
          const Text(
            'Deux possibilités : envoyer ta demande à tous les infirmiers disponibles de ta zone '
            '(le premier qui accepte s\'en charge), ou choisir un infirmier précis ci-dessous.',
            style: TextStyle(fontSize: 12.5, color: _gris),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: authOrange, foregroundColor: Colors.white),
            onPressed: diffusion ? onDiffuser : null,
            icon: const Icon(Icons.campaign_outlined),
            label: Text(diffusion ? 'Envoyer à tous les infirmiers de ma zone' : 'Aucun infirmier ne couvre ta zone'),
          ),
        ]),
      ),
      if (infirmiers.isEmpty)
        _vide('Aucun infirmier inscrit ne propose ce soin pour le moment.')
      else
        SizedBox(
          height: 128,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final i in infirmiers)
              _Carte(
                largeur: 230,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.health_and_safety_outlined, color: authBleu, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('${i['prenom'] ?? ''} ${i['nom'] ?? ''}'.trim(), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
                    ),
                    const Icon(Icons.verified, size: 16, color: authBleuVif),
                  ]),
                  const SizedBox(height: 4),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    if (i['distance_km'] != null) _Badge(_km(i['distance_km']), couleur: _gris),
                    if (i['hors_zone'] == true) const _Badge('Hors de sa zone', couleur: Color(0xFFB26A00)),
                    if (i['cnam'] == true) const _Badge('CNAM'),
                  ]),
                  const Spacer(),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: authBleu, visualDensity: VisualDensity.compact),
                        onPressed: () => onChoisir(i),
                        child: const Text('Choisir'),
                      ),
                    ),
                    _contacts(i['telephone']?.toString(), i['whatsapp']?.toString()),
                  ]),
                ]),
              ),
          ]),
        ),
    ]);
  }
}

// ---------- Confirmation des médicaments reconnus (§9.7, étape 1) ----------

class ConfirmationMedicaments extends StatefulWidget {
  const ConfirmationMedicaments({super.key, required this.donnees, required this.onConfirmer, this.desactive = false});
  final Map<String, dynamic> donnees;
  final void Function(List<MedicamentChoisi> liste) onConfirmer;
  final bool desactive;

  @override
  State<ConfirmationMedicaments> createState() => _ConfirmationMedicamentsState();
}

class _ConfirmationMedicamentsState extends State<ConfirmationMedicaments> {
  late final List<Map<String, dynamic>> _lignes = _liste(widget.donnees['lignes']);
  late final List<String?> _choix = [
    for (final l in _lignes) _liste(l['correspondances']).isEmpty || l['dosage_a_verifier'] == true ? null : _liste(l['correspondances']).first['id']?.toString(),
  ];

  @override
  Widget build(BuildContext context) {
    final retenus = <MedicamentChoisi>[];
    for (var i = 0; i < _lignes.length; i++) {
      final c = _liste(_lignes[i]['correspondances']).where((x) => x['id']?.toString() == _choix[i]);
      if (c.isEmpty) continue;
      final m = c.first;
      if (retenus.any((r) => r.id == m['id'].toString())) continue;
      retenus.add(MedicamentChoisi(
        id: m['id'].toString(),
        nom: [m['nom'], m['dosage']].where((x) => x != null && x.toString().isNotEmpty).join(' '),
        dci: m['dci']?.toString(),
        surOrdonnance: m['sur_ordonnance'] == true,
      ));
    }
    final rx = retenus.any((m) => m.surOrdonnance);

    return _Carte(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Vérifie les médicaments reconnus', style: TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
        const SizedBox(height: 2),
        const Text('Corrige la liste avant la recherche.', style: TextStyle(fontSize: 12, color: _gris)),
        const SizedBox(height: 8),
        for (var i = 0; i < _lignes.length; i++) _ligne(i),
        if (rx)
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              'Ce médicament est délivré sur ordonnance. Vous devrez présenter l\'ordonnance originale au retrait, '
              'sinon il ne pourra pas vous être remis.',
              style: TextStyle(fontSize: 12, color: Color(0xFF8A5A00)),
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: authBleu),
            onPressed: widget.desactive || retenus.isEmpty ? null : () => widget.onConfirmer(retenus.take(10).toList()),
            icon: const Icon(Icons.local_pharmacy_outlined),
            label: Text(widget.desactive ? 'Recherche lancée' : 'Chercher dans les pharmacies (${retenus.length})'),
          ),
        ),
      ]),
    );
  }

  Widget _ligne(int i) {
    final l = _lignes[i];
    final corr = _liste(l['correspondances']);
    final lu = l['lu']?.toString() ?? '';
    if (corr.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          const Icon(Icons.help_outline, size: 18, color: _gris),
          const SizedBox(width: 6),
          Expanded(child: Text('« $lu » : introuvable dans le catalogue', style: const TextStyle(color: _gris))),
        ]),
      );
    }
    final choisi = corr.where((c) => c['id']?.toString() == _choix[i]).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l['par_substance'] == true ? '« $lu » : même substance active (${l['dci_recherchee']})' : '« $lu »',
            style: const TextStyle(fontSize: 12, color: _gris)),
        if (l['dosage_a_verifier'] == true)
          const Text('Ce dosage n\'est pas au catalogue : choisis seulement si un produit te convient.',
              style: TextStyle(fontSize: 12, color: Color(0xFF8A5A00))),
        DropdownButton<String?>(
          isExpanded: true,
          value: _choix[i],
          onChanged: widget.desactive ? null : (v) => setState(() => _choix[i] = v),
          items: [
            for (final c in corr)
              DropdownMenuItem(
                value: c['id']?.toString(),
                child: Text(
                  [c['nom'], c['dosage'], if (c['dci'] != null) '(${c['dci']})']
                      .where((x) => x != null && x.toString().isNotEmpty).join(' '),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const DropdownMenuItem(value: null, child: Text('Ne pas chercher ce médicament')),
          ],
        ),
        if (choisi != null)
          Wrap(spacing: 4, children: [
            if (choisi['sur_ordonnance'] == true) const _Badge('Sur ordonnance', couleur: Color(0xFFB26A00)),
            if (choisi['allergie_signalee'] == true) const _Badge('⚠ Allergie déclarée dans ton dossier', couleur: _rouge),
          ]),
      ]),
    );
  }
}

// ---------- Pharmacies (§9.7, étapes 2 et 3) ----------

String _nomMedicament(Map<String, dynamic> d, String id) {
  final m = _liste(d['medicaments']).where((x) => x['id'] == id).firstOrNull;
  return m?['nom']?.toString() ?? 'Médicament';
}

/// Texte de synthèse calculé sur l'appareil à partir des résultats réels (aucune invention).
String resumePharmacies(Map<String, dynamic> d, [Parler parler = Parler.fr]) {
  final pharmacies = _liste(d['pharmacies']);
  final parId = {for (final p in pharmacies) p['id']: p};
  final completes = (d['completes'] as List? ?? const []);
  final combinaison = _liste(d['combinaison']);
  final introuvables = (d['introuvables'] as List? ?? const []).map((e) => e.toString()).toList();
  final rayon = d['rayon_km'] ?? 10;
  String t({required String fr, required String ar, required String tn, required String az}) =>
      selon(parler, fr: fr, ar: ar, tn: tn, az: az);
  final b = StringBuffer();

  if (completes.isNotEmpty) {
    final n = completes.length;
    b.write(t(
      fr: n == 1 ? 'Une pharmacie a tous tes médicaments.' : '$n pharmacies ont tous tes médicaments.',
      ar: 'عدد الصيدليات التي لديها كل أدويتك: $n.',
      tn: n == 1 ? 'فمّا صيدلية وحدة عندها دواك الكل.' : 'فمّا $n صيدليات عندهم دواك الكل.',
      az: n == 1 ? 'Fama pharmacie wa7da 3andha dwek el kol.' : 'Fama $n pharmaciet 3andhom dwek el kol.',
    ));
    final p = parId[completes.first];
    if (p != null) {
      final km = _km(p['distance_km']);
      b.write(' ${t(fr: 'La plus proche est à $km.', ar: 'الأقرب على بعد $km.', tn: 'أقرب وحدة على $km.', az: 'A9reb wa7da 3la $km.')}');
    }
  } else if (combinaison.isNotEmpty) {
    b.write(t(
      fr: "Aucune pharmacie n'a toute la liste. Répartition possible : ",
      ar: 'لا توجد صيدلية لديها القائمة كاملة. توزيع ممكن: ',
      tn: 'ما فمّا حتى صيدلية عندها القايمة الكل. تنجم تقسّمها هكّا: ',
      az: 'Ma fama 7atta pharmacie 3andha el liste el kol. Tnajem t9assemha hakka: ',
    ));
    b.write(combinaison.map((c) {
      final nom = parId[c['pharmacie_id']]?['nom'] ?? 'Pharmacie';
      final meds = (c['medicament_ids'] as List).map((id) => _nomMedicament(d, id.toString())).join(', ');
      return '$nom : $meds';
    }).join(' ; '));
    b.write('.');
  } else {
    b.write(t(
      fr: 'Aucune pharmacie à moins de $rayon km ne signale ces médicaments en stock.',
      ar: 'لا توجد صيدلية على أقل من $rayon كم لديها هذه الأدوية.',
      tn: 'ما فمّا حتى صيدلية على أقل من $rayon كم عندها الدواء هذا.',
      az: 'Ma fama 7atta pharmacie 3la a9al men $rayon km 3andha el dwe hedha.',
    ));
  }
  if (introuvables.isNotEmpty && (completes.isNotEmpty || combinaison.isNotEmpty)) {
    final noms = introuvables.map((id) => _nomMedicament(d, id)).join(', ');
    b.write('\n${t(
      fr: 'Introuvable à moins de $rayon km : $noms.',
      ar: 'غير متوفر على أقل من $rayon كم: $noms.',
      tn: 'ما لقيناهش على أقل من $rayon كم: $noms.',
      az: 'Ma l9inehech 3la a9al men $rayon km: $noms.',
    )}');
  }
  b.write('\n${t(
    fr: 'À toi de choisir : tout réserver dans une pharmacie, faire une réservation par pharmacie, ou créer une alerte.',
    ar: 'الاختيار لك: احجز الكل في صيدلية واحدة، أو احجز في كل صيدلية على حدة، أو أنشئ تنبيهًا.',
    tn: 'إنت تختار: تحجز الكل في صيدلية وحدة، ولا تحجز في كل صيدلية وحدها، ولا تعمل تنبيه.',
    az: 'Enti tekhtar: ta7jez el kol fi pharmacie wa7da, wala ta7jez fi kol pharmacie wa7adha, wala ta3mel alerte.',
  )}');
  return b.toString();
}

class ResultatsPharmacies extends StatelessWidget {
  const ResultatsPharmacies({super.key, required this.donnees, required this.onReserver, required this.onAlerte});
  final Map<String, dynamic> donnees;
  final void Function(Map<String, dynamic> pharmacie, List<MedicamentChoisi> medicaments) onReserver;
  final void Function(String medicamentId, String nom) onAlerte;

  static const _libelles = {
    'disponible': ('Disponible', _vert),
    'quantite_limitee': ('Quantité limitée, à confirmer', Color(0xFFB26A00)),
    'a_confirmer': ('À confirmer', Color(0xFF546E7A)),
  };

  @override
  Widget build(BuildContext context) {
    final d = donnees;
    final pharmacies = _liste(d['pharmacies']);
    final medicaments = _liste(d['medicaments']);
    final introuvables = (d['introuvables'] as List? ?? const []).map((e) => e.toString()).toList();
    final alternatives = _liste(d['alternatives']);
    final plafond = d['plafond'] is Map ? d['plafond'] as Map : const {};
    final rx = medicaments.any((m) => m['sur_ordonnance'] == true);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final p in pharmacies) _pharmacie(p, medicaments),
      for (final id in introuvables)
        _Carte(
          child: Row(children: [
            const Icon(Icons.remove_shopping_cart_outlined, color: _rouge, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text('${_nomMedicament(d, id)} : indisponible dans le rayon',
                style: const TextStyle(color: authBleuFonce))),
            TextButton(onPressed: () => onAlerte(id, _nomMedicament(d, id)), child: const Text('Me prévenir')),
          ]),
        ),
      if (alternatives.isNotEmpty)
        _Carte(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Alternatives génériques (même substance)',
                style: TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce)),
            const SizedBox(height: 4),
            for (final a in alternatives)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Pour ${_nomMedicament(d, a['pour_medicament_id'].toString())} : '
                  '${(a['medicament'] as Map)['nom']} ${(a['medicament'] as Map)['dosage'] ?? ''} — '
                  '${_liste(a['pharmacies']).map((p) => '${p['nom']} (${_km(p['distance_km'])})').join(', ')}',
                  style: const TextStyle(fontSize: 13, color: authBleuFonce),
                ),
              ),
            const SizedBox(height: 6),
            Text(d['avertissement_generique']?.toString() ??
                'Toute substitution doit être vérifiée auprès de votre pharmacien ou de votre médecin.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF8A5A00))),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(
          'Disponibilités indicatives. Au plus ${plafond['boites'] ?? 5} boîtes par médicament et par pharmacie sur '
          '${plafond['fenetre_jours'] ?? 90} jours (${plafond['boites_ordonnance'] ?? 9} sur ordonnance), '
          '${plafond['reservations_par_jour'] ?? 3} réservations par jour.'
          '${rx ? ' L\'ordonnance originale sera exigée au retrait.' : ''}',
          style: const TextStyle(fontSize: 11.5, color: _gris),
        ),
      ),
    ]);
  }

  Widget _pharmacie(Map<String, dynamic> p, List<Map<String, dynamic>> medicaments) {
    final produits = _liste(p['produits']);
    final meds = <MedicamentChoisi>[];
    for (final x in produits) {
      final m = medicaments.where((y) => y['id'] == x['medicament_id']).firstOrNull;
      if (m == null) continue;
      meds.add(MedicamentChoisi(
        id: m['id'].toString(), nom: m['nom']?.toString() ?? '', dci: m['dci']?.toString(),
        surOrdonnance: m['sur_ordonnance'] == true,
      ));
    }
    final lat = p['latitude'], lon = p['longitude'];
    return _Carte(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.local_pharmacy, color: _vert, size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text(p['nom']?.toString() ?? 'Pharmacie',
              style: const TextStyle(fontWeight: FontWeight.w800, color: authBleuFonce))),
          if (p['complete'] == true) const _Badge('Tout disponible', couleur: _vert),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: [
          _Badge(_km(p['distance_km']), couleur: _gris),
          _Badge(p['ouverte'] == true ? 'Ouverte' : 'Fermée', couleur: p['ouverte'] == true ? _vert : _rouge),
          if (p['cnam'] == true) const _Badge('CNAM'),
          if (p['tpe'] == true) const _Badge('TPE'),
          if (p['pmr'] == true) const _Badge('PMR'),
        ]),
        const SizedBox(height: 8),
        for (final x in produits)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  medicaments.where((y) => y['id'] == x['medicament_id']).firstOrNull?['nom']?.toString() ?? '',
                  style: const TextStyle(fontSize: 13, color: authBleuFonce),
                ),
              ),
              Text(_libelles[x['disponibilite']]?.$1 ?? '',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _libelles[x['disponibilite']]?.$2 ?? _gris)),
              if (x['prix'] != null) ...[
                const SizedBox(width: 8),
                Text(_prix(x['prix']), style: const TextStyle(fontSize: 12, color: _gris)),
              ],
            ]),
          ),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: authBleu, visualDensity: VisualDensity.compact),
              onPressed: meds.isEmpty ? null : () => onReserver(p, meds),
              child: Text(meds.length > 1 ? 'Réserver ici (${meds.length})' : 'Réserver ici'),
            ),
          ),
          if (lat != null && lon != null)
            IconButton(
              tooltip: 'Itinéraire',
              onPressed: () => _ouvrir('https://www.openstreetmap.org/directions?to=$lat%2C$lon'),
              icon: const Icon(Icons.directions_outlined, color: authBleu),
            ),
          _contacts(p['telephone']?.toString(), ''),   // pas de WhatsApp pour une pharmacie
        ]),
      ]),
    );
  }
}
