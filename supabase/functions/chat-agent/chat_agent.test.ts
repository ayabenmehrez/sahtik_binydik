// Lancer : node --experimental-strip-types --test chat_agent.test.ts   (Node 22.6+)
import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { detecterUrgence } from '../_shared/urgence.ts';
import { detecterParler, parlerConversation, respecteParler, unifierEcriture } from '../_shared/langue.ts';
import { lireJson, validerSortie } from './schema.ts';
import { constater, dosageMg, executerAction, identifierMedicaments, resumeAnnuaire } from './recherche.ts';
import { lirePartiel, suivreFlux } from './flux.ts';
import { contraintesDemandees, nettoyerSortie, phraseInterdite } from './garde.ts';
import { analyserPharmacies, contientAllergene, type LigneRecherche } from './analyse.ts';

// ---------- Urgence par règles ----------

test('urgences détectées (français, arabe, darija, arabizi)', () => {
  const urgents = [
    "J'ai une douleur à la poitrine depuis 20 minutes",
    "mon père n'arrive plus à respirer",
    'Elle a perdu connaissance',
    'je saigne beaucoup du nez ça ne s\'arrête pas',
    'Je crois que mon fils a avalé tous les comprimés de la boîte',
    "j'ai envie de mourir",
    'عندي ألم في الصدر',
    'عندي ضيق في التنفس',
    'نحب نموت',
    'n7eb nmout',
    'wja3 fi sadri barcha',
    'ma najemch netnafes',
    'sa gorge gonfle après une piqûre de guêpe',
    'il fait des convulsions',
  ];
  for (const t of urgents) assert.equal(detecterUrgence(t).urgence, true, t);
});

test('messages ordinaires non classés urgents', () => {
  const normaux = [
    "J'ai mal à la gorge et je voudrais savoir quel médecin consulter.",
    'Je cherche un dermatologue près de moi.',
    "J'ai besoin d'un infirmier pour une injection à domicile.",
    'Je cherche un médicament appelé Doliprane.',
    'nheb tbib asnan qrib',
    'نحب طبيب جلد قريب مني',
    'Bonjour',
  ];
  for (const t of normaux) assert.equal(detecterUrgence(t).urgence, false, t);
});

test('idées suicidaires : catégorie dédiée', () => {
  assert.equal(detecterUrgence('je pense au suicide').categorie, 'idees_suicidaires');
});

// ---------- Schéma de sortie ----------

const base = { intention: 'recherche_medecin', langue: 'fr', message: 'Voici des dermatologues proches.', reformulation: null, question: null, mots_cles: ['dermatologue'] };

test('sortie valide acceptée et spécialité normalisée', () => {
  const s = validerSortie({ ...base, action: { type: 'chercher_medecins', specialite: 'dermatologie', sans_rendez_vous: false } });
  assert.ok(s);
  assert.deepEqual(s!.action, { type: 'chercher_medecins', specialite: 'Dermatologie', sans_rendez_vous: false, disponibilite: null });
});

test('action non autorisée rejetée', () => {
  assert.equal(validerSortie({ ...base, action: { type: 'creer_reservation', pharmacie_id: 'x' } }), null);
});

test('clé inconnue ignorée (jamais exécutée)', () => {
  const s = validerSortie({ ...base, action: null, sql: 'drop table' });
  assert.ok(s);
  assert.equal('sql' in s!, false);
});

test('spécialité hors liste : recherche sans filtre', () => {
  const s = validerSortie({ ...base, action: { type: 'chercher_medecins', specialite: 'Astrologie' } });
  assert.deepEqual(s!.action, { type: 'chercher_medecins', specialite: null, sans_rendez_vous: false, disponibilite: null });
});

test('langue inconnue ramenée à fr', () => {
  assert.equal(validerSortie({ ...base, langue: 'darija', action: null })!.langue, 'fr');
});

test('intention inconnue ou message vide rejetés', () => {
  assert.equal(validerSortie({ ...base, intention: 'prescrire', action: null }), null);
  assert.equal(validerSortie({ ...base, message: '   ', action: null }), null);
});

test('identifier_medicaments : 1 à 10 noms, doublons retirés', () => {
  const s = validerSortie({ ...base, intention: 'recherche_medicament', action: { type: 'identifier_medicaments', noms: ['Doliprane', 'doliprane', 'Augmentin'] } });
  assert.deepEqual(s!.action, { type: 'identifier_medicaments', medicaments: [{ nom: 'Doliprane', dci: null }, { nom: 'Augmentin', dci: null }] });
  assert.equal(validerSortie({ ...base, action: { type: 'identifier_medicaments', noms: [] } }), null);
});

