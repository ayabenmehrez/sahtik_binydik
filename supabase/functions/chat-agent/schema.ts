// Schéma JSON STRICT de la sortie du modèle (cahier client §9.11, « Sorties validées »).
// Sont rejetées : intention inconnue, message vide, action non autorisée. Les écarts mineurs
// (clé en trop, spécialité hors liste, texte trop long) sont neutralisés sans être exécutés. Code pur (sans Deno) : testable avec Node.
//
// {
//   "intention": <INTENTIONS>,
//   "langue": "fr" | "ar",
//   "message": "texte affiché au client (1 à 1200 caractères)",
//   "reformulation": "besoin reformulé" | null,
//   "question": "question de précision" | null,
//   "action": null | <ACTION>,
//   "points": ["...", ...],            // 0 à 5 informations clés (puces), vocabulaire médical expliqué
//   "signes_alerte": ["...", ...],     // 0 à 5 signes qui doivent faire consulter rapidement
//   "reponses_rapides": ["...", ...],  // 0 à 3 réponses courtes proposées au client (boutons)
//   "mots_cles": ["...", ...]          // 0 à 6, conservés localement sur l'appareil (§9.10)
// }
// ACTION (outils en LECTURE SEULE uniquement) :
//   { "type": "chercher_medecins", "specialite": <SPECIALITES> | null, "sans_rendez_vous": boolean, "disponibilite": "aujourdhui" | "demain" | null }
//   { "type": "chercher_infirmiers", "type_soin": <TYPES_SOIN> | null }
//   { "type": "identifier_medicaments", "medicaments": [{ "nom": "...", "dci": "..." | null }] }   // 1 à 10
//   { "type": "chercher_pharmacies", "ouverte": boolean }             // pharmacies proches, ouvertes ou de garde
//   { "type": "informer_medicament", "medicaments": [...] }          // fiche du catalogue, sans recherche de stock
//   { "type": "consulter_suivi", "objet": <SUIVIS> }                 // éléments du client lui-même (RLS)
//   { "type": "ouvrir_scanner" }                                     // le client veut analyser une ordonnance

export const INTENTIONS = [
  'orientation_medicale', 'recherche_medecin', 'recherche_infirmier', 'demande_soin',
  'recherche_medicament', 'analyse_ordonnance', 'question_application', 'urgence', 'hors_sujet',
] as const;
export type Intention = typeof INTENTIONS[number];

// Noms exacts de la table specialite (migration recherche_client_et_reference)
export const SPECIALITES = [
  'Médecine générale', 'Cardiologie', 'Dermatologie', 'Pédiatrie', 'Gynécologie-obstétrique',
  'Ophtalmologie', 'ORL', 'Pneumologie', 'Gastro-entérologie', 'Endocrinologie', 'Neurologie',
  'Rhumatologie', 'Urologie', 'Psychiatrie', 'Orthopédie',
] as const;

// Noms exacts de la table type_soin (migration profiles_et_referentiels)
export const TYPES_SOIN = [
  'injection', 'prise de sang', 'pansement simple', 'pansement complexe', 'perfusion',
  'aide à la toilette', 'surveillance des constantes', 'glycémie et insuline',
  "ablation de fils ou d'agrafes", 'nébulisation', 'pose ou retrait de sonde',
  'soins post-opératoires', 'autre',
] as const;

export const SUIVIS = ['rendez_vous', 'reservations', 'soins', 'alertes'] as const;
export type Suivi = typeof SUIVIS[number];

export type Action =
  | { type: 'chercher_pharmacies'; ouverte: boolean }
  | { type: 'informer_medicament'; medicaments: { nom: string; dci: string | null }[] }
  | { type: 'consulter_suivi'; objet: Suivi }
  | { type: 'chercher_medecins'; specialite: string | null; sans_rendez_vous: boolean; disponibilite: 'aujourdhui' | 'demain' | null }
  | { type: 'chercher_infirmiers'; type_soin: string | null }
  | { type: 'identifier_medicaments'; medicaments: { nom: string; dci: string | null }[] }
  | { type: 'ouvrir_scanner' };

export type SortieAgent = {
  intention: Intention;
  langue: 'fr' | 'ar';
  message: string;
  reformulation: string | null;
  question: string | null;
  action: Action | null;
  points: string[];
  signes_alerte: string[];
  reponses_rapides: string[];
  mots_cles: string[];
};

// Même format, imposé à Gemini pendant l'écriture (responseSchema) : clés dans l'ordre, valeurs de listes exactes.
// La validation ci-dessous reste obligatoire.
const texte = (description: string, nullable = false) => ({ type: 'STRING', description, ...(nullable ? { nullable } : {}) });
const liste = (description: string, maxItems: number) => ({ type: 'ARRAY', description, maxItems, items: { type: 'STRING' } });
const CHAMPS = {
  traduction: texte('Le dernier message du client, traduit en FRANÇAIS, en lettres latines. Jamais recopié.'),
  analyse: texte('En français : qui, quelle partie du corps ou quel sujet, depuis quand, quelle demande ; spécialité indiquée.'),
  intention: { type: 'STRING', enum: [...INTENTIONS] },
  langue: { type: 'STRING', enum: ['fr', 'ar'] },
  message: texte('Réponse au client, dans la langue imposée.'),
  reformulation: texte('Besoin reformulé, dans la langue imposée.', true),
  question: texte('Une seule question utile, absente du message, dans la langue imposée.', true),
  action: {
    type: 'OBJECT', nullable: true, required: ['type'],
    properties: {
      type: { type: 'STRING', enum: ['chercher_medecins', 'chercher_infirmiers', 'chercher_pharmacies', 'identifier_medicaments', 'informer_medicament', 'consulter_suivi', 'ouvrir_scanner'], description: 'identifier_medicaments : le client veut trouver ou réserver le médicament. informer_medicament : il pose une question dessus.' },
      ouverte: { type: 'BOOLEAN', nullable: true, description: 'chercher_pharmacies : true si le client veut une pharmacie ouverte ou de garde maintenant.' },
      objet: { type: 'STRING', nullable: true, enum: [...SUIVIS], description: 'consulter_suivi seulement.' },
      specialite: { type: 'STRING', nullable: true, enum: [...SPECIALITES], description: 'Spécialité médicalement indiquée, même si aucun médecin n\'y est inscrit.' },
      sans_rendez_vous: { type: 'BOOLEAN', nullable: true },
      disponibilite: { type: 'STRING', nullable: true, enum: ['aujourdhui', 'demain'], description: 'Seulement si le client a demandé ce jour.' },
      type_soin: { type: 'STRING', nullable: true, enum: [...TYPES_SOIN] },
      medicaments: {
        type: 'ARRAY', nullable: true,
        items: { type: 'OBJECT', required: ['nom'], properties: { nom: { type: 'STRING' }, dci: { type: 'STRING', nullable: true } } },
      },
    },
  },
  points: liste('Informations utiles, dans la langue imposée.', 5),
  signes_alerte: liste('Signes de gravité propres à ce symptôme, dans la langue imposée.', 5),
  reponses_rapides: liste('Réponses possibles du client à ta question, dans la langue imposée.', 3),
  mots_cles: liste('Mots-clés non identifiants.', 6),
};
export const SCHEMA_GEMINI = {
  type: 'OBJECT', properties: CHAMPS, required: Object.keys(CHAMPS), propertyOrdering: Object.keys(CHAMPS),
};

// Liste de textes courts : éléments non textuels ou vides ignorés, longueurs bornées
function listeTextes(v: unknown, max: number, longueur: number): string[] {
  if (!Array.isArray(v)) return [];
  return v.filter((x): x is string => typeof x === 'string').map((x) => x.trim())
    .filter((x) => x.length > 0).map((x) => x.slice(0, longueur)).slice(0, max);
}

const cle = (s: string) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[’`]/g, "'").trim();

// Valeur d'une liste fermée, insensible à la casse et aux accents ; undefined si absente
function dansListe(v: unknown, liste: readonly string[]): string | undefined {
  if (typeof v !== 'string') return undefined;
  const k = cle(v);
  return liste.find((x) => cle(x) === k);
}

function texteOuNull(v: unknown, max: number): string | null | undefined {
  if (v === null || v === undefined) return null;
  if (typeof v !== 'string') return undefined;
  const t = v.trim();
  if (t.length === 0) return null;
  return t.slice(0, max);
}

function validerAction(a: unknown): Action | null | undefined {
  if (a === null || a === undefined) return null;
  if (typeof a !== 'object' || Array.isArray(a)) return undefined;
  const o = a as Record<string, unknown>;
  switch (o.type) {
    case 'chercher_medecins': {
      // Spécialité hors liste : recherche sans filtre (jamais une valeur libre envoyée à la base)
      const specialite = dansListe(o.specialite, SPECIALITES) ?? null;
      const disponibilite = o.disponibilite === 'aujourdhui' || o.disponibilite === 'demain' ? o.disponibilite : null;
      return { type: 'chercher_medecins', specialite, sans_rendez_vous: o.sans_rendez_vous === true, disponibilite };
    }
    case 'chercher_infirmiers': {
      const typeSoin = dansListe(o.type_soin, TYPES_SOIN) ?? null;
      return { type: 'chercher_infirmiers', type_soin: typeSoin };
    }
    case 'chercher_pharmacies':
      return { type: 'chercher_pharmacies', ouverte: o.ouverte === true };
    case 'consulter_suivi': {
      const objet = dansListe(o.objet, SUIVIS) as Suivi | undefined;
      return objet ? { type: 'consulter_suivi', objet } : null;
    }
    case 'informer_medicament':
    case 'identifier_medicaments': {
      // « medicaments » [{nom, dci}] ; une simple liste « noms » reste acceptée
      const liste = Array.isArray(o.medicaments) ? o.medicaments : o.noms;
      if (!Array.isArray(liste) || liste.length < 1 || liste.length > 10) return undefined;
      const medicaments: { nom: string; dci: string | null }[] = [];
      for (const x of liste) {
        const nom = typeof x === 'string' ? x : (x as Record<string, unknown> | null)?.nom;
        const dci = typeof x === 'string' ? null : (x as Record<string, unknown> | null)?.dci;
        if (typeof nom !== 'string') continue;
        const t = nom.trim().slice(0, 80);
        if (t.length < 2 || medicaments.some((m) => cle(m.nom) === cle(t))) continue;
        medicaments.push({ nom: t, dci: typeof dci === 'string' && dci.trim().length >= 3 ? dci.trim().slice(0, 80) : null });
      }
      if (medicaments.length === 0) return undefined;
      return { type: o.type, medicaments };
    }
    case 'ouvrir_scanner':
      return { type: 'ouvrir_scanner' };
    default:
      return undefined;                                   // action non autorisée
  }
}

// Renvoie la sortie validée, ou null si elle ne respecte pas le schéma
export function validerSortie(brut: unknown): SortieAgent | null {
  if (typeof brut !== 'object' || brut === null || Array.isArray(brut)) return null;
  const o = brut as Record<string, unknown>;
  // Les clés en trop sont ignorées (jamais exécutées) ; seules les clés connues sont lues.

  const intention = typeof o.intention === 'string' && (INTENTIONS as readonly string[]).includes(o.intention)
    ? o.intention as Intention : null;
  if (!intention) return null;

  if (typeof o.message !== 'string') return null;
  const message = o.message.trim();
  if (message.length < 1) return null;
  const langue: 'fr' | 'ar' = o.langue === 'ar' ? 'ar' : 'fr';
  const reformulation = texteOuNull(o.reformulation, 300) ?? null;
  const question = texteOuNull(o.question, 300) ?? null;

  const action = validerAction(o.action);
  if (action === undefined) return null;

  return {
    intention, langue, message: message.slice(0, 1200), reformulation, question, action,
    points: listeTextes(o.points, 5, 220),
    signes_alerte: listeTextes(o.signes_alerte, 5, 160),
    reponses_rapides: listeTextes(o.reponses_rapides, 3, 60),
    mots_cles: listeTextes(o.mots_cles, 6, 40),
  };
}

// Extrait un objet JSON d'un texte de modèle (tolère les balises ```json)
export function lireJson(texte: string): unknown {
  const t = (texte ?? '').trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '');
  try {
    return JSON.parse(t);
  } catch {
    return undefined;
  }
}
