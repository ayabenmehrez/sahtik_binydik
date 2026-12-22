import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { json } from './http.ts';

const url = Deno.env.get('SUPABASE_URL')!;
const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
});

export type ContexteIA = { sb: SupabaseClient; userId: string; langue: 'fr' | 'ar' };

// Étape 1 : client authentifié, compte actif, consentement santé donné.
// Le client Supabase renvoyé agit AVEC le jeton de l'utilisateur (RLS et auth.uid() = lui).
export async function authentifierClient(req: Request): Promise<ContexteIA | Response> {
  const authorization = req.headers.get('Authorization') ?? '';
  const jeton = authorization.replace(/^Bearer\s+/i, '');
  if (!jeton) return json(401, { code: 'non_authentifie' });

  const { data: { user }, error } = await admin.auth.getUser(jeton);
  if (error || !user) return json(401, { code: 'non_authentifie' });

  const { data: profil } = await admin.from('profiles')
    .select('role, langue, consentement_sante_le, supprime_le')
    .eq('id', user.id).maybeSingle();
  if (!profil || profil.supprime_le || profil.role !== 'client') {
    return json(403, { code: 'reserve_aux_clients' });
  }
  if (!profil.consentement_sante_le) return json(403, { code: 'consentement_requis' });

  const sb = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  return { sb, userId: user.id, langue: profil.langue === 'ar' ? 'ar' : 'fr' };
}

// Étape 2 : une requête IA de plus aujourd'hui (30 par jour), une fois la requête validée
export async function consommerQuota(userId: string): Promise<{ restant: number } | Response> {
  const { data, error } = await admin.rpc('incrementer_usage_ia', { p_client_id: userId });
  if (error) {
    console.error('incrementer_usage_ia', error.message);
    return json(500, { code: 'erreur_serveur' });
  }
  const u = data as { code: string; limite?: number; restant?: number };
  if (u.code === 'limite_atteinte') return json(429, { code: 'limite_atteinte', limite: u.limite });
  if (u.code !== 'ok') return json(403, { code: u.code });
  return { restant: u.restant ?? 0 };
}

// Aucun modèle n'a répondu : la question n'est pas décomptée au client. Renvoie le nouveau nombre restant.
export async function rendreQuota(userId: string, restant: number): Promise<number> {
  try {
    const { data } = await admin.from('usage_ia').select('jour, nb_requetes').eq('client_id', userId)
      .order('jour', { ascending: false }).limit(1).maybeSingle();
    if (!data || data.nb_requetes < 1) return restant;
    // Condition sur l'ancienne valeur : une autre question envoyée en même temps n'est pas effacée
    const { data: maj, error } = await admin.from('usage_ia').update({ nb_requetes: data.nb_requetes - 1 })
      .eq('client_id', userId).eq('jour', data.jour).eq('nb_requetes', data.nb_requetes).select('jour');
    if (error) console.error('rendreQuota', error.message);
    return !error && maj?.length ? restant + 1 : restant;
  } catch {
    return restant;
  }
}
