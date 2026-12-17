// Lancer : node --experimental-strip-types --test verification_identite.test.ts   (Node 22.6+)
import { test } from "node:test";
import assert from "node:assert/strict";
import { verifierIdentite, nomsConcordent, diplomeValide, normaliserCin } from "./verification_identite.ts";
import type { Saisie } from "./verification_identite.ts";

// [arabe, latin] : transcriptions courantes en Tunisie (exemples fictifs)
const noms: [string, string][] = [
  ["بن علي", "Ben Ali"], ["الطرابلسي", "Trabelsi"], ["الغربي", "Gharbi"], ["الخليفي", "Khelifi"],
  ["الجلاصي", "Jlassi"], ["الشابي", "Chebbi"], ["الشابي", "Echebbi"], ["ذويب", "Dhouib"],
  ["حميدة", "Hmida"], ["اليحياوي", "Yahyaoui"], ["الماجري", "Mejri"], ["القاسمي", "Guesmi"],
  ["قدور", "Gaddour"], ["صفاقسي", "Sfaxi"], ["العياري", "Ayari"], ["الورتاني", "Ouertani"],
  ["بوعزيزي", "Bouazizi"], ["الزواري", "Zouari"], ["المنصوري", "El Mansouri"],
];
const prenoms: [string, string][] = [
  ["محمد", "Mohamed"], ["محمد", "Mohammed"], ["أحمد", "Ahmed"], ["يوسف", "Youssef"], ["أيمن", "Aymen"],
  ["ياسمين", "Yasmine"], ["آية", "Aya"], ["إيمان", "Imen"], ["فاطمة", "Fatma"], ["خديجة", "Khadija"],
  ["عبد الله", "Abdallah"], ["صلاح", "Salah"], ["وليد", "Walid"], ["مريم", "Mariem"], ["سيرين", "Cyrine"],
  ["شيماء", "Chayma"], ["غفران", "Ghofrane"], ["أنيس", "Anis"], ["حمزة", "Hamza"], ["وائل", "Wael"],
];

const base = (over: Partial<Saisie> = {}): Saisie => ({
  role: "infirmier", cin: "01234567",
  nomCinAr: "الطرابلسي", prenomCinAr: "ياسمين", nom: "Trabelsi", prenom: "Yasmine",
  diplome: { langue: "fr", intitule: "Diplôme d'Infirmière", nom: "TRABELSI", prenom: "Yasmine" },
  ...over,
});

test("noms de famille et prénoms courants", () => {
  for (const [ar, la] of noms)
    assert.ok(nomsConcordent(base({ nomCinAr: ar, nom: la, diplome: { ...base().diplome, nom: la } })), `${ar} / ${la}`);
  for (const [ar, la] of prenoms)
    assert.ok(nomsConcordent(base({ prenomCinAr: ar, prenom: la, diplome: { ...base().diplome, prenom: la } })), `${ar} / ${la}`);
});

test("noms différents refusés", () => {
  const faux: [string, string][] = [["الطرابلسي", "Gharbi"], ["الغربي", "Khelifi"], ["بن علي", "Ben Salah"], ["الماجري", "Trabelsi"]];
  for (const [ar, la] of faux)
    assert.equal(verifierIdentite(base({ nomCinAr: ar, nom: la, diplome: { ...base().diplome, nom: la } })), "noms_differents", `${ar} / ${la}`);
  assert.equal(verifierIdentite(base({ diplome: { ...base().diplome, prenom: "Mariem" } })), "noms_differents");
  assert.equal(verifierIdentite(base({ nom: " " })), "noms_differents");
  assert.equal(verifierIdentite(base({ nomCinAr: "Trabelsi" })), "noms_differents");
});

test("diplôme en arabe", () => {
  const s = base({ diplome: { langue: "ar", intitule: "الإجازة في علوم التمريض", nom: "الطرابلسي", prenom: "ياسمين" } });
  assert.equal(verifierIdentite(s), "ok");
});

test("racine de la profession", () => {
  assert.ok(diplomeValide("medecin", "شهادة الدكتوراه في الطب"));
  assert.ok(diplomeValide("medecin", "Docteur en Médecine"));
  assert.ok(!diplomeValide("medecin", "دكتور في طب الأسنان"));
  assert.ok(!diplomeValide("medecin", "الطب البيطري"));
  assert.ok(!diplomeValide("medecin", "Docteur en médecine vétérinaire"));
  assert.ok(diplomeValide("pharmacien", "الدكتوراه في الصيدلة"));
  assert.ok(diplomeValide("pharmacien", "Docteur en Pharmacie"));
  assert.ok(!diplomeValide("pharmacien", "Docteur en Médecine"));
  assert.ok(diplomeValide("infirmier", "ممرضة"));
});

test("numéro de CIN", () => {
  assert.equal(normaliserCin("٠١٢٣ ٤٥٦٧"), "01234567");
  assert.equal(verifierIdentite(base({ cin: "1234567" })), "cin_invalide");
});

test("diplôme français au nom différent de la CIN", () => {
  assert.equal(verifierIdentite(base({ diplome: { ...base().diplome, nom: "GHARBI" } })), "noms_differents");
});