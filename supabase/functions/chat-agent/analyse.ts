// Analyse multi-pharmacies (cahier client §9.7, étape 3). Code pur, testable avec Node.
// Entrée : lignes de la fonction SQL rechercher_pharmacies (une ligne par pharmacie × médicament,
// disponibilité en indication seulement, jamais de stock exact).

export type LigneRecherche = {
  pharmacie_id: string; nom: string; adresse: string | null;
  latitude: number | null; longitude: number | null; telephone: string | null;
  conventionnee_cnam: boolean | null; accepte_tpe: boolean | null; acces_pmr: boolean | null;
  distance_km: number; ouverte_maintenant: boolean;
  medicament_id: string; disponibilite: string; prix: number | null;
};

export type ProduitPharmacie = { medicament_id: string; disponibilite: string; prix: number | null };

export type PharmacieAnalyse = {
  id: string; nom: string; adresse: string | null; latitude: number | null; longitude: number | null;
  telephone: string | null; distance_km: number; ouverte: boolean;
  cnam: boolean; tpe: boolean; pmr: boolean;
  produits: ProduitPharmacie[];                // seulement les médicaments demandés présents (≠ indisponible)
  complete: boolean;
};

export type Analyse = {
  pharmacies: PharmacieAnalyse[];
  completes: string[];                                      // pharmacies qui ont TOUTE la liste, plus proches d'abord
  combinaison: { pharmacie_id: string; medicament_ids: string[] }[]; // répartition proposée si aucune n'a tout
  introuvables: string[];                                   // médicaments absents de toutes les pharmacies du rayon
};

const court = (x: unknown, n = 120) => (x === null || x === undefined ? null : String(x).slice(0, n));

export function analyserPharmacies(lignes: LigneRecherche[], medicamentIds: string[], max = 8): Analyse {
  const parPharmacie = new Map<string, PharmacieAnalyse>();
  for (const l of lignes) {
    let p = parPharmacie.get(l.pharmacie_id);
    if (!p) {
      p = {
        id: l.pharmacie_id, nom: court(l.nom, 80) ?? '', adresse: court(l.adresse),
        latitude: l.latitude, longitude: l.longitude, telephone: court(l.telephone, 30),
        distance_km: Number(l.distance_km), ouverte: l.ouverte_maintenant === true,
        cnam: l.conventionnee_cnam === true, tpe: l.accepte_tpe === true, pmr: l.acces_pmr === true,
        produits: [], complete: false,
      };
      parPharmacie.set(l.pharmacie_id, p);
    }
    if (l.disponibilite !== 'indisponible' && medicamentIds.includes(l.medicament_id)
        && !p.produits.some((x) => x.medicament_id === l.medicament_id)) {
      p.produits.push({
        medicament_id: l.medicament_id, disponibilite: l.disponibilite,
        prix: l.prix === null || l.prix === undefined ? null : Number(l.prix),
      });
    }
  }

  const avecStock = [...parPharmacie.values()].filter((p) => p.produits.length > 0);
  for (const p of avecStock) p.complete = medicamentIds.every((id) => p.produits.some((x) => x.medicament_id === id));
  const parDistance = (a: PharmacieAnalyse, b: PharmacieAnalyse) => a.distance_km - b.distance_km || a.nom.localeCompare(b.nom);

  const completes = avecStock.filter((p) => p.complete).sort(parDistance);
  const trouves = new Set(avecStock.flatMap((p) => p.produits.map((x) => x.medicament_id)));
  const introuvables = medicamentIds.filter((id) => !trouves.has(id));

  // Répartition gloutonne : à chaque étape, la pharmacie qui couvre le plus de médicaments restants
  // (la plus proche en cas d'égalité). Proposée seulement si aucune pharmacie n'a toute la liste.
  const combinaison: Analyse['combinaison'] = [];
  if (completes.length === 0) {
    const restants = new Set(medicamentIds.filter((id) => trouves.has(id)));
    const candidates = [...avecStock].sort(parDistance);
    while (restants.size > 0) {
      let meilleure: PharmacieAnalyse | null = null;
      let couverts: string[] = [];
      for (const p of candidates) {
        const c = p.produits.map((x) => x.medicament_id).filter((id) => restants.has(id));
        if (c.length > couverts.length) { meilleure = p; couverts = c; }
      }
      if (!meilleure) break;
      combinaison.push({ pharmacie_id: meilleure.id, medicament_ids: couverts });
      for (const id of couverts) restants.delete(id);
    }
  }

  // Ordre d'affichage : complètes, puis celles de la combinaison, puis les autres, plus proches d'abord
  const prioritaires = new Set([...completes.map((p) => p.id), ...combinaison.map((c) => c.pharmacie_id)]);
  const pharmacies = [
    ...completes,
    ...combinaison.map((c) => parPharmacie.get(c.pharmacie_id)!).filter((p) => !p.complete),
    ...avecStock.filter((p) => !prioritaires.has(p.id)).sort(parDistance),
  ].slice(0, max);

  return { pharmacies, completes: completes.map((p) => p.id), combinaison, introuvables };
}

// Une alternative générique (même DCI) ne doit contenir aucune substance déclarée allergène (§9.8)
export function contientAllergene(dci: string | null | undefined, allergies: string[]): boolean {
  if (!dci) return false;
  const norm = (s: string) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim();
  const d = norm(dci);
  return allergies.some((a) => {
    const x = norm(a);
    return x.length >= 3 && (d.includes(x) || x.includes(d));
  });
}
