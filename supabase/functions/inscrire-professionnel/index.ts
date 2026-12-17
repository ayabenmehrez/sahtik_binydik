import { createClient } from "npm:@supabase/supabase-js@2";
import { verifierIdentite, normaliserCin } from "../_shared/verification_identite.ts";
import type { Saisie } from "../_shared/verification_identite.ts";

const ROLES = ["pharmacien", "medecin", "infirmier"];
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

async function hmacHex(message: string, key: string): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(key), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(message));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const texte = (v: unknown) => (typeof v === "string" ? v : "");

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json(405, { code: "methode_non_autorisee" });

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // L'utilisateur vient du jeton de session, jamais du corps de la requête
    const jeton = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth, error: errAuth } = await admin.auth.getUser(jeton);
    if (errAuth || !auth.user) return json(401, { code: "non_authentifie" });

    const b = await req.json().catch(() => null);
    if (!b || typeof b !== "object") return json(400, { code: "requete_invalide" });
    if (!ROLES.includes(b.role)) return json(400, { code: "role_invalide" });

    const d = b.diplome ?? {};
    const saisie: Saisie = {
      role: b.role,
      cin: texte(b.cin),
      nomCinAr: texte(b.nomCinAr), prenomCinAr: texte(b.prenomCinAr),
      nom: texte(b.nom), prenom: texte(b.prenom),
      diplome: {
        langue: d.langue === "ar" ? "ar" : "fr",
        intitule: texte(d.intitule),
        nom: texte(d.nom), prenom: texte(d.prenom),
      },
    };

    const code = verifierIdentite(saisie);
    if (code !== "ok") return json(422, { code });

    const cleHmac = Deno.env.get("CIN_HMAC_KEY");
    if (!cleHmac) return json(500, { code: "erreur_serveur" });
    const cinHash = await hmacHex(normaliserCin(saisie.cin), cleHmac);

    const date = /^\d{4}-\d{2}-\d{2}$/.test(texte(d.dateObtention)) ? d.dateObtention : null;

    const { data: resultat, error } = await admin.rpc("inscrire_professionnel", {
      p_user_id: auth.user.id,
      p_role: saisie.role,
      p_cin_hash: cinHash,
      p_nom: saisie.nom.trim(),
      p_prenom: saisie.prenom.trim(),
      p_nom_cin: saisie.nomCinAr.trim(),
      p_prenom_cin: saisie.prenomCinAr.trim(),
      p_diplome_langue: saisie.diplome.langue,
      p_intitule: saisie.diplome.intitule.trim(),
      p_etablissement: texte(d.etablissement).trim() || null,
      p_nom_extrait: saisie.diplome.nom.trim(),
      p_prenom_extrait: saisie.diplome.prenom.trim(),
      p_date_obtention: date,
    });
    if (error) {
      console.error(error.message);
      return json(500, { code: "erreur_serveur" });
    }
    if (resultat !== "ok") return json(409, { code: resultat });
    return json(200, { code: "ok" });
  } catch (e) {
    console.error(e);
    return json(500, { code: "erreur_serveur" });
  }
});