import { createClient } from 'npm:@supabase/supabase-js@2';
import { corsHeaders, json, lireCorps } from '../_shared/http.ts';

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json(405, { code: 'methode_non_autorisee' });

  // L'utilisateur est celui du jeton, jamais celui du corps de la requête
  const jeton = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!jeton) return json(401, { code: 'non_authentifie' });
  const { data: { user }, error: errUser } = await admin.auth.getUser(jeton);
  if (errUser || !user) return json(401, { code: 'non_authentifie' });

  // Confirmation explicite : l'application affiche un écran de confirmation avant
  const corps = (await lireCorps(req)) as { confirmation?: string } | null;
  if (!corps || corps.confirmation !== 'SUPPRIMER') {
    return json(400, { code: 'confirmation_requise' });
  }

  // 1. Anonymisation en base (refusée s'il reste des engagements en cours)
  const { data, error } = await admin.rpc('supprimer_compte', { p_user_id: user.id });
  if (error) {
    console.error('supprimer_compte', error.message);
    return json(500, { code: 'erreur_serveur' });
  }
  const res = data as { code: string; chemins_storage?: string[]; nb?: number };
  if (res.code !== 'ok') return json(409, res);

  // 2. Fichiers du dossier
  const chemins = res.chemins_storage ?? [];
  if (chemins.length > 0) {
    const { error: errStorage } = await admin.storage.from('documents-patients').remove(chemins);
    if (errStorage) console.error('suppression fichiers à refaire', errStorage.message, chemins);
  }

  // 3. Compte d'authentification (en dernier : en cas d'échec, on peut réessayer sans risque)
  const { error: errAuth } = await admin.auth.admin.deleteUser(user.id);
  if (errAuth) {
    console.error('deleteUser', errAuth.message);
    return json(500, { code: 'suppression_compte_echouee' });
  }
  return json(200, { code: 'ok' });
});