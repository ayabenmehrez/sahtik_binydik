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