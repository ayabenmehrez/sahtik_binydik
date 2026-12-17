// deno-lint-ignore-file no-explicit-any
import { corsHeaders, json, lireCorps } from '../_shared/http.ts';
import { authentifierClient, consommerQuota } from '../_shared/ia.ts';
import { appelerGemini } from '../_shared/gemini.ts';
import { DECLARATIONS, SYSTEME } from './consignes.ts';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const court = (x: unknown, n = 80) => String(x ?? '').slice(0, n);

type Position = { lat: number; lon: number } | null;
type Suggestion = { type: string; id: string; [cle: string]: unknown };

function distanceKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const r = (d: number) => (d * Math.PI) / 180;
  const a = Math.sin(r(lat2 - lat1) / 2) ** 2 +
    Math.cos(r(lat1)) * Math.cos(r(lat2)) * Math.sin(r(lon2 - lon1) / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(a));
}

function suggerer(liste: Suggestion[], s: Suggestion) {
  if (liste.length < 12 && !liste.some((x) => x.type === s.type && x.id === s.id)) liste.push(s);
}

// Outils en LECTURE SEULE, exécutés avec l'identité du client
async function executerOutil(
  nom: string, args: Record<string, unknown>,
  sb: any, position: Position, suggestions: Suggestion[],
): Promise<unknown> {
  try {
    if (nom === 'rechercher_medicaments') {
      const texte = court(args.texte, 100).trim();
      if (texte.length < 2) return { medicaments: [], note: 'texte_trop_court' };
      const { data, error } = await sb.rpc('rechercher_medicaments', { p_texte: texte });
      if (error) return { erreur: 'indisponible' };
      const liste = (data ?? []).slice(0, 8).map((m: any) => ({
        id: m.id, nom: court(m.nom_commercial), dci: court(m.dci), dosage: court(m.dosage, 40),
        forme: court(m.forme, 40), sur_ordonnance: m.sur_ordonnance === true,
      }));
      for (const m of liste.slice(0, 3)) suggerer(suggestions, { type: 'medicament', ...m });
      return { medicaments: liste };
    }

    if (nom === 'chercher_pharmacies') {
      const ids = Array.isArray(args.medicament_ids)
        ? args.medicament_ids.filter((x): x is string => typeof x === 'string' && UUID.test(x)).slice(0, 3)
        : [];
      if (ids.length === 0) return { erreur: 'medicament_ids_invalides' };
      if (!position) return { erreur: 'position_requise' };
      const rayon = Math.min(Math.max(Number(args.rayon_km) || 10, 1), 20);
      const { data, error } = await sb.rpc('rechercher_pharmacies', {
        p_medicament_ids: ids, p_latitude: position.lat, p_longitude: position.lon, p_rayon_km: rayon,
      });
      if (error) return { erreur: 'indisponible' };
      const parPharmacie = new Map<string, any>();
      for (const l of data ?? []) {
        const p = parPharmacie.get(l.pharmacie_id) ?? {
          id: l.pharmacie_id, nom: court(l.nom), adresse: court(l.adresse, 120),
          telephone: court(l.telephone, 30), distance_km: l.distance_km,
          ouverte: l.ouverte_maintenant === true, produits: [],
        };
        p.produits.push({ medicament_id: l.medicament_id, disponibilite: l.disponibilite, prix: l.prix });
        parPharmacie.set(l.pharmacie_id, p);
      }
      const pharmacies = [...parPharmacie.values()]
        .filter((p) => p.produits.some((x: any) => x.disponibilite !== 'indisponible'))
        .sort((a, b) => a.distance_km - b.distance_km).slice(0, 6);
      for (const p of pharmacies) suggerer(suggestions, { type: 'pharmacie', ...p });
      return pharmacies.length > 0
        ? { pharmacies }
        : { pharmacies: [], note: 'aucune_pharmacie_avec_stock_dans_le_rayon' };
    }

    if (nom === 'chercher_medecins') {
      let requete = sb.from('annuaire_medecins')
        .select('id, nom, prenom, specialite, adresse, latitude, longitude, conventionne_cnam, accepte_sans_rendez_vous')
        .limit(50);
      const specialite = court(args.specialite, 60).replace(/[%_\\,()]/g, '').trim();
      if (specialite) requete = requete.ilike('specialite', `%${specialite}%`);
      const { data, error } = await requete;
      if (error) return { erreur: 'indisponible' };
      const medecins = (data ?? []).map((m: any) => ({
        id: m.id, nom: court(m.nom), prenom: court(m.prenom), specialite: court(m.specialite),
        adresse: court(m.adresse, 120), conventionne_cnam: m.conventionne_cnam,
        accepte_sans_rendez_vous: m.accepte_sans_rendez_vous,
        distance_km: position && m.latitude != null && m.longitude != null
          ? Math.round(distanceKm(position.lat, position.lon, m.latitude, m.longitude) * 10) / 10 : null,
      })).sort((a: any, b: any) => (a.distance_km ?? 1e9) - (b.distance_km ?? 1e9)).slice(0, 6);
      for (const m of medecins) suggerer(suggestions, { type: 'medecin', ...m });
      return { medecins };
    }

    if (nom === 'chercher_infirmiers') {
      if (!position) return { erreur: 'position_requise' };
      const { data, error } = await sb.rpc('annuaire_infirmiers', {
        p_latitude: position.lat, p_longitude: position.lon,
      });
      if (error) return { erreur: 'indisponible' };
      const infirmiers = (data ?? [])
        .filter((i: any) => i.hors_zone === false)
        .sort((a: any, b: any) => (a.distance_km ?? 1e9) - (b.distance_km ?? 1e9)).slice(0, 6)
        .map((i: any) => ({
          id: i.id, nom: court(i.nom), prenom: court(i.prenom), distance_km: i.distance_km,
          conventionne_cnam: i.conventionne_cnam,
        }));
      for (const i of infirmiers) suggerer(suggestions, { type: 'infirmier', ...i });
      return infirmiers.length > 0 ? { infirmiers } : { infirmiers: [], note: 'aucun_infirmier_dans_la_zone' };
    }

    return { erreur: 'outil_inconnu' };
  } catch (e) {
    console.error('outil', nom, (e as Error).message);
    return { erreur: 'indisponible' };
  }
}

const MSG_INDISPONIBLE = {
  fr: "Je n'ai pas pu répondre à cette demande. Reformulez ou contactez un pharmacien ou un médecin. En cas d'urgence, appelez le 190.",
  ar: 'لم أتمكن من الإجابة على طلبك. أعد صياغته أو استشر صيدليًا أو طبيبًا. في حالة الطوارئ اتصل بالرقم 190.',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json(405, { code: 'methode_non_autorisee' });

  const ctx = await authentifierClient(req);
  if (ctx instanceof Response) return ctx;

  // Validation de la requête : 20 messages au plus, 2000 caractères chacun, le dernier vient de l'utilisateur
  const corps = (await lireCorps(req, 60_000)) as any;
  if (!corps || !Array.isArray(corps.messages)) return json(400, { code: 'requete_invalide' });
  let messages = corps.messages.slice(-20).map((m: any) => ({
    role: m?.role === 'model' ? 'model' : m?.role === 'user' ? 'user' : null,
    text: typeof m?.text === 'string' ? m.text.trim().slice(0, 2000) : '',
  }));
  if (messages.some((m: any) => !m.role || !m.text)) return json(400, { code: 'requete_invalide' });
  while (messages.length > 0 && messages[0].role !== 'user') messages = messages.slice(1);
  if (messages.length === 0 || messages[messages.length - 1].role !== 'user') {
    return json(400, { code: 'requete_invalide' });
  }
  const lat = Number(corps.position?.latitude);
  const lon = Number(corps.position?.longitude);
  const position: Position =
    Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
      ? { lat, lon } : null;

  const quota = await consommerQuota(ctx.userId);
  if (quota instanceof Response) return quota;

  const contents: any[] = messages.map((m: any) => ({ role: m.role, parts: [{ text: m.text }] }));
  const suggestions: Suggestion[] = [];
  let reponse = '';

  for (let tour = 0; tour < 5; tour++) {
    const r = await appelerGemini({
      systemInstruction: { parts: [{ text: SYSTEME }] },
      contents,
      tools: [{ functionDeclarations: DECLARATIONS }],
      generationConfig: { temperature: 0.3, maxOutputTokens: 1024 },
    });
    if (!r.ok) return json(502, { code: 'ia_indisponible' });

    const candidat = r.data?.candidates?.[0];
    const parties: any[] | undefined = candidat?.content?.parts;
    if (!parties) break;                                   // réponse bloquée ou vide

    const appels = parties.filter((p) => p.functionCall);
    if (appels.length === 0) {
      reponse = parties.filter((p) => typeof p.text === 'string' && !p.thought)
        .map((p) => p.text).join('').trim();
      break;
    }
    contents.push(candidat.content);                       // conservé tel quel (signatures de réflexion)
    const resultats: any[] = [];
    for (const p of appels) {
      const resultat = await executerOutil(
        p.functionCall.name, p.functionCall.args ?? {}, ctx.sb, position, suggestions,
      );
      resultats.push({
        functionResponse: {
          name: p.functionCall.name,
          ...(p.functionCall.id ? { id: p.functionCall.id } : {}),
          response: { result: resultat },
        },
      });
    }
    contents.push({ role: 'user', parts: resultats });
  }

  if (!reponse) reponse = MSG_INDISPONIBLE[ctx.langue];
  return json(200, {
    code: 'ok', reponse: reponse.slice(0, 2500), suggestions, restant: quota.restant,
  });
});