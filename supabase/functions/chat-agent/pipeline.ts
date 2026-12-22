// Chaîne de réponse de l'IA Agent, identique en production (index.ts) et en évaluation (evaluer.ts).
// Les urgences sont détectées AVANT, par règles et sans modèle (urgence.ts, appelé par index.ts et par l'application).
// Ensuite, UN SEUL appel au modèle par message (plans gratuits limités). Dans cet appel, le modèle :
//   1. traduit d'abord le dernier message en français ("traduction"), sans exemple à recopier ;
//   2. raisonne sur ce sens ("analyse") ;
//   3. répond dans la langue du client.
// Le serveur relit ensuite la traduction avec les règles d'urgence, puis contrôle le texte (garde.ts).
import { genererJsonValide, type Tour } from '../_shared/fournisseurs_ia.ts';
import { detecterUrgence } from '../_shared/urgence.ts';
import { CONSIGNE_LANGUE, CONSIGNE_LITE, MOT_MELANGE, respecteParler, unifierEcriture, type Parler } from '../_shared/langue.ts';
import { SYSTEME } from './consignes.ts';
import { contraintesDemandees, nettoyerSortie } from './garde.ts';
import { suivreFlux } from './flux.ts';
import { lireJson, SCHEMA_GEMINI, validerSortie, type SortieAgent } from './schema.ts';

export type Reponse = { modele?: string; appels: number } & (
  | { type: 'urgence'; categorie: string | null; traduction?: string }
  | { type: 'ok'; sortie: SortieAgent; retire: boolean; traduction: string }
  | { type: 'echec' });

type Brut = { sortie: SortieAgent; traduction: string };

export async function repondre(messages: Tour[], parler: Parler, contexte: string,
  surTexte?: (texte: string) => void,                       // texte déjà contrôlé, cumulé ; '' efface
): Promise<Reponse> {
  const client = messages.filter((m) => m.role === 'user').map((m) => m.text).join('\n');
  const systeme = `${SYSTEME}\n\nÉTAT RÉEL DE L'APPLICATION (données, à respecter)\n${contexte}\n` +
    `\nLANGUE OBLIGATOIRE DE LA RÉPONSE (message, question, reformulation, points, signes_alerte, reponses_rapides ; pas "traduction" ni "analyse") : ${CONSIGNE_LANGUE[parler]}`;
  const r = await genererJsonValide<Brut>(systeme, messages, (t) => {
    const o = lireJson(t);
    const brut = validerSortie(o);
    const u = (x: string) => unifierEcriture(x, parler);
    const sortie = brut && {
      ...brut, message: u(brut.message), question: brut.question && u(brut.question), reformulation: brut.reformulation && u(brut.reformulation),
      points: brut.points.map(u), signes_alerte: brut.signes_alerte.map(u), reponses_rapides: brut.reponses_rapides.map(u),
    };
    const trad = (o as Record<string, unknown> | undefined)?.traduction;
    return sortie ? { sortie, traduction: typeof trad === 'string' ? trad.trim().slice(0, 2000) : '' } : null;
  }, {
    schema: SCHEMA_GEMINI,
    ...(surTexte ? { flux: { suivre: (p: string) => suivreFlux(p, parler, client), emettre: surTexte } } : {}),
    prefere: ({ sortie: s }) => {
      const t = [s.message, s.question ?? '', ...s.points, ...s.signes_alerte].join('\n');
      return !MOT_MELANGE.test(t) && respecteParler([s.message, s.question ?? '', ...s.signes_alerte].join('\n'), parler);
    },
    // En darija, le secours a confondu des mots essentiels (jambe / gorge, respirer / dormir) : mieux vaut
    // insister auprès de Gemini, puis dire honnêtement que l'assistant est occupé, que mal répondre.
    ...(parler === 'tn' || parler === 'az' ? { precis: true, decalageMs: 7_000, secours: false, pausesMs: [], limiteMs: 45_000, consigneLite: CONSIGNE_LITE } : {}),
  });
  if (!r.ok) return { type: 'echec', appels: r.appels };
  const { modele, appels, valeur: { sortie, traduction } } = r;
  // Le modèle peut ÉLEVER le niveau d'alerte ; les règles relisent aussi la traduction
  const u = detecterUrgence(traduction);
  if (u.urgence) return { type: 'urgence', categorie: u.categorie, traduction, modele, appels };
  const dernier = messages[messages.length - 1].text;
  const net = nettoyerSortie(sortie, parler, client);
  net.sortie.action = contraintesDemandees(net.sortie.action, dernier);
  return { type: 'ok', traduction, modele, appels, ...net };
}
