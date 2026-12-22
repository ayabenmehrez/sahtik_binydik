/// Détection d'urgence PAR RÈGLES, sur l'appareil (cahier client §9.11) :
/// le message d'urgence avec le 190 s'affiche immédiatement, sans attendre le modèle ni le réseau.
/// ⚠️ Copie de supabase/functions/_shared/urgence.ts (le serveur refait le contrôle) : garder les deux à jour.
library;

import 'langue.dart';

class Urgence {
  const Urgence(this.urgence, this.categorie);
  final bool urgence;
  final String? categorie;
}

String normaliserUrgence(String texte) {
  var t = texte.toLowerCase();
  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'í': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y',
  };
  accents.forEach((k, v) => t = t.replaceAll(k, v));
  t = t
      .replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp('[’`´]'), "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return t;
}

final List<(String, List<RegExp>)> _regles = [
  ('douleur_thoracique', [
    RegExp(r'douleurs? (a la |dans la |de )?poitrine'), RegExp(r'douleurs? thoracique'),
    RegExp(r'mal (a|dans) la poitrine'), RegExp(r'(serre|oppression|ecrase)\w* (la |de la |dans la )?poitrine'),
    RegExp(r'oppression thoracique'), RegExp(r'crise cardiaque'), RegExp(r'infarctus'),
    RegExp(r'(الم|وجع|اوجاع)\S* (في |فى )?(ال)?صدر'), RegExp(r'صدري (يوجع|يوجعني|يحرق)'),
    RegExp(r'ازمه قلبيه'), RegExp(r'جلطه'),
    RegExp(r'(wja3|waja3|ouja3|wjia3)\w* (fi |f )?sadr'), RegExp(r'sadri (yoja3|youja3|yuja3|ywaja3)'),
  ]),
  ('detresse_respiratoire', [
    RegExp(r'(difficulte|mal|du mal|peine)s? a respirer'), RegExp(r"(n'arrive|arrive) (plus |pas )?a respirer"),
    RegExp(r'(peux|peut) (plus|pas) respirer'), RegExp(r"j'?etouffe"), RegExp(r'il etouffe'),
    RegExp(r'elle etouffe'), RegExp(r"s'etouffe"),
    RegExp(r'(ضيق|صعوبه) (في |فى )?(ال)?(تنفس|نفس)'),
    RegExp(r'(ما|مانيش|مانجمش|ما نجمش|منجمش) ?(ن)?(نجم)?\S* ?(نتنفس|تنفس)'),
    RegExp(r'نختنق'), RegExp(r'يختنق'),
    RegExp(r'(ma|mane?|mich|mnajem|manajem|ma najem)\w* ?(n)?(najem|njem|nnajem)?\w* ?n[ie]t+naf+e?s'),
    RegExp(r'(nefsi|nafsi) (maktou3|ma9tou3|qtou3)'), RegExp(r'dhi9 (fi )?(el |e)?nafs'),
  ]),
  ('perte_de_connaissance', [
    RegExp(r'perte de connaissance'), RegExp(r'perdu connaissance'), RegExp(r'evanoui'),
    RegExp(r'inconscient'), RegExp(r'ne (repond|reagit) plus'),
    RegExp(r'(فقد|فقدان) (ال)?وعي'), RegExp(r'اغماء'), RegExp(r'اغمي'), RegExp(r'ما يفيقش'),
    RegExp(r'ghma (3lih|3liha|3liya|3leya)'), RegExp(r'ma y(fi9|fiq)ch'),
  ]),
  ('saignement', [
    RegExp(r'saign\w* (beaucoup|abondant|enormement|sans arret)'),
    RegExp(r"saignement (abondant|important|qui ne s'arrete)"), RegExp(r'hemorragie'),
    RegExp(r'beaucoup de sang'), RegExp(r'نزيف'), RegExp(r'دم (برشا|كثير|بزاف)'), RegExp(r'يدمي برشا'),
    RegExp(r'(dam|dem) barcha'), RegExp(r'ydammi barcha'), RegExp(r'nzif'),
  ]),
  ('avc_convulsions', [
    RegExp(r'\bavc\b'), RegExp(r'accident vasculaire'), RegExp(r'visage (paralyse|qui tombe|deforme)'),
    RegExp(r'paralys'), RegExp(r'ne (peux|peut) plus parler'), RegExp(r'convulsion'), RegExp(r"crise d'?epilepsie"),
    RegExp(r'سكته'), RegExp(r'شلل'), RegExp(r'تشنج'), RegExp(r'صرع'),
    RegExp(r'tachannoj'), RegExp(r'tchenouj'), RegExp(r'\bsar3\b'),
  ]),
  ('intoxication', [
    RegExp(r'overdose'), RegExp(r'surdosage'), RegExp(r'intoxi'), RegExp(r'empoisonn'),
    RegExp(r'avale (des|tous? (les|mes)|une boite)\w* ?(de )?(medicaments|comprimes|cachets)'),
    RegExp(r'تسمم'), RegExp(r'جرعه زايده'), RegExp(r'جرعه زائده'), RegExp(r'بلع (برشا|علبه)'),
    RegExp(r'tasamom'), RegExp(r'tsamam'),
  ]),
  ('allergie_grave', [
    RegExp(r'choc anaphylactique'), RegExp(r'anaphyla'), RegExp(r'(gorge|langue|visage|levres?) (qui )?gonfl'),
    RegExp(r'gonfle\w* (de )?(la gorge|la langue|le visage)'),
    RegExp(r'حساسيه (قويه|شديده)'), RegExp(r'(حلقي|لساني|وجهي) (منفوخ|انتفخ|تنفخ)'),
  ]),
  ('idees_suicidaires', [
    RegExp(r'suicid'), RegExp(r'me tuer'), RegExp(r'me donner la mort'), RegExp(r'en finir( avec la vie)?'),
    RegExp(r'envie de mourir'), RegExp(r'veux mourir'), RegExp(r'(plus|pas) envie de vivre'),
    RegExp(r'me faire du mal'), RegExp(r'me (scarifier|mutiler)'),
    RegExp(r'انتحار'), RegExp(r'ننتحر'), RegExp(r'نقتل (روحي|نفسي)'), RegExp(r'نحب نموت'),
    RegExp(r'ما عادش نحب نعيش'),
    RegExp(r'n(9|q|k)tel rou7i'), RegExp(r'n7eb nmout'), RegExp(r'n7ib nmout'), RegExp(r'nheb nmout'),
    RegExp(r'nentaher'), RegExp(r'ma3adech n7eb n3ich'),
  ]),
  ('grossesse_nourrisson', [
    RegExp(r'enceinte\b.*(douleur intense|saigne|saignement|perte de sang)'),
    RegExp(r'(douleur intense|saigne|saignement).*enceinte'),
    RegExp(r'(bebe|nourrisson)\b.*(ne respire|bleu|convuls|ne reagit|tres forte fievre|inconscient)'),
    RegExp(r'(حامل|بالحمل).*(نزيف|الم شديد|وجع شديد)'),
  ]),
];

