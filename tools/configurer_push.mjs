// Règle les secrets du push en ligne, sans jamais les afficher.
//
//   node tools/configurer_push.mjs                      répare le secret partagé base <-> fonction envoyer-push
//   node tools/configurer_push.mjs "C:\...\cle.json"    remplace aussi la clé de service Firebase
//
// Le fichier de clé doit rester hors du projet et être supprimé ensuite.
import { spawnSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const racine = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const arret = (m) => { console.error('\n' + m); process.exit(1); };

/** Lance la CLI Supabase du projet. Sa sortie est gardée, jamais recopiée : elle peut citer la commande. */
function supabase(...args) {
  const r = spawnSync(process.execPath, [join(racine, 'node_modules/supabase/dist/supabase.js'), ...args, '--yes'], { cwd: racine, encoding: 'utf8' });
  return { ok: r.status === 0, sortie: r.stdout ?? '' };
}

/** Clé de service vérifiée, sur une seule ligne. */
export function lireCle(chemin, projetAndroid) {
  let c;
  try { c = JSON.parse(readFileSync(chemin, 'utf8')); } catch { arret('Fichier de clé introuvable ou illisible.'); }
  if (c.type !== 'service_account' || !c.private_key || !c.client_email || !c.project_id) {
    arret("Ce fichier n'est pas une clé de service Firebase (Paramètres du projet > Comptes de service > Générer une clé).");
  }
  if (projetAndroid && projetAndroid !== c.project_id) {
    arret(`La clé vient du projet « ${c.project_id} », mais google-services.json du projet « ${projetAndroid} ». Prenez les deux dans le même projet.`);
  }
  return JSON.stringify(c);
}

function principal(chemin) {
  if (!existsSync(join(racine, 'node_modules/supabase'))) arret('Lancez d’abord : npm install');
  const secrets = { PUSH_WEBHOOK_SECRET: randomBytes(32).toString('hex') };
  if (chemin) {
    if (resolve(chemin).toLowerCase().startsWith((racine + sep).toLowerCase())) arret('Sortez d’abord ce fichier du dossier du projet : il ne doit jamais partir sur GitHub.');
    const android = join(racine, 'app/android/app/google-services.json');
    const projet = existsSync(android) ? JSON.parse(readFileSync(android, 'utf8')).project_info?.project_id : null;
    secrets.FIREBASE_SERVICE_ACCOUNT = lireCle(chemin, projet);
  }

  // Par fichier et non en argument : les arguments d'un programme sont visibles des autres programmes
  const dossier = mkdtempSync(join(tmpdir(), 'push-'));
  try {
    const env = join(dossier, 'secrets.env'), sql = join(dossier, 'coffre.sql');
    writeFileSync(env, Object.entries(secrets).map(([n, v]) => `${n}='${v}'`).join('\n') + '\n', { mode: 0o600 });
    writeFileSync(sql, `select vault.update_secret(id, '${secrets.PUSH_WEBHOOK_SECRET}') from vault.secrets where name = 'push_webhook_secret';\n`, { mode: 0o600 });

    console.log('1/3  Secrets de la fonction envoyer-push…');
    if (!supabase('secrets', 'set', '--env-file', env).ok) arret('Refusé par Supabase. Rien n’a changé. Vérifiez : npx supabase login');
    console.log('2/3  Même secret dans le coffre de la base…');
    if (!supabase('db', 'query', '--remote', '--file', sql).ok) arret('Le coffre n’a pas été mis à jour : relancez ce script. En attendant, aucun push ne part.');
  } finally {
    rmSync(dossier, { recursive: true, force: true });
  }

  // Supabase ne rend que des empreintes : elles suffisent pour comparer
  console.log('3/3  Vérification…');
  const empreinte = (v) => createHash('sha256').update(v).digest('hex');
  const liste = supabase('secrets', 'list', '--output-format', 'json').sortie;
  const base = supabase('db', 'query', '--remote', "select encode(sha256(convert_to(decrypted_secret, 'UTF8')), 'hex') as empreinte from vault.decrypted_secrets where name = 'push_webhook_secret'").sortie;
  const faux = Object.entries(secrets).filter(([, v]) => !liste.includes(empreinte(v))).map(([n]) => n);
  if (!base.includes(empreinte(secrets.PUSH_WEBHOOK_SECRET))) faux.push('coffre de la base');
  if (faux.length) arret(`Valeur différente après l’envoi : ${faux.join(', ')}. Dites-le-moi avant de continuer.`);
  if (!chemin && liste.includes(empreinte(''))) {
    arret('Le secret partagé est bon, mais un secret en ligne est VIDE (sûrement la clé Firebase) : aucun push ne peut partir.\nRelancez avec la clé de service : node tools/configurer_push.mjs "C:\\...\\cle.json"');
  }
  console.log('\nC’est réglé : la base et la fonction partagent le même secret.' + (chemin ? '\nSupprimez maintenant le fichier de clé de votre ordinateur.' : ''));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) principal(process.argv[2]);
