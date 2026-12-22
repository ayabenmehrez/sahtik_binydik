// Appel du modèle avec bascule automatique (cahier client §9.13) :
//   1. Gemini (fournisseur principal, secret GEMINI_API_KEY)
//   2. Fournisseur secondaire gratuit, compatible avec l'API « chat completions » d'OpenAI
//      (Groq, OpenRouter, Mistral… à choisir par l'équipe), configuré par les secrets :
//        IA_SECOURS_URL     ex. https://api.groq.com/openai/v1/chat/completions
//        IA_SECOURS_CLE     clé du fournisseur (jamais dans git)
//        IA_SECOURS_MODELE  nom du modèle
// Économie d'appels (plans gratuits) : en temps normal, UN SEUL appel par message. Un autre modèle n'est appelé
// que si le précédent échoue ou tarde. Un modèle qui répond 429 n'est plus appelé avant le délai annoncé.
// Le secours, plus faible en darija, passe en dernier ; sa réponse peut attendre un peu celle de Gemini.
// La réponse des deux fournisseurs passe par le MÊME validateur de schéma JSON :
// une sortie invalide de Gemini déclenche aussi la bascule. Si les deux échouent, l'appelant
// passe en mode dégradé (recherche directe), sans erreur bloquante.
import { appelerGemini } from './gemini.ts';

export type Tour = { role: 'user' | 'model'; text: string };
export type ResultatModele<T> = { ok: true; valeur: T; modele: string; appels: number } | { ok: false; appels: number };

// deno-lint-ignore no-explicit-any
function texteGemini(data: any): string {
  return (data?.candidates?.[0]?.content?.parts ?? [])
    // deno-lint-ignore no-explicit-any
    .filter((p: any) => typeof p.text === 'string' && !p.thought).map((p: any) => p.text).join('');
}

async function appelerSecours(systeme: string, tours: Tour[], arret: AbortSignal, maxJetons: number): Promise<string | null> {
  const url = Deno.env.get('IA_SECOURS_URL');
  const cle = Deno.env.get('IA_SECOURS_CLE');
  const modele = Deno.env.get('IA_SECOURS_MODELE');
  if (!url || !cle || !modele) return null;               // secours non configuré
  // Modèles « à raisonnement » (ex. openai/gpt-oss-120b sur Groq) : effort de raisonnement moyen
  // (« low » donnait des réponses hors sujet en darija). Si le fournisseur refuse
  // une option (400), on réessaie sans elle.
  let options: Record<string, unknown> = {
    response_format: { type: 'json_object' },
    ...(/gpt-oss|qwen|deepseek|o\d/i.test(modele) ? { reasoning_effort: 'medium' } : {}),
  };
  for (let essai = 0; essai < 3; essai++) {
    try {
      const r = await fetch(url, {
        method: 'POST',
        headers: { Authorization: `Bearer ${cle}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          model: modele,
          temperature: 0.3,
          max_tokens: maxJetons,                               // compté dans la limite de jetons par minute du plan gratuit
          ...options,
          messages: [
            { role: 'system', content: systeme },
            ...tours.map((t) => ({ role: t.role === 'model' ? 'assistant' : 'user', content: t.text })),
          ],
        }),
        signal: AbortSignal.any([arret, AbortSignal.timeout(20_000)]),
      });
      if (r.status === 400 && 'reasoning_effort' in options) {
        const { reasoning_effort: _r, ...reste } = options;
        options = reste;
        continue;
      }
      if (r.status === 400 && 'response_format' in options) {
        const { response_format: _f, ...reste } = options;
        options = reste;
        continue;
      }
      if (!r.ok) {
        if (r.status === 429) {
          const s = Number(r.headers.get('retry-after')) || 20;
          bloques.set('secours', Date.now() + Math.min(s, 3600) * 1000);
          // Type de limite seulement (TPM, RPD…), jamais le contenu
          const type = (await r.text().catch(() => '')).match(/\((TPM|TPD|RPM|RPD)\)/)?.[1] ?? '';
          console.error('ia secours', modele, 429, type, `${s} s`);
        } else console.error('ia secours', modele, r.status);
        return null;
      }
      const d = await r.json();
      const t = d?.choices?.[0]?.message?.content;
      return typeof t === 'string' ? t : null;
    } catch (e) {
      if (arret.aborted) return null;
      console.error('ia secours réseau', modele, (e as Error).name);
      return null;
    }
  }
  return null;
}

// Modèles à ne pas appeler avant une date (429), en mémoire de l'instance
const bloques = new Map<string, number>();
const estBloque = (m: string) => (bloques.get(m) ?? 0) > Date.now();
/** Délai avant qu'un modèle soit de nouveau utilisable ; 0 si au moins un l'est déjà. */
export function attenteQuotaMs(): number {
  return Math.min(...FILE_RAPIDE.map((m) => Math.max(0, (bloques.get(m) ?? 0) - Date.now())));
}
// Chaque modèle a son propre quota gratuit. « lite » a le plus large et suffit en français et en arabe standard ;
// la darija, plus difficile, passe d'abord par les modèles les plus forts (un 429 répond tout de suite, puis le
// modèle est laissé de côté). Le principal est rappelé en fin de file : une saturation 503 dure peu.
// Noms vérifiés dans la documentation Google le 2026-12-22.
const PRINCIPAL = Deno.env.get('GEMINI_MODEL') ?? 'gemini-3.5-flash-lite';
const FILE_RAPIDE = [...new Set([PRINCIPAL, 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.6-flash',
  'gemini-3-flash-preview', 'gemini-3.8-flash', 'gemini-helium', 'gemini-4-hydrogen'])];
// Hydrogen d'abord : mesuré le 2026-12-22, il répond en 4 à 7 s alors qu'Helium est souvent saturé
const FILE_PRECISE = [...new Set(['gemini-4-hydrogen', 'gemini-helium', 'gemini-3.8-flash', 'gemini-3-flash-preview',
  'gemini-3.6-flash', PRINCIPAL, 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite'])];
let schemaRefuse = false;                                 // un modèle a refusé le schéma : on ne l'envoie plus

async function appelerModele(modele: string, systeme: string, tours: Tour[], arret: AbortSignal, maxJetons: number, precis: boolean, schemaVoulu?: unknown, consigneLite = '',
  surTexte?: (cumul: string) => void): Promise<string | null> {
  if (modele === 'secours') return await appelerSecours(systeme, tours, arret, maxJetons);
  // Réflexion réduite : par défaut les modèles 3.x « réfléchissent » longtemps (20 s et plus).
  let reflexion: Record<string, unknown> | null = /^gemini-2\./.test(modele)
    ? { thinkingBudget: 0 } : { thinkingLevel: precis && /lite/.test(modele) ? 'medium' : 'low' };
  let schema = schemaRefuse ? undefined : schemaVoulu;
  for (let essai = 0; essai < 3; essai++) {
    const g = await appelerGemini({
      systemInstruction: { parts: [{ text: /lite/.test(modele) && consigneLite ? `${systeme}\n${consigneLite}` : systeme }] },
      contents: tours.map((t) => ({ role: t.role, parts: [{ text: t.text }] })),
      generationConfig: {
        temperature: 0.3, maxOutputTokens: 8192, responseMimeType: 'application/json',   // la réflexion compte dans ce total
        ...(schema ? { responseSchema: schema } : {}),
        ...(reflexion ? { thinkingConfig: reflexion } : {}),
      },
    }, modele, 20_000, arret, surTexte);
    if (g.ok) {
      if (schemaVoulu && !schema && !schemaRefuse) schemaRefuse = true;
      return texteGemini(g.data);
    }
    if (g.attendreMs) bloques.set(modele, Date.now() + g.attendreMs);
    if (g.statut === 400 && schema) { schema = undefined; continue; }
    if (g.statut === 400 && reflexion) { reflexion = null; continue; }   // réflexion refusée par ce modèle
    return null;
  }
  return null;
}

export type OptionsGeneration<T> = {
  /** Critère souhaité mais non bloquant (ex. bonne langue) : à défaut, la réponse reste en réserve. */
  prefere?: (v: T) => boolean;
  decalageMs?: number;                                    // entre deux modèles Gemini
  secoursApresMs?: number;                                // démarrage du secours
  attenteSecoursMs?: number;                              // âge à partir duquel la réponse du secours est acceptée
  /** false : ne jamais utiliser le secours (il comprend mal la darija). */
  secours?: boolean;
  /** Pauses avant chaque nouvelle tentative du modèle principal, quand tous sont saturés. */
  pausesMs?: number[];
  /** Modèles les plus forts d'abord (darija). */
  precis?: boolean;
  /** Consigne ajoutée pour les petits modèles (« lite ») seulement. */
  consigneLite?: string;
  /** Schéma de sortie imposé à Gemini. */
  schema?: unknown;
  /** Affichage en direct. Le premier modèle dont un texte est montré est gardé ; s'il échoue ensuite, emettre('') l'efface. */
  flux?: {
    suivre: (partiel: string) => { texte?: string; conclure?: T };
    emettre: (texte: string) => void;
  };
  maxJetonsSecours?: number;                              // le plan gratuit limite les jetons par minute
  limiteMs?: number;                                      // l'application attend 70 s au plus
};

export async function genererJsonValide<T>(
  systeme: string, tours: Tour[], valider: (texte: string) => T | null, options: OptionsGeneration<T> = {},
): Promise<ResultatModele<T>> {
  const { prefere = () => true, decalageMs = 5_000, secoursApresMs = 7_000, attenteSecoursMs = 9_000, limiteMs = 35_000, maxJetonsSecours = 2_500,
    secours: avecSecours = true, pausesMs = [1_500], precis = false, schema, consigneLite, flux } = options;
  const debut = Date.now();
  const FILE = precis ? FILE_PRECISE : FILE_RAPIDE;
  const file = Deno.env.get('GEMINI_API_KEY') ? [...FILE, ...pausesMs.map(() => PRINCIPAL)] : [];
  let appels = 0;

  return await new Promise((resoudre) => {
    const arret = new AbortController();
    const minuteries: ReturnType<typeof setTimeout>[] = [];
    let pausesFaites = 0;
    let attend = false, reprises = 0;                         // pause avant de reprendre toute la file
    let fini = false, enCours = 0, prochain = 0;
    let secoursLance = !avecSecours || !Deno.env.get('IA_SECOURS_CLE') || estBloque('secours');
    let reserve: ResultatModele<T> | null = null;
    let reserveConforme = false;
    let relais: ReturnType<typeof setTimeout> | undefined;
    let montre: string | null = null;                         // modèle dont le texte est déjà à l'écran
    let dernierTexte = '', dernierSigne = 0;
    const ecrit = () => montre !== null || Date.now() - dernierSigne < 3_000;   // un modèle est en train d'écrire

    const terminer = (r: ResultatModele<T>) => {
      if (fini) return;
      fini = true;
      minuteries.forEach(clearTimeout);
      clearTimeout(relais);
      resoudre(r);
      arret.abort();                                      // annule les appels devenus inutiles
    };
    const plusTard = (f: () => void, ms: number) => { minuteries.push(setTimeout(f, Math.max(0, ms))); };
    // Plus rien à attendre : on rend la réserve, ou l'échec
    const verifierFin = () => {
      if (!fini && !attend && enCours === 0 && prochain >= file.length && secoursLance) terminer(reserve ?? { ok: false, appels });
    };

    const rendreReserve = () => { if (montre) plusTard(rendreReserve, 1_000); else terminer(reserve!); };
    const recevoir = (modele: string, partiel: string) => {
      if (fini) return;
      dernierSigne = Date.now();
      if (montre && montre !== modele) return;
      const { texte, conclure } = flux!.suivre(partiel);
      if (conclure) return terminer({ ok: true, valeur: conclure, modele, appels });
      if (!texte || texte === dernierTexte) return;
      montre = modele;
      dernierTexte = texte;
      flux!.emettre(texte);
    };

    const essayer = (modele: string, suite: () => void) => {
      const t0 = Date.now();
      enCours++;
      appels++;
      appelerModele(modele, systeme, tours, arret.signal, maxJetonsSecours, precis, schema, consigneLite,
        flux && modele !== 'secours' ? (t) => recevoir(modele, t) : undefined).catch(() => null).then((texte) => {
        enCours--;
        if (fini) return;
        const v = texte === null ? null : valider(texte);
        if (v === null) {
          if (montre === modele) {                            // réponse coupée après un début affiché : on l'efface
            montre = null;
            dernierTexte = '';
            flux!.emettre('');
            if (reserve && reserveConforme) return terminer(reserve);
          }
          if (texte !== null) console.error('ia sortie hors schéma', modele);
          suite();
          return verifierFin();
        }
        const secours = modele === 'secours';
        const r = { ok: true as const, valeur: v, modele, appels };
        const conforme = prefere(v);
        console.log('ia ok', modele, `${Date.now() - t0} ms`, `total ${Date.now() - debut} ms`, `${appels} appel(s)`, conforme ? '' : 'autre langue');
        const age = Date.now() - debut;
        if (montre === modele) return terminer(r);
        if (!montre && conforme && (!secours || age >= attenteSecoursMs)) return terminer(r);
        if (!reserve || (conforme && !reserveConforme)) {
          reserve = r;
          reserveConforme = conforme;
          plusTard(rendreReserve, conforme ? attenteSecoursMs - age : 5_000);
        }
        if (!conforme) suite();
        verifierFin();
      });
    };
    const lancerSecours = () => {
      if (fini || secoursLance) return;
      if (ecrit()) return plusTard(lancerSecours, 1_500);
      secoursLance = true;
      essayer('secours', lancerGemini);
    };
    const lancerGemini = () => {
      clearTimeout(relais);
      if (fini) return;
      if (enCours > 0 && ecrit()) { relais = setTimeout(lancerGemini, 1_500); return; }
      while (prochain < file.length && estBloque(file[prochain])) prochain++;
      if (prochain >= file.length) {
        // Sans secours : on reprend la file après une courte pause (saturation), ou à la fin de la limite par
        // minute la plus proche, plutôt que d'échouer tout de suite
        const d = Math.max(2_000, Math.min(...FILE.map((m) => Math.max(0, (bloques.get(m) ?? 0) - Date.now()))));
        if (!avecSecours && enCours === 0 && reprises < 4 && !reserve && file.length > 0 && Date.now() - debut + d + 6_000 < limiteMs) {
          reprises++;
          attend = true;
          relais = setTimeout(() => {
            attend = false;
            prochain = 0;
            lancerGemini();
            verifierFin();
          }, d + 200);
          return;
        }
        return lancerSecours();
      }
      // Nouvelle tentative du modèle principal : courte pause, la saturation est passagère
      const rang = prochain - FILE.length;
      if (rang >= pausesFaites) {
        pausesFaites = rang + 1;
        relais = setTimeout(lancerGemini, pausesMs[rang]);
        lancerSecours();                                  // tous les autres ont échoué : le secours part sans attendre
        return;
      }
      relais = setTimeout(lancerGemini, decalageMs);
      essayer(file[prochain++], lancerGemini);
    };
    const arreter = () => terminer(reserve ?? { ok: false, appels });
    plusTard(() => { if (montre) plusTard(arreter, 12_000); else arreter(); }, limiteMs);
    plusTard(lancerSecours, secoursApresMs);
    lancerGemini();
    verifierFin();
  });
}