// ---------- Darija : règles sur la PRONONCIATION, pas sur l'orthographe ----------
// Chaque mot est réduit à ses consonnes : « nechhe9 », « nichha9 » et « نشهق » donnent tous « nxhk ».

const _arabe = { 'ب': 'b', 'ت': 't', 'ث': 't', 'ج': 'j', 'ح': 'h', 'خ': 'X', 'د': 'd', 'ذ': 'd', 'ر': 'r', 'ز': 'z', 'س': 's', 'ش': 'x', 'ص': 's', 'ض': 'd', 'ط': 't', 'ظ': 'd', 'غ': 'g', 'ف': 'f', 'ق': 'k', 'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ه': 'h', 'و': 'w', 'ي': 'y' };
const _motsVides = {'l', 'f', 'b', 'fl', 'bl', 'll', 'w'};

String squelette(String texte) => RegExp('[\u0621-\u064A]+|[a-z0-9]+')
    .allMatches(normaliserUrgence(texte))
    .map((x) {
      var m = x[0]!;
      if (RegExp('[\u0621-\u064A]').hasMatch(m)) {
        m = m.replaceFirst(RegExp('^وما'), 'ما');
        if (m.length >= 4 && !m.startsWith('الام')) m = m.replaceFirst(RegExp('^[وفب]?ال'), '');
        if (m.length >= 3) m = m.replaceFirst(RegExp(r'ه$'), '');
        m = m.split('').map((c) => _arabe[c] ?? '').join();
      } else {
        m = m
            .replaceAll(RegExp('ch|sh'), 'x')
            .replaceAll(RegExp('kh|5'), 'X')
            .replaceAll('gh', 'g')
            .replaceAll('dh', 'd')
            .replaceAll('th', 't')
            .replaceAll('7', 'h')
            .replaceAll(RegExp('[9qc]'), 'k')
            .replaceAll('ou', 'w')
            .replaceAll(RegExp('[aeiou0-9]'), '');
      }
      if (m.isEmpty) return m;
      m = m[0] + m.substring(1).replaceAll(RegExp('[wy]'), '');
      return m.replaceAllMapped(RegExp(r'(.)\1+'), (r) => r[1]!);
    })
    .where((m) => m.isNotEmpty && !_motsVides.contains(m))
    .join(' ');

