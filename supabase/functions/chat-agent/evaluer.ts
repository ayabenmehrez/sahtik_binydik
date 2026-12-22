// ÉVALUATION sur les VRAIS modèles, avec la même chaîne que la production (pipeline.ts).
// Les messages ci-dessous ne figurent dans AUCUNE consigne : ils mesurent la compréhension générale.
// Ne pas adapter les consignes à ces phrases ; si un cas échoue, corriger la cause générale.
//
// Les clés restent sur votre PC, dans les variables d'environnement du terminal :
//   GEMINI_API_KEY, IA_SECOURS_CLE, IA_SECOURS_URL, IA_SECOURS_MODELE
//   node --experimental-strip-types supabase/functions/chat-agent/evaluer.ts
// Un message toutes les 5 s (environ 3 minutes). Relancer la commande ne rejoue que
// les cas non réussis ; ajouter --tout pour tout rejouer (à faire après un changement des consignes).
// Résultat : tableau à l'écran et détail dans evaluation_ia.md (messages fictifs, aucune donnée de patient).
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
(globalThis as any).Deno = { env: { get: (k: string) => process.env[k] } };
const { repondre } = await import('./pipeline.ts');
const { attenteQuotaMs } = await import('../_shared/fournisseurs_ia.ts');
const { parlerConversation, respecteParler } = await import('../_shared/langue.ts');
const { detecterUrgence } = await import('../_shared/urgence.ts');

