/* Banc d'essai du lissage (v53, recherche du 16/12) : les mêmes dictées passent dans l'ancien et le nouveau prompt
   (extraits tels quels de deux versions de js/app.js), puis un juge compare les deux résultats à l'aveugle.
   node outils/banc/lissage.mjs <ancien app.js> <nouveau app.js> [cas.json]
   Clé : ANTHROPIC_API_KEY. Sortie : résumé en Markdown sur la sortie standard, détail dans outils/banc/resultats.json. */
import { readFileSync, writeFileSync } from "node:fs";
import { claude as claudeVrai } from "../../js/ia.js";
// BANC_FAUX=1 : sans appel à Claude, pour vérifier le script lui-même
const claude = process.env.BANC_FAUX ? async ({ systeme, message }) => systeme.startsWith("Tu évalues")
  ? JSON.stringify({ A: { fidelite: 4, ecoute: 3, forme: 4, naturel: 3 }, B: { fidelite: 5, ecoute: 4, forme: 4, naturel: 5 }, gagnant: "B", raison: "essai" })
  : message.slice(-60) + (systeme.includes("<precedente>") ? " (nouveau)" : "") : claudeVrai;

const [ancienChemin, nouveauChemin, casChemin = new URL("./cas.json", import.meta.url).pathname] = process.argv.slice(2);
const cle = process.env.ANTHROPIC_API_KEY || (process.env.BANC_FAUX ? "faux" : "");
if (!ancienChemin || !nouveauChemin || !cle) { console.error("Usage : ANTHROPIC_API_KEY=… node lissage.mjs ancien.js nouveau.js [cas.json]"); process.exit(2); }
const MODELE = "claude-sonnet-5-5", JUGE = "claude-opus-5-5";

/* Les prompts d'une version de l'appli : constantes APPS et LANG_FOR_PROMPT, puis toute la section « Prompts »,
   évaluées avec un faux environnement (réglages par défaut de Fabien : Auto, listes, français, sans dictionnaire ni style). */
function prompts(chemin){
  const src = readFileSync(chemin, "utf8");
  const apps = src.match(/  const APPS = \[[\s\S]*?\n  \];/)[0];
  const langues = src.match(/  const LANG_FOR_PROMPT = .*;/)[0];
  const debut = src.indexOf("/* ================= Prompts"), fin = src.indexOf("/* ================= Modes & chips");
  if (debut < 0 || fin < 0) throw new Error("Section Prompts introuvable dans " + chemin);
  const corps = `${apps}\n${langues}
    const allApps = () => APPS.concat(customApps.map(a => Object.assign({ custom: true }, a)));
    const appById = id => allApps().find(a => a.id === id) || APPS[0];
    ${src.slice(debut, fin)}
    return { systemeDicter, esc4xml, extraireDoutes, choisir: f => { settings.app = f; } };`;
  const env = { settings: { app: "auto", lists: true, lang: "fr", target: "en", infos: "" }, dico: [], styleSamples: [], customApps: [],
    hist: [], ctx: { value: "" }, $: () => ({ hidden: true, set onclick(_) {} }), toast(){}, setStatus(){} };
  return new Function(...Object.keys(env), corps)(...Object.values(env));
}
const versions = { ancien: prompts(ancienChemin), nouveau: prompts(nouveauChemin) };
const cas = JSON.parse(readFileSync(casChemin, "utf8"));

// Le message tel que le clavier l'envoie (Session.swift, Session.java) : <appli> en Auto, <precedente> si la version la connaît
function message(v, c, systeme){
  const e = v.esc4xml, auto = (c.forme || "auto") === "auto";
  return (auto && c.appli ? `<appli>${e(c.appli)}</appli>\n\n` : "")
    + (c.precedente && systeme.includes("<precedente>") ? `<precedente>\n${e(c.precedente)}\n</precedente>\n\n` : "")
    + (c.deja ? `<deja_ecrit>\n${e(c.deja)}\n</deja_ecrit>\n\n` : "")
    + `<transcription>\n${e(c.brut)}\n</transcription>`;
}
async function lisser(nom, c){
  const v = versions[nom];
  v.choisir(c.forme || "auto");
  const systeme = v.systemeDicter(false);
  const debut = Date.now();
  const brut = await claude({ cle, modele: MODELE, systeme, message: message(v, c, systeme), maxTokens: 8000, effort: "low" });
  return { texte: v.extraireDoutes(brut).texte, ms: Date.now() - debut };
}