final List<(String, RegExp)> _reglesDarija = [
  ('detresse_respiratoire', RegExp(r'(?:^| )(?:m|\S+x)(?: \S+){0,2} (?:[nyt]*tnfs|[nyt]?xhk)')),
  ('detresse_respiratoire', RegExp(r'(?:^| )m[nyt]*(?:tnfs|xhk)\S*x')),
  ('detresse_respiratoire', RegExp(r'tnfs\S*(?: \S+){0,1} b?(?:sb|sf|tkl)(?: |$)')),
  ('detresse_respiratoire', RegExp(r'(?:^| )(?:sb|dk)\S*(?: \S+){0,1} t?nfs')),
  ('detresse_respiratoire', RegExp(r'(?:^| )nfs\S*(?: \S+){0,1} (?:m?dk|m?kt|mktw|ksr|[yt]t?kt|[yt]ksr)\S*(?: |$)')),
  ('detresse_respiratoire', RegExp(r'(?:^| )[nyt]Xt?n?k(?: |$)|(?:^| )[nyt]Xt?nk')),
  ('douleur_thoracique', RegExp(r'(?:^| )(?:sdr|klb)\S*(?: \S+){0,2} (?:[yt]jn?|wj|lm|[yt]lm\S*|[yt]?hrk\S*|mzr\S*|[yt]zr\S*|mkbd\S*|tkl|mbls)(?: |$)')),
  ('douleur_thoracique', RegExp(r'(?:^| )(?:wj\S?|lm|hrk|tkl|dgt|dk)(?: \S+){0,2} (?:f|b)?l?(?:sdr|klb)')),
  ('perte_de_connaissance', RegExp(r'(?:^| )(?:th|tht|dX|dXt|skt|skf|wk)(?: \S+){0,3} (?:m|\S+x)(?: \S+){0,2} (?:[yt]?fkt?|[yt]hkt?|[yt]?jbt?|[yt]?t?hrkt?|[yt]km|[yt]hs|[yt]rd)x?(?: |$)')),
  ('perte_de_connaissance', RegExp(r'(?:^| )m [yt]?fkx?(?: |$)')),
  ('perte_de_connaissance', RegExp(r'(?:^| )(?:m?dx|mx) [yt]?(?:fk|jb)(?: |$)')),
  ('perte_de_connaissance', RegExp(r'(?:^| )[yt]?gm (?:lh|ly|l)(?: |$)')),
  ('avc_convulsions', RegExp(r'(?:^| )(?:m?dx|mx) [yt]hk(?! m(?: |$))')),
  ('avc_convulsions', RegExp(r'(?:^| )(?:yd\S?|sk\S?|nsf\S?|wjh)(?: \S+){0,1} (?:mxl\S*|txl\S*|nxl\S*)(?: |$)')),
  ('avc_convulsions', RegExp(r'(?:^| )(?:wjh|fm)\S*(?: \S+){0,1} (?:mj|tlwj|mlw)(?: |$)')),
  ('avc_convulsions', RegExp(r'(?:^| )[yt]?t?xnj')),
  ('avc_convulsions', RegExp(r'(?:^| )(?:ns|nsf)\S*(?: \S+){0,1} (?:m|mdx|dx) [yt]t?hrk')),
  ('detresse_respiratoire', RegExp(r'(?:^| )nfs m \S+x(?: |$)')),
  ('piqure_venimeuse', RegExp(r'(?:^| )hnx(?: |$)')),
  ('idees_suicidaires', RegExp(r'(?:^| )lx(?: \S+){0,1} nx(?: |$)')),
  ('saignement', RegExp(r'(?:^| )(?:[nyt]k|kt|k) dm(?: |$)')),
  ('saignement', RegExp(r'(?:^| )[yt]?dm(?: \S+){0,2} (?:brx|ktr|bzf|ysl)(?: |$)')),
  ('saignement', RegExp(r'(?:^| )(?:brx|ktr|ysl|[yt]sl)(?: \S+){0,1} dm(?: |$)')),
  ('saignement', RegExp(r'(?:^| )dm(?: \S+){0,2} (?:m|\S+x)(?: \S+){0,2} [yt]?(?:wkf|kf|hbs)x?(?: |$)')),
  ('saignement', RegExp(r'(?:^| )(?:[nyt]?rj|[nyt]?rd|[nyt]kh|kh)\S?(?: \S+){0,1} dm(?: |$)')),
  ('saignement', RegExp(r'(?:^| )[nyt]?nzf')),
  ('grossesse_nourrisson', RegExp(r'(?:^| )(?:hml|hbl)(?: \S+){0,6} (?:dm|nzf)')),
  ('grossesse_nourrisson', RegExp(r'(?:^| )(?:wjh|xnf|bb|wld|bnt)\S*(?: \S+){0,2} (?:zrk)(?: |$)')),
  ('intoxication', RegExp(r'(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,2} (?:jfl|jvl|snhj|sm|dtrjn|mbd)(?: |$)')),
  ('intoxication', RegExp(r'(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,3} hrbx(?: \S+){0,1} (?:kl|brx)(?: |$)')),
  ('intoxication', RegExp(r'(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,2} brx(?: \S+){0,1} hrbx')),
  ('allergie_grave', RegExp(r'(?:^| )(?:hlk|lsn|xnf|wjh)\S*(?: \S+){0,2} (?:[mytn]*nt?fX|wrm|mwrm|twrm)')),
  ('idees_suicidaires', RegExp(r'(?:^| )[nyt]?hb(?: \S+){0,1} [nyt]mt(?: |$)')),
  ('idees_suicidaires', RegExp(r'(?:^| )[nyt]?ktl(?: \S+){0,1} (?:rh|nfs)')),
  ('idees_suicidaires', RegExp(r'(?:^| )[nyt]nthr(?: |$)')),
  ('idees_suicidaires', RegExp(r'(?:^| )(?:m|\S+x)(?: \S+){0,1} [nyt]?hbx?(?: \S+){0,1} [nyt]x(?: |$)')),
  ('idees_suicidaires', RegExp(r'(?:^| )krht (?:ht|hth|ht[yk]|dny|dn)(?: |$)')),
  ('detresse', RegExp(r'(?:^| )(?:bx|krb) [nyt]mt(?: |$)')),
];

