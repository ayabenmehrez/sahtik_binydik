export const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

export function json(statut: number, corps: unknown): Response {
  return new Response(JSON.stringify(corps), {
    status: statut,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

// Réponse envoyée au fur et à mesure (text/event-stream) : une ligne « data: {...} » par événement
export function enFlux(produire: (envoyer: (evenement: unknown) => void) => Promise<void>): Response {
  const enc = new TextEncoder();
  let ouvert = true;
  const corps = new ReadableStream<Uint8Array>({
    async start(c) {
      const ecrire = (t: string) => {
        if (!ouvert) return;
        try { c.enqueue(enc.encode(t)); } catch { ouvert = false; }
      };
      const battement = setInterval(() => ecrire(': attente\n\n'), 10_000);   // garde la connexion ouverte
      ecrire(': debut\n\n');
      try {
        await produire((e) => ecrire(`data: ${JSON.stringify(e)}\n\n`));
      } catch (e) {
        console.error('erreur imprévue', (e as Error).name);
        ecrire(`data: ${JSON.stringify({ type: 'fin', reponse: { code: 'erreur_serveur' } })}\n\n`);
      } finally {
        clearInterval(battement);
        if (ouvert) try { c.close(); } catch { /* déjà fermé par le client */ }
      }
    },
    cancel() { ouvert = false; },
  });
  return new Response(corps, {
    headers: { ...corsHeaders, 'Content-Type': 'text/event-stream; charset=utf-8', 'Cache-Control': 'no-cache', 'X-Accel-Buffering': 'no' },
  });
}

// Erreur imprévue : réponse JSON avec les en-têtes CORS (sinon l'application web croit à une panne de réseau)
export function proteger(traiter: (req: Request) => Promise<Response>): (req: Request) => Promise<Response> {
  return async (req) => {
    try {
      return await traiter(req);
    } catch (e) {
      console.error('erreur imprévue', (e as Error).name);
      return json(500, { code: 'erreur_serveur' });
    }
  };
}

// Corps JSON limité en taille ; null si trop gros ou invalide
export async function lireCorps(req: Request, maxCaracteres = 100_000): Promise<unknown | null> {
  const texte = await req.text();
  if (texte.length > maxCaracteres) return null;
  try {
    return JSON.parse(texte);
  } catch {
    return null;
  }
}