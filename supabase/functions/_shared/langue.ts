// Langue ET écriture du client (cahier §9.12), déterminées par règles : la réponse doit être dans
// la même langue que le message, sans dépendre du modèle.
// ⚠️ Copie Dart : app/lib/espaces/client/sante_ia/langue.dart (garder les deux à jour).
import { normaliser } from './urgence.ts';

// fr : français · ar : arabe standard · tn : darija en lettres arabes · az : darija en lettres latines (arabizi)
export type Parler = 'fr' | 'ar' | 'tn' | 'az';

const MSA = new Set(('اريد ابحث لدي هل ماذا اين كيف الذي التي منذ اعاني اشعر يمكنني استطيع سوف ليس لماذا متي ' +
  'يوجد توجد يؤلمني عندما اود ارجو يمكن هذا هذه الان').split(' '));
const DARIJA = new Set(('نحب شنو شنوه شنيه وجيعه توجع يوجع توجعني يوجعني برشا فما فمه كيفاش علاش وين وينو باش موش مانيش متاع متاعي ' +
  'تو توه ياسر سخانه قداش نلقي نلقاو غدوه زاده هكا هكه لاباس عسلامه نلوج عاونوني يزي حاجه ماعنديش مانجمش ' +
  'نجم ينجم تنجم اش اشكون شكون وقتاش كرشي راسي دوخه كحه فرملي زريقه باهي اي ايه مرحبا يعيشك نهارين البارح ' +
  'معاش ماعادش هاذا هاذي هذاكا ولا').split(' '));
const ARABIZI = new Set(('nheb nhebb nhib barcha aslema salem chnowa chnouwa chnia chnoua kifech kifeh fama famma mouch mech tbib tbiba rasi ' +
  'kerchi sadri youja3 toujaa youjaa behi ey eyh lyoum elyoum ghodwa win winou dwe dwa mte3 mta3 hedha hedhi taw tawa andi ' +
  'nlawej nlawwej lezem lazem inajem najem nejem tnajem najjem marid mridha mridh chkoun wa9tech waqtech labes yezzi yaser fia fiya ' +
  'wlidi weldi benti nharin elbereh bech bach skhana dawkha farmli 3aslema ya3tik ena enti howa heya ama kol ' +
  'chwaya chweya mazel zeda hakka houni ghadi mrigel nhar jomaa mel lel fel walla wala mahouch manich').split(' '));
const FRANCAIS = new Set(("je j'ai tu il elle on nous vous un une le les des du de et est suis ai pour pas que qui quel quelle quels " +
  'mon mes mal avec depuis cherche trouve trouvez moi pres proche medecin docteur besoin voudrais veux bonjour bonsoir merci ' +
  'comment pourquoi dans sur tete ventre gorge fievre douleur medicament pharmacie infirmier infirmiere au aux en ce cette ' +
  'disponible demain prendre puis peux peut est-ce salut suite non').split(' '));
