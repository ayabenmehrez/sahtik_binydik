// deno-lint-ignore-file no-explicit-any
// Recherches en LECTURE SEULE de l'IA Agent dans la base (cahier client §9.4 à §9.8), exécutées avec
// l'identité du client (RLS), et « constat » : phrase calculée par le serveur à partir des lignes
// réellement trouvées. Le modèle n'écrit jamais un nombre, une distance ou une disponibilité.
// Code sans dépendance Deno : testable avec Node et une base simulée.
import { contientAllergene } from './analyse.ts';
import type { Action, Suivi } from './schema.ts';
import type { Parler } from '../_shared/langue.ts';

export type Position = { lat: number; lon: number } | null;

export const court = (x: unknown, n = 80) => (x === null || x === undefined ? null : String(x).slice(0, n));

const GENERALISTE = 'Médecine générale';
const DELAI_RDV_MS = 2 * 3600_000;                        // un rendez-vous se prend au moins 2 h à l'avance

export function distanceKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const r = (d: number) => (d * Math.PI) / 180;
  const a = Math.sin(r(lat2 - lat1) / 2) ** 2 +
    Math.cos(r(lat1)) * Math.cos(r(lat2)) * Math.sin(r(lon2 - lon1) / 2) ** 2;
  return Math.round(2 * 6371 * Math.asin(Math.sqrt(a)) * 10) / 10;
}

// Date AAAA-MM-JJ à Tunis, décalée de n jours (UTC+1 toute l'année, sans heure d'été)
export function jourTunis(n: number, maintenant = Date.now()): string {
  return new Date(maintenant + 3600_000 + n * 86_400_000).toISOString().slice(0, 10);
}

// ---------- Annuaire résumé, donné au modèle avant qu'il réponde ----------

// Même annuaire public pour tous les clients : relu au plus toutes les 5 minutes par instance
let annuaireLu: { texte: string; le: number } | null = null;
export async function resumeAnnuaireEnCache(sb: any): Promise<string> {
  if (annuaireLu && Date.now() - annuaireLu.le < 300_000) return annuaireLu.texte;
  const texte = await resumeAnnuaire(sb);
  if (texte) annuaireLu = { texte, le: Date.now() };
  return texte;
}

export async function resumeAnnuaire(sb: any): Promise<string> {
  const [{ data, error }, ph, inf] = await Promise.all([
    sb.from('annuaire_medecins').select('specialite').limit(1000),
    sb.from('pharmacies_publiques').select('id').limit(1000),
    sb.rpc('annuaire_infirmiers', { p_latitude: null, p_longitude: null }),
  ]);
  if (error || !data) return '';
  const autres = [
    ...(ph.error ? [] : [`Pharmacies inscrites : ${ph.data.length}.`]),
    ...(inf.error ? [] : [`Infirmiers à domicile inscrits : ${inf.data.length}.`]),
  ].join(' ');
  const n = new Map<string, number>();
  for (const m of data) if (m.specialite) n.set(m.specialite, (n.get(m.specialite) ?? 0) + 1);
  if (n.size === 0) return `Aucun médecin avec une spécialité renseignée n'est inscrit pour le moment. ${autres}`;
  return 'Médecins inscrits par spécialité : ' +
    [...n].sort((a, b) => b[1] - a[1]).map(([s, c]) => `${s} (${c})`).join(', ') +
    `. Toute autre spécialité : aucun inscrit. ${autres}`;
}

// ---------- Médecins (§9.5) ----------

async function prochainCreneau(sb: any, id: string, maintenant: number): Promise<string | null> {
  for (const jours of [[0, 1, 2], [3, 4, 5, 6]]) {
    const listes = await Promise.all(jours.map((j) =>
      sb.rpc('creneaux_disponibles', { p_medecin_id: id, p_date: jourTunis(j, maintenant) })));
    const debuts = listes.flatMap((r: any) => (r.error ? [] : r.data ?? [])).map((c: any) => String(c.debut))
      .filter((d: string) => Date.parse(d) >= maintenant + DELAI_RDV_MS)
      .sort((a: string, b: string) => Date.parse(a) - Date.parse(b));
    if (debuts.length > 0) return debuts[0];
  }
  return null;
}

