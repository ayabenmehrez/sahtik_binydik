/// Langue ET écriture du client (cahier client §9.12), déterminées par règles sur l'appareil :
/// l'agent répond toujours dans la même langue que le message.
/// ⚠️ Copie de supabase/functions/_shared/langue.ts : garder les deux à jour.
library;

import 'urgence.dart' show normaliserUrgence;

/// fr : français · ar : arabe standard · tn : darija en lettres arabes · az : darija en lettres latines (arabizi)
enum Parler { fr, ar, tn, az }

Parler parlerDepuisCode(String? code) => Parler.values.asNameMap()[code] ?? Parler.fr;

/// Choisit le texte correspondant au parler.
String selon(Parler p, {required String fr, required String ar, required String tn, required String az}) =>
    switch (p) { Parler.fr => fr, Parler.ar => ar, Parler.tn => tn, Parler.az => az };

Set<String> _mots(String s) => s.split(' ').where((m) => m.isNotEmpty).toSet();

final _msa = _mots(
      "اريد ابحث لدي هل ماذا اين كيف الذي التي منذ اعاني اشعر يمكنني استطيع سوف ليس لماذا متي يوجد "
      "توجد يؤلمني عندما اود ارجو يمكن هذا هذه الان");
final _darija = _mots(
      "نحب شنو شنوه شنيه وجيعه توجع يوجع توجعني يوجعني برشا فما فمه كيفاش علاش وين وينو باش موش مانيش "
      "متاع متاعي تو توه ياسر سخانه قداش نلقي نلقاو غدوه زاده هكا هكه لاباس عسلامه نلوج عاونوني يزي "
      "حاجه ماعنديش مانجمش نجم ينجم تنجم اش اشكون شكون وقتاش كرشي راسي دوخه كحه فرملي زريقه باهي اي "
      "ايه مرحبا يعيشك نهارين البارح معاش ماعادش هاذا هاذي هذاكا ولا");
final _arabizi = _mots(
      "nheb nhebb nhib barcha aslema salem chnowa chnouwa chnia chnoua kifech kifeh fama famma mouch "
      "mech tbib tbiba rasi kerchi sadri youja3 toujaa youjaa behi ey eyh lyoum elyoum ghodwa win "
      "winou dwe dwa mte3 mta3 hedha hedhi taw tawa andi nlawej nlawwej lezem lazem inajem najem nejem "
      "tnajem najjem marid mridha mridh chkoun wa9tech waqtech labes yezzi yaser fia fiya wlidi weldi "
      "benti nharin elbereh bech bach skhana dawkha farmli 3aslema ya3tik ena enti howa heya ama kol "
      "chwaya chweya mazel zeda hakka houni ghadi mrigel nhar jomaa mel lel fel walla wala mahouch "
      "manich");
final _francais = _mots(
      "je j'ai tu il elle on nous vous un une le les des du de et est suis ai pour pas que qui quel "
      "quelle quels mon mes mal avec depuis cherche trouve trouvez moi pres proche medecin docteur "
      "besoin voudrais veux bonjour bonsoir merci comment pourquoi dans sur tete ventre gorge fievre "
      "douleur medicament pharmacie infirmier infirmiere au aux en ce cette disponible demain prendre "
      "puis peux peut est-ce salut suite non");
final _motChiffre = RegExp(r"^(?=.*[a-z].*[a-z])(?:[a-z']+[23579][a-z0-9']*|[23579][a-z][a-z0-9']+)$");
final _negation = RegExp(r'^(ma)?[nyt][a-z0-9]{3,}ch$');
final _unite = RegExp(r'^\d+(mg|g|kg|ml|cl|l|cm|mm|km|min|h|j|jours?|fois|ans?|mois|semaines?|heures?|eme|ieme|nd|nde|comprimes?|boites?|ui|x|dt)\d*$');
final _code = RegExp(r'^(b|c|d|k|t|j|h|pm|sp|co|covid|omega|hba|ph)\d+[a-z]?\d*$');
final _elision = RegExp(r"^(j|l|d|n|qu|c|s|m)'[a-z]{2,}");

/// null : message neutre (« ok », « 2 », un nom de médicament).
Parler? detecterParler(String texte) {
  final t = normaliserUrgence(texte);
  final arabes = RegExp('[\u0621-\u064A]').allMatches(t).length;
  final latines = RegExp('[a-z]').allMatches(t).length;
  if (arabes > 0 && arabes * 2 >= latines) {
    final mots = t.split(RegExp('[^\u0621-\u064A]+')).where((m) => m.isNotEmpty);
    bool connu(Set<String> s, String m) =>
        s.contains(m) || (m.length > 3 && RegExp('^[وف]').hasMatch(m) && s.contains(m.substring(1)));
    final tn = mots.where((m) => connu(_darija, m)).length;
    final ar = mots.where((m) => connu(_msa, m)).length;
    return ar > tn ? Parler.ar : Parler.tn;
  }
  final mots = t.split(RegExp(r"[^a-z0-9'-]+")).where((m) => m.isNotEmpty);
  final az = mots
      .where((m) => _arabizi.contains(m) || _negation.hasMatch(m) || (_motChiffre.hasMatch(m) && !_unite.hasMatch(m) && !_code.hasMatch(m)))
      .length;
  final fr = mots.where((m) => _francais.contains(m) || _elision.hasMatch(m)).length;
  if (az == 0 && fr == 0) return null;
  return az >= fr ? Parler.az : Parler.fr;
}

/// Langue du dernier message ; s'il est neutre, celle du message précédent le plus récent.
Parler parlerConversation(Iterable<String> messagesClient) {
  for (final m in messagesClient.toList().reversed) {
    final p = detecterParler(m);
    if (p != null) return p;
  }
  return Parler.fr;
}
