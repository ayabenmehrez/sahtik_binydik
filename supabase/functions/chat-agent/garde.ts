// Contrôle du texte écrit par le modèle, après validation du schéma (cahier §9.8 et §9.11).
// Toute phrase qui contient une posologie, un prix ou le nom d'un professionnel ou d'une pharmacie
// est retirée : ces informations ne peuvent venir que de la base ou d'un professionnel de santé.
import type { Action, SortieAgent } from './schema.ts';
import { normaliser } from '../_shared/urgence.ts';
import type { Parler } from '../_shared/langue.ts';

// Médicaments courants : une phrase qui en cite un que le client n'a pas mentionné est retirée
// (l'agent ne propose jamais de médicament à partir de symptômes, §9.11)
const MEDICAMENTS: [RegExp, RegExp][] = [
  [/parac[ée]tamol|doliprane|efferalgan|panadol|باراسيتامول|دوليبران/iu, /parac|dolip|efferal|panadol|باراسيتامول|دوليبران/iu],
  [/ibuprof[èe]ne|advil|nurofen|diclof[ée]nac|voltar[èe]ne|k[ée]toprof[èe]ne|anti-?inflammatoires?|ايبوبروفين|إيبوبروفين/iu, /ibupro|advil|nurofen|diclof|voltar|k[ée]topro|inflammatoire|بروفين/iu],
  [/aspirine|aspegic|أسبرين|اسبرين/iu, /aspirin|aspegic|سبرين/iu],
  [/amoxicilline|augmentin|azithromycine|clamoxyl|أموكسيسيلين/iu, /amoxi|augmentin|azithro|clamox|موكسي/iu],
  [/cortisone|cortico[ïi]des?|prednisolone|كورتيزون/iu, /corti|predni|كورتيزون/iu],
];
// Quantité d'eau ou durée dangereuse inventée (ex. « 8 litres par jour »)
const LITRES = /(?<![\d.,])(?:[4-9]|\d{2,})\s*(litres?|l|لتر|لترات)(?![\p{L}'’])/iu;

const DOSE = /\d+([.,]\d+)?\s*(mg|g|ml|µg|mcg|ui|gouttes?|comprim[ée]s?|g[ée]lules?|sachets?|cuill[eè]res?|cp|حبة|حبات|أقراص|قرص|ملغ|مغ|غ|مل)(?![\p{L}])/iu;
const FREQUENCE = /(par jour|par prise|\/\s*j(our)?\b|fois|toutes les|chaque|matin|midi|\bsoir\b|maximum|max\b|kol|f(i|el)?\s?n?har|في اليوم|يوميا|يوميًا|كل|مرات|مرة|صباح|مساء)/iu;
const PRIX = /\d+([.,]\d+)?\s*(dt|tnd|dinars?|millimes?|دينار|دنانير|مليم)(?![\p{L}])/iu;
const NOM = /(^|[\s(«])([Dd]r|[Dd]octeur)\.?\s+\p{Lu}|(^|[\s(«])[Pp]harmacie\s+(?!de garde)\p{Lu}[\p{Ll}]|الدكتور(ة)?\s+(?!المختص|المناسب|المعالج)\p{L}+/u;

export function phraseInterdite(p: string, texteClient = ''): boolean {
  if (LITRES.test(p) || MEDICAMENTS.some(([cite, demande]) => cite.test(p) && !demande.test(texteClient))) return true;
  return (DOSE.test(p) && FREQUENCE.test(p)) || PRIX.test(p) || NOM.test(p);
}

export function decouperPhrases(t: string): string[] {
  return t.match(/[^.!?؟\n]+(?:[.!?؟](?=\d)[^.!?؟\n]*)*[.!?؟\n]*\s*/gu) ?? [t];
}

function filtrerTexte(t: string, client: string): string {
  return decouperPhrases(t).filter((p) => !phraseInterdite(p, client)).join('').trim();
}

const REMPLACEMENT: Record<Parler, string> = {
  tn: 'ما ننجمش نعطيك هنا جرعة ولا سوم ولا اسم. اسأل الصيدلي ولا الطبيب، وننجم نعاونك باش تلقاهم.',
  az: 'Ma nnajemch na3tik houni dose wala soum wala esm. Es2el el pharmacien wala el tbib, w nnajem n3awnek bech tal9ahom.',
  fr: "Je ne peux pas donner de dose, de prix ni de nom ici. Demandez conseil à votre pharmacien ou à votre médecin ; je peux vous aider à les trouver.",
  ar: 'لا يمكنني تحديد جرعة أو سعر أو اسم هنا. استشر الصيدلي أو الطبيب، ويمكنني مساعدتك في العثور عليهما.',
};

export function nettoyerSortie(s: SortieAgent, parler: Parler = s.langue, client = ''): { sortie: SortieAgent; retire: boolean } {
  const permis = (t: string | null) => (t && !phraseInterdite(t, client) ? t : null);
  const question = permis(s.question);
  let message = filtrerTexte(s.message, client) || REMPLACEMENT[parler];
  // La question est affichée à part : on ne la répète pas dans le message
  if (question && message !== question && message.includes(question)) message = message.replace(question, '').replace(/[ \t]{2,}/g, ' ').trim() || message;
  const reponses_rapides = s.reponses_rapides.filter((p) => permis(p));
  const points = s.points.filter((p) => !phraseInterdite(p, client));
  const signes_alerte = s.signes_alerte.filter((p) => !phraseInterdite(p, client));
  return {
    sortie: { ...s, message, question, reformulation: permis(s.reformulation), points, signes_alerte, reponses_rapides },
    retire: filtrerTexte(s.message, client) !== s.message.trim() || question !== s.question || points.length !== s.points.length || signes_alerte.length !== s.signes_alerte.length,
  };
}

// Contraintes gardées seulement si le client les a exprimées : sinon la recherche annonçait
// « aucun créneau à la date demandée » alors qu'aucune date n'avait été demandée.
const VEUT_JOUR = /aujourd|ce (soir|matin)|cet apres|maintenant|demain|urgen|au plus vite|rapidement|disponible|today|tomorrow|(?:^| )(?:el ?|l)[iy]?oum(?= |$)|(?:^| )ta?wa(?= |$)|gh?odwa|fi ?sa3|اليوم|الان|(?:^| )تو[ها]?(?= |$)|غدو|غدا|فيسع|بسرعه|الليله/;
const VEUT_SANS_RDV = /sans (rendez|rdv)|(bla|blech|men ?ghi?r|bidoun) .{0,6}(rend|rdv|maw)|(من غير|بلا|بلاش|بدون) (رندي|رونديفو|موعد)/;
export function contraintesDemandees(action: Action | null, client: string): Action | null {
  if (action?.type !== 'chercher_medecins') return action;
  const t = normaliser(client);
  return {
    ...action,
    disponibilite: VEUT_JOUR.test(t) ? action.disponibilite : null,
    sans_rendez_vous: action.sans_rendez_vous && VEUT_SANS_RDV.test(t),
  };
}