async function chercherMedecins(
  sb: any, a: Extract<Action, { type: 'chercher_medecins' }>, position: Position, maintenant: number,
) {
  const lire = async (specialite: string | null, sansRdv: boolean) => {
    let q = sb.from('annuaire_medecins')
      .select('id, nom, prenom, telephone, whatsapp, avatar_url, specialite, adresse, latitude, longitude, conventionne_cnam, accepte_tpe, acces_pmr, accepte_sans_rendez_vous');
    if (specialite) q = q.eq('specialite', specialite);
    if (sansRdv) q = q.eq('accepte_sans_rendez_vous', true);
    const { data, error } = await q.limit(200);
    if (error) throw new Error(error.message);
    return data ?? [];
  };

  // Élargissement progressif, toujours signalé au client dans le constat
  let lignes = await lire(a.specialite, a.sans_rendez_vous);
  let elargi: 'sans_rendez_vous' | 'generaliste' | null = null;
  if (lignes.length === 0 && a.sans_rendez_vous) {
    lignes = await lire(a.specialite, false);
    if (lignes.length > 0) elargi = 'sans_rendez_vous';
  }
  if (lignes.length === 0 && a.specialite && a.specialite !== GENERALISTE) {
    lignes = await lire(GENERALISTE, false);
    if (lignes.length > 0) elargi = 'generaliste';
  }

  const medecins = lignes.map((m: any) => ({
    id: m.id, nom: court(m.nom), prenom: court(m.prenom), specialite: court(m.specialite),
    adresse: court(m.adresse, 160), telephone: court(m.telephone, 30), whatsapp: court(m.whatsapp, 30),
    avatar_url: court(m.avatar_url, 500), latitude: m.latitude, longitude: m.longitude,
    cnam: m.conventionne_cnam === true, tpe: m.accepte_tpe === true, pmr: m.acces_pmr === true,
    sans_rendez_vous: m.accepte_sans_rendez_vous === true,
    distance_km: position && m.latitude != null && m.longitude != null
      ? distanceKm(position.lat, position.lon, m.latitude, m.longitude) : null,
    prochain_creneau: null as string | null,
  })).sort((x: any, y: any) => (x.distance_km ?? 1e9) - (y.distance_km ?? 1e9)).slice(0, 8);

  // Vrais créneaux libres (7 jours) des médecins les plus proches
  await Promise.all(medecins.slice(0, 4).map(async (m: any) => {
    m.prochain_creneau = await prochainCreneau(sb, m.id, maintenant);
  }));
  if (a.disponibilite) {
    const t = (m: any) => (m.prochain_creneau ? Date.parse(m.prochain_creneau) : Infinity);
    medecins.sort((x: any, y: any) => (t(x) === t(y) ? 0 : t(x) - t(y)));
  }
  return {
    type: 'medecins', specialite: a.specialite, sans_rendez_vous: a.sans_rendez_vous,
    disponibilite: a.disponibilite, elargi, position_connue: !!position, total: lignes.length, medecins,
  };
}

// ---------- Infirmiers (§9.6) ----------

async function chercherInfirmiers(sb: any, a: Extract<Action, { type: 'chercher_infirmiers' }>, position: Position) {
  if (!position) return { type: 'position_requise', pour: 'chercher_infirmiers', type_soin: a.type_soin };
  const { data, error } = await sb.rpc('annuaire_infirmiers', { p_latitude: position.lat, p_longitude: position.lon });
  if (error) throw new Error(error.message);
  let liste: any[] = data ?? [];

  // Seuls les infirmiers qui acceptent le soin demandé peuvent être choisis (§8.4 B)
  if (a.type_soin) {
    const { data: ts, error: e1 } = await sb.from('type_soin').select('id').eq('nom', a.type_soin).maybeSingle();
    if (e1) throw new Error(e1.message);
    if (ts?.id) {
      const { data: its, error: e2 } = await sb.from('infirmier_type_soin').select('infirmier_id').eq('type_soin_id', ts.id);
      if (e2) throw new Error(e2.message);
      const ok = new Set((its ?? []).map((x: any) => x.infirmier_id));
      liste = liste.filter((i) => ok.has(i.id));
    }
  }
  const infirmiers = [...liste]
    .sort((x, y) => Number(x.hors_zone === true) - Number(y.hors_zone === true)
      || (x.distance_km ?? 1e9) - (y.distance_km ?? 1e9))
    .slice(0, 8)
    .map((i) => ({
      id: i.id, nom: court(i.nom), prenom: court(i.prenom), telephone: court(i.telephone, 30),
      whatsapp: court(i.whatsapp, 30), avatar_url: court(i.avatar_url, 500),
      cnam: i.conventionne_cnam === true, tpe: i.accepte_tpe === true,
      distance_km: i.distance_km, hors_zone: i.hors_zone === true,
    }));
  const dansZone = liste.filter((i) => i.hors_zone !== true).length;
  return {
    type: 'infirmiers', type_soin: a.type_soin, infirmiers, total: liste.length, dans_zone: dansZone,
    // Le mode diffusion ne cible que les infirmiers dont la zone couvre l'adresse (§8.4 A)
    diffusion_possible: dansZone > 0,
  };
}

// ---------- Médicaments (§9.7, étape 1) ----------

const sansDosage = (s: string) =>
  s.replace(/\d+([.,]\d+)?\s*(mg|g|µg|mcg|ml|ui|%)(?![a-z])/gi, ' ').replace(/\s+/g, ' ').trim();

// Dosage en mg (1 g = 1000 mg) ; null si absent ou dans une autre unité
export function dosageMg(s: unknown): number | null {
  const m = String(s ?? '').match(/(\d+(?:[.,]\d+)?)\s*(mg|g|µg|mcg)(?![a-z])/i);
  if (!m) return null;
  const n = Number(m[1].replace(',', '.'));
  const u = m[2].toLowerCase();
  return u === 'g' ? n * 1000 : u === 'mg' ? n : n / 1000;
}