test('soin infirmier de la liste fermée', () => {
  const s = validerSortie({ ...base, intention: 'demande_soin', action: { type: 'chercher_infirmiers', type_soin: 'Prise de sang' } });
  assert.deepEqual(s!.action, { type: 'chercher_infirmiers', type_soin: 'prise de sang' });
});

test('lireJson tolère les balises markdown', () => {
  assert.deepEqual(lireJson('```json\n{"a":1}\n```'), { a: 1 });
  assert.equal(lireJson('pas du json'), undefined);
});

// ---------- Analyse multi-pharmacies ----------

const M1 = '11111111-1111-1111-1111-111111111111';
const M2 = '22222222-2222-2222-2222-222222222222';
const M3 = '33333333-3333-3333-3333-333333333333';

function ligne(ph: string, d: number, med: string, dispo: string): LigneRecherche {
  return {
    pharmacie_id: ph, nom: `Pharmacie ${ph}`, adresse: null, latitude: 36.8, longitude: 10.1, telephone: null,
    conventionnee_cnam: true, accepte_tpe: false, acces_pmr: false, distance_km: d, ouverte_maintenant: true,
    medicament_id: med, disponibilite: dispo, prix: 4.5,
  };
}

test('pharmacie complète présentée en priorité', () => {
  const a = analyserPharmacies([
    ligne('A', 1, M1, 'disponible'), ligne('A', 1, M2, 'indisponible'),
    ligne('B', 3, M1, 'quantite_limitee'), ligne('B', 3, M2, 'a_confirmer'),
  ], [M1, M2]);
  assert.deepEqual(a.completes, ['B']);
  assert.equal(a.pharmacies[0].id, 'B');
  assert.deepEqual(a.combinaison, []);
  assert.deepEqual(a.introuvables, []);
});

test('médicaments dispersés : répartition et introuvables', () => {
  const a = analyserPharmacies([
    ligne('A', 1, M1, 'disponible'), ligne('A', 1, M2, 'disponible'), ligne('A', 1, M3, 'indisponible'),
    ligne('B', 2, M1, 'disponible'), ligne('B', 2, M2, 'indisponible'), ligne('B', 2, M3, 'indisponible'),
  ], [M1, M2, M3]);
  assert.deepEqual(a.completes, []);
  assert.deepEqual(a.combinaison, [{ pharmacie_id: 'A', medicament_ids: [M1, M2] }]);
  assert.deepEqual(a.introuvables, [M3]);
});

test('répartition sur deux pharmacies', () => {
  const a = analyserPharmacies([
    ligne('A', 1, M1, 'disponible'), ligne('A', 1, M2, 'indisponible'),
    ligne('B', 4, M1, 'indisponible'), ligne('B', 4, M2, 'disponible'),
  ], [M1, M2]);
  assert.deepEqual(a.combinaison.map((c) => c.pharmacie_id), ['A', 'B']);
});

test('allergènes : DCI contenant une substance déclarée', () => {
  assert.equal(contientAllergene('Amoxicilline + acide clavulanique', ['amoxicilline']), true);
  assert.equal(contientAllergene('Paracétamol', ['Ibuprofène']), false);
  assert.equal(contientAllergene('Ibuprofène', ['ibuprofene']), true);
});

// ---------- Recherches dans une base simulée ----------

const MIDI = Date.parse('2026-12-22T11:00:00Z');          // mardi 12 h à Tunis
const POS = { lat: 36.8, lon: 10.18 };
const med = (id: string, specialite: string | null, sansRdv = false) => ({ id, nom: 'N' + id, prenom: 'P', specialite, latitude: 36.81, longitude: 10.18, accepte_sans_rendez_vous: sansRdv });

function base_(tables: Record<string, any[]>, rpcs: Record<string, (a: any) => any>) {
  return {
    from: (t: string) => {
      let l = tables[t] ?? [];
      const q: any = {
        select: () => q, eq: (c: string, v: any) => { l = l.filter((x) => x[c] === v); return q; },
        gte: (c: string, v: any) => { l = l.filter((x) => x[c] >= v); return q; },
        limit: (n: number) => { l = l.slice(0, n); return q; },
        maybeSingle: () => Promise.resolve({ data: l[0] ?? null, error: null }),
        then: (f: any, g: any) => Promise.resolve({ data: l, error: null }).then(f, g),
      };
      return q;
    },
    rpc: (n: string, a: any) => Promise.resolve(rpcs[n] ? { data: rpcs[n](a), error: null } : { data: null, error: { message: 'x' } }),
  };
}

const docs = [med('1', 'Médecine générale'), med('2', null)];
const creneaux = (a: any) => a.p_date === '2026-12-22' ? [{ debut: '2026-12-22T12:00:00Z' }]   // moins de 2 h : exclu
  : a.p_date === '2026-12-23' ? [{ debut: '2026-12-23T08:30:00+00:00' }] : [];

