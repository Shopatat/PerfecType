// Lancement A/B alterné, polices locales ou immédiates. node 1b-lancement-ab.mjs <avant> <après> [essais] [cpu]
import { servir, lancer, page, med } from "./commun.mjs";
const [a, b, n = 15, cpu = 4] = process.argv.slice(2); const nav = await lancer(), R = {};
const S = [["avant", await servir(a)], ["après", await servir(b)]];
for (let i = 0; i < +n; i++) for (const [k, s] of S) { const p = await page(nav, s.url, { cpu: +cpu }); await p.waitForTimeout(500); const x = await p.evaluate(() => ({ pret: window.__pret, fcp: performance.getEntriesByName("first-contentful-paint")[0]?.startTime, tache: Math.max(0, ...window.__longues.map(x => x[1])), somme: window.__longues.reduce((a, x) => a + x[1], 0) })); (R[k] = R[k] || []).push(x); await p.context().close(); }
console.table(Object.fromEntries(Object.entries(R).map(([k, l]) => [k, Object.fromEntries(Object.keys(l[0]).map(c => [c, med(l.map(x => x[c]))]))]))); await nav.close(); S.forEach(s => s[1].stop());
