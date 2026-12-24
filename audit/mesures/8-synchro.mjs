// Synchronisation au retour dans l'appli : blocage du fil principal. node 8-synchro.mjs <dossier> [essais] [cpu]
import { servir, lancer, page, med } from "./commun.mjs"; import fs from "node:fs";
const [dir, n = 5, cpu = 4] = process.argv.slice(2); const s = await servir(dir), nav = await lancer(), R = [];
for (let i = 0; i < +n; i++) { const p = await page(nav, s.url, { cpu: +cpu, aller: false, retouche: { synchro: { cle: "11".repeat(32), jeton: "22".repeat(32), t: 1 } } }); let bloc = null, puts = 0;
  await p.context().route(/relais\.json/, r => r.fulfill({ json: { url: "https://relais.exemple" } }));
  await p.context().route(/relais\.exemple/, r => { const q = r.request(), h = { "access-control-allow-origin": "*", "access-control-allow-headers": "*", "access-control-allow-methods": "*" }; if (q.method() === "OPTIONS") return r.fulfill({ status: 204, headers: h }); if (q.method() === "PUT") { bloc = q.postDataBuffer(); puts++; return r.fulfill({ status: 200, headers: h }); } return bloc ? r.fulfill({ status: 200, headers: h, body: bloc, contentType: "application/octet-stream" }) : r.fulfill({ status: 204, headers: h }); });
  await p.goto(s.url); await p.waitForTimeout(6000); const statut = await p.evaluate(() => document.getElementById("synchroEtat").textContent);
  await p.evaluate(() => { window.__longues.length = 0; document.getElementById("synchroMaintenant").click(); }); await p.waitForTimeout(3000);
  const l = await p.evaluate(() => window.__longues); R.push({ octets: bloc && bloc.length, puts, statut, max: Math.max(0, ...l.map(x => x[1])), somme: l.reduce((a, x) => a + x[1], 0) }); await p.context().close(); }
console.log(R[0], "tâche max", med(R.map(r => r.max)), "somme", med(R.map(r => r.somme))); await nav.close(); s.stop();
