// Affichage en direct (streaming) SANS contourner la sécurité (cahier §9.11).
// Le modèle écrit un objet JSON dont l'ordre des clés est imposé : traduction, analyse, intention, puis message.
// Rien n'est montré avant que la traduction et l'intention soient complètes et sans urgence. Ensuite, seules des
// PHRASES ENTIÈRES sortent, après le même contrôle que la réponse finale (garde.ts, écriture, langue).
// Code pur (sans Deno) : testable avec Node.
import { decouperPhrases, phraseInterdite } from './garde.ts';
import { INTENTIONS, type SortieAgent } from './schema.ts';
import { detecterUrgence } from '../_shared/urgence.ts';
import { MOT_MELANGE, respecteParler, unifierEcriture, type Parler } from '../_shared/langue.ts';

type Champ = { valeur: string; fini: boolean };

/** Champs texte du premier niveau d'un objet JSON encore incomplet. */
export function lirePartiel(texte: string): Record<string, Champ> {
  const champs: Record<string, Champ> = {};
  let i = texte.indexOf('{');
  if (i < 0) return champs;
  i++;
  const chaine = (): Champ => {                            // texte[i] === '"'
    let v = '';
    for (i++; i < texte.length; i++) {
      const c = texte[i];
      if (c === '"') { i++; return { valeur: v, fini: true }; }
      if (c !== '\\') { v += c; continue; }
      const e = texte[i + 1];
      if (e === undefined) break;                          // échappement coupé : on attend la suite
      if (e === 'u') {
        const h = texte.slice(i + 2, i + 6);
        if (h.length < 4) break;
        v += String.fromCharCode(parseInt(h, 16) || 0xFFFD);
        i += 5;
      } else {
        v += ({ n: '\n', t: '\t', r: '\r', b: '', f: '' } as Record<string, string>)[e] ?? e;
        i++;
      }
    }
    i = texte.length;
    return { valeur: v, fini: false };
  };
  const passer = (re: RegExp) => { while (i < texte.length && re.test(texte[i])) i++; };
  while (i < texte.length) {
    passer(/[\s,]/);
    if (texte[i] !== '"') break;                           // fin de l'objet, ou texte inattendu
    const cle = chaine();
    passer(/[\s:]/);
    if (!cle.fini || i >= texte.length) break;
    if (texte[i] === '"') { champs[cle.valeur] ??= chaine(); continue; }
    for (let niveau = 0; i < texte.length; i++) {          // objet, liste, nombre, null : ignoré
      const c = texte[i];
      if (c === '"') { chaine(); i--; } else if (c === '{' || c === '[') niveau++;
      else if (c === '}' || c === ']') { if (niveau === 0) return champs; niveau--; } else if (c === ',' && niveau === 0) break;
    }
  }
  return champs;
}

/** Partie du message qui peut déjà être montrée : phrases terminées et permises, dans la bonne langue. */
export function texteMontrable(message: Champ, parler: Parler, client: string): string {
  const phrases = decouperPhrases(unifierEcriture(message.valeur.trimStart().slice(0, 1200), parler));
  if (!message.fini) phrases.pop();                        // la dernière peut encore changer (« 1. » puis « 5 g »)
  let t = '';
  for (const p of phrases) {
    if (/[?؟]\s*$/.test(p)) break;                         // la question est affichée à part, à la fin
    if (!phraseInterdite(p, client)) t += p;
  }
  t = t.trim();
  return t && !MOT_MELANGE.test(t) && respecteParler(t, parler) ? t : '';
}

const URGENCE: SortieAgent = {
  intention: 'urgence', langue: 'fr', message: '190', reformulation: null, question: null, action: null,
  points: [], signes_alerte: [], reponses_rapides: [], mots_cles: [],
};

/** Décision à chaque morceau reçu : montrer du texte, conclure tout de suite à l'urgence, ou attendre. */
export function suivreFlux(partiel: string, parler: Parler, client: string):
  { texte?: string; conclure?: { sortie: SortieAgent; traduction: string } } {
  const { traduction, intention, message } = lirePartiel(partiel);
  if (!traduction?.fini || !traduction.valeur.trim()) return {};
  if (detecterUrgence(traduction.valeur).urgence || (intention?.fini && intention.valeur === 'urgence')) {
    return { conclure: { sortie: URGENCE, traduction: traduction.valeur.trim().slice(0, 2000) } };
  }
  if (!intention?.fini || !(INTENTIONS as readonly string[]).includes(intention.valeur) || !message) return {};
  return { texte: texteMontrable(message, parler, client) };
}