// Utilisé aussi par le scan d'ordonnance (scan-prescription). « dosage » : dosage lu ou écrit par le client.
export async function identifierMedicaments(
  sb: any, demandes: { nom: string; dci: string | null; dosage?: string | null }[], allergies: string[],
) {
  const chercher = async (texte: string) => {
    if (texte.length < 2) return [];
    const { data, error } = await sb.rpc('rechercher_medicaments', { p_texte: texte });
    if (error) throw new Error(error.message);
    return data ?? [];
  };
  const lignes = await Promise.all(demandes.map(async ({ nom, dci, dosage }) => {
    let trouves = await chercher(nom);
    if (trouves.length === 0 && sansDosage(nom) !== nom) trouves = await chercher(sansDosage(nom));
    // Marque absente du catalogue (ex. Doliprane) : produits de même substance active (DCI),
    // sans aucune substance à laquelle le client est allergique (§9.8)
    let parSubstance = false;
    if (trouves.length === 0 && dci) {
      trouves = (await chercher(dci)).filter((m: any) => !contientAllergene(m.dci, allergies));
      parSubstance = trouves.length > 0;
    }
    // Le bon dosage d'abord ; s'il n'existe pas au catalogue, l'application ne présélectionne rien
    const voulu = dosageMg(dosage) ?? dosageMg(nom);
    const mg = (m: any) => dosageMg(m.dosage) ?? dosageMg(m.nom_commercial);
    if (voulu !== null) trouves = [...trouves].sort((x: any, y: any) => Number(mg(y) === voulu) - Number(mg(x) === voulu));
    return {
      lu: nom, dci_recherchee: parSubstance ? dci : null, par_substance: parSubstance,
      dosage_a_verifier: voulu !== null && trouves.length > 0 && mg(trouves[0]) !== voulu,
      correspondances: trouves.slice(0, 4).map((m: any) => ({
        id: m.id, nom: court(m.nom_commercial), dci: court(m.dci), dosage: court(m.dosage, 40),
        forme: court(m.forme, 40), sur_ordonnance: m.sur_ordonnance === true,
        allergie_signalee: contientAllergene(m.dci, allergies),
      })),
    };
  }));
  return { type: 'medicaments_a_confirmer', lignes };
}

// ---------- Pharmacies proches, ouvertes ou de garde ----------

async function chercherPharmacies(sb: any, a: Extract<Action, { type: 'chercher_pharmacies' }>, position: Position, maintenant: number) {
  if (!position) return { type: 'position_requise', pour: 'chercher_pharmacies' };
  const local = new Date(maintenant + 3600_000);           // heure de Tunis
  const jour = local.getUTCDay() || 7;                     // 1 = lundi … 7 = dimanche
  const heure = local.toISOString().slice(11, 19);
  const [ph, ho, ga] = await Promise.all([
    sb.from('pharmacies_publiques').select('id, nom, adresse, latitude, longitude, telephone, conventionnee_cnam').limit(1000),
    sb.from('horaire_pharmacie').select('pharmacie_id, heure_debut, heure_fin, ferme').eq('jour', jour).limit(1000),
    sb.from('garde_pharmacie').select('pharmacie_id, debut, fin').gte('fin', new Date(maintenant).toISOString()).limit(1000),
  ]);
  for (const r of [ph, ho, ga]) if (r.error) throw new Error(r.error.message);
  const garde = new Set(ga.data.filter((g: any) => Date.parse(g.debut) <= maintenant && maintenant < Date.parse(g.fin)).map((g: any) => g.pharmacie_id));
  const enHoraire = new Set(ho.data.filter((h: any) => !h.ferme && h.heure_debut <= heure && heure < h.heure_fin).map((h: any) => h.pharmacie_id));
  const toutes = ph.data.filter((p: any) => p.latitude != null && p.longitude != null).map((p: any) => ({
    id: p.id, nom: court(p.nom), adresse: court(p.adresse, 160), telephone: court(p.telephone, 30),
    latitude: p.latitude, longitude: p.longitude, cnam: p.conventionnee_cnam === true,
    distance_km: distanceKm(position.lat, position.lon, p.latitude, p.longitude),
    garde: garde.has(p.id), ouverte: garde.has(p.id) || enHoraire.has(p.id),
  })).sort((x: any, y: any) => x.distance_km - y.distance_km);
  const ouvertes = toutes.filter((p: any) => p.ouverte);
  const liste = a.ouverte && ouvertes.length > 0 ? ouvertes : toutes;
  return { type: 'pharmacies_proches', ouverte: a.ouverte, total: toutes.length, ouvertes: ouvertes.length, pharmacies: liste.slice(0, 8) };
}

// ---------- Suivi du client (ses propres données, avec son identité) ----------

