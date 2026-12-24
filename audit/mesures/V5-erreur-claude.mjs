// V5 : dictée PC, fenêtre sans focus, Claude refuse la clé. L'appli (correctif NEW-01 appliqué) → les états envoyés sont rejoués dans pastille.html.
import fs from "node:fs"; import { servir, lancer, page } from "./commun.mjs";
const nav = await lancer(), s = await servir(process.argv[2]);
const p = await page(nav, s.url, { cpu: 1, natif: false, aller: false });
await p.route(/api\.anthropic\.com/, r => r.fulfill({ status: r.request().method() === "OPTIONS" ? 204 : 401, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "*" }, contentType: "application/json", body: '{"type":"error","error":{"type":"authentication_error","message":"x"}}' }));
await p.addInitScript(() => { document.hasFocus = () => false; window.__a = []; window.__ec = {}; window.__TAURI__ = { core: { invoke: async (c, o) => { window.__a.push([Math.round(performance.now()), c, o]); if (c === "transcrire_mistral") return { text: "bonjour je teste la dictée" }; if (c === "version") return "0.3.4"; return null; } }, event: { listen: async (n, f) => { window.__ec[n] = f; } } }; });
await p.goto(s.url); await p.waitForFunction(() => window.__pret); await p.waitForTimeout(1500);
await p.evaluate(() => __ec.raccourci({ payload: "appui" })); await p.waitForTimeout(200); await p.evaluate(() => __ec.raccourci({ payload: "court" })); await p.waitForTimeout(2500);
await p.evaluate(() => { __a.length = 0; __ec.raccourci({ payload: "appui" }); }); await p.waitForTimeout(5000);
const etats = (await p.evaluate(() => __a)).filter(x => x[1] === "pastille").map(x => [x[0], x[2]]);
console.log(etats.map(([t, e]) => `${t - etats[0][0]} ms ${e.etat} ${e.texte || ""}`).join("\n"));
const src = fs.readFileSync("/home/user/perfectype/appli-pc/pastille/pastille.html", "utf8").replace(/<link rel="stylesheet"[^>]*>/, "");
const corr = src.replace('const avant = etat; etat = p.etat;', 'if (p.etat === "idle" && etat === "message") return;\n    const avant = etat; etat = p.etat;');
for (const [nom, html] of [["actuelle", src], ["corrigée", corr]]) {
  const q = await nav.newPage(); await q.addInitScript(() => { window.__inv = []; window.__TAURI__ = { core: { invoke: c => window.__inv.push([c, performance.now()]) }, event: { listen: (n, f) => { window.ecoute = f; }, emitTo() {} } }; });
  await q.route("**/*", r => r.fulfill({ contentType: "text/html", body: html })); await q.goto("http://x.test/");
  console.log(nom, await q.evaluate(async l => { let tm = 0; for (let i = 0; i < l.length; i++) { if (i) await new Promise(r => setTimeout(r, Math.min(1500, l[i][0] - l[i - 1][0]))); if (l[i][1].etat === "message") tm = performance.now(); ecoute({ payload: l[i][1] }); } await new Promise(r => setTimeout(r, 5000)); return "fenêtre cachée " + window.__inv.map(x => Math.round(x[1] - tm)).join(", ") + " ms après le message"; }, etats));
}
await nav.close(); s.stop(); process.exit(0);
