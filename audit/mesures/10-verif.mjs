// Vérifs du correctif : captures avant/après, saut de défilement en supprimant, coût de localStorage et de l'apprentissage. node 10-verif.mjs <avant> <après>
import { servir, lancer, page, phrase } from "./commun.mjs"; const nav = await lancer();
for (const [k, d] of [["avant", process.argv[2]], ["apres", process.argv[3]]]) { const s = await servir(d); const p = await page(nav, s.url, { cpu: 4 }); await p.waitForTimeout(2500);
  await p.screenshot({ path: `/tmp/flu/${k}-texte.png` }); await p.evaluate(() => document.getElementById("micBtn").click()); await p.waitForTimeout(2200); await p.screenshot({ path: `/tmp/flu/${k}-ecoute.png` }); await p.touchscreen.tap(200, 400); await p.waitForTimeout(4500); await p.screenshot({ path: `/tmp/flu/${k}-fin.png` });
  await p.evaluate(() => document.querySelector('.tab[data-v="histo"]').click()); await p.waitForTimeout(700); await p.screenshot({ path: `/tmp/flu/${k}-histo.png` });
  const saut = await p.evaluate(async () => { const a = document.querySelector(".app"), w = ms => new Promise(r => setTimeout(r, ms)); for (let y = 0; y <= 4000; y += 400) { a.scrollTop = y; await w(60); } await w(300);
    const vis = () => [...document.querySelectorAll(".hitem")].map(e => ({ e, t: e.getBoundingClientRect().top })).filter(x => x.t > 150 && x.t < 700); const v = vis(), ref = v[0], txt = ref.e.textContent, haut = ref.t; const del = v[1].e.querySelector(".hact button:last-child"); del.click(); del.click(); await w(500);
    const q = [...document.querySelectorAll(".hitem")].find(e => e.textContent === txt); return Math.round(q.getBoundingClientRect().top - haut); });
  const cout = await p.evaluate(long => { const m = f => { const l = []; for (let i = 0; i < 9; i++) { const t = performance.now(); f(i); l.push(performance.now() - t); } return +l.sort((a, b) => a - b)[4].toFixed(1); }; const h = JSON.parse(localStorage.getItem("pt-hist"));
    return { "ranger l'historique (ms)": m(i => localStorage.setItem("x", JSON.stringify(h) + i)), Ko: Math.round(JSON.stringify(h).length / 1024) }; });
  const q = await p.evaluate(async long => { document.querySelector('.tab[data-v="histo"]').click(); const e = document.querySelector(".hitem .txt"); e.click(); const o = document.getElementById("out"); return o.value.length; });
  console.log(k, "décalage de la carte repère après suppression :", saut, "px", cout, p.erreurs); await p.context().close(); s.stop(); }
await nav.close();