const SUIVI: Record<Suivi, { rpc: string; actifs: string[]; date: string }> = {
  rendez_vous: { rpc: 'lire_mes_rendez_vous', actifs: ['en_attente', 'confirme', 'contre_propose'], date: 'debut' },
  reservations: { rpc: 'lire_mes_reservations', actifs: ['en_attente', 'confirmee'], date: 'retrait_limite_le' },
  soins: { rpc: 'lire_mes_demandes_soin', actifs: ['en_attente', 'acceptee'], date: 'date_souhaitee' },
  alertes: { rpc: 'lire_mes_alertes_retour_stock', actifs: ['active'], date: 'expire_le' },
};

async function consulterSuivi(sb: any, objet: Suivi, maintenant: number) {
  const S = SUIVI[objet];
  const { data, error } = await sb.rpc(S.rpc);
  if (error) throw new Error(error.message);
  let actifs = ((data ?? []) as any[]).filter((x) => S.actifs.includes(x.statut));
  if (objet === 'rendez_vous') {
    actifs = actifs.filter((x) => Date.parse(x.fin ?? x.debut) >= maintenant).sort((x, y) => Date.parse(x.debut) - Date.parse(y.debut));
  }
  const nom = (p: any) => court([p?.prenom, p?.nom].filter(Boolean).join(' '));
  const elements = actifs.slice(0, 5).map((x) => ({
    id: x.id, statut: x.statut, date: x[S.date] ?? null,
    titre: objet === 'rendez_vous' ? `Dr ${nom(x.medecin)}` : objet === 'reservations' ? court(x.pharmacie?.nom)
      : objet === 'soins' ? court((x.soins ?? []).join(', '), 160) || 'Soin à domicile' : court([x.medicament?.nom, x.medicament?.dosage].filter(Boolean).join(' ')),
    detail: objet === 'rendez_vous' ? court([x.medecin?.specialite, x.medecin?.adresse].filter(Boolean).join(' · '), 160)
      : objet === 'reservations' ? court((x.lignes ?? []).map((l: any) => `${l.nom} × ${l.quantite}`).join(', '), 160)
      : objet === 'soins' ? nom(x.infirmier) || null : null,
    telephone: court(x.medecin?.telephone ?? x.pharmacie?.telephone, 30),
  }));
  return { type: 'suivi', objet, total: actifs.length, elements };
}

export async function executerAction(
  sb: any, action: Action | null, position: Position, allergies: string[], maintenant = Date.now(),
): Promise<any> {
  if (!action) return null;
  try {
    switch (action.type) {
      case 'chercher_medecins': return await chercherMedecins(sb, action, position, maintenant);
      case 'chercher_infirmiers': return await chercherInfirmiers(sb, action, position);
      case 'identifier_medicaments': return await identifierMedicaments(sb, action.medicaments, allergies);
      case 'informer_medicament': {
        const r = await identifierMedicaments(sb, action.medicaments.map((m) => ({ nom: m.nom, dci: null })), allergies);
        return { ...r, type: 'fiche_medicament',
          lignes: r.lignes.map((l: any, i: number) => ({ ...l, allergie: contientAllergene(action.medicaments[i].dci, allergies) || l.correspondances[0]?.allergie_signalee === true })) };
      }
      case 'chercher_pharmacies': return await chercherPharmacies(sb, action, position, maintenant);
      case 'consulter_suivi': return await consulterSuivi(sb, action.objet, maintenant);
      case 'ouvrir_scanner': return { type: 'ouvrir_scanner' };
    }
  } catch (e) {
    console.error('action', action.type, (e as Error).message);
    return { type: 'erreur', code: 'indisponible' };
  }
}

// ---------- Constat ----------

type Textes = {
  erreur: string;
  aucunMedecin: (s: string | null) => string;
  generaliste: (s: string, n: number) => string;
  pasSansRdv: string;
  medecins: (n: number, s: string | null) => string;
  distance: (km: number) => string;
  localisation: string;
  dateIndisponible: string;
  creneau: (quand: string) => string;
  pasDeCreneau: string;
  quand: (jour: 'aujourdhui' | 'demain' | null, date: string, heure: string) => string;
  aucunInfirmier: (soin: string) => string;
  infirmiersHorsZone: (n: number, soin: string) => string;
  infirmiers: (n: number, soin: string) => string;
  horsCatalogue: (nom: string) => string;
  memeSubstance: (nom: string, dci: string) => string;
  allergie: (nom: string) => string;
  confirmer: string;
  fiche: (produit: string, dci: string, forme: string, ordonnance: boolean) => string;
  aucunePharmacie: string;
  pharmacies: (n: number, ouvertes: number) => string;
  pharmaciesFermees: (n: number) => string;
  suiviVide: (o: Suivi) => string;
  suivi: (o: Suivi, n: number) => string;
  prochain: (quand: string, attente: boolean) => string;
};

const virgule = (d: number) => String(d).replace('.', ',');
const pl = (n: number, un: string, plusieurs: string) => (n > 1 ? plusieurs : un);

