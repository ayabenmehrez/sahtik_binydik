import { createClient } from 'npm:@supabase/supabase-js@2';
import { messagePush } from './messages.ts';

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);
const secretWebhook = Deno.env.get('PUSH_WEBHOOK_SECRET') ?? '';

function egalConstante(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let ecart = 0;
  for (let i = 0; i < a.length; i++) ecart |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return ecart === 0;
}

function base64url(donnees: string | ArrayBuffer): string {
  const octets = typeof donnees === 'string'
    ? new TextEncoder().encode(donnees)
    : new Uint8Array(donnees);
  let s = '';
  for (const o of octets) s += String.fromCharCode(o);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

// Jeton d'accès Google (compte de service Firebase), mis en cache
// deno-lint-ignore no-explicit-any
let compte: any = null;
let cache: { jeton: string; expire: number } | null = null;

async function jetonGoogle(): Promise<string> {
  if (cache && cache.expire > Date.now() + 60_000) return cache.jeton;
  if (!compte) compte = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? '{}');
  const maintenant = Math.floor(Date.now() / 1000);
  const entete = base64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const charge = base64url(JSON.stringify({
    iss: compte.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: maintenant,
    exp: maintenant + 3600,
  }));
  const pem = String(compte.private_key).replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const cle = await crypto.subtle.importKey(
    'pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5', cle, new TextEncoder().encode(`${entete}.${charge}`),
  );
  const reponse = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${entete}.${charge}.${base64url(signature)}`,
    }),
  });
  if (!reponse.ok) throw new Error(`oauth ${reponse.status}`);
  const { access_token, expires_in } = await reponse.json();
  cache = { jeton: access_token, expire: Date.now() + expires_in * 1000 };
  return access_token;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('methode_non_autorisee', { status: 405 });
  if (!egalConstante(req.headers.get('x-webhook-secret') ?? '', secretWebhook)) {
    return new Response('non_autorise', { status: 401 });
  }

  const corps = await req.json().catch(() => null) as { notification_id?: string } | null;
  const id = corps?.notification_id;
  if (typeof id !== 'string') return new Response('requete_invalide', { status: 400 });

  const { data: notif } = await admin.from('notification')
    .select('id, destinataire_id, type, reference_type, reference_id, push_envoye_le')
    .eq('id', id).maybeSingle();
  if (!notif || notif.push_envoye_le) return new Response('ignore', { status: 200 });

  const { data: profil } = await admin.from('profiles')
    .select('langue, supprime_le').eq('id', notif.destinataire_id).maybeSingle();
  if (!profil || profil.supprime_le) return new Response('ignore', { status: 200 });

  const { data: appareils } = await admin.from('appareil_notification')
    .select('id, jeton').eq('profile_id', notif.destinataire_id).eq('actif', true);
  if (!appareils || appareils.length === 0) return new Response('aucun_appareil', { status: 200 });

  const texte = messagePush(notif.type, profil.langue);
  let jeton: string;
  try {
    jeton = await jetonGoogle();
  } catch (e) {
    console.error('jeton google', (e as Error).message);
    return new Response('firebase_indisponible', { status: 502 });
  }

  let envoyes = 0;
  for (const appareil of appareils) {
    const reponse = await fetch(
      `https://fcm.googleapis.com/v1/projects/${compte.project_id}/messages:send`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${jeton}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          message: {
            token: appareil.jeton, // accepte les anciens jetons et les nouveaux identifiants ; passer à « fid » quand il n'y aura plus d'anciens
            notification: { title: texte.titre, body: texte.corps },
            data: {
              type: notif.type,
              reference_type: notif.reference_type,
              reference_id: notif.reference_id,
              notification_id: notif.id,
            },
            android: { priority: 'HIGH' },
          },
        }),
      },
    );
    if (reponse.ok) {
      envoyes++;
    } else {
      const erreur = await reponse.json().catch(() => ({}));
      const code = JSON.stringify(erreur).includes('UNREGISTERED') || reponse.status === 404;
      if (code) {                                  // appareil désinstallé : on le désactive
        await admin.from('appareil_notification').update({ actif: false }).eq('id', appareil.id);
      } else {
        console.error('fcm', reponse.status);
      }
    }
  }
  if (envoyes > 0) {
    await admin.from('notification')
      .update({ push_envoye_le: new Date().toISOString() }).eq('id', notif.id);
  }
  return new Response(JSON.stringify({ envoyes }), { status: 200 });
});