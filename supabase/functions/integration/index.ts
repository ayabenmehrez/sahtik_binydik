import { createClient } from 'npm:@supabase/supabase-js@2';

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

function rep(statut: number, corps: unknown): Response {
  return new Response(JSON.stringify(corps), {
    status: statut,
    headers: { 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req) => {
  const segments = new URL(req.url).pathname.split('/').filter(Boolean);
  const route = segments.slice(segments.indexOf('integration') + 1).join('/');

  // 1. Authentification par clé d'API (jamais journalisée)
  const cle = req.headers.get('x-api-key')?.trim() ?? '';
  if (cle === '' || cle.length > 200) return rep(401, { code: 'cle_invalide' });
  const { data: pharmacieId, error: errCle } = await admin.rpc('verifier_cle_api', { p_cle: cle });
  if (errCle) {
    console.error('verifier_cle_api', errCle.message);
    return rep(500, { code: 'erreur_serveur' });
  }
  if (!pharmacieId) return rep(401, { code: 'cle_invalide' });

  // 2. Routes
  if (route === 'ping' && req.method === 'GET') return rep(200, { code: 'ok' });
  if (route !== 'ventes') return rep(404, { code: 'route_inconnue' });
  if (req.method !== 'POST') return rep(405, { code: 'methode_non_autorisee' });

  const texte = await req.text();
  if (texte.length > 200_000) return rep(413, { code: 'corps_trop_gros' });
  // deno-lint-ignore no-explicit-any
  let corps: any;
  try {
    corps = JSON.parse(texte);
  } catch {
    return rep(400, { code: 'json_invalide' });
  }

  // Un événement {event_id, code_barres, quantite} ou un lot {evenements: [...]} (100 au plus)
  const liste: unknown[] = Array.isArray(corps?.evenements) ? corps.evenements : [corps];
  if (liste.length < 1 || liste.length > 100) return rep(400, { code: 'lot_invalide', max: 100 });

  const resultats: Record<string, unknown>[] = [];
  for (const brut of liste) {
    // deno-lint-ignore no-explicit-any
    const ev = brut as any;
    if (typeof ev?.event_id !== 'string' || typeof ev?.code_barres !== 'string'
        || !Number.isInteger(ev?.quantite)) {
      resultats.push({
        event_id: typeof ev?.event_id === 'string' ? ev.event_id : null,
        code: 'evenement_invalide',
      });
      continue;
    }
    const contenu = JSON.stringify(ev).length <= 4000 ? ev : {};
    const { data, error } = await admin.rpc('integrer_vente_caisse', {
      p_pharmacie_id: pharmacieId,
      p_event_id: ev.event_id,
      p_code_barres: ev.code_barres,
      p_quantite: ev.quantite,
      p_contenu: contenu,
    });
    if (error) {
      console.error('integrer_vente_caisse', error.message);
      resultats.push({ event_id: ev.event_id, code: 'erreur_serveur' });
      continue;
    }
    resultats.push({ event_id: ev.event_id, ...(data as Record<string, unknown>) });
  }
  return rep(200, { code: 'ok', resultats });
});