const TEXTES: Record<Parler, Textes> = {
  fr: {
    erreur: "La recherche dans l'annuaire n'a pas abouti. Réessayez dans un instant.",
    aucunMedecin: (s) => `Aucun médecin${s ? ` en ${s}` : ''} n'est inscrit dans l'application pour le moment.`,
    generaliste: (s, n) => `Aucun médecin en ${s} n'est encore inscrit. Un généraliste peut vous examiner et vous adresser à un spécialiste : ${n} ${pl(n, 'inscrit', 'inscrits')}.`,
    pasSansRdv: 'Aucun ne reçoit sans rendez-vous.',
    medecins: (n, s) => `J'ai trouvé ${n} ${pl(n, 'médecin inscrit', 'médecins inscrits')}${s ? ` en ${s}` : ''}.`,
    distance: (d) => `Le plus proche est à ${virgule(d)} km.`,
    localisation: 'Activez la localisation pour les classer par distance.',
    dateIndisponible: 'Aucun créneau libre à la date demandée.',
    creneau: (q) => `Premier créneau libre : ${q}.`,
    pasDeCreneau: 'Aucun créneau en ligne trouvé sur 7 jours : contactez directement le cabinet.',
    quand: (j, d, h) => `${j === 'aujourdhui' ? "aujourd'hui" : j === 'demain' ? 'demain' : `le ${d}`} à ${h}`,
    aucunInfirmier: (s) => `Aucun infirmier inscrit ne propose ce soin pour le moment${s && ` (${s})`}.`,
    infirmiersHorsZone: (n, s) => `${n} ${pl(n, 'infirmier trouvé', 'infirmiers trouvés')}${s && ` pour « ${s} »`}, mais aucun ne couvre votre zone. Vous pouvez en choisir un, s'il accepte de se déplacer.`,
    infirmiers: (n, s) => `${n} ${pl(n, 'infirmier couvre', 'infirmiers couvrent')} votre zone${s && ` pour « ${s} »`}.`,
    horsCatalogue: (m) => `« ${m} » n'est pas dans le catalogue de l'application.`,
    memeSubstance: (m, d) => `« ${m} » n'est pas au catalogue sous ce nom ; voici les produits de même substance active (${d}). Faites vérifier toute substitution par votre pharmacien.`,
    allergie: (m) => `Attention : « ${m} » contient une substance déclarée dans vos allergies. Ne le prenez pas sans avis médical.`,
    confirmer: 'Confirmez la liste pour lancer la recherche en pharmacie.',
    fiche: (p, d, f, o) => `Dans le catalogue de l'application : ${p} (${d})${f && `, ${f}`}, ${o ? 'délivré sur ordonnance' : 'délivré sans ordonnance'}.`,
    aucunePharmacie: "Aucune pharmacie n'est inscrite dans l'application pour le moment.",
    pharmacies: (n, o) => `${n} ${pl(n, 'pharmacie inscrite', 'pharmacies inscrites')}, dont ${o} ${pl(o, 'ouverte', 'ouvertes')} maintenant.`,
    pharmaciesFermees: (n) => `Aucune pharmacie inscrite n'est ouverte ni de garde en ce moment, selon les horaires publiés (${n} ${pl(n, 'inscrite', 'inscrites')}).`,
    suiviVide: (o) => ({ rendez_vous: "Vous n'avez aucun rendez-vous à venir.", reservations: "Vous n'avez aucune réservation en cours.", soins: "Vous n'avez aucune demande de soin en cours.", alertes: "Vous n'avez aucune alerte de retour en stock active." })[o],
    suivi: (o, n) => `Vous avez ${n} ${({ rendez_vous: 'rendez-vous à venir', reservations: pl(n, 'réservation en cours', 'réservations en cours'), soins: pl(n, 'demande de soin en cours', 'demandes de soin en cours'), alertes: pl(n, 'alerte active', 'alertes actives') })[o]}.`,
    prochain: (q, a) => `Le prochain est ${q}${a ? ', en attente de confirmation' : ''}.`,
  },
  ar: {
    erreur: 'تعذّر البحث في قاعدة البيانات الآن. أعد المحاولة بعد قليل.',
    aucunMedecin: (s) => `لا يوجد حاليًا أي طبيب مسجّل في التطبيق${s ? ` في اختصاص ${s}` : ''}.`,
    generaliste: (s, n) => `لا يوجد حاليًا طبيب مسجّل في اختصاص ${s}. يمكن لطبيب عام أن يفحصك ويوجّهك (العدد: ${n}).`,
    pasSansRdv: 'لا يوجد طبيب يستقبل بدون موعد.',
    medecins: (n, s) => `عدد الأطباء المسجّلين${s ? ` في اختصاص ${s}` : ''}: ${n}.`,
    distance: (d) => `الأقرب على بعد ${d} كم.`,
    localisation: 'فعّل تحديد الموقع لترتيبهم حسب المسافة.',
    dateIndisponible: 'لا يوجد موعد شاغر في التاريخ المطلوب.',
    creneau: (q) => `أول موعد شاغر: ${q}.`,
    pasDeCreneau: 'لا توجد مواعيد شاغرة منشورة خلال 7 أيام: اتصل بالعيادة مباشرة.',
    quand: (j, d, h) => `${j === 'aujourdhui' ? 'اليوم' : j === 'demain' ? 'غدًا' : `يوم ${d}`} على الساعة ${h}`,
    aucunInfirmier: (s) => `لا يوجد حاليًا ممرض مسجّل يقدّم هذه الخدمة${s && ` (${s})`}.`,
    infirmiersHorsZone: (n, s) => `عدد الممرضين${s && ` (${s})`}: ${n}، لكن لا أحد منهم يغطي منطقتك. يمكنك اختيار ممرض معيّن إن قبل التنقل.`,
    infirmiers: (n, s) => `عدد الممرضين الذين يغطّون منطقتك${s && ` (${s})`}: ${n}.`,
    horsCatalogue: (m) => `« ${m} » غير موجود في دليل الأدوية بالتطبيق.`,
    memeSubstance: (m, d) => `« ${m} » غير موجود بهذا الاسم؛ هذه أدوية بنفس المادة الفعّالة (${d}). استشر الصيدلي قبل أي استبدال.`,
    allergie: (m) => `تنبيه: « ${m} » يحتوي على مادة مصرّح بحساسيتك لها. لا تستعمله قبل استشارة طبيب أو صيدلي.`,
    confirmer: 'أكّد القائمة لأبحث عنها في الصيدليات.',
    fiche: (p, d, f, o) => `في دليل الأدوية بالتطبيق: ${p} (${d})${f && `، ${f}`}، ${o ? 'يُصرف بوصفة طبية' : 'يُصرف بدون وصفة'}.`,
    aucunePharmacie: 'لا توجد حاليًا أي صيدلية مسجّلة في التطبيق.',
    pharmacies: (n, o) => `عدد الصيدليات المسجّلة: ${n}، المفتوحة الآن: ${o}.`,
    pharmaciesFermees: (n) => `لا توجد الآن صيدلية مسجّلة مفتوحة أو مناوبة حسب الأوقات المنشورة (عدد المسجّلة: ${n}).`,
    suiviVide: (o) => ({ rendez_vous: 'ليس لديك أي موعد قادم.', reservations: 'ليس لديك أي حجز جارٍ.', soins: 'ليس لديك أي طلب رعاية جارٍ.', alertes: 'ليس لديك أي تنبيه نشط.' })[o],
    suivi: (o, n) => `${({ rendez_vous: 'عدد مواعيدك القادمة', reservations: 'عدد حجوزاتك الجارية', soins: 'عدد طلبات الرعاية الجارية', alertes: 'عدد تنبيهاتك النشطة' })[o]}: ${n}.`,
    prochain: (q, a) => `الموعد القادم: ${q}${a ? '، في انتظار التأكيد' : ''}.`,
  },
  tn: {
    erreur: 'ما نجمتش نلوّج في القايمة توّة. عاود جرّب بعد شوية.',
    aucunMedecin: (s) => `ما فمّاش توّة حتى طبيب مسجّل في التطبيق${s ? ` في اختصاص ${s}` : ''}.`,
    generaliste: (s, n) => `ما فمّاش توّة طبيب مسجّل في ${s}. طبيب عام ينجم يفحصك ويوجّهك للاختصاص (العدد: ${n}).`,
    pasSansRdv: 'ما فمّا حتى واحد يقبل من غير رنديفو.',
    medecins: (n, s) => `لقيت ${n} ${pl(n, 'طبيب مسجّل', 'أطباء مسجّلين')}${s ? ` في ${s}` : ''}.`,
    distance: (d) => `أقرب واحد على ${d} كم.`,
    localisation: 'حلّ الموقع (localisation) باش نرتّبهم بالأقرب.',
    dateIndisponible: 'ما فمّاش رنديفو فارغ في النهار اللي طلبتو.',
    creneau: (q) => `أول رنديفو فارغ: ${q}.`,
    pasDeCreneau: 'ما لقيتش رنديفو فارغ في السبعة أيام الجايين: كلّم العيادة طول.',
    quand: (j, d, h) => `${j === 'aujourdhui' ? 'اليوم' : j === 'demain' ? 'غدوة' : `نهار ${d}`} مع ${h}`,
    aucunInfirmier: (s) => `ما فمّاش توّة فرملي مسجّل يعمل الخدمة هذي${s && ` (${s})`}.`,
    infirmiersHorsZone: (n, s) => `لقيت ${n} فرملي${s && ` (${s})`}، أما حتى واحد ما يغطّي منطقتك. تنجم تختار واحد كان يقبل يجيك.`,
    infirmiers: (n, s) => `فمّا ${n} فرملي ${pl(n, 'يغطّي', 'يغطّيو')} منطقتك${s && ` (${s})`}.`,
    horsCatalogue: (m) => `« ${m} » موش موجود في قايمة الدواء متاع التطبيق.`,
    memeSubstance: (m, d) => `« ${m} » موش موجود بالاسم هذا، أما هاذم أدوية فيهم نفس المادة الفعّالة (${d}). اسأل الصيدلي قبل ما تبدّل.`,
    allergie: (m) => `رد بالك: « ${m} » فيه مادة مصرّح اللي عندك حساسية منها. ما تاخذوش قبل ما تسأل طبيب ولا صيدلي.`,
    confirmer: 'أكّد القايمة باش نلوّج عليها في الصيدليات.',
    fiche: (p, d, f, o) => `في قايمة الدواء متاع التطبيق: ${p} (${d})${f && `، ${f}`}، ${o ? 'يتباع كان بالوصفة' : 'يتباع من غير وصفة'}.`,
    aucunePharmacie: 'ما فمّاش توّة حتى صيدلية مسجّلة في التطبيق.',
    pharmacies: (n, o) => `فمّا ${n} ${pl(n, 'صيدلية مسجّلة', 'صيدليات مسجّلين')}، منهم ${o} محلولة توّة.`,
    pharmaciesFermees: (n) => `ما فمّا حتى صيدلية مسجّلة محلولة ولا في الحراسة توّة، حسب الأوقات المنشورة (المسجّلين: ${n}).`,
    suiviVide: (o) => ({ rendez_vous: 'ما عندك حتى رنديفو جاي.', reservations: 'ما عندك حتى حجز متاع دواء توّة.', soins: 'ما عندك حتى طلب فرملي توّة.', alertes: 'ما عندك حتى تنبيه على الدواء توّة.' })[o],
    suivi: (o, n) => `عندك ${n} ${({ rendez_vous: 'رنديفو جاي', reservations: 'حجز دواء', soins: 'طلب فرملي', alertes: 'تنبيه على الدواء' })[o]}.`,
    prochain: (q, a) => `الرنديفو الجاي: ${q}${a ? '، مازال ما تأكّدش' : ''}.`,
  },
  az: {
    erreur: "Ma najjamtech nlawej fel annuaire tawa. 3awed jarreb ba3d chwaya.",
    aucunMedecin: (s) => `Ma famech tawa 7atta tbib msajjel fel application${s ? ` fi ${s}` : ''}.`,
    generaliste: (s, n) => `Ma famech tawa tbib msajjel fi ${s}. Tbib généraliste ynajem yef7sek w ywajhek lel spécialiste (${n} ${pl(n, 'msajjel', 'msajlin')}).`,
    pasSansRdv: 'Ma fama 7atta wa7ed ya9bel men ghir rendez-vous.',
    medecins: (n, s) => `L9it ${n} ${pl(n, 'tbib msajjel', 'tobba msajlin')}${s ? ` fi ${s}` : ''}.`,
    distance: (d) => `A9reb wa7ed 3la ${virgule(d)} km.`,
    localisation: '7ell el localisation bech nrattebhom bel a9reb.',
    dateIndisponible: 'Ma famech rendez-vous fergh fel nhar elli tlabtou.',
    creneau: (q) => `Awel rendez-vous fergh: ${q}.`,
    pasDeCreneau: 'Ma l9itech rendez-vous fergh fel 7 ayyem ejjeyin: kallem el cabinet toul.',
    quand: (j, d, h) => `${j === 'aujourdhui' ? 'lyoum' : j === 'demain' ? 'ghodwa' : `nhar ${d}`} m3a ${h}`,
    aucunInfirmier: (s) => `Ma famech tawa infirmier msajjel ya3mel el khedma hedhi${s && ` (${s})`}.`,
    infirmiersHorsZone: (n, s) => `L9it ${n} ${pl(n, 'infirmier', 'infirmiers')}${s && ` (${s})`}, ama 7atta wa7ed ma yghatti mante9tek. Tnajem tekhtar wa7ed ken ya9bel yjik.`,
    infirmiers: (n, s) => `Fama ${n} ${pl(n, 'infirmier yghatti', 'infirmiers yghattiw')} mante9tek${s && ` (${s})`}.`,
    horsCatalogue: (m) => `« ${m} » mouch mawjoud fel catalogue mta3 el application.`,
    memeSubstance: (m, d) => `« ${m} » mouch mawjoud bel esm hedha, ama hedhom dwe fihom nafs el substance active (${d}). Es2el el pharmacien 9bal ma tbaddel.`,
    allergie: (m) => `Rod belek: « ${m} » fih substance msajla fel allergies mte3ek. Ma tekhdhouch 9bal ma tes2el tbib wala pharmacien.`,
    confirmer: 'Akked el liste bech nlawej 3liha fel pharmaciet.',
    fiche: (p, d, f, o) => `Fel catalogue mta3 el application: ${p} (${d})${f && `, ${f}`}, ${o ? 'yetba3 ken b ordonnance' : 'yetba3 men ghir ordonnance'}.`,
    aucunePharmacie: 'Ma famech tawa 7atta pharmacie msajla fel application.',
    pharmacies: (n, o) => `Fama ${n} ${pl(n, 'pharmacie msajla', 'pharmaciet msajlin')}, menhom ${o} ma7loula tawa.`,
    pharmaciesFermees: (n) => `Ma fama 7atta pharmacie msajla ma7loula wala de garde tawa, 7asb el horaires elli mawjoudin (${n} msajla).`,
    suiviVide: (o) => ({ rendez_vous: 'Ma 3andek 7atta rendez-vous jey.', reservations: 'Ma 3andek 7atta réservation mta3 dwe tawa.', soins: 'Ma 3andek 7atta demande mta3 infirmier tawa.', alertes: 'Ma 3andek 7atta alerte 3al dwe tawa.' })[o],
    suivi: (o, n) => `3andek ${n} ${({ rendez_vous: 'rendez-vous jey', reservations: 'réservation mta3 dwe', soins: 'demande mta3 infirmier', alertes: 'alerte 3al dwe' })[o]}.`,
    prochain: (q, a) => `El rendez-vous ejjey: ${q}${a ? ', mezel ma tconfirmech' : ''}.`,
  },
};