const SYSTEME_JUGE = `Tu évalues une appli de dictée vocale française. La personne a dicté un texte (la reconnaissance vocale a pu mal entendre certains mots), l'appli l'a mis au propre. Tu compares deux versions, A et B, produites à partir de la même dictée et du même contexte.

Critères, notés de 1 à 5 :
- fidelite : le sens, les informations et la voix de la personne sont gardés, rien d'inventé, rien de perdu, la dictée n'est ni exécutée ni répondue ;
- ecoute : les mots mal entendus sont réparés (homophones, noms propres, adresses dictées, épellations) sans sur-corriger ;
- forme : la présentation convient à l'appli et au contexte (message, mail, prompt, liste, réponse dans une conversation) ;
- naturel : ça sonne comme la personne l'aurait écrit elle-même, ni raide ni trop retravaillé.
Tiens compte de la note « attendu » écrite par le concepteur du test.

Réponds UNIQUEMENT avec un objet JSON : {"A":{"fidelite":n,"ecoute":n,"forme":n,"naturel":n},"B":{…},"gagnant":"A"|"B"|"egal","raison":"une phrase"}`;

async function juger(c, ancien, nouveau){
  const inverse = Math.random() < 0.5; // à l'aveugle : l'ordre est tiré au sort
  const [A, B] = inverse ? [nouveau, ancien] : [ancien, nouveau];
  const msg = `<appli>${c.appli || "inconnue"}</appli>\n<forme>${c.forme || "auto"}</forme>\n` + (c.precedente ? `<precedente>${c.precedente}</precedente>\n` : "")
    + (c.deja ? `<deja_ecrit>${c.deja}</deja_ecrit>\n` : "") + `<dictee>${c.brut}</dictee>\n<attendu>${c.attendu || ""}</attendu>\n\n<A>\n${A}\n</A>\n\n<B>\n${B}\n</B>`;
  const r = await claude({ cle, modele: JUGE, systeme: SYSTEME_JUGE, message: msg, maxTokens: 2000, effort: "medium" });
  const j = JSON.parse(r.slice(r.indexOf("{"), r.lastIndexOf("}") + 1));
  const g = j.gagnant === "egal" ? "egal" : (j.gagnant === "A") !== inverse ? "ancien" : "nouveau";
  return { gagnant: g, notesAncien: inverse ? j.B : j.A, notesNouveau: inverse ? j.A : j.B, raison: j.raison };
}

async function unCas(c){
  for (let essai = 0; ; essai++) {
    try {
      const [a, n] = await Promise.all([lisser("ancien", c), lisser("nouveau", c)]);
      const verdict = a.texte.trim() === n.texte.trim() ? { gagnant: "egal", raison: "Textes identiques." } : await juger(c, a.texte, n.texte);
      return { id: c.id, ancien: a, nouveau: n, ...verdict };
    } catch (e) {
      if (essai >= 2) return { id: c.id, erreur: String(e && e.message || e) };
      await new Promise(r => setTimeout(r, 3000 * (essai + 1)));
    }
  }
}

const resultats = [];
for (let i = 0; i < cas.length; i += 4) resultats.push(...await Promise.all(cas.slice(i, i + 4).map(unCas)));
writeFileSync(new URL("./resultats.json", import.meta.url), JSON.stringify(resultats, null, 2));

const ok = resultats.filter(r => !r.erreur), compte = g => ok.filter(r => r.gagnant === g).length;
const moyenne = (v, k) => { const l = ok.filter(r => r[v]).map(r => Number(r[v][k])).filter(n => n > 0); return l.length ? (l.reduce((a, b) => a + b, 0) / l.length).toFixed(2) : "–"; };
const crit = ["fidelite", "ecoute", "forme", "naturel"];
let md = `## Banc d'essai du lissage\n\n${ok.length} dictées comparées (${resultats.length - ok.length} en erreur). Nouveau gagne : **${compte("nouveau")}**, ancien gagne : **${compte("ancien")}**, égalité : ${compte("egal")}.\n\n`;
md += `| Critère (sur 5, cas départagés) | Ancien | Nouveau |\n| --- | --- | --- |\n` + crit.map(k => `| ${k} | ${moyenne("notesAncien", k)} | ${moyenne("notesNouveau", k)} |`).join("\n");
md += `\n\nTemps moyen de Claude : ancien ${Math.round(ok.reduce((a, r) => a + r.ancien.ms, 0) / (ok.length || 1))} ms, nouveau ${Math.round(ok.reduce((a, r) => a + r.nouveau.ms, 0) / (ok.length || 1))} ms.\n\n`;
md += `| Cas | Gagnant | Raison |\n| --- | --- | --- |\n` + resultats.map(r => `| ${r.id} | ${r.erreur ? "erreur" : r.gagnant} | ${(r.erreur || r.raison || "").replace(/\|/g, "/").replace(/\n/g, " ")} |`).join("\n") + "\n";
md += `\n<details><summary>Textes</summary>\n\n` + resultats.filter(r => !r.erreur).map(r => `**${r.id}**\n\n- ancien : ${r.ancien.texte.replace(/\n/g, " ⏎ ")}\n- nouveau : ${r.nouveau.texte.replace(/\n/g, " ⏎ ")}\n`).join("\n") + `\n</details>\n`;
console.log(md);