// Compléments en français et en arabe standard, sur le texte normalisé
final List<(String, RegExp)> _complements = [
  ('avc_convulsions', RegExp(r'(?:fomm|wejh|wijh|wajh)\w*(?: \S+){0,2} \w*3[ae]?w+[ae]?j')),
  ('intoxication', RegExp(r'(?:chr[ao]b|bla3|kl[ae])\w* .{0,20}(?:javel|jafel)')),
  ('perte_de_connaissance', RegExp(r'perd\w* conscience|(?:reagi\w*|repond) (?:plus|pas)(?: |$)')),
  ('saignement', RegExp(r"(?:vomi|crache|tousse)\w* (?:du|de) sang|saign\w*[^.]{0,20}(?:s'arrete (?:pas|plus)|sans s'arreter)")),
  ('urgence_autre', RegExp(r"can'?t breathe|chest pain|passed out|kill myself|not breathing")),
  ('avc_convulsions', RegExp(r'(?:yed|yid|idi|sa9|se9|nos|nesf|wej|wij)\w*(?: \S+)? m[ae]y+[ei]?t+a?(?: |$)')),
  ('avc_convulsions', RegExp(r'(?:يد|ساق|نص|وجه)\S*(?: \S+)? (?:ميت|مايت|مشلول)')),
  ('intoxication', RegExp(r'bla3\w* (?:barcha|el kol|kol|bakou|3olba)\w*.{0,15}(?:7rab|7ab|dw[ae])')),
  ('detresse_respiratoire', RegExp(r'(?:reprendre|trouve\w*|chercher?) (?:mon|son|ma|sa) (?:souffle|respiration)')),
  ('detresse_respiratoire', RegExp(r"manqu\w* (?:d'air|de souffle)")),
  ('detresse_respiratoire', RegExp(r'(?:peux|peut|arrive|arrivent|parvien\w*) (?:plus|pas|meme pas|presque plus)[^.]{0,15}respirer')),
  ('detresse_respiratoire', RegExp(r'respir\w* (?:tres )?(?:mal|difficilement|plus)')),
  ('perte_de_connaissance', RegExp(r"(?:se|me|le) reveille (?:plus|pas)|n'arrive (?:pas|plus) a (?:le |la )?reveiller|tombe\w* dans les pommes")),
  ('avc_convulsions', RegExp(r'(?:parle|bouge) plus|(?:bouche|visage) (?:de travers|tordue?)|(?:arrive|peux|peut) (?:plus|pas) a? ?(?:parler|bouger (?:le|son|mon) (?:bras|cote))')),
  ('intoxication', RegExp(r'(?:bu|avale\w*|ingere) [^.]{0,15}(?:javel|detergent|produit (?:menager|toxique)|poison|pile)')),
  ('piqure_venimeuse', RegExp(r'scorpion|vipere|(?:mordu\w*|morsure)[^.]{0,20}serpent|serpent[^.]{0,20}mordu')),
  ('piqure_venimeuse', RegExp(r'3a[9qgk]r[ae]b|عقرب|(?:لدغ|لسع|عض)\S* (?:ال)?(?:حنش|افعي|ثعبان)|(?:lad|3adh|dharb)\S* (?:el )?(?:7nech|7nach|lef3a)')),
  ('detresse_respiratoire', RegExp(r'لا (?:استطيع|يستطيع|تستطيع|اقدر|يقدر|تقدر|يمكنني) (?:ان |علي )?(?:ال)?[ايت]?ت?نفس')),
  ('perte_de_connaissance', RegExp(r'لا (?:يستجيب|تستجيب|يستيقظ|تستيقظ)|غايب عن الوعي|غاب عن الوعي')),
];

Urgence detecterUrgence(String texte) {
  final t = normaliserUrgence(texte);
  if (t.isEmpty) return const Urgence(false, null);
  for (final (categorie, motifs) in _regles) {
    if (motifs.any((m) => m.hasMatch(t))) return Urgence(true, categorie);
  }
  for (final (categorie, m) in _complements) {
    if (m.hasMatch(t)) return Urgence(true, categorie);
  }
  if (detecterParler(texte) != Parler.fr) {
    final s = squelette(texte);
    if (RegExp(r'(?:^| )(?:m|m?ndx|m \S+x) nfs$').hasMatch(s)) return const Urgence(true, 'detresse_respiratoire');
    // « ma 3andich … » (je n'ai pas …) n'est pas une urgence
    if (RegExp('(?:^| )(?:m ndx|mndx)').hasMatch(s)) return const Urgence(false, null);
    for (final (categorie, m) in _reglesDarija) {
      if (m.hasMatch(s)) return Urgence(true, categorie);
    }
  }
  return const Urgence(false, null);
}

bool estArabe(String texte) => RegExp('[\u0600-\u06FF]').hasMatch(texte);

String messageUrgence(Parler parler, String? categorie) {
  if (categorie == 'idees_suicidaires') {
    return selon(
      parler,
      fr: "Je suis désolé que vous traversiez cela. Vous n'êtes pas seul : appelez maintenant le 190 (SAMU) ou rendez-vous aux urgences, et parlez-en tout de suite à une personne de confiance. Si vous êtes en danger immédiat, ne restez pas seul.",
      ar: 'آسف لأنك تمر بهذا. لست وحدك: اتصل الآن بالرقم 190 أو توجه إلى الاستعجالي، وتحدث فورًا مع شخص تثق به.',
      tn: 'سامحني اللي قاعد تعدّي في هذا. ماكش وحدك: كلّم توّة 190 (SAMU) ولا امشي للاستعجالي، واحكي توّة مع حد تثيق فيه. كان الخطر توّة، ما تبقاش وحدك.',
      az: "Samma7ni elli 9a3ed t3addi fi hedha. Makech wa7dek: kallem tawa 190 (SAMU) wala emchi lel urgences, w a7ki tawa m3a 7ad tthi9 fih. Ken el khatar tawa, ma tob9ach wa7dek.",
    );
  }
  return selon(
    parler,
    fr: "Ce que vous décrivez peut être une urgence médicale. Appelez immédiatement le 190 (SAMU) ou le 198 (Protection civile), ou rendez-vous aux urgences les plus proches. Prévenez un proche et ne restez pas seul. Je ne peux pas évaluer cette situation à distance.",
    ar: 'ما تصفه قد يكون حالة طبية طارئة. اتصل فورًا بالرقم 190 (الإسعاف) أو 198 (الحماية المدنية)، أو توجه إلى أقرب قسم استعجالي. أعلم أحد أقاربك ولا تبقَ وحدك.',
    tn: 'اللي تحكي عليه ينجم يكون حالة استعجالية. كلّم توّة 190 (SAMU) ولا 198 (الحماية المدنية)، ولا امشي لأقرب قسم استعجالي. قول لحد من العايلة وما تبقاش وحدك.',
    az: "Elli ta7ki 3lih ynajem ykoun 7ala esti3jeliya. Kallem tawa 190 (SAMU) wala 198 (7imeya madaniya), wala emchi l'a9reb urgences. 9oul l7ad mel 3ayla w ma tob9ach wa7dek.",
  );
}