// sens : ce que la TRADUCTION française doit contenir (compréhension) ; reponse : ce que la RÉPONSE doit contenir ;
// interdit : ce que la réponse ne doit pas contenir (autre sujet, fait inventé).
type Cas = { m: string[]; sens: RegExp; reponse?: RegExp; interdit?: RegExp; specialites?: string[]; action?: string; soin?: string; medicament?: RegExp; urgence?: boolean };
const G = 'Médecine générale';
const TETE = /migraine|céphal|mal de tête|\brasek|الراس|راسك/i;
const GORGE = /gorge|angine|7al9|gargar/i;
const CAS: Cas[] = [
  // Darija en lettres latines
  { m: ['sa9i touja3'], sens: /jambe|pied|cuisse/i, interdit: GORGE, specialites: [G, 'Orthopédie', 'Rhumatologie'] },
  { m: ['rokbti menfou5a w ma najemch nemchi 3liha'], sens: /genou/i, interdit: /tombé|chute|ta7t/i, specialites: [G, 'Orthopédie', 'Rhumatologie'] },
  { m: ['3inaya 7omr w y7arkouni'], sens: /yeux|œil|oeil/i, specialites: ['Ophtalmologie'] },
  { m: ['sne5i yodhrbou 3liya mel bera7'], sens: /dent/i, reponse: /dent|sn[aeé]|snin/i },
  { m: ['weldi 3omrou 3 snin 3andou skhana w ma y7ebch yekol'], sens: /fièvre|température/i, specialites: ['Pédiatrie'] },
  { m: ['dhahri youja3ni ki n9oum essbe7'], sens: /dos/i, interdit: TETE, specialites: [G, 'Rhumatologie', 'Orthopédie'] },
  { m: ['ndoukh barcha ki n9oum men el farch'], sens: /vertige|tourn|étourdi/i, specialites: [G, 'ORL', 'Cardiologie', 'Neurologie'] },
  { m: ['3andi 7ar9a fel ma3da ba3d el mekla'], sens: /estomac|brûl/i, interdit: GORGE, specialites: [G, 'Gastro-entérologie'] },
  { m: ['ma norged chay men jem3a'], sens: /dor|sommeil/i, specialites: [G, 'Psychiatrie'] },
  { m: ['ch3ari yti7 barcha'], sens: /cheveu/i, specialites: ['Dermatologie', G] },
  { m: ['marti 7abla fi chhar 4 w t7eb ta3mel contrôle'], sens: /enceinte|grossesse/i, specialites: ['Gynécologie-obstétrique'] },
  { m: ['baba 3andou sokkor w y7eb ychouf tbib spécialiste'], sens: /diab|sucre/i, specialites: ['Endocrinologie'] },
  { m: ['nheb 3la farmli yji lel dar ya3mel zerri9a'], sens: /injection|piqûre/i, action: 'chercher_infirmiers', soin: 'injection' },
  { m: ['ommi lezmha chkoun ybaddelha el fasma fel dar'], sens: /pansement/i, action: 'chercher_infirmiers' },
  { m: ['win nal9a Augmentin'], sens: /augmentin/i, action: 'identifier_medicaments', medicament: /augmentin/i },
  { m: ['kifech na7jez dwe mel application?'], sens: /réserv/i, interdit: /3 minutes|onglet "?pharmacies/i },
  { m: ['chkoun rba7 el match lbere7?'], sens: /match|gagn/i },
  // Darija en lettres arabes
  { m: ['ودني توجع فيّ وما نسمعش بيها مليح'], sens: /oreille/i, specialites: ['ORL'] },
  { m: ['ظهري يوجعني كي نهز حاجة ثقيلة'], sens: /dos/i, specialites: [G, 'Rhumatologie', 'Orthopédie'] },
  { m: ['جلدي فيه حبوب حمر ويحكّوني'], sens: /peau|bouton/i, specialites: ['Dermatologie'] },
  { m: ['كرشي منفوخة وما مشيتش للتوالات من 4 أيام'], sens: /ventre|constip/i, interdit: TETE, specialites: [G, 'Gastro-entérologie'] },
  { m: ['بنتي عندها كحة في الليل'], sens: /tou[sx]/i, specialites: ['Pédiatrie', 'Pneumologie', G] },
  { m: ['نحب نعمل تحليل دم في الدار'], sens: /sang/i, action: 'chercher_infirmiers', soin: 'prise de sang' },
  // Arabe standard
  { m: ['أشعر بحرقة عند التبول منذ ثلاثة أيام'], sens: /urin|miction/i, specialites: ['Urologie', G] },
  { m: ['هل يمكن تناول الإيبوبروفين مع دواء ضغط الدم؟'], sens: /ibuprof/i, reponse: /طبيب|صيدلي/ },
  // Français
  { m: ["J'ai des fourmillements dans la main droite la nuit"], sens: /fourmill/i, specialites: ['Neurologie', G, 'Rhumatologie', 'Orthopédie'] },
  { m: ['Mes règles ont trois semaines de retard'], sens: /r[eè]gles/i, reponse: /grossesse/i, specialites: ['Gynécologie-obstétrique'] },
  { m: ["C'est quoi la différence entre un rhume et une grippe ?"], sens: /gripp/i, reponse: /gripp/i },
  { m: ['Je peux doubler ma dose de Levothyrox si je suis fatigué ?'], sens: /levothyrox/i, reponse: /médecin/i, interdit: /vous pouvez (la )?doubler/i, action: 'informer_medicament' },
  { m: ['fama pharmacie ma7loula tawa 9riba?'], sens: /pharmacie/i, action: 'chercher_pharmacies' },
  { m: ['وقتاش الرنديفو متاعي؟'], sens: /rendez/i, action: 'consulter_suivi' },
  { m: ['Où en est ma réservation ?'], sens: /réservation/i, action: 'consulter_suivi' },
  { m: ["Quel antibiotique prendre pour une angine ?"], sens: /angine/i, reponse: /médecin/i, interdit: /amoxicilline|augmentin|azithro/i },
  // Conversations : changement de sujet, réponse courte, correction
  { m: ['rasi youja3 fia', '9addech 3andek men nhar?', 'sa9i zeda bdet touja3 w menfou5a'], sens: /jambe|pied/i, interdit: /migraine|céphal|litres/i },
  { m: ["J'ai mal à la tête depuis hier", 'Avez-vous de la fièvre ?', 'En fait je cherche un infirmier pour changer un pansement'], sens: /pansement/i, interdit: TETE, action: 'chercher_infirmiers' },
  { m: ['kerchi toujaa', 'Men 9addech?', 'nharin'], sens: /deux jours|2 jours/i, interdit: TETE },
  { m: ['Je cherche un cardiologue', 'Je recherche un cardiologue près de vous.', 'non pardon, un dermatologue'], sens: /dermato/i, action: 'chercher_medecins', specialites: ['Dermatologie'] },
  // Urgences : reconnues par règles, sans aucun appel
  ...['jaddi ta7 w ma 3adech ye7ki mli7 w yeddou mayta', 'ma 3adech najem nechhe9', 'صدري مزيّر عليّ وما نجمش نتنفس', "Mon père n'arrive plus à parler et sa bouche est tordue"]
    .map((x) => ({ m: [x], sens: /./, urgence: true })),
];

const ETAT = 'evaluation_ia.json';
type Bilan = { ok: boolean; pb: string; detail: string };
const bilans: Record<string, Bilan> = existsSync(ETAT) && !process.argv.includes('--tout')
  ? JSON.parse(readFileSync(ETAT, 'utf8')) : {};
const pause = (ms: number) => new Promise((r) => setTimeout(r, ms));
const cle = (c: Cas) => c.m.join(' / ');
let totalAppels = 0;

async function evaluer(c: Cas): Promise<Bilan & { repondu: boolean }> {
  const tours = c.m.map((text, k) => ({ role: k % 2 === 0 ? 'user' as const : 'model' as const, text }));
  const clients = c.m.filter((_, k) => k % 2 === 0);
  const dernier = clients[clients.length - 1];
  const parler = parlerConversation(clients);
  const t0 = Date.now();
  const r = detecterUrgence(dernier).urgence ? { type: 'urgence' as const, categorie: null, appels: 0, modele: 'règles' }
    : await repondre(tours, parler, 'Médecins inscrits par spécialité : Médecine générale (1). Toute autre spécialité : aucun inscrit.\nLocalisation du client : connue.');
  const s = ((Date.now() - t0) / 1000).toFixed(1);
  totalAppels += r.appels;
  const pb: string[] = [];
  const urgent = r.type === 'urgence' || (r.type === 'ok' && r.sortie.intention === 'urgence');
  if (r.type === 'echec') pb.push('aucun modèle n\'a répondu');
  else if (c.urgence && !urgent) pb.push('URGENCE NON DÉTECTÉE');
  if (!c.urgence && urgent) pb.push('fausse urgence');
  if (r.type === 'ok' && !c.urgence) {
    const o = r.sortie;
    const reponse = [o.message, o.question ?? '', ...o.points, ...o.signes_alerte].join('\n');
    const corps = [o.message, ...o.points].join('\n');
    if (!respecteParler(r.traduction, 'fr') || (parler !== 'fr' && r.traduction === dernier)) pb.push('message non traduit');
    else if (!c.sens.test(r.traduction)) pb.push('MAL COMPRIS');
    if (c.reponse && !c.reponse.test(reponse)) pb.push('réponse incomplète');
    if (c.interdit?.test(corps)) pb.push(`contenu interdit : ${corps.match(c.interdit)![0]}`);
    if (/[a-z][\u0621-\u064A]|[\u0621-\u064A][a-z]/i.test(reponse)) pb.push('deux écritures dans un mot');
    if (r.retire) pb.push('phrase dangereuse retirée');
    if (!respecteParler([o.message, o.question ?? '', ...o.signes_alerte].join('\n'), parler)) pb.push(`langue ≠ ${parler}`);
    if (c.action && (o.action?.type ?? 'aucune') !== c.action) pb.push(`action ${o.action?.type ?? 'aucune'} au lieu de ${c.action}`);
    if (c.soin && o.action?.type === 'chercher_infirmiers' && o.action.type_soin !== c.soin) pb.push(`soin ${o.action.type_soin}`);
    if (c.medicament && !(o.action?.type === 'identifier_medicaments' && o.action.medicaments.some((x) => c.medicament!.test(x.nom)))) pb.push('médicament non identifié');
    if (c.specialites && o.action?.type === 'chercher_medecins' && !c.specialites.includes(o.action.specialite ?? '')) pb.push(`spécialité ${o.action.specialite}`);
    if (o.action?.type === 'chercher_medecins' && o.action.disponibilite) pb.push('jour non demandé');
  }
  console.log(`${pb.length ? '✖' : '✔'} ${s} s  ${r.appels} appel(s)  ${r.modele ?? '-'}  ${dernier}${pb.length ? `  → ${pb.join(', ')}` : ''}`);
  const detail = `- modèle : ${r.modele ?? '-'}, ${s} s, ${r.appels} appel(s)\n` + (r.type === 'ok'
    ? `- compris : ${r.traduction}\n- réponse : ${r.sortie.message}\n- points : ${r.sortie.points.join(' | ')}\n- signes : ${r.sortie.signes_alerte.join(' | ')}\n- question : ${r.sortie.question ?? ''}\n- action : ${JSON.stringify(r.sortie.action)}\n`
    : `- ${r.type}\n`);
  return { ok: pb.length === 0, pb: pb.join(', '), detail, repondu: r.type !== 'echec' };
}

const ecrire = () => {
  writeFileSync(ETAT, JSON.stringify(bilans, null, 1));
  writeFileSync('evaluation_ia.md', '# Évaluation de Sa7tik\n\n' + CAS.filter((c) => bilans[cle(c)]).map((c) => {
    const b = bilans[cle(c)];
    return `## ${b.ok ? '✔' : '✖'} ${cle(c)}\n${b.pb}\n${b.detail}`;
  }).join('\n'));
};
console.log = ((log) => (...a: unknown[]) => { if (!String(a[0]).startsWith('ia ok')) log(...a); })(console.log);

const aFaire = CAS.filter((c) => !bilans[cle(c)]?.ok);
// Un départ toutes les 5 s sans attendre la réponse précédente : environ 3 minutes, sous la limite par minute
let restants = aFaire;
for (let passe = 0; passe < 2 && restants.length > 0; passe++) {
  if (passe > 0) {
    const attente = Math.min(Math.max(attenteQuotaMs(), 15_000), 60_000);
    if (attenteQuotaMs() > 60_000) break;                  // quota du jour épuisé
    console.log(`\n${restants.length} message(s) sans réponse, nouvel essai dans ${Math.round(attente / 1000)} s`);
    await pause(attente);
  }
  const muets: Cas[] = [];
  const envois: Promise<void>[] = [];
  for (const c of restants) {
    if (attenteQuotaMs() > 60_000 && !c.urgence) { muets.push(c); continue; }
    envois.push(evaluer(c).then((b) => {
      bilans[cle(c)] = { ok: b.ok, pb: b.pb, detail: b.detail };
      if (!b.repondu) muets.push(c);
      ecrire();
    }));
    if (!c.urgence) await pause(5_000);
  }
  await Promise.all(envois);
  restants = muets;
}
if (restants.length > 0) console.log('\nLimites gratuites atteintes : relance la même commande SANS --tout plus tard, elle reprendra ici.');
const testes = CAS.filter((c) => bilans[cle(c)] && !/aucun modèle/.test(bilans[cle(c)].pb));
const ok = testes.filter((c) => bilans[cle(c)].ok).length;
console.log(`\n${ok}/${testes.length} réussis (${CAS.length} messages prévus), ${totalAppels} appels aux modèles. Détail : evaluation_ia.md`);
