// Temps propre + cumulé par fonction de app.js. node 5-profil.mjs <dossier> <lancement|histo|recherche|retour|envol> [cpu]
import { servir, lancer, page } from "./commun.mjs";
const [dir, quoi = "lancement", cpu = 4] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(); const p = await page(nav, s.url, { cpu: +cpu, aller: quoi !== "lancement" && quoi !== "apres" });
if (quoi !== "lancement" && quoi !== "apres") await p.waitForTimeout(3500);
if (quoi === "recherche") { await p.evaluate(() => document.querySelector('.tab[data-v="histo"]').click()); await p.waitForTimeout(800); }
await p.cdp.send("Profiler.enable"); await p.cdp.send("Profiler.setSamplingInterval", { interval: 200 }); await p.cdp.send("Profiler.start");
if (quoi === "lancement" || quoi === "apres") { await p.goto(s.url, { waitUntil: "commit" }); await p.waitForFunction(() => window.__pret); if (quoi === "apres") await p.waitForTimeout(4000); }
if (quoi === "histo") { await p.evaluate(() => document.querySelector('.tab[data-v="histo"]').click()); await p.waitForTimeout(500); }
if (quoi === "recherche") { await p.focus("#q"); await p.keyboard.type("projet", { delay: 150 }); await p.waitForTimeout(400); }
if (quoi === "retour") { await p.evaluate(() => { document.dispatchEvent(new Event("visibilitychange")); }); await p.waitForTimeout(2500); }
const { profile } = await p.cdp.send("Profiler.stop"); const par = new Map(profile.nodes.map(n => [n.id, n])); const own = {}; profile.samples.forEach((id, i) => own[id] = (own[id] || 0) + profile.timeDeltas[i] / 1000);
const tot = n => n.t ??= (own[n.id] || 0) + (n.children || []).reduce((a, c) => a + tot(par.get(c)), 0); const A = {}; const vu = [];
const marche = (n, pile) => { const k = n.callFrame.functionName + ":" + (n.callFrame.url.split("/").pop() || "") + ":" + (n.callFrame.lineNumber + 1); if (!pile.includes(k)) A[k] = (A[k] || 0) + tot(n); (n.children || []).forEach(c => marche(par.get(c), [...pile, k])); }; marche(profile.nodes[0], []);
console.log(Object.entries(A).sort((a, b) => b[1] - a[1]).slice(0, 28).map(([k, v]) => v.toFixed(1).padStart(8) + "  " + k).join("\n"));
console.log("tâches longues", await p.evaluate(() => JSON.stringify(window.__longues)), "pret", await p.evaluate(() => window.__pret)); await nav.close(); s.stop();
