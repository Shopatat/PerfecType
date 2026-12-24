// Temps jusqu'à html.pret selon le délai des polices Google. node 1-lancement.mjs <dossier appli> [essais] [cpu]
import { servir, lancer, page, med } from "./commun.mjs";
const [dir, n = 7, cpu = 4] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(); const R = {};
for (const [nom, ms] of [["polices immédiates", 0], ["polices +300 ms", 300], ["polices +2 s", 2000], ["polices +8 s", 8000], ["hors ligne", null]]) {
  const l = [], fcp = [], lt = []; for (let i = 0; i < (ms > 1000 ? 3 : +n); i++) { const p = await page(nav, s.url, { cpu: +cpu, policesMs: ms }); await p.waitForTimeout(400); l.push(await p.evaluate(() => window.__pret)); fcp.push(await p.evaluate(() => performance.getEntriesByName("first-contentful-paint")[0]?.startTime)); lt.push(await p.evaluate(() => Math.max(0, ...window.__longues.map(x => x[1])))); if (p.erreurs.length) console.log(p.erreurs); await p.context().close(); }
  R[nom] = { pret: med(l), premiereImage: med(fcp), plusLongueTache: med(lt) };
}
console.table(R); await nav.close(); s.stop();
