// La recherche clignote-t-elle ? Opacité de la 1re carte juste après chaque lettre. node 11-frappe-recherche.mjs <dossier>
import { servir, lancer, page } from "./commun.mjs"; const s = await servir(process.argv[2]), nav = await lancer(); const p = await page(nav, s.url, { cpu: 1 }); await p.waitForTimeout(1500);
await p.evaluate(() => document.querySelector('.tab[data-v="histo"]').click()); await p.waitForTimeout(700); await p.focus("#q"); const l = [];
for (const c of "projet") { await p.keyboard.type(c); l.push(await p.evaluate(() => +getComputedStyle(document.querySelector(".hitem")).opacity)); await p.waitForTimeout(300); } console.log("opacité après chaque lettre", l); await nav.close(); s.stop();
