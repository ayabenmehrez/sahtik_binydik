import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'animations.dart';
import 'palette.dart';

/// Transition douce (fondu + léger glissement) entre deux écrans.
Route<T> routeDouce<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, a, _, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: c,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.06, 0), end: Offset.zero)
              .animate(c),
          child: child,
        ),
      );
    },
  );
}

OutlineInputBorder _bord(Color c, [double l = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: l),
    );

/// Champ de formulaire au style de l'application.
class ChampPro extends StatelessWidget {
  const ChampPro({
    super.key,
    required this.controleur,
    required this.libelle,
    required this.icone,
    this.validateur,
    this.type,
    this.cache = false,
    this.suffixe,
    this.onChange,
    this.maxLongueur,
    this.aide,
    this.formats,
  });

  final TextEditingController controleur;
  final String libelle;
  final IconData icone;
  final String? Function(String?)? validateur;
  final TextInputType? type;
  final bool cache;
  final Widget? suffixe;
  final ValueChanged<String>? onChange;
  final int? maxLongueur;
  final String? aide;
  final List<TextInputFormatter>? formats;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controleur,
        keyboardType: type,
        obscureText: cache,
        validator: validateur,
        onChanged: onChange,
        maxLength: maxLongueur,
        inputFormatters: formats,
        style: const TextStyle(color: Pal.b8),
        decoration: InputDecoration(
          labelText: libelle,
          helperText: aide,
          counterText: '',
          prefixIcon: Icon(icone, color: Pal.b4),
          suffixIcon: suffixe,
          filled: true,
          fillColor: Colors.white,
          labelStyle: const TextStyle(color: Pal.gris),
          border: _bord(Pal.b1),
          enabledBorder: _bord(Pal.b1),
          focusedBorder: _bord(Pal.b4, 1.6),
          errorBorder: _bord(Pal.rouge),
          focusedErrorBorder: _bord(Pal.rouge, 1.6),
        ),
      ),
    );
  }
}

enum StyleBouton { bleu, blanc, contour }

/// Grand bouton plein avec effet d'appui et indicateur de chargement.
class BoutonPlein extends StatelessWidget {
  const BoutonPlein({
    super.key,
    required this.texte,
    required this.onTap,
    this.chargement = false,
    this.style = StyleBouton.bleu,
  });

  final String texte;
  final VoidCallback onTap;
  final bool chargement;
  final StyleBouton style;

  @override
  Widget build(BuildContext context) {
    final fond = switch (style) {
      StyleBouton.bleu => Pal.b4,
      StyleBouton.blanc => Colors.white,
      StyleBouton.contour => Colors.transparent,
    };
    final texteCouleur = switch (style) {
      StyleBouton.bleu => Colors.white,
      StyleBouton.blanc => Pal.b6,
      StyleBouton.contour => Colors.white,
    };
    return Presse(
      onTap: chargement ? () {} : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 54,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fond,
          borderRadius: BorderRadius.circular(16),
          border: style == StyleBouton.contour
              ? Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1.5)
              : null,
          boxShadow: style == StyleBouton.contour
              ? []
              : [
                  BoxShadow(
                      color: Pal.b8.withValues(alpha: 0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 6)),
                ],
        ),
        child: chargement
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: style == StyleBouton.bleu ? Colors.white : Pal.b4),
              )
            : Text(texte,
                style: TextStyle(
                    color: texteCouleur, fontWeight: FontWeight.w700, fontSize: 16)),
      ),
    );
  }
}

/// En-tête dégradé avec bouton retour, titre et contenu optionnel.
class EnteteAuth extends StatelessWidget {
  const EnteteAuth({
    super.key,
    required this.titre,
    required this.sousTitre,
    this.bas,
    this.grand = false,
  });
  final String titre;
  final String sousTitre;
  final Widget? bas;
  final bool grand; // en-tête plus haut, titre et sous-titre plus grands

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Stack(children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Pal.b4, Pal.b6],
              ),
            ),
          ),
        ),
        const Positioned(
          right: -40,
          top: -40,
          child: Flottant(taille: 170, couleur: Color(0x14FFFFFF)),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 8, 20, grand ? 60 : 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: grand ? 40 : 26,
                          fontWeight: FontWeight.w800)),
                  SizedBox(height: grand ? 10 : 4),
                  Text(sousTitre,
                      style: TextStyle(
                          color: Pal.b0, fontSize: grand ? 18 : 14)),
                ]),
              ),
              if (bas != null)
                Padding(
                    padding: const EdgeInsets.only(top: 18, left: 12), child: bas),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Bandeau d'information ou d'erreur.
class Bandeau extends StatelessWidget {
  const Bandeau(this.texte, {super.key, this.erreur = false, this.alerte = false});
  final String texte;
  final bool erreur;
  final bool alerte;

  @override
  Widget build(BuildContext context) {
    final couleur = erreur ? Pal.rouge : (alerte ? Pal.orange : Pal.b5);
    final fond = erreur
        ? const Color(0xFFFAE7E4)
        : (alerte ? const Color(0xFFFBF1DC) : Pal.b0);
    final icone = erreur
        ? Icons.error_outline
        : (alerte ? Icons.info_outline : Icons.shield_outlined);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration:
          BoxDecoration(color: fond, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 20, color: couleur),
        const SizedBox(width: 10),
        Expanded(
            child: Text(texte, style: TextStyle(color: couleur, fontSize: 13))),
      ]),
    );
  }
}

/// Décoration de champ (listes déroulantes, etc.) au style de l'application.
InputDecoration decorationPro(String libelle, IconData icone, {String? aide}) {
  return InputDecoration(
    labelText: libelle,
    helperText: aide,
    prefixIcon: Icon(icone, color: Pal.b4),
    filled: true,
    fillColor: Colors.white,
    labelStyle: const TextStyle(color: Pal.gris),
    border: _bord(Pal.b1),
    enabledBorder: _bord(Pal.b1),
    focusedBorder: _bord(Pal.b4, 1.6),
    errorBorder: _bord(Pal.rouge),
    focusedErrorBorder: _bord(Pal.rouge, 1.6),
  );
}