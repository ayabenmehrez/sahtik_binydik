// deno-lint-ignore-file no-explicit-any
// IA Agent de l'espace Client (cahier client §9).
//
// Deux modes, même authentification (JWT client + consentement santé) :
//
// 1. mode "discussion" (par défaut) : { messages: [{role:"user"|"model", text}], position?: {latitude, longitude}, flux?: true }
//    flux: true → réponse en direct (text/event-stream), événements :
//      { type:"texte", texte } phrases déjà contrôlées, cumulées ("" = effacer) ; { type:"recherche" } ;
//      { type:"fin", reponse } même objet que sans flux. Urgence par règles, quota et refus : JSON immédiat.
//    a. détection d'urgence PAR RÈGLES sur le dernier message, avant tout appel au modèle
//       (réponse immédiate avec le 190, sans consommer de quota) ;
//    b. quota de 30 requêtes par jour (usage_ia) ;
//    c. modèle (Gemini, bascule vers le fournisseur secondaire) → sortie JSON validée par schema.ts ;
//    d. contrôle du texte (garde.ts : ni posologie, ni prix, ni nom), puis le serveur exécute lui-même
//       l'action choisie (recherche.ts, lecture seule, RLS) et ajoute au message le constat réel ;
//    e. si les deux fournisseurs échouent : { code: "mode_degrade" } (l'application propose la recherche directe).
//
// 2. mode "pharmacies" : { medicaments: [{id, nom?, dci?, sur_ordonnance?}], position, rayon_km?, allergies?: [..] }
//    Recherche multi-pharmacies d'une liste CONFIRMÉE par le client (après saisie ou scan d'ordonnance),
//    sans appel au modèle (pas de quota) : pharmacies complètes, répartition, introuvables,
//    alternatives génériques de même DCI sans substance allergène.
//
// Aucun identifiant du compte n'est envoyé au fournisseur d'IA ; aucun message n'est conservé.
import { corsHeaders, enFlux, json, lireCorps, proteger } from '../_shared/http.ts';
import { authentifierClient, consommerQuota, rendreQuota } from '../_shared/ia.ts';
import type { Tour } from '../_shared/fournisseurs_ia.ts';
import {
  detecterUrgence, MESSAGE_URGENCE, MESSAGE_URGENCE_SUICIDE,
} from '../_shared/urgence.ts';
import { parlerConversation, type Parler } from '../_shared/langue.ts';
import { repondre } from './pipeline.ts';
import { constater, court, executerAction, resumeAnnuaireEnCache, type Position } from './recherche.ts';
import { analyserPharmacies, contientAllergene, type LigneRecherche } from './analyse.ts';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const PLAFOND = { boites: 5, boites_ordonnance: 9, fenetre_jours: 90, reservations_par_jour: 3 };

const MSG_DEGRADE = {
  fr: "L'assistant est très sollicité en ce moment. Réessayez dans une minute. Vous pouvez utiliser la recherche directe de médicaments, de médecins et d'infirmiers. En cas d'urgence, appelez le 190.",
  tn: 'فمّا برشا ضغط على المساعد توّة. عاود جرّب بعد دقيقة. تنجم تستعمل البحث المباشر على الدواء والأطباء والفرملية. كان حاجة استعجالية كلّم 190.',
  az: "Fama barcha dhaght 3al assistant tawa. 3awed jarreb ba3d d9i9a. Tnajem testa3mel el recherche directe 3al dwe, el tobba wel infirmiers. Ken 7aja esti3jeliya, kallem 190.",
  ar: 'المساعد مشغول حاليًا. أعد المحاولة بعد دقيقة. يمكنك استعمال البحث المباشر عن الأدوية والأطباء والممرضين. في حالة الطوارئ اتصل بالرقم 190.',
};

function lirePosition(p: any): Position {
  const lat = Number(p?.latitude);
  const lon = Number(p?.longitude);
  return Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
    && !(lat === 0 && lon === 0) ? { lat, lon } : null;
}

function lireAllergies(a: any): string[] {
  if (!Array.isArray(a)) return [];
  return a.filter((x) => typeof x === 'string').map((x: string) => x.trim().slice(0, 60))
    .filter((x: string) => x.length >= 3).slice(0, 20);
}

// ---------- Mode discussion ----------

function reponseUrgence(categorie: string | null | undefined, parler: Parler, restant?: number): Response {
  const msg = categorie === 'idees_suicidaires' ? MESSAGE_URGENCE_SUICIDE : MESSAGE_URGENCE;
  return json(200, {
    code: 'ok', urgence: true, categorie, intention: 'urgence', parler, message: msg[parler],
    numeros: [{ numero: '190', libelle: 'SAMU' }, { numero: '198', libelle: 'Protection civile' }],
    resultats: null, mots_cles: [], ...(restant === undefined ? {} : { restant }),
  });
}

async function discussion(ctx: any, corps: any): Promise<Response> {
  let messages = (Array.isArray(corps.messages) ? corps.messages : []).slice(-20).map((m: any) => ({
    role: m?.role === 'model' ? 'model' : m?.role === 'user' ? 'user' : null,
    text: typeof m?.text === 'string' ? m.text.trim().slice(0, 2000) : '',
  }));
  if (messages.length === 0 || messages.some((m: any) => !m.role || !m.text)) return json(400, { code: 'requete_invalide' });
  while (messages.length > 0 && messages[0].role !== 'user') messages = messages.slice(1);
  if (messages.length === 0 || messages[messages.length - 1].role !== 'user') return json(400, { code: 'requete_invalide' });

  const dernier: string = messages[messages.length - 1].text;
  // Langue et écriture du client, fixées par règles : le modèle ne les choisit pas
  const parler = parlerConversation(messages.filter((m: any) => m.role === 'user').map((m: any) => m.text));
  const position = lirePosition(corps.position);
  const allergies = lireAllergies(corps.allergies);

  // a. Urgence par règles : avant le modèle et sans quota. Le modèle ne peut pas abaisser ce niveau.
  const u = detecterUrgence(dernier);
  if (u.urgence) return reponseUrgence(u.categorie, parler);

  // b. Quota
  const [quota, annuaire] = await Promise.all([consommerQuota(ctx.userId), resumeAnnuaireEnCache(ctx.sb)]);
  if (quota instanceof Response) return quota;

  if (corps.flux === true) {
    return enFlux(async (envoyer) => {
      const r = await comprendre(ctx, messages, parler, position, allergies, annuaire, quota.restant,
        (texte) => envoyer({ type: 'texte', texte }), () => envoyer({ type: 'recherche' }));
      envoyer({ type: 'fin', reponse: await r.json() });
    });
  }
  return await comprendre(ctx, messages, parler, position, allergies, annuaire, quota.restant);
}

async function comprendre(
  ctx: any, messages: any[], parler: Parler, position: Position, allergies: string[], annuaire: string, restant: number,
  surTexte?: (t: string) => void, surRecherche?: () => void,
): Promise<Response> {
  // c. Compréhension, puis réponse validée (pipeline.ts). Le modèle connaît l'état réel de l'annuaire.
  const r = await repondre(messages as Tour[], parler,
    `${annuaire}\nLocalisation du client : ${position ? 'connue' : 'non partagée'}.`, surTexte);
  if (r.type === 'urgence') return reponseUrgence(r.categorie, parler, restant);
  if (r.type === 'echec') {
    // Diagnostic sans secret : indique seulement si les fournisseurs sont configurés
    const diagnostic = !Deno.env.get('GEMINI_API_KEY') && !Deno.env.get('IA_SECOURS_CLE')
      ? 'aucune_cle_ia_configuree' : 'fournisseurs_ia_en_echec';
    console.error('mode dégradé', diagnostic);
    return json(200, { code: 'mode_degrade', diagnostic, message: MSG_DEGRADE[parler], parler, restant: await rendreQuota(ctx.userId, restant) });
  }
  const { sortie, retire } = r;
  if (retire) console.warn('garde : phrase retirée');     // jamais le contenu

  // Le modèle peut ÉLEVER le niveau d'alerte, jamais l'abaisser
  if (sortie.intention === 'urgence') {
    // Texte fixe et relu, jamais celui du modèle : le 190 y figure toujours
    return reponseUrgence('modele', parler, restant);
  }

  // d. Action en lecture seule
  if (sortie.action && sortie.action.type !== 'ouvrir_scanner') surRecherche?.();
  const resultats = await executerAction(ctx.sb, sortie.action, position, allergies);
  const constat = constater(resultats, parler);
  if (resultats) console.log('recherche', resultats.type, resultats.total ?? resultats.lignes?.length ?? '');

  return json(200, {
    code: 'ok', urgence: false, intention: sortie.intention, langue: sortie.langue, parler,
    message: constat ? `${sortie.message}\n\n${constat}` : sortie.message,
    reformulation: sortie.reformulation, question: sortie.question,
    points: sortie.points, signes_alerte: sortie.signes_alerte, reponses_rapides: sortie.reponses_rapides,
    resultats, mots_cles: sortie.mots_cles, restant,
  });
}

// ---------- Mode pharmacies (sans modèle) ----------

async function pharmacies(ctx: any, corps: any): Promise<Response> {
  const position = lirePosition(corps.position);
  if (!position) return json(400, { code: 'position_requise' });
  const allergies = lireAllergies(corps.allergies);
  const rayon = Math.min(Math.max(Number(corps.rayon_km) || 10, 1), 20);

  const demandes = (Array.isArray(corps.medicaments) ? corps.medicaments : [])
    .filter((m: any) => typeof m?.id === 'string' && UUID.test(m.id))
    .map((m: any) => ({ id: m.id as string, nom: court(m.nom), dci: court(m.dci), sur_ordonnance: m.sur_ordonnance === true }));
  const ids: string[] = [...new Set<string>(demandes.map((m: any) => m.id))];
  if (ids.length < 1 || ids.length > 10) return json(400, { code: 'medicaments_invalides' });

  const { data, error } = await ctx.sb.rpc('rechercher_pharmacies', {
    p_medicament_ids: ids, p_latitude: position.lat, p_longitude: position.lon, p_rayon_km: rayon,
  });
  if (error) {
    console.error('rechercher_pharmacies', error.message);
    return json(502, { code: 'recherche_indisponible' });
  }
  const analyse = analyserPharmacies((data ?? []) as LigneRecherche[], ids);

  // Alternatives génériques (même DCI) pour les médicaments introuvables, sans substance allergène
  const alternatives: any[] = [];
  const candidats: { pour: string; m: any }[] = [];
  const recherches = await Promise.all(analyse.introuvables.map(async (id: string) => {
    const d = demandes.find((x: any) => x.id === id);
    if (!d?.dci || d.dci.length < 3 || contientAllergene(d.dci, allergies)) return null;
    const { data: memes } = await ctx.sb.rpc('rechercher_medicaments', { p_texte: d.dci });
    return { id, d, memes };
  }));
  for (const x of recherches) {
    if (!x) continue;
    const { id, d, memes } = x;
    for (const m of (memes ?? [])) {
      if (m.id === id || ids.includes(m.id)) continue;
      if (String(m.dci ?? '').toLowerCase().trim() !== d.dci.toLowerCase().trim()) continue;
      if (contientAllergene(m.dci, allergies)) continue;
      if (candidats.filter((c) => c.pour === id).length >= 2) break;
      candidats.push({ pour: id, m });
    }
  }
  if (candidats.length > 0) {
    const altIds = candidats.slice(0, 10).map((c) => c.m.id);
    const { data: lignesAlt } = await ctx.sb.rpc('rechercher_pharmacies', {
      p_medicament_ids: altIds, p_latitude: position.lat, p_longitude: position.lon, p_rayon_km: rayon,
    });
    for (const c of candidats.slice(0, 10)) {
      const ph = ((lignesAlt ?? []) as LigneRecherche[])
        .filter((l) => l.medicament_id === c.m.id && l.disponibilite !== 'indisponible')
        .sort((a, b) => a.distance_km - b.distance_km).slice(0, 3)
        .map((l) => ({
          id: l.pharmacie_id, nom: court(l.nom), distance_km: l.distance_km, ouverte: l.ouverte_maintenant === true,
          disponibilite: l.disponibilite, prix: l.prix === null ? null : Number(l.prix),
        }));
      if (ph.length === 0) continue;
      alternatives.push({
        pour_medicament_id: c.pour,
        medicament: {
          id: c.m.id, nom: court(c.m.nom_commercial), dci: court(c.m.dci), dosage: court(c.m.dosage, 40),
          forme: court(c.m.forme, 40), sur_ordonnance: c.m.sur_ordonnance === true,
        },
        pharmacies: ph,
      });
    }
  }

  return json(200, {
    code: 'ok', type: 'pharmacies', rayon_km: rayon,
    medicaments: demandes.map((d: any) => ({ ...d, allergie_signalee: contientAllergene(d.dci, allergies) })),
    ...analyse, alternatives, plafond: PLAFOND,
    avertissement_generique: alternatives.length > 0
      ? 'Toute substitution par un générique doit être vérifiée auprès de votre pharmacien ou de votre médecin.' : null,
  });
}

Deno.serve(proteger(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json(405, { code: 'methode_non_autorisee' });

  const ctx = await authentifierClient(req);
  if (ctx instanceof Response) return ctx;

  const corps = (await lireCorps(req, 60_000)) as any;
  if (!corps || typeof corps !== 'object') return json(400, { code: 'requete_invalide' });

  if (corps.mode === 'pharmacies') return await pharmacies(ctx, corps);
  if (corps.mode === undefined || corps.mode === 'discussion') return await discussion(ctx, corps);
  return json(400, { code: 'mode_inconnu' });
}));
