// Lecture d'image (scan d'ordonnance), par ordre de préférence. Chaque modèle a son propre quota gratuit.
// Noms vérifiés dans la documentation Google le 2026-12-22 (gemini-3.5-flash et 3.7-flash sont remplacés).
export const MODELES_GEMINI = [
  'gemini-3.8-flash', 'gemini-helium', 'gemini-4-hydrogen', 'gemini-3.6-flash', 'gemini-3.5-flash-lite',
];
const MODELE = MODELES_GEMINI[0];

// deno-lint-ignore no-explicit-any
export async function appelerGemini(
  corps: Record<string, unknown>, modele: string = MODELE, delaiMs = 25_000, arret?: AbortSignal,
): Promise<{ ok: boolean; data?: any; statut: number; attendreMs?: number }> {
  const cle = Deno.env.get('GEMINI_API_KEY');
  if (!cle) {
    console.error('GEMINI_API_KEY manquante');
    return { ok: false, statut: 500 };
  }
  try {
    const reponse = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${modele}:generateContent`,
      {
        method: 'POST',
        headers: { 'x-goog-api-key': cle, 'Content-Type': 'application/json' },
        body: JSON.stringify(corps),
        signal: arret ? AbortSignal.any([arret, AbortSignal.timeout(delaiMs)]) : AbortSignal.timeout(delaiMs),
      },
    );
    if (!reponse.ok) {
      // 429 : Google indique la limite dépassée (par minute ou par jour) et le délai avant de réessayer
      const corpsErreur = reponse.status === 429 ? await reponse.text().catch(() => '') : '';
      const limite = corpsErreur.match(/"quotaId":\s*"([A-Za-z0-9_-]+)"/)?.[1] ?? '';
      const delai = Number(corpsErreur.match(/"retryDelay":\s*"(\d+)/)?.[1] ?? 0) * 1000;
      const attendreMs = reponse.status === 404 ? 3600_000        // modèle retiré : inutile de le rappeler
        : reponse.status !== 429 ? undefined
        : /PerDay/i.test(limite) ? 3600_000 : (delai > 0 ? delai + 500 : 20_000);
      console.error('gemini', modele, reponse.status, limite);     // jamais le contenu : données de santé
      return { ok: false, statut: reponse.status, attendreMs };
    }
    return { ok: true, data: await reponse.json(), statut: 200 };
  } catch (e) {
    if (arret?.aborted) return { ok: false, statut: -1 };           // une autre réponse est déjà arrivée
    console.error('gemini réseau', modele, (e as Error).name);
    return { ok: false, statut: 0 };
  }
}