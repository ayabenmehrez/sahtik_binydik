const MODELE = Deno.env.get('GEMINI_MODEL') ?? 'gemini-3.8-flash';

// deno-lint-ignore no-explicit-any
export async function appelerGemini(corps: Record<string, unknown>): Promise<{ ok: boolean; data?: any; statut: number }> {
  const cle = Deno.env.get('GEMINI_API_KEY');
  if (!cle) {
    console.error('GEMINI_API_KEY manquante');
    return { ok: false, statut: 500 };
  }
  try {
    const reponse = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${MODELE}:generateContent`,
      {
        method: 'POST',
        headers: { 'x-goog-api-key': cle, 'Content-Type': 'application/json' },
        body: JSON.stringify(corps),
        signal: AbortSignal.timeout(25_000),
      },
    );
    if (!reponse.ok) {
      console.error('gemini', reponse.status);             // jamais le contenu : données de santé
      return { ok: false, statut: reponse.status };
    }
    return { ok: true, data: await reponse.json(), statut: 200 };
  } catch (e) {
    console.error('gemini réseau', (e as Error).name);
    return { ok: false, statut: 0 };
  }
}