export function libelleCreneau(iso: string, parler: Parler, maintenant = Date.now()): string {
  const local = new Date(Date.parse(iso) + 3600_000).toISOString();
  const jour = local.slice(0, 10);
  const [, mois, j] = jour.split('-');
  return TEXTES[parler].quand(
    jour === jourTunis(0, maintenant) ? 'aujourdhui' : jour === jourTunis(1, maintenant) ? 'demain' : null,
    `${j}/${mois}`, local.slice(11, 16));
}

export function constater(r: any, parler: Parler, maintenant = Date.now()): string | null {
  if (!r) return null;
  const T = TEXTES[parler];
  const p: string[] = [];
  switch (r.type) {
    case 'erreur':
      return T.erreur;
    case 'medecins': {
      if (r.total === 0) return T.aucunMedecin(r.specialite);
      if (r.elargi === 'generaliste') {
        p.push(T.generaliste(r.specialite, r.total));
      } else {
        if (r.elargi === 'sans_rendez_vous') p.push(T.pasSansRdv);
        p.push(T.medecins(r.total, r.specialite));
      }
      const distances = r.medecins.map((m: any) => m.distance_km).filter((d: any) => d != null);
      if (distances.length > 0) p.push(T.distance(Math.min(...distances)));
      else if (!r.position_connue) p.push(T.localisation);
      const c = r.medecins.map((m: any) => m.prochain_creneau).filter(Boolean)
        .sort((x: string, y: string) => Date.parse(x) - Date.parse(y))[0];
      if (!c) {
        p.push(T.pasDeCreneau);
      } else {
        const jour = new Date(Date.parse(c) + 3600_000).toISOString().slice(0, 10);
        const limite = r.disponibilite === 'aujourdhui' ? jourTunis(0, maintenant)
          : r.disponibilite === 'demain' ? jourTunis(1, maintenant) : null;
        if (limite && jour > limite) p.push(T.dateIndisponible);
        p.push(T.creneau(libelleCreneau(c, parler, maintenant)));
      }
      return p.join(' ');
    }
    case 'infirmiers': {
      const soin = r.type_soin ?? '';
      if (r.total === 0) return T.aucunInfirmier(soin);
      return r.dans_zone === 0 ? T.infirmiersHorsZone(r.total, soin) : T.infirmiers(r.dans_zone, soin);
    }
    case 'fiche_medicament': {
      for (const l of r.lignes) {
        const c = l.correspondances[0];
        if (!c) p.push(T.horsCatalogue(l.lu));
        else p.push(T.fiche([c.nom, String(c.nom).includes(c.dosage ?? '') ? null : c.dosage].filter(Boolean).join(' '), c.dci ?? '', c.forme ?? '', c.sur_ordonnance));
        if (l.allergie) p.push(T.allergie(l.lu));
      }
      return p.join(' ');
    }
    case 'pharmacies_proches': {
      if (r.total === 0) return T.aucunePharmacie;
      p.push(r.ouverte && r.ouvertes === 0 ? T.pharmaciesFermees(r.total) : T.pharmacies(r.total, r.ouvertes));
      p.push(T.distance(r.pharmacies[0].distance_km).replace(/^Le /, 'La '));
      return p.join(' ');
    }
    case 'suivi': {
      if (r.total === 0) return T.suiviVide(r.objet);
      p.push(T.suivi(r.objet, r.total));
      // Ni nom ni lieu ici : ce texte repart avec la conversation. Le détail est dans la fiche.
      if (r.objet === 'rendez_vous') p.push(T.prochain(libelleCreneau(r.elements[0].date, parler, maintenant), r.elements[0].statut !== 'confirme'));
      return p.join(' ');
    }
    case 'medicaments_a_confirmer': {
      for (const l of r.lignes) {
        if (l.correspondances.length === 0) p.push(T.horsCatalogue(l.lu));
        else if (l.par_substance) p.push(T.memeSubstance(l.lu, l.dci_recherchee));
        if (l.correspondances.some((c: any) => c.allergie_signalee)) p.push(T.allergie(l.lu));
      }
      if (r.lignes.some((l: any) => l.correspondances.length > 0)) p.push(T.confirmer);
      return p.join(' ');
    }
    default:
      return null;
  }
}
