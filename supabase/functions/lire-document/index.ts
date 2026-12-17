import { createClient } from 'npm:@supabase/supabase-js@2';
import { corsHeaders, json, lireCorps } from '../_shared/http.ts';

const url = Deno.env.get('SUPABASE_URL')!;
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
});

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json(405, { code: 'methode_non_autorisee' });

  const authorization = req.headers.get('Authorization') ?? '';
  if (!/^Bearer\s+\S+/i.test(authorization)) return json(401, { code: 'non_authentifie' });

  const corps = (await lireCorps(req)) as { document_id?: unknown } | null;
  const id = corps?.document_id;
  if (typeof id !== 'string' || !/^[0-9a-f-]{36}$/i.test(id)) {
    return json(400, { code: 'document_invalide' });
  }

  // Contrôle d'accès exécuté AVEC le jeton de l'utilisateur (auth.uid() = lui)
  const utilisateur = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  const { data, error } = await utilisateur.rpc('lire_document', { p_document_id: id });
  if (error) {
    const m = error.message ?? '';
    if (m.includes('acces_refuse')) return json(403, { code: 'acces_refuse' });
    if (m.includes('document_introuvable')) return json(404, { code: 'document_introuvable' });
    if (m.includes('non_authentifie') || error.code === 'PGRST301' || /jwt/i.test(m)) {
      return json(401, { code: 'non_authentifie' });
    }
    console.error('lire_document', m);
    return json(500, { code: 'erreur_serveur' });
  }

  const doc = data as { chemin: string; type_mime: string };
  const { data: lien, error: errLien } = await admin.storage
    .from('documents-patients')
    .createSignedUrl(doc.chemin, 60);
  if (errLien || !lien) {
    console.error('createSignedUrl', errLien?.message);
    return json(500, { code: 'lien_indisponible' });
  }
  return json(200, { code: 'ok', url: lien.signedUrl, type_mime: doc.type_mime, expire_dans_s: 60 });
});