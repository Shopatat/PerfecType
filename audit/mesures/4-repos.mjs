// Travail au repos et pendant l'écoute : images dessinées, CPU du rendu et du processus graphique (dessin logiciel : sert de comparaison).
// node 4-repos.mjs <dossier> [essais]
import { servir, lancer, page, med, tracer } from "./commun.mjs";
const [dir, n = 3] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(); const b = await nav.newBrowserCDPSession(); const R = {};
const cpuP = async () => { const { processInfo } = await b.send("SystemInfo.getProcessInfo"); const o = {}; processInfo.forEach(x => o[x.type] = (o[x.type] || 0) + x.cpuTime); return o; };
const cas = { "repos (tel quel)": "", "repos sans halo": ".halo{animation:none!important}", "repos sans flou (backdrop-filter)": ".tabs,.tabbar::before{backdrop-filter:none!important}", "repos sans halo ni flou": ".halo{animation:none!important}.tabs,.tabbar::before{backdrop-filter:none!important}" };
for (const [nom, css] of Object.entries(cas)) for (let i = 0; i < +n; i++) {
  const p = await page(nav, s.url, { cpu: 1 }); if (css) await p.addStyleTag({ content: css }); await p.waitForTimeout(3500);
  const a = await cpuP(); const t = await tracer(p, () => p.waitForTimeout(4000)); const z = await cpuP();
  (R[nom] = R[nom] || []).push({ "images/s": t.dessinees / 4, "fil principal ms/s": (t.ms.RunTask || 0) / 4, "GPU ms/s": ((z.GPU || 0) - (a.GPU || 0)) * 1000 / (t.duree / 1000), "rendu ms/s": ((z.renderer || 0) - (a.renderer || 0)) * 1000 / (t.duree / 1000) }); await p.context().close();
}
const O = {}; for (const k in R) { O[k] = {}; for (const c in R[k][0]) O[k][c] = med(R[k].map(x => x[c])); } console.table(O); await nav.close(); s.stop();
