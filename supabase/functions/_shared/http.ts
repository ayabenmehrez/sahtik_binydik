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