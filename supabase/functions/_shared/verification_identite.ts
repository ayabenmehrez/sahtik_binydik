// Vérification de cohérence CIN / diplôme (récapitulatif v13, annexe E).
// Module pur, sans dépendance : importé par l'Edge Function `inscrire-professionnel`.

export type Role = "pharmacien" | "medecin" | "infirmier";

export interface Saisie {
  role: Role;
  cin: string;                                  // 8 chiffres
  nomCinAr: string; prenomCinAr: string;        // tels qu'écrits sur la CIN (arabe)
  nom: string; prenom: string;                  // en lettres latines (affichés dans l'application)
  diplome: {
    langue: "ar" | "fr";
    intitule: string;                           // ligne qui nomme la profession
    nom: string; prenom: string;                // dans la langue du diplôme
  };
}

export type Code = "ok" | "cin_invalide" | "noms_differents" | "diplome_invalide";

const chiffresAscii = (s: string) =>
  s.replace(/[\u0660-\u0669\u06F0-\u06F9]/g, (c) => String(c.charCodeAt(0) & 0xf));

export const normaliserCin = (s: string) => chiffresAscii(s).replace(/[\s\u200E\u200F]/g, "");

export function normaliserArabe(s: string): string {
  return s.normalize("NFKC")
    .replace(/[\u064B-\u065F\u0670\u0640\u200C-\u200F\u202A-\u202E\u2066-\u2069]/g, "")
    .replace(/[أإآٱ]/g, "ا").replace(/ى/g, "ي").replace(/ة/g, "ه")
    .replace(/\s+/g, " ").trim();
}

export function normaliserLatin(s: string): string {
  return s.toLowerCase().replace(/ç/g, "s")
    .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z]+/g, " ").trim();
}

// Squelette consonantique commun aux deux écritures.
const AR: Record<string, string> = {
  "ب": "B", "پ": "B", "ت": "T", "ث": "T", "ط": "T", "ج": "J", "ح": "H", "ه": "H", "خ": "X",
  "د": "D", "ذ": "D", "ض": "D", "ظ": "D", "ر": "R", "ز": "Z", "س": "S", "ص": "S", "ش": "C",
  "غ": "G", "ف": "F", "ڤ": "F", "ق": "K", "ك": "K", "ڨ": "K", "ل": "L", "م": "M", "ن": "N",
};
const LA: Record<string, string> = {
  tch: "C", ch: "C", sh: "C", kh: "X", gh: "G", th: "T", dh: "D", dj: "J", ph: "F", ck: "K",
  b: "B", p: "B", t: "T", d: "D", j: "J", h: "H", r: "R", z: "Z", s: "S", f: "F", v: "F",
  c: "K", k: "K", q: "K", g: "K", x: "KS", l: "L", m: "M", n: "N",
};

const sansDoublons = (s: string) => s.replace(/(.)\1+/g, "$1");

function combiner(mots: string[][]): Set<string> {
  let res = [""];
  for (const options of mots) res = res.flatMap((r) => options.map((o) => r + o)).slice(0, 64);
  const out = new Set<string>();
  for (const r of res) {
    const s = sansDoublons(r);
    out.add(s);
    out.add(s.replace(/H$/, ""));               // h final souvent non transcrit
  }
  return out;
}

export function squelettesArabes(nom: string): Set<string> {
  // La ta marbuta finale est muette : on la retire avant la normalisation.
  const mots = normaliserArabe(nom.normalize("NFKC").replace(/ة/g, "")).split(" ");
  const sq = (m: string) => [...m].map((c) => AR[c] ?? "").join("");
  return combiner(mots.map((m) =>
    m.startsWith("ال") && m.length > 3 ? [sq(m), sq(m.slice(2))] : [sq(m)]));
}

export function squelettesLatins(nom: string): Set<string> {
  const mots = normaliserLatin(nom).split(" ");
  const sq = (m: string) =>
    (m.match(/tch|ch|sh|kh|gh|th|dh|dj|ph|ck|c(?=[eiy])|./g) ?? [])
      .map((t, i, a) => (t === "c" && /^[eiy]/.test(a[i + 1] ?? "") ? "S" : LA[t] ?? ""))
      .join("");
  return combiner(mots.map((m) => {
    if (/^(el|al)$/.test(m)) return [sq(m), ""];
    if (/^(el|al)./.test(m)) return [sq(m), sq(m.slice(2))];
    return [sq(m)];
  }));
}

const intersecte = (a: Set<string>, b: Set<string>) => [...a].some((x) => b.has(x));

export function nomsConcordent(s: Saisie): boolean {
  const champs = [s.nomCinAr, s.prenomCinAr, s.nom, s.prenom];
  if (champs.some((c) => !c.trim())) return false;
  if ([s.nomCinAr, s.prenomCinAr].some((c) => !/[\u0621-\u064A]/.test(c.normalize("NFKC")))) return false;
  if ([s.nom, s.prenom].some((c) => !normaliserLatin(c))) return false;

  // 1) CIN (arabe) <-> nom saisi en latin
  const nomAr = squelettesArabes(s.nomCinAr), prenomAr = squelettesArabes(s.prenomCinAr);
  if (nomAr.has("") && prenomAr.has("")) return false;
  if (!intersecte(nomAr, squelettesLatins(s.nom))) return false;
  if (!intersecte(prenomAr, squelettesLatins(s.prenom))) return false;

  // 2) diplôme <-> CIN (arabe) ou nom latin (français)
  const colle = (x: string) => x.replace(/ /g, "");
  const memeAr = (a: string, b: string) => colle(normaliserArabe(a)) === colle(normaliserArabe(b));
  const memeLa = (a: string, b: string) => colle(normaliserLatin(a)) === colle(normaliserLatin(b));
  const d = s.diplome;
  return d.langue === "ar"
    ? memeAr(d.nom, s.nomCinAr) && memeAr(d.prenom, s.prenomCinAr)
    : memeLa(d.nom, s.nom) && memeLa(d.prenom, s.prenom);
}

export function diplomeValide(role: Role, intitule: string): boolean {
  const ar = normaliserArabe(intitule), la = normaliserLatin(intitule);
  if (role === "pharmacien") return /صيدل/.test(ar) || la.includes("pharmaci");
  if (role === "infirmier") return /تمريض|ممرض/.test(ar) || la.includes("infirmi");
  if (/بيطر|اسنان/.test(ar) || /veterinaire|dentaire/.test(la)) return false;
  return /(^| )[وبل]?(ال|لل)?طب( |$)|طبيب/.test(ar) || la.includes("medecin");
}

export function verifierIdentite(s: Saisie): Code {
  if (!/^\d{8}$/.test(normaliserCin(s.cin))) return "cin_invalide";
  if (!nomsConcordent(s)) return "noms_differents";
  if (!diplomeValide(s.role, s.diplome.intitule)) return "diplome_invalide";
  return "ok";
}