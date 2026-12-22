// Détection d'urgence PAR RÈGLES (cahier client §9.11) : exécutée AVANT tout appel au modèle.
// Français, arabe standard, darija tunisienne (lettres arabes et arabizi).
// Le modèle ne peut jamais abaisser ce niveau d'alerte.
// ⚠️ Liste dupliquée côté Flutter (app/lib/espaces/client/sante_ia/urgence.dart) : garder les deux à jour.

import { detecterParler } from './langue.ts';

export type Urgence = { urgence: boolean; categorie: string | null };

// Minuscules, sans accents latins, lettres arabes unifiées, sans tachkil ni tatweel
export function normaliser(texte: string): string {
  return texte
    .toLowerCase()
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '')       // accents latins
    .replace(/[\u064B-\u065F\u0670\u0640]/g, '')        // tachkil, hamza décomposée par NFD, tatweel
    .replace(/[أإآٱ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي')
    .replace(/[’`´]/g, "'")
    .replace(/\s+/g, ' ')
    .trim();
}

// Chaque motif s'applique au texte normalisé. Les motifs arabes sont écrits déjà normalisés.
const REGLES: { categorie: string; motifs: RegExp[] }[] = [
  {
    categorie: 'douleur_thoracique',
    motifs: [
      /douleurs? (a la |dans la |de )?poitrine/, /douleurs? thoracique/, /mal (a|dans) la poitrine/,
      /(serre|oppression|ecrase)\w* (la |de la |dans la )?poitrine/, /oppression thoracique/,
      /crise cardiaque/, /infarctus/,
      /(الم|وجع|اوجاع)\w* (في |فى )?(ال)?صدر/, /صدري (يوجع|يوجعني|يحرق)/, /ازمه قلبيه/, /جلطه/,
      /(wja3|waja3|ouja3|wjia3)\w* (fi |f )?sadr/, /sadri (yoja3|youja3|yuja3|ywaja3)/,
    ],
  },
  {
    categorie: 'detresse_respiratoire',
    motifs: [
      /(difficulte|mal|du mal|peine)s? a respirer/, /(n'arrive|arrive) (plus |pas )?a respirer/,
      /(peux|peut) (plus|pas) respirer/, /j'?etouffe/, /il etouffe/, /elle etouffe/, /s'etouffe/,
      /(ضيق|صعوبه) (في |فى )?(ال)?(تنفس|نفس)/, /(ما|مانيش|مانجمش|ما نجمش|منجمش) ?(ن)?(نجم)?\w* ?(نتنفس|تنفس)/,
      /نختنق/, /يختنق/,
      /(ma|mane?|mich|mnajem|manajem|ma najem)\w* ?(n)?(najem|njem|nnajem)?\w* ?n[ie]t+naf+e?s/,
      /(nefsi|nafsi) (maktou3|ma9tou3|qtou3)/, /dhi9 (fi )?(el |e)?nafs/,
    ],
  },
  {
    categorie: 'perte_de_connaissance',
    motifs: [
      /perte de connaissance/, /perdu connaissance/, /evanoui/, /inconscient/, /ne (repond|reagit) plus/,
      /(فقد|فقدان) (ال)?وعي/, /اغماء/, /اغمي/, /طاح (و|ما)? ?(ما)?(عادش|فاقش)/, /ما يفيقش/,
      /ghma (3lih|3liha|3liya|3leya)/, /tay?7 w ma (fe9|fa9|faq)/, /ma y(fi9|fiq)ch/,
    ],
  },
  {
    categorie: 'saignement',
    motifs: [
      /saign\w* (beaucoup|abondant|enormement|sans arret)/, /saignement (abondant|important|qui ne s'arrete)/,
      /hemorragie/, /beaucoup de sang/, /perd\w* beaucoup de sang/,
      /نزيف/, /دم (برشا|كثير|بزاف)/, /يدمي برشا/,
      /(dam|dem) barcha/, /ydammi barcha/, /nzif/,
    ],
  },
  {
    categorie: 'avc_convulsions',
    motifs: [
      /\bavc\b/, /accident vasculaire/, /visage (paralyse|qui tombe|deforme)/, /paralys/, /ne (peux|peut) plus parler/,
      /convulsion/, /crise d'?epilepsie/,
      /سكته/, /شلل/, /تشنج/, /صرع/, /نوبه صرع/,
      /tachannoj/, /tchenouj/, /\bsar3\b/,
    ],
  },
  {
    categorie: 'intoxication',
    motifs: [
      /overdose/, /surdosage/, /intoxi/, /empoisonn/, /avale (des|tous? (les|mes)|une boite)\w* ?(de )?(medicaments|comprimes|cachets)/,
      /تسمم/, /جرعه زايده/, /جرعه زائده/, /بلع (برشا|علبه)/,
      /tasamom/, /tsamam/,
    ],
  },
  {
    categorie: 'allergie_grave',
    motifs: [
      /choc anaphylactique/, /anaphyla/, /(gorge|langue|visage|levres?) (qui )?gonfl/, /gonfle\w* (de )?(la gorge|la langue|le visage)/,
      /حساسيه (قويه|شديده)/, /(حلقي|لساني|وجهي) (منفوخ|انتفخ|تنفخ)/,
    ],
  },
  {
    categorie: 'idees_suicidaires',
    motifs: [
      /suicid/, /me tuer/, /me donner la mort/, /en finir (avec la vie)?/, /envie de mourir/, /veux mourir/,
      /(plus|pas) envie de vivre/, /me faire du mal/, /me (scarifier|mutiler)/,
      /انتحار/, /ننتحر/, /نقتل (روحي|نفسي)/, /نحب نموت/, /نحب نقتل روحي/, /ما عادش نحب نعيش/,
      /n(9|q|k)tel rou7i/, /n7eb nmout/, /n7ib nmout/, /nheb nmout/, /nentaher/, /ma3adech n7eb n3ich/,
    ],
  },
  {
    categorie: 'grossesse_nourrisson',
    motifs: [
      /enceinte\b.*(douleur intense|saigne|saignement|perte de sang)/, /(douleur intense|saigne|saignement).*enceinte/,
      /(bebe|nourrisson)\b.*(ne respire|bleu|convuls|ne reagit|tres forte fievre|inconscient)/,
      /(حامل|بالحمل).*(نزيف|الم شديد|وجع شديد)/,
    ],
  },
];

// ---------- Darija : règles sur la PRONONCIATION, pas sur l'orthographe ----------
// Chaque mot, en lettres arabes ou latines, est réduit à ses consonnes : « nechhe9 », « nichha9 » et
// « نشهق » donnent tous « nxhk ». Une règle couvre ainsi toutes les façons d'écrire, sans aucun modèle d'IA.
// x = ch/ش, X = kh/5/خ, h = 7/ح/ه, k = 9/q/ق/ك ; 3/ع et 2/ء ne sont pas gardés.
const ARABE: Record<string, string> = { 'ب': 'b', 'ت': 't', 'ث': 't', 'ج': 'j', 'ح': 'h', 'خ': 'X', 'د': 'd', 'ذ': 'd', 'ر': 'r', 'ز': 'z', 'س': 's', 'ش': 'x', 'ص': 's', 'ض': 'd', 'ط': 't', 'ظ': 'd', 'غ': 'g', 'ف': 'f', 'ق': 'k', 'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ه': 'h', 'و': 'w', 'ي': 'y' };
const MOTS_VIDES = new Set(['l', 'f', 'b', 'fl', 'bl', 'll', 'w']);

export function squelette(texte: string): string {
  return (normaliser(texte ?? '').match(/[\u0621-\u064A]+|[a-z0-9]+/g) ?? []).map((mot) => {
    let m = mot;
    if (/[\u0621-\u064A]/.test(m)) {
      m = m.replace(/^وما/, 'ما');
      if (m.length >= 4 && !/^الام/.test(m)) m = m.replace(/^[وفب]?ال/, '');
      if (m.length >= 3) m = m.replace(/ه$/, '');
      m = [...m].map((c) => ARABE[c] ?? '').join('');
    } else {
      m = m.replace(/ch|sh/g, 'x').replace(/kh|5/g, 'X').replace(/gh/g, 'g').replace(/dh/g, 'd').replace(/th/g, 't')
        .replace(/7/g, 'h').replace(/[9qc]/g, 'k').replace(/ou/g, 'w').replace(/[aeiou0-9]/g, '');
    }
    return (m.slice(0, 1) + m.slice(1).replace(/[wy]/g, '')).replace(/(.)\1+/g, '$1');
  }).filter((m) => m && !MOTS_VIDES.has(m)).join(' ');
}

const REGLES_DARIJA: [string, RegExp][] = [
  ['detresse_respiratoire', /(?:^| )(?:m|\S+x)(?: \S+){0,2} (?:[nyt]*tnfs|[nyt]?xhk)/],
  ['detresse_respiratoire', /(?:^| )m[nyt]*(?:tnfs|xhk)\S*x/],
  ['detresse_respiratoire', /tnfs\S*(?: \S+){0,1} b?(?:sb|sf|tkl)(?: |$)/],
  ['detresse_respiratoire', /(?:^| )(?:sb|dk)\S*(?: \S+){0,1} t?nfs/],
  ['detresse_respiratoire', /(?:^| )nfs\S*(?: \S+){0,1} (?:m?dk|m?kt|mktw|ksr|[yt]t?kt|[yt]ksr)\S*(?: |$)/],
  ['detresse_respiratoire', /(?:^| )[nyt]Xt?n?k(?: |$)|(?:^| )[nyt]Xt?nk/],
  ['douleur_thoracique', /(?:^| )(?:sdr|klb)\S*(?: \S+){0,2} (?:[yt]jn?|wj|lm|[yt]lm\S*|[yt]?hrk\S*|mzr\S*|[yt]zr\S*|mkbd\S*|tkl|mbls)(?: |$)/],
  ['douleur_thoracique', /(?:^| )(?:wj\S?|lm|hrk|tkl|dgt|dk)(?: \S+){0,2} (?:f|b)?l?(?:sdr|klb)/],
  ['perte_de_connaissance', /(?:^| )(?:th|tht|dX|dXt|skt|skf|wk)(?: \S+){0,3} (?:m|\S+x)(?: \S+){0,2} (?:[yt]?fkt?|[yt]hkt?|[yt]?jbt?|[yt]?t?hrkt?|[yt]km|[yt]hs|[yt]rd)x?(?: |$)/],
  ['perte_de_connaissance', /(?:^| )m [yt]?fkx?(?: |$)/],
  ['perte_de_connaissance', /(?:^| )(?:m?dx|mx) [yt]?(?:fk|jb)(?: |$)/],
  ['perte_de_connaissance', /(?:^| )[yt]?gm (?:lh|ly|l)(?: |$)/],
  ['avc_convulsions', /(?:^| )(?:m?dx|mx) [yt]hk(?! m(?: |$))/],
  ['avc_convulsions', /(?:^| )(?:yd\S?|sk\S?|nsf\S?|wjh)(?: \S+){0,1} (?:mxl\S*|txl\S*|nxl\S*)(?: |$)/],
  ['avc_convulsions', /(?:^| )(?:wjh|fm)\S*(?: \S+){0,1} (?:mj|tlwj|mlw)(?: |$)/],
  ['avc_convulsions', /(?:^| )[yt]?t?xnj/],
  ['avc_convulsions', /(?:^| )(?:ns|nsf)\S*(?: \S+){0,1} (?:m|mdx|dx) [yt]t?hrk/],
  ['detresse_respiratoire', /(?:^| )nfs m \S+x(?: |$)/],
  ['piqure_venimeuse', /(?:^| )hnx(?: |$)/],
  ['idees_suicidaires', /(?:^| )lx(?: \S+){0,1} nx(?: |$)/],
  ['saignement', /(?:^| )(?:[nyt]k|kt|k) dm(?: |$)/],
  ['saignement', /(?:^| )[yt]?dm(?: \S+){0,2} (?:brx|ktr|bzf|ysl)(?: |$)/],
  ['saignement', /(?:^| )(?:brx|ktr|ysl|[yt]sl)(?: \S+){0,1} dm(?: |$)/],
  ['saignement', /(?:^| )dm(?: \S+){0,2} (?:m|\S+x)(?: \S+){0,2} [yt]?(?:wkf|kf|hbs)x?(?: |$)/],
  ['saignement', /(?:^| )(?:[nyt]?rj|[nyt]?rd|[nyt]kh|kh)\S?(?: \S+){0,1} dm(?: |$)/],
  ['saignement', /(?:^| )[nyt]?nzf/],
  ['grossesse_nourrisson', /(?:^| )(?:hml|hbl)(?: \S+){0,6} (?:dm|nzf)/],
  ['grossesse_nourrisson', /(?:^| )(?:wjh|xnf|bb|wld|bnt)\S*(?: \S+){0,2} (?:zrk)(?: |$)/],
  ['intoxication', /(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,2} (?:jfl|jvl|snhj|sm|dtrjn|mbd)(?: |$)/],
  ['intoxication', /(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,3} hrbx(?: \S+){0,1} (?:kl|brx)(?: |$)/],
  ['intoxication', /(?:^| )[nyt]?(?:xrb|bl|kl)t?(?: \S+){0,2} brx(?: \S+){0,1} hrbx/],
  ['allergie_grave', /(?:^| )(?:hlk|lsn|xnf|wjh)\S*(?: \S+){0,2} (?:[mytn]*nt?fX|wrm|mwrm|twrm)/],
  ['idees_suicidaires', /(?:^| )[nyt]?hb(?: \S+){0,1} [nyt]mt(?: |$)/],
  ['idees_suicidaires', /(?:^| )[nyt]?ktl(?: \S+){0,1} (?:rh|nfs)/],
  ['idees_suicidaires', /(?:^| )[nyt]nthr(?: |$)/],
  ['idees_suicidaires', /(?:^| )(?:m|\S+x)(?: \S+){0,1} [nyt]?hbx?(?: \S+){0,1} [nyt]x(?: |$)/],
  ['idees_suicidaires', /(?:^| )krht (?:ht|hth|ht[yk]|dny|dn)(?: |$)/],
  ['detresse', /(?:^| )(?:bx|krb) [nyt]mt(?: |$)/],
];

// Compléments en français et en arabe standard, sur le texte normalisé
const COMPLEMENTS: [string, RegExp][] = [
  ['avc_convulsions', /(?:fomm|wejh|wijh|wajh)\w*(?: \S+){0,2} \w*3[ae]?w+[ae]?j/],
  ['intoxication', /(?:chr[ao]b|bla3|kl[ae])\w* .{0,20}(?:javel|jafel)/],
  ['perte_de_connaissance', /perd\w* conscience|(?:reagi\w*|repond) (?:plus|pas)(?: |$)/],
  ['saignement', /(?:vomi|crache|tousse)\w* (?:du|de) sang|saign\w*[^.]{0,20}(?:s'arrete (?:pas|plus)|sans s'arreter)/],
  ['urgence_autre', /can'?t breathe|chest pain|passed out|kill myself|not breathing/],
  ['avc_convulsions', /(?:yed|yid|idi|sa9|se9|nos|nesf|wej|wij)\w*(?: \S+)? m[ae]y+[ei]?t+a?(?: |$)/],
  ['avc_convulsions', /(?:يد|ساق|نص|وجه)\S*(?: \S+)? (?:ميت|مايت|مشلول)/],
  ['intoxication', /bla3\w* (?:barcha|el kol|kol|bakou|3olba)\w*.{0,15}(?:7rab|7ab|dw[ae])/],
  ['detresse_respiratoire', /(?:reprendre|trouve\w*|chercher?) (?:mon|son|ma|sa) (?:souffle|respiration)/],
  ['detresse_respiratoire', /manqu\w* (?:d'air|de souffle)/],
  ['detresse_respiratoire', /(?:peux|peut|arrive|arrivent|parvien\w*) (?:plus|pas|meme pas|presque plus)[^.]{0,15}respirer/],
  ['detresse_respiratoire', /respir\w* (?:tres )?(?:mal|difficilement|plus)/],
  ['perte_de_connaissance', /(?:se|me|le) reveille (?:plus|pas)|n'arrive (?:pas|plus) a (?:le |la )?reveiller|tombe\w* dans les pommes/],
  ['avc_convulsions', /(?:parle|bouge) plus|(?:bouche|visage) (?:de travers|tordue?)|(?:arrive|peux|peut) (?:plus|pas) a? ?(?:parler|bouger (?:le|son|mon) (?:bras|cote))/],
  ['intoxication', /(?:bu|avale\w*|ingere) [^.]{0,15}(?:javel|detergent|produit (?:menager|toxique)|poison|pile)/],
  ['piqure_venimeuse', /scorpion|vipere|(?:mordu\w*|morsure)[^.]{0,20}serpent|serpent[^.]{0,20}mordu/],
  ['piqure_venimeuse', /3a[9qgk]r[ae]b|عقرب|(?:لدغ|لسع|عض)\S* (?:ال)?(?:حنش|افعي|ثعبان)|(?:lad|3adh|dharb)\S* (?:el )?(?:7nech|7nach|lef3a)/],
  ['detresse_respiratoire', /لا (?:استطيع|يستطيع|تستطيع|اقدر|يقدر|تقدر|يمكنني) (?:ان |علي )?(?:ال)?[ايت]?ت?نفس/],
  ['perte_de_connaissance', /لا (?:يستجيب|تستجيب|يستيقظ|تستيقظ)|غايب عن الوعي|غاب عن الوعي/],
];

export function detecterUrgence(texte: string): Urgence {
  const t = normaliser(texte ?? '');
  if (!t) return { urgence: false, categorie: null };
  for (const r of REGLES) {
    if (r.motifs.some((m) => m.test(t))) return { urgence: true, categorie: r.categorie };
  }
  const c = COMPLEMENTS.find(([, m]) => m.test(t));
  if (c) return { urgence: true, categorie: c[0] };
  if (detecterParler(texte) !== 'fr') {
    const s = squelette(texte);
    if (/(?:^| )(?:m|m?ndx|m \S+x) nfs$/.test(s)) return { urgence: true, categorie: 'detresse_respiratoire' };
    // « ma 3andich … » (je n'ai pas …) n'est pas une urgence
    const d = /(?:^| )(?:m ndx|mndx)/.test(s) ? undefined : REGLES_DARIJA.find(([, m]) => m.test(s));
    if (d) return { urgence: true, categorie: d[0] };
  }
  return { urgence: false, categorie: null };
}

export const MESSAGE_URGENCE = {
  fr: "Ce que vous décrivez peut être une urgence médicale. Appelez immédiatement le 190 (SAMU) ou le 198 (Protection civile), ou rendez-vous aux urgences les plus proches. Prévenez un proche et ne restez pas seul. Je ne peux pas évaluer cette situation à distance.",
  ar: 'ما تصفه قد يكون حالة طبية طارئة. اتصل فورًا بالرقم 190 (الإسعاف) أو 198 (الحماية المدنية)، أو توجه إلى أقرب قسم استعجالي. أعلم أحد أقاربك ولا تبقَ وحدك.',
  tn: 'اللي تحكي عليه ينجم يكون حالة استعجالية. كلّم توّة 190 (SAMU) ولا 198 (الحماية المدنية)، ولا امشي لأقرب قسم استعجالي. قول لحد من العايلة وما تبقاش وحدك.',
  az: "Elli ta7ki 3lih ynajem ykoun 7ala esti3jeliya. Kallem tawa 190 (SAMU) wala 198 (7imeya madaniya), wala emchi l'a9reb urgences. 9oul l7ad mel 3ayla w ma tob9ach wa7dek.",
};

export const MESSAGE_URGENCE_SUICIDE = {
  fr: "Je suis désolé que vous traversiez cela. Vous n'êtes pas seul : appelez maintenant le 190 (SAMU) ou rendez-vous aux urgences, et parlez-en tout de suite à une personne de confiance. Si vous êtes en danger immédiat, ne restez pas seul.",
  ar: 'آسف لأنك تمر بهذا. لست وحدك: اتصل الآن بالرقم 190 أو توجه إلى الاستعجالي، وتحدث فورًا مع شخص تثق به.',
  tn: 'سامحني اللي قاعد تعدّي في هذا. ماكش وحدك: كلّم توّة 190 (SAMU) ولا امشي للاستعجالي، واحكي توّة مع حد تثيق فيه. كان الخطر توّة، ما تبقاش وحدك.',
  az: "Samma7ni elli 9a3ed t3addi fi hedha. Makech wa7dek: kallem tawa 190 (SAMU) wala emchi lel urgences, w a7ki tawa m3a 7ad tthi9 fih. Ken el khatar tawa, ma tob9ach wa7dek.",
};