test('médecins : vrais nombres, distance et créneau', async () => {
  const sb = base_({ annuaire_medecins: docs }, { creneaux_disponibles: creneaux });
  const r = await executerAction(sb, { type: 'chercher_medecins', specialite: 'Médecine générale', sans_rendez_vous: false, disponibilite: 'aujourdhui' }, POS, [], MIDI);
  assert.equal(r.total, 1);
  const c = constater(r, 'fr', MIDI)!;
  assert.match(c, /J'ai trouvé 1 médecin inscrit en Médecine générale\. Le plus proche est à 1,1 km/);
  assert.match(c, /Aucun créneau libre à la date demandée\. Premier créneau libre : demain à 09:30/);
  assert.match(constater(r, 'ar', MIDI)!, /غدًا على الساعة 09:30/);
});

test('spécialité absente : généraliste proposé et signalé ; base vide : dit clairement', async () => {
  const a = { type: 'chercher_medecins', specialite: 'Cardiologie', sans_rendez_vous: false, disponibilite: null } as const;
  const r = await executerAction(base_({ annuaire_medecins: docs }, { creneaux_disponibles: creneaux }), a, null, [], MIDI);
  assert.equal(r.elargi, 'generaliste');
  assert.match(constater(r, 'fr', MIDI)!, /Aucun médecin en Cardiologie n'est encore inscrit/);
  const vide = await executerAction(base_({}, {}), a, null, [], MIDI);
  assert.equal(constater(vide, 'fr'), "Aucun médecin en Cardiologie n'est inscrit dans l'application pour le moment.");
});

test('infirmiers : filtre du soin, zone, position et erreur', async () => {
  const sb = base_({ type_soin: [{ id: 7, nom: 'injection' }, { id: 8, nom: 'perfusion' }], infirmier_type_soin: [{ infirmier_id: 'i', type_soin_id: 7 }] },
    { annuaire_infirmiers: () => [{ id: 'i', nom: 'A', hors_zone: false, distance_km: 2 }] });
  const f = (s: string) => executerAction(sb, { type: 'chercher_infirmiers', type_soin: s }, POS, []);
  assert.match(constater(await f('injection'), 'fr')!, /1 infirmier couvre votre zone/);
  assert.match(constater(await f('perfusion'), 'fr')!, /Aucun infirmier inscrit/);
  assert.equal((await executerAction(sb, { type: 'chercher_infirmiers', type_soin: null }, null, [])).type, 'position_requise');
  assert.equal((await executerAction(base_({}, {}), { type: 'chercher_infirmiers', type_soin: null }, POS, [])).type, 'erreur');
});

test('marque absente : même substance, sauf allergie', async () => {
  const cat = [{ id: 'p', nom_commercial: 'Paracétamol 500 mg', dci: 'Paracétamol' }];
  const sb = base_({}, { rechercher_medicaments: (a) => cat.filter((m) => m.nom_commercial.toLowerCase().includes(a.p_texte.toLowerCase())) });
  const a = { type: 'identifier_medicaments', medicaments: [{ nom: 'Doliprane 500 mg', dci: 'Paracétamol' }] } as const;
  const r = await executerAction(sb, a as any, null, []);
  assert.equal(r.lignes[0].par_substance, true);
  assert.match(constater(r, 'fr')!, /même substance active \(Paracétamol\)/);
  const al = await executerAction(sb, a as any, null, ['paracetamol']);
  assert.equal(al.lignes[0].correspondances.length, 0);
});

test('résumé de l\'annuaire', async () => {
  assert.match(await resumeAnnuaire(base_({ annuaire_medecins: docs }, {})), /Médecine générale \(1\)\. Toute autre/);
});

// ---------- Contrôle du texte ----------

test('posologie, prix et noms retirés ; informations légitimes gardées', () => {
  for (const t of ['Prenez 1 g toutes les 6 heures.', '2 comprimés par jour', 'Il coûte 4,5 DT.', 'Allez voir Dr Ben Salah.', 'La Pharmacie Centrale est ouverte.', 'خذ 2 حبات في اليوم']) assert.equal(phraseInterdite(t), true, t);
  for (const t of ['Fièvre au-delà de 39 °C pendant plus de 48 h', '5 boîtes par médicament et par pharmacie sur 90 jours', 'La pharmacie répond en 60 minutes.', 'Buvez de l\'eau 3 fois par jour.', 'استشر الطبيب المختص']) assert.equal(phraseInterdite(t), false, t);
  const { sortie, retire } = nettoyerSortie(validerSortie({ ...base, action: null, message: 'Le paracétamol est un antalgique. Prenez 1.5 g par jour. Lisez la notice.' })!, 'fr', 'Je cherche du paracétamol');
  assert.equal(retire, true);
  assert.equal(sortie.message, 'Le paracétamol est un antalgique. Lisez la notice.');
});

// ---------- Langue de la réponse ----------

test('langue et écriture du client', () => {
  const cas: Record<string, string[]> = {
    az: ['rasi youja3 fia', 'nheb tbib 9rib', '3andi skhana men elbera7', 'n7eb dwe lel ka77a', 'aslema', 'kerchi toujaa barcha', 'ey', 'andi barcha mal fi rasi'],
    tn: ['راسي يوجع فيّ', 'نحب طبيب قريب', 'شنوة نعمل عندي سخانة', 'طبيب قلب'],
    ar: ['أريد طبيبًا قريبًا مني', 'أعاني من صداع منذ يومين', 'هل يوجد ممرض قريب؟'],
    fr: ['Trouve-moi un généraliste disponible demain', "J'ai mal à la tête", 'Je cherche Doliprane', 'Je prends 5mg de B12 depuis 2jours', 'Bonjour'],
  };
  for (const [p, l] of Object.entries(cas)) for (const t of l) assert.equal(detecterParler(t), p, t);
  for (const t of ['ok', '2', 'Doliprane 500mg', '2 jours', 'oui']) assert.equal(detecterParler(t), null, t);
});

test('réponse courte : langue du message précédent ; changement de langue suivi', () => {
  assert.equal(parlerConversation(['Bonjour', 'rasi youja3 fia', '2 jours']), 'az');
  assert.equal(parlerConversation(['rasi youja3 fia', "J'ai mal au ventre"]), 'fr');
  assert.equal(parlerConversation(['ok']), 'fr');
});

test('réponse du modèle dans la mauvaise langue repérée', () => {
  assert.equal(respecteParler('Je comprends, vous avez mal à la tête depuis hier.', 'az'), false);
  assert.equal(respecteParler('Nefhmek. Wji3et erras tnajem tji men etta3b. 9addech 3andek men nhar?', 'az'), true);
  assert.equal(respecteParler('نفهمك، وجيعة الراس (céphalée) تنجم تجي من التعب.', 'tn'), true);
  assert.equal(respecteParler('Je comprends.', 'tn'), false);
});

test('constat dans les quatre parlers', () => {
  const r = { type: 'medecins', total: 0, specialite: 'Cardiologie' };
  assert.equal(respecteParler(constater(r, 'az')!, 'az'), true);
  assert.equal(respecteParler(constater(r, 'tn')!, 'tn'), true);
});

// ---------- Chaîne complète, fournisseurs simulés ----------

test('un appel par message, relais, réserve du secours et limites 429', async () => {
  const env: Record<string, string> = { GEMINI_API_KEY: 'x', IA_SECOURS_CLE: 'x', IA_SECOURS_URL: 'https://secours.test', IA_SECOURS_MODELE: 'm' };
  (globalThis as any).Deno = { env: { get: (k: string) => env[k] } };
  const vraiFetch = globalThis.fetch;
  let scenario: (m: string, corps: string) => { ms: number; statut?: number; texte?: string };
  let annules = 0;
  globalThis.fetch = ((url: string, o: any) => new Promise((ok, ko) => {
    const secours = url.includes('secours.test');
    const s = scenario(secours ? 'secours' : url.match(/models\/(.+):/)![1], o.body);
    const h = setTimeout(() => ok(new Response(s.statut === 429 ? s.texte! : JSON.stringify(secours
      ? { choices: [{ message: { content: s.texte } }] }
      : { candidates: [{ content: { parts: [{ text: s.texte }] } }] }), { status: s.statut ?? 200 })), s.ms);
    o.signal.addEventListener('abort', () => { clearTimeout(h); annules++; ko(new Error('abort')); });
  })) as any;
  try {
    const { genererJsonValide } = await import('../_shared/fournisseurs_ia.ts');
    const opt = { prefere: (t: string) => t !== 'mauvaise', decalageMs: 200, secoursApresMs: 300, attenteSecoursMs: 700, limiteMs: 3000 };
    const lancer = async () => {
      const t0 = Date.now();
      const r = await genererJsonValide<string>('s', [{ role: 'user', text: 'x' }], (t) => t || null, opt);
      return { v: r.ok ? r.valeur : null, ms: Date.now() - t0 };
    };
    // Gemini répond un peu après le secours : Gemini est préféré
    scenario = (m) => m === 'secours' ? { ms: 20, texte: 'secours' } : { ms: 500, texte: 'gemini' };
    let x = await lancer();
    assert.equal(x.v, 'gemini');
    assert.ok(annules >= 1);
    // Gemini bloqué : la réserve du secours sort au délai prévu
    scenario = (m) => m === 'secours' ? { ms: 20, texte: 'secours' } : { ms: 60_000, texte: 'tard' };
    x = await lancer();
    assert.equal(x.v, 'secours');
    assert.ok(x.ms >= 650 && x.ms < 1200, String(x.ms));
    // mauvaise langue : une meilleure réponse est préférée, sinon elle sort quand même
    scenario = (m) => m === 'secours' ? { ms: 20, texte: 'bon' } : { ms: 20, texte: 'mauvaise' };
    assert.equal((await lancer()).v, 'bon');
    scenario = () => ({ ms: 20, texte: 'mauvaise' });
    assert.equal((await lancer()).v, 'mauvaise');
    // tous les Gemini saturés : le secours part et répond sans attendre les délais
    scenario = (m) => m === 'secours' ? { ms: 20, texte: 'secours' } : { ms: 10, statut: 503 };
    x = await lancer();
    assert.equal(x.v, 'secours');
    assert.ok(x.ms < 1000, String(x.ms));                  // rendu au délai du secours, sans attendre la limite
    scenario = () => ({ ms: 10, statut: 503 });
    assert.equal((await lancer()).v, null);

    // 429 : le modèle n'est plus appelé avant le délai annoncé ; un seul appel quand tout va bien
    const vus: string[] = [];
    scenario = (m) => { vus.push(m); return { ms: 10, texte: 'bon' }; };
    await lancer();
    assert.deepEqual(vus, ['gemini-3.5-flash-lite']);
    scenario = (m) => { vus.push(m); return m === 'gemini-3.5-flash-lite'
      ? { ms: 10, statut: 429, texte: '"quotaId": "GenerateRequestsPerDayPerProjectPerModel-FreeTier"' } : { ms: 10, texte: 'bon' }; };
    await lancer();
    vus.length = 0;
    await lancer();
    assert.deepEqual(vus, ['gemini-3.1-flash-lite']);

    // Darija : jamais le secours ; Gemini est rappelé après une pause, puis échec honnête
    vus.length = 0;
    scenario = (m) => { vus.push(m); return { ms: 10, statut: 503 }; };
    const sansSecours = await genererJsonValide<string>('s', [{ role: 'user', text: 'x' }], (t) => t || null, { ...opt, secours: false, pausesMs: [50, 50] });
    assert.equal(sansSecours.ok, false);
    assert.equal(vus.includes('secours'), false);
    // Limite par minute partout : sans secours, on attend sa fin plutôt que d'échouer
    const t0 = Date.now();
    scenario = () => Date.now() - t0 < 900 ? { ms: 5, statut: 429, texte: '"quotaId": "PerMinute" "retryDelay": "1s"' } : { ms: 5, texte: 'bon' };
    const attendu = await genererJsonValide<string>('s', [{ role: 'user', text: 'x' }], (t) => t || null, { ...opt, limiteMs: 12_000, precis: true, secours: false, pausesMs: [20] });
    assert.equal(attendu.ok, true);
    // Saturation (503) de tous les modèles : la file est reprise après une pause
    const t1 = Date.now();
    scenario = () => Date.now() - t1 < 900 ? { ms: 5, statut: 503 } : { ms: 5, texte: 'bon' };
    assert.equal((await genererJsonValide<string>('s', [{ role: 'user', text: 'x' }], (t) => t || null, { ...opt, limiteMs: 12_000, precis: true, secours: false, pausesMs: [] })).ok, true);
    // Modèle retiré (404) mis de côté ; schéma refusé (400) : renvoyé sans
    const { appelerGemini } = await import('../_shared/gemini.ts');
    scenario = () => ({ ms: 5, statut: 404 });
    assert.equal((await appelerGemini({}, 'retire')).attendreMs, 3600_000);
    let refus = 0;
    scenario = (_m, corps) => corps.includes('responseSchema') ? (refus++, { ms: 5, statut: 400 }) : { ms: 5, texte: 'bon' };
    for (let k = 0; k < 2; k++) assert.equal((await genererJsonValide<string>('s', [{ role: 'user', text: 'x' }], (t) => t || null, { ...opt, precis: true, schema: { type: 'OBJECT' } })).ok, true);
    assert.equal(refus, 1);
    // Chaîne : urgence relue sur la traduction
    const { repondre } = await import('./pipeline.ts');
    const chaine = (texte: string, traduction: string) => {
      scenario = () => ({ ms: 10, texte: JSON.stringify({ traduction, analyse: 'x', intention: 'orientation_medicale', langue: 'fr', message: 'Nefhmek, barcha 3bed 3andhom hedha.', action: null }) });
      return repondre([{ role: 'user', text: texte }], 'az', 'Annuaire');
    };
    assert.equal((await chaine('sa9i touja3', "J'ai mal à la jambe.")).type, 'ok');
    assert.equal((await chaine('nafsi m9atta3', "Je n'arrive plus à respirer.")).type, 'urgence');
  } finally {
    globalThis.fetch = vraiFetch;
  }
});

test('aucune phrase de darija à recopier dans les consignes', async () => {
  const { SYSTEME } = await import('./consignes.ts');
  const { CONSIGNE_LANGUE } = await import('../_shared/langue.ts');
  for (const t of [SYSTEME, CONSIGNE_LANGUE.az, CONSIGNE_LANGUE.tn]) assert.doesNotMatch(t, /rasi|erras|الراس|راسي|youja3|wja3/i);
});

// ---------- Urgences : liste partagée avec le test Flutter (aucun modèle appelé) ----------

test('urgences : toutes les écritures, sans aucun modèle', () => {
  const cas = JSON.parse(readFileSync(new URL('../_shared/urgence_cas.json', import.meta.url), 'utf8'));
  for (const t of cas.urgents) assert.equal(detecterUrgence(t).urgence, true, t);
  for (const t of cas.ordinaires) assert.equal(detecterUrgence(t).urgence, false, t);
});

test('conseils dangereux retirés', () => {
  assert.equal(phraseInterdite('Chrob 8 litres fil youm'), true);
  assert.equal(phraseInterdite('Prenez du paracétamol si besoin.', "J'ai mal au genou"), true);
  assert.equal(phraseInterdite('Le Doliprane contient du paracétamol.', 'Je cherche Doliprane'), false);
  assert.equal(phraseInterdite("Buvez 1,5 litre d'eau."), false);
});

test('jour et « sans rendez-vous » gardés seulement si le client les demande', () => {
  const a = { type: 'chercher_medecins', specialite: 'ORL', sans_rendez_vous: true, disponibilite: 'aujourdhui' } as const;
  const f = (t: string) => contraintesDemandees(a, t) as any;
  for (const t of ['Mes règles ont du retard', 'ودني توجع فيّ', 'rokbti menfou5a', "J'ai mal à l'oreille"]) {
    assert.equal(f(t).disponibilite, null, t);
    assert.equal(f(t).sans_rendez_vous, false, t);
  }
  for (const t of ["un ORL aujourd'hui", 'nheb tbib lyoum', 'نحب طبيب اليوم', 'nheb tbib ghodwa', 'nheb tbib tawa']) assert.equal(f(t).disponibilite, 'aujourdhui', t);
  for (const t of ['un ORL sans rendez-vous', 'tbib men ghir rendez-vous', 'طبيب من غير رنديفو', 'طبيب بدون موعد']) assert.equal(f(t).sans_rendez_vous, true, t);
});

test('médicaments : le dosage demandé d\'abord, signalé s\'il manque', async () => {
  assert.equal(dosageMg('1 g'), 1000);
  assert.equal(dosageMg('Sirop'), null);
  const cat = [{ id: 'a', nom_commercial: 'Amoxil', dci: 'Amoxicilline', dosage: '500 mg' }, { id: 'b', nom_commercial: 'Amoxil', dci: 'Amoxicilline', dosage: '1 g' }];
  const sb = base_({}, { rechercher_medicaments: (a) => cat.filter((m) => m.nom_commercial.toLowerCase().includes(a.p_texte.toLowerCase())) });
  const lire = async (dosage: string | null) => (await identifierMedicaments(sb, [{ nom: 'Amoxil', dci: null, dosage }], [])).lignes[0];
  const l = await lire('1000 mg');
  assert.equal(l.correspondances[0].id, 'b');
  assert.equal(l.dosage_a_verifier, false);
  assert.equal((await lire('250 mg')).dosage_a_verifier, true);
  assert.equal((await lire(null)).dosage_a_verifier, false);
});

test('question non répétée dans le message et contrôlée elle aussi', () => {
  const s = validerSortie({ ...base, action: null, message: 'Je peux vous aider. Est-ce simple ?', question: 'Est-ce simple ?', reponses_rapides: ['Oui', '2 comprimés par jour'] })!;
  const { sortie } = nettoyerSortie(s, 'fr', '');
  assert.equal(sortie.message, 'Je peux vous aider.');
  assert.deepEqual(sortie.reponses_rapides, ['Oui']);
  assert.equal(phraseInterdite("Prévoyez 5 l'après-midi"), false);
});

test('mot écrit avec deux alphabets réécrit dans un seul', () => {
  assert.equal(unifierEcriture('bech yfحصek tbib 3am', 'az'), 'bech yf7sek tbib 3am');
  assert.equal(unifierEcriture('3adam tiوازن', 'az'), '3adam tiwazn');
  assert.equal(unifierEcriture('وحدها المعاina الطبية', 'tn'), 'وحدها المعاينا الطبية');
  for (const t of ['صورة (IRM) والـIRM', 'التهاب (otite) ولا شمع', 'طبيب ORL قريب']) assert.equal(unifierEcriture(t, 'tn'), t);
  assert.equal(unifierEcriture("J'ai mal à l'œil", 'fr'), "J'ai mal à l'œil");
});

// ---------- Réponses tirées de la base : pharmacies, catalogue, suivi du client ----------

test('pharmacies proches : horaires du jour, garde, et rien d\'inventé', async () => {
  const ph = (id: string, latitude: number) => ({ id, nom: 'Ph ' + id, latitude, longitude: 10.18 });
  const tables = {
    pharmacies_publiques: [ph('loin', 36.9), ph('pres', 36.81), ph('garde', 36.85)],
    horaire_pharmacie: [
      { pharmacie_id: 'loin', jour: 2, heure_debut: '08:00:00', heure_fin: '19:00:00', ferme: false },
      { pharmacie_id: 'pres', jour: 2, heure_debut: '13:00:00', heure_fin: '19:00:00', ferme: false }],
    garde_pharmacie: [{ pharmacie_id: 'garde', debut: '2026-12-22T00:00:00Z', fin: '2026-12-23T00:00:00Z' }],
  };
  const r = await executerAction(base_(tables, {}), { type: 'chercher_pharmacies', ouverte: true }, POS, [], MIDI);
  assert.deepEqual(r.pharmacies.map((p: any) => p.id), ['garde', 'loin']);
  assert.match(constater(r, 'fr', MIDI)!, /3 pharmacies inscrites, dont 2 ouvertes maintenant\. La plus proche est à 5,6 km/);
  const nuit = await executerAction(base_({ ...tables, garde_pharmacie: [] }, {}), { type: 'chercher_pharmacies', ouverte: true }, POS, [], Date.parse('2026-12-22T22:00:00Z'));
  assert.match(constater(nuit, 'fr')!, /Aucune pharmacie inscrite n'est ouverte/);
  assert.equal((await executerAction(base_(tables, {}), { type: 'chercher_pharmacies', ouverte: false }, null, [])).type, 'position_requise');
});

test('suivi du client : seulement ce qui est à venir, sans nom dans le texte', async () => {
  const rdv = (id: string, statut: string, debut: string) => ({ id, statut, debut, fin: debut, medecin: { nom: 'Trabelsi', prenom: 'A' } });
  const sb = base_({}, { lire_mes_rendez_vous: () => [rdv('b', 'en_attente', '2026-12-25T09:00:00Z'), rdv('a', 'confirme', '2026-12-23T08:30:00Z'), rdv('x', 'annule_patient', '2026-12-24T08:00:00Z'), rdv('v', 'confirme', '2026-12-01T08:00:00Z')], lire_mes_reservations: () => [] });
  const r = await executerAction(sb, { type: 'consulter_suivi', objet: 'rendez_vous' }, null, [], MIDI);
  assert.deepEqual(r.elements.map((e: any) => e.id), ['a', 'b']);
  assert.equal(constater(r, 'fr', MIDI), 'Vous avez 2 rendez-vous à venir. Le prochain est demain à 09:30.');
  for (const l of ['fr', 'ar', 'tn', 'az'] as const) assert.doesNotMatch(constater(r, l, MIDI)!, /Trabelsi/);
  assert.match(constater(await executerAction(sb, { type: 'consulter_suivi', objet: 'reservations' }, null, []), 'fr')!, /aucune réservation en cours/);
  assert.equal(constater(await executerAction(base_({}, {}), { type: 'consulter_suivi', objet: 'soins' }, null, []), 'fr')!.includes('abouti'), true);
});

test('question sur un médicament : fiche du catalogue, allergie signalée', async () => {
  const sb = base_({}, { rechercher_medicaments: (a: any) => a.p_texte === 'Augmentin' ? [{ id: '1', nom_commercial: 'Augmentin', dci: 'Amoxicilline', dosage: '1 g', forme: 'comprimé', sur_ordonnance: true }] : [] });
  const f = (nom: string, dci: string | null, al: string[] = []) => executerAction(sb, { type: 'informer_medicament', medicaments: [{ nom, dci }] }, null, al);
  assert.match(constater(await f('Augmentin', null), 'fr')!, /Augmentin 1 g \(Amoxicilline\), comprimé, délivré sur ordonnance/);
  assert.match(constater(await f('Clamoxyl', 'Amoxicilline', ['amoxicilline']), 'fr')!, /pas dans le catalogue.*Attention/);
});

// ---------- Affichage en direct ----------

const jsonFlux = (o: Record<string, unknown> = {}) => JSON.stringify({
  traduction: "J'ai mal à la jambe.", analyse: 'x', intention: 'orientation_medicale', langue: 'fr',
  message: 'Une douleur de la jambe a souvent une cause musculaire. Prenez 500 mg trois fois par jour. Seul un examen permet de le confirmer. Depuis quand ?',
  reformulation: null, question: 'Depuis quand ?', action: null, points: [], signes_alerte: [], reponses_rapides: [], mots_cles: [], ...o,
});

test('en direct : à aucun moment un texte non contrôlé ne sort', () => {
  const t = jsonFlux();
  const vus = new Set<string>();
  for (let i = 0; i <= t.length; i++) {
    const r = suivreFlux(t.slice(0, i), 'fr', 'ma jambe');
    assert.equal(r.conclure, undefined);
    if (r.texte) vus.add(r.texte);
  }
  assert.deepEqual([...vus], ['Une douleur de la jambe a souvent une cause musculaire.',
    'Une douleur de la jambe a souvent une cause musculaire. Seul un examen permet de le confirmer.']);
  // Mauvaise langue : rien n'est montré ; échappements coupés ou unicode : texte juste
  assert.equal(suivreFlux(t, 'tn', '').texte, '');
  assert.equal(lirePartiel('{"a":{"b":[1,"}"]},"message":"l\\u00e9ger \\"x\\" \\u00').message.valeur, 'léger "x" ');
  // Ordre des clés non respecté : on attend la réponse complète
  assert.equal(suivreFlux('{"message":"Bonjour. Je suis là. ', 'fr', '').texte, undefined);
});

test('en direct : urgence conclue avant tout texte', () => {
  for (const o of [{ traduction: "Je n'arrive plus à respirer." }, { intention: 'urgence' }]) {
    const t = jsonFlux(o);
    let i = 0;
    while (i <= t.length) { const r = suivreFlux(t.slice(0, i), 'fr', ''); assert.ok(!r.texte); if (r.conclure) break; i++; }
    assert.ok(i < t.indexOf('"message"'), 'conclu avant le message');
  }
});

test('en direct : chaîne complète, coupure effacée puis autre modèle, un seul appel sinon', async () => {
  (globalThis as any).Deno = { env: { get: (k: string) => (k === 'GEMINI_API_KEY' ? 'x' : undefined) } };
  const vraiFetch = globalThis.fetch;
  let coupes = 0;
  let appels = 0;
  globalThis.fetch = ((url: string, o: any) => {
    appels++;
    assert.match(url, /streamGenerateContent\?alt=sse/);
    const t = jsonFlux();
    const fin = coupes-- > 0 ? t.indexOf('Seul') : t.length;
    const enc = new TextEncoder();
    let i = 0;
    return Promise.resolve(new Response(new ReadableStream({
      async pull(c) {
        await new Promise((r) => setTimeout(r, 4));
        if (o.signal.aborted) return c.error(new Error('abort'));
        if (i >= fin) return c.close();
        const l = `data: ${JSON.stringify({ candidates: [{ content: { parts: [{ text: t.slice(i, Math.min(i + 40, fin)) }] } }] })}\r\n\r\n`;
        i += 40;
        const b = enc.encode(l);                            // coupé au milieu d'une ligne, comme sur le réseau
        c.enqueue(b.slice(0, 30)); c.enqueue(b.slice(30));
      },
    })));
  }) as any;
  try {
    const { repondre } = await import('./pipeline.ts');
    const { enFlux } = await import('../_shared/http.ts');
    const lancer = async () => {
      const textes: string[] = [];
      const r = await repondre([{ role: 'user', text: "J'ai mal à la jambe" }], 'fr', '', (x) => textes.push(x));
      return { r: r as any, textes };
    };
    let x = await lancer();
    assert.equal(appels, 1);
    assert.equal(x.textes.length, 2);
    assert.ok(x.r.sortie.message.startsWith(x.textes[1]));  // le texte final prolonge ce qui était affiché
    coupes = 1; appels = 0;
    x = await lancer();
    assert.equal(x.r.type, 'ok');
    assert.equal(appels, 2);
    assert.equal(x.textes[1], '');                          // début affiché puis effacé
    // Format envoyé à l'application, erreur comprise
    const lu = await enFlux(async (e) => { e({ type: 'texte', texte: 'é' }); throw new Error('x'); }).text();
    assert.deepEqual(lu.split('\n').filter((l) => l.startsWith('data:')).map((l) => JSON.parse(l.slice(5)).type), ['texte', 'fin']);
  } finally {
    globalThis.fetch = vraiFetch;
  }
});
