// Dictée complète : envol + vague, écoute, arrêt, texte. node 3-micro.mjs <dossier> [essais] [cpu] [délai après ouverture en ms]
import { servir, lancer, page, med, tracer, imagesStats } from "./commun.mjs";
const [dir, n = 5, cpu = 4, delai = 3500] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(); const R = {};
async function appui(p){ const b = await p.evaluate(() => { const r = document.getElementById("micBtn").getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; });
  await p.cdp.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [b] }); await p.waitForTimeout(90); await p.cdp.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }); }
const mesure = async (p, nom, fn) => { await p.evaluate(() => { window.__fin = window.__images(); }); const t = await tracer(p, fn); const im = imagesStats(await p.evaluate(() => window.__fin())); (R[nom] = R[nom] || []).push({ ...t, im }); };
for (let i = 0; i < +n; i++) {
  const p = await page(nav, s.url, { cpu: +cpu }); await p.waitForTimeout(+delai);
  await mesure(p, "1. envol + vague (1,2 s, 1re fois)", async () => { await appui(p); await p.waitForTimeout(1200); });
  await mesure(p, "2. écoute (3 s)", () => p.waitForTimeout(3000));
  await mesure(p, "3. arrêt + retour micro (1,2 s)", async () => { await p.touchscreen.tap(200, 400); await p.waitForTimeout(1200); });
  await p.waitForFunction(() => document.body.classList.contains("repos")).catch(() => {}); await p.waitForTimeout(2500);
  await mesure(p, "4. envol + vague (2e fois)", async () => { await appui(p); await p.waitForTimeout(1200); });
  await p.touchscreen.tap(200, 400); await p.waitForTimeout(300);
  if (p.erreurs.length) console.log(p.erreurs); await p.context().close();
}
const O = {}; for (const k in R) { const m = f => med(R[k].map(f)); O[k] = { "tâche max": m(t => t.max.RunTask), script: m(t => t.ms.FunctionCall || 0), "script anim": m(t => t.ms.FireAnimationFrame || 0), style: m(t => t.ms.UpdateLayoutTree || 0), "mise en page": m(t => t.ms.Layout || 0), "nb layouts": m(t => t.n.Layout || 0), peinture: m(t => (t.ms.Paint || 0) + (t.ms.PrePaint || 0)), "total fil": m(t => t.ms.RunTask), images: m(t => t.im.n), "image max": m(t => t.im.max), ">34ms": m(t => t.im.sup34) }; }
console.table(O); await nav.close(); s.stop();