// Chiffres utilisés comme lettres (3 = ع, 7 = ح, 9 = ق, 5 = خ, 2 = ء), hors unités, quantités et vitamines
const MOT_CHIFFRE = /^(?=.*[a-z].*[a-z])(?:[a-z']+[23579][a-z0-9']*|[23579][a-z][a-z0-9']+)$/;
// Verbe nié en darija : « ynajemch », « manajamch », « tjewebch »
const NEGATION = /^(ma)?[nyt][a-z0-9]{3,}ch$/;
const UNITE = /^\d+(mg|g|kg|ml|cl|l|cm|mm|km|min|h|j|jours?|fois|ans?|mois|semaines?|heures?|eme|ieme|nd|nde|comprimes?|boites?|ui|x|dt)\d*$/;
const CODE = /^(b|c|d|k|t|j|h|pm|sp|co|covid|omega|hba|ph)\d+[a-z]?\d*$/;

/** null : message neutre (« ok », « 2 », un nom de médicament), à lire avec les messages précédents. */
export function detecterParler(texte: string): Parler | null {
  const t = normaliser(texte ?? '');
  const arabes = (t.match(/[\u0621-\u064A]/g) ?? []).length;
  const latines = (t.match(/[a-z]/g) ?? []).length;
  if (arabes > 0 && arabes * 2 >= latines) {
    const mots = t.split(/[^\u0621-\u064A]+/).filter(Boolean);
    const connu = (s: Set<string>, m: string) => s.has(m) || (m.length > 3 && /^[وف]/.test(m) && s.has(m.slice(1)));
    const tn = mots.filter((m) => connu(DARIJA, m)).length;
    const ar = mots.filter((m) => connu(MSA, m)).length;
    return ar > tn ? 'ar' : 'tn';                          // application tunisienne : darija en cas de doute
  }
  const { az, fr } = compterLatin(t);
  if (az === 0 && fr === 0) return null;
  return az >= fr ? 'az' : 'fr';
}

function compterLatin(t: string): { az: number; fr: number } {
  const mots = t.split(/[^a-z0-9'-]+/).filter(Boolean);
  const az = mots.filter((m) => ARABIZI.has(m) || NEGATION.test(m) || (MOT_CHIFFRE.test(m) && !UNITE.test(m) && !CODE.test(m))).length;
  const fr = mots.filter((m) => FRANCAIS.has(m) || /^(j|l|d|n|qu|c|s|m)'[a-z]{2,}/.test(m)).length;
  return { az, fr };
}

/** Langue du dernier message ; s'il est neutre, celle du message précédent le plus récent. */
export function parlerConversation(messagesClient: string[]): Parler {
  for (let i = messagesClient.length - 1; i >= 0; i--) {
    const p = detecterParler(messagesClient[i]);
    if (p) return p;
  }
  return 'fr';
}

/** Le texte écrit par le modèle est-il bien dans la langue et l'écriture attendues ? */
export function respecteParler(texte: string, attendu: Parler): boolean {
  const t = normaliser(texte);
  const arabes = (t.match(/[\u0621-\u064A]/g) ?? []).length;
  const latines = (t.match(/[a-z]/g) ?? []).length;
  if (attendu === 'ar' || attendu === 'tn') return arabes > latines;
  if (arabes > latines) return false;
  if (attendu === 'fr') return (detecterParler(texte) ?? 'fr') === 'fr';
  // Arabizi : les Tunisiens y mêlent des mots français ; on refuse seulement un texte surtout français
  const { az, fr } = compterLatin(t);
  return az >= 2 && az * 2 >= fr;
}

// Les petits modèles glissent parfois des lettres arabes dans un mot latin (« yfحصek »), ou l'inverse : le mot est
// réécrit dans une seule écriture, sans nouvel appel. Un sigle collé (« الـIRM ») ou un mot entier n'est pas touché.
const VERS_LATIN: Record<string, string> = { 'ا': 'a', 'أ': 'a', 'إ': 'i', 'آ': 'a', 'ء': '2', 'ئ': '2', 'ؤ': '2', 'ب': 'b', 'ت': 't',
  'ث': 'th', 'ج': 'j', 'ح': '7', 'خ': 'kh', 'د': 'd', 'ذ': 'dh', 'ر': 'r', 'ز': 'z', 'س': 's', 'ش': 'ch', 'ص': 's', 'ض': 'dh', 'ط': 't',
  'ظ': 'dh', 'ع': '3', 'غ': 'gh', 'ف': 'f', 'ق': '9', 'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ه': 'h', 'ة': 'a', 'و': 'w', 'ي': 'y', 'ى': 'a' };
const VERS_ARABE: Record<string, string> = { ch: 'ش', sh: 'ش', kh: 'خ', gh: 'غ', th: 'ث', dh: 'ذ', ou: 'و', a: 'ا', b: 'ب', c: 'ك', d: 'د', e: 'ا',
  f: 'ف', g: 'ڨ', h: 'ه', i: 'ي', j: 'ج', k: 'ك', l: 'ل', m: 'م', n: 'ن', o: 'و', p: 'ب', q: 'ق', r: 'ر', s: 'س', t: 'ت', u: 'و', v: 'ف',
  w: 'و', x: 'كس', y: 'ي', z: 'ز', 2: 'ء', 3: 'ع', 5: 'خ', 7: 'ح', 9: 'ق' };
// Mot mêlant les deux écritures (« yfحصek ») : illisible
export const MOT_MELANGE = /[a-z][\u0621-\u064A]|[\u0621-\u064A][a-z]/;
export function unifierEcriture(texte: string, parler: Parler): string {
  return texte.replace(/[a-zà-ÿ0-9'\u0621-\u0652]+/giu, (mot) => {
    if (!/[a-zà-ÿ][\u0621-\u064A]|[\u0621-\u064A][a-zà-ÿ]/i.test(mot) || /[A-Z]{2,}/.test(mot)) return mot;
    if (parler === 'fr' || parler === 'az') {
      return mot.replace(/[\u064B-\u0652\u0640]/g, '').replace(/[\u0621-\u064A]/g, (c) => VERS_LATIN[c] ?? '');
    }
    return mot.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f']/g, '')
      .replace(/ch|sh|kh|gh|th|dh|ou|[a-z0-9]/g, (c) => VERS_ARABE[c] ?? c);
  });
}

// Pour les modèles « lite » : ils inventent des mots de darija ou recopient l'arabe littéraire
export const CONSIGNE_LITE = 'Écris TRÈS simplement : phrases de 12 mots au plus, seulement des mots courants dont tu es sûr. ' +
  'Pour un symptôme, une maladie, un examen ou un médecin spécialiste, écris directement le mot français. Aucun mot d\'arabe littéraire.';

// Aucun exemple de phrase ici : un modèle faible les recopie au lieu de répondre au message.
const STYLE_DARIJA = 'Écris comme un médecin tunisien parle à son patient : phrases courtes, simples et correctes. ' +
  'Pour un mot que tu ne connais pas sûrement en darija, emploie le mot français courant plutôt que d\'inventer. Relis : chaque phrase doit avoir un sens. ' +
  'Vocabulaire tunisien seulement (ni marocain, ni égyptien).';
export const CONSIGNE_LANGUE: Record<Parler, string> = {
  fr: 'français.',
  ar: 'arabe standard, en lettres arabes. "langue" = "ar".',
  tn: `darija TUNISIENNE en lettres arabes, ni arabe littéraire ni français. ${STYLE_DARIJA} "langue" = "ar".`,
  az: `darija TUNISIENNE en lettres latines (arabizi, avec 3, 7 et 9), et non des phrases en français. ${STYLE_DARIJA} "langue" = "fr".`,
};
