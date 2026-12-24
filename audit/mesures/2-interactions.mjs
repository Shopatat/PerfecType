// Coût du fil principal et images en retard pour chaque geste. node 2-interactions.mjs <dossier> [essais] [cpu]
import { servir, lancer, page, med, tracer, imagesStats, phrase } from "./commun.mjs";
const [dir, n = 5, cpu = 4, filtre = ""] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(); const R = {};
const tab = v => `.tab[data-v="${v}"]`;
const clic = (p, sel) => p.evaluate(x => document.querySelector(x).click(), sel);
const G = {
  "onglet Historique (80)": [null, async p => { await clic(p, tab("histo")); await p.waitForTimeout(500); }],
  "retour onglet Texte": [async p => { await clic(p, tab("histo")); await p.waitForTimeout(500); }, async p => { await clic(p, tab("dicter")); await p.waitForTimeout(500); }],
  "onglet Activité": [null, async p => { await clic(p, tab("activite")); await p.waitForTimeout(500); }],
  "onglet Réglages": [null, async p => { await clic(p, tab("reglages")); await p.waitForTimeout(500); }],
  "recherche : 6 lettres": [async p => { await clic(p, tab("histo")); await p.waitForTimeout(500); await p.focus("#q"); }, async p => { for (const c of "projet") { await p.keyboard.type(c); await p.waitForTimeout(150); } await p.waitForTimeout(300); }],
  "épingler (historique)": [async p => { await clic(p, tab("histo")); await p.waitForTimeout(500); }, async p => { await clic(p, ".hitem:nth-of-type(5) .hact button:nth-child(3)"); await p.waitForTimeout(400); }],
  "éventail ouvrir": [null, async p => { await clic(p, "#fbtn"); await p.waitForTimeout(700); }],
  "choisir une forme": [async p => { await clic(p, "#fbtn"); await p.waitForTimeout(700); }, async p => { await clic(p, "#fan .fic:nth-child(3)"); await p.waitForTimeout(500); }],
  "saisie résultat (30 lettres, 400 mots)": [async (p) => { await p.evaluate(t => { const o = document.getElementById("out"); document.getElementById("raw").dispatchEvent(new Event("focus")); o.value = t; }, phrase(400)); await p.focus("#out"); }, async p => { for (const c of "essai de saisie pour la mesure") { await p.keyboard.type(c); await p.waitForTimeout(20); } }],
  "saisie En réponse à (30 lettres)": [async p => p.focus("#ctx"), async p => { for (const c of "essai de saisie pour la mesure") { await p.keyboard.type(c); await p.waitForTimeout(20); } }],
  "ajouter un mot": [async p => { await clic(p, tab("reglages")); await p.waitForTimeout(400); await p.fill("#dicoIn", "Nouveau"); }, async p => { await clic(p, "#dicoAdd"); await p.waitForTimeout(300); }],
  "copier après retouche (400 mots)": [async p => { const t = phrase(400); await p.route(/api\.anthropic/, r => r.fallback()); await p.evaluate(async t => { document.querySelector("#v-histo"); }, t); await clic(p, tab("histo")); await p.waitForTimeout(400); await p.evaluate(() => { const l = [...document.querySelectorAll(".hitem .txt")]; l.sort((a, b) => b.textContent.length - a.textContent.length)[0].click(); }); await p.waitForTimeout(500); await p.evaluate(() => { const o = document.getElementById("out"); o.value = o.value.replace("Bonjour", "Bonsoir") + " Cordialement, Nadège"; }); }, async p => { await clic(p, "#copyBtn"); await p.waitForTimeout(300); }],
  "défiler Historique (3 s)": [async p => { await clic(p, tab("histo")); await p.waitForTimeout(600); }, async p => { await p.cdp.send("Input.synthesizeScrollGesture", { x: 200, y: 500, yDistance: -4000, speed: 1600, gestureSourceType: "touch" }); }],
};
for (const [nom, [avant, geste]] of Object.entries(G)) {
  if (filtre && !nom.includes(filtre)) continue;
  const T = []; for (let i = 0; i < +n; i++) { const p = await page(nav, s.url, { cpu: +cpu }); await p.waitForTimeout(3200); if (avant) await avant(p); await p.evaluate(() => { window.__fin = window.__images(); });
    const t = await tracer(p, () => geste(p)); const im = imagesStats(await p.evaluate(() => window.__fin())); T.push({ ...t, im }); if (p.erreurs.length) console.log(nom, p.erreurs); await p.context().close(); }
  const m = f => med(T.map(f));
  R[nom] = { "tâche max": m(t => t.max.RunTask), script: m(t => t.ms.FunctionCall || 0), style: m(t => t.ms.UpdateLayoutTree || 0), "mise en page": m(t => t.ms.Layout || 0), peinture: m(t => (t.ms.Paint || 0) + (t.ms.PrePaint || 0)), "nb layouts": m(t => t.n.Layout || 0), "image max": m(t => t.im.max), ">34ms": m(t => t.im.sup34), perdues: m(t => t.perdues) };
}
console.table(R); await nav.close(); s.stop();
