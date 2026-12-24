// Halo en pause (classe « dort ») : l'appli ne redessine plus rien. node 9-halo-pause.mjs <dossier corrigé>
import { servir, lancer, page, tracer } from "./commun.mjs";
const s = await servir(process.argv[2]), nav = await lancer(); const p = await page(nav, s.url, { cpu: 1 }); await p.waitForTimeout(3500);
for (const d of [false, true, false]) { await p.evaluate(d => document.body.classList.toggle("dort", d), d); await p.waitForTimeout(300); const t = await tracer(p, () => p.waitForTimeout(3000)); console.log(d ? "en pause" : "actif", (t.dessinees / 3).toFixed(1), "images/s"); }
await nav.close(); s.stop();
