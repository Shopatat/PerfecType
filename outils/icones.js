// Génère les icônes PNG de l'appli à partir d'un SVG : node outils/icones.js (besoin de Playwright).
// Icône « L'onde chromée » : cinq barres en métal poli sur le dégradé violet de l'appli, avec deux éclats.
const { chromium } = require("playwright");
const path = require("path");
const BARRES = [[105, 96], [175, 220], [241, 330], [307, 190], [377, 84]];
const ECLATS = [[404, 132, 5.2], [446, 196, 2.2]];
// Variantes iOS 18+ : « sombre » (fond nuit, barres lilas qui brillent) et « teintée » (gris, l'iPhone y met sa couleur).
const FONDS = {
  clair: `<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#4C1487"/><stop offset=".48" stop-color="#7422B8"/><stop offset="1" stop-color="#C043E6"/></linearGradient>`,
  sombre: `<radialGradient id="g" cx=".5" cy=".42" r=".75"><stop offset="0" stop-color="#2A1046"/><stop offset=".55" stop-color="#160A26"/><stop offset="1" stop-color="#0A0611"/></radialGradient>`,
  teintee: `<linearGradient id="g"><stop offset="0" stop-color="#000"/></linearGradient>`
};
const METAUX = {
  clair: `<stop offset="0" stop-color="#FFFFFF"/><stop offset=".42" stop-color="#E6E0EE"/><stop offset=".5" stop-color="#B2A6C4"/><stop offset=".62" stop-color="#F4F0F8"/><stop offset="1" stop-color="#CABFD8"/>`,
  sombre: `<stop offset="0" stop-color="#F6E6FF"/><stop offset=".42" stop-color="#D9A6F5"/><stop offset=".5" stop-color="#9A5CC8"/><stop offset=".62" stop-color="#E7C4FA"/><stop offset="1" stop-color="#B46CF0"/>`,
  teintee: `<stop offset="0" stop-color="#FFFFFF"/><stop offset=".42" stop-color="#E2E2E2"/><stop offset=".5" stop-color="#A8A8A8"/><stop offset=".62" stop-color="#F0F0F0"/><stop offset="1" stop-color="#C4C4C4"/>`
};
const svg = (echelle, variante = "clair") => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <defs>
    ${FONDS[variante]}
    <linearGradient id="metal" x1="0" y1="0" x2="0" y2="1">${METAUX[variante]}</linearGradient>
    <filter id="lueur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>
  </defs>
  <rect width="512" height="512" fill="url(#g)"/>
  ${variante === "sombre" ? `<g transform="translate(256 256) scale(${echelle}) translate(-256 -256)" filter="url(#lueur)" opacity=".55">${BARRES.map(([x, h]) => `<rect x="${x}" y="${256 - h / 2}" width="32" height="${h}" rx="16" fill="#B23FE8"/>`).join("")}</g>` : ""}
  <g transform="translate(256 256) scale(${echelle}) translate(-256 -256)">
    ${BARRES.map(([x, h]) => `<rect x="${x}" y="${256 - h / 2}" width="32" height="${h}" rx="16" fill="url(#metal)"/>`).join("")}
    ${ECLATS.map(([x, y, s]) => `<path transform="translate(${x} ${y}) scale(${s})" d="M0-10C1-3 3-1 10 0C3 1 1 3 0 10C-1 3-3 1-10 0C-3-1-1-3 0-10Z" fill="${variante === "sombre" ? "#F3DDFF" : "#fff"}"/>`).join("")}
  </g></svg>`;
(async () => {
  const b = await chromium.launch(); const p = await b.newPage();
  const dossier = process.argv[2] || path.join(__dirname, "..", "icons");
  for (const [n, size, ech] of [["icon-180.png", 180, 1], ["icon-192.png", 192, 1], ["icon-512.png", 512, 1], ["icon-512-maskable.png", 512, .8]]) {
    await p.setViewportSize({ width: size, height: size });
    await p.setContent(`<style>html,body{margin:0}svg{width:${size}px;height:${size}px;display:block}</style>${svg(ech)}`);
    await p.screenshot({ path: path.join(dossier, n) });
  }
  // Icônes de l'appli iPhone (Capacitor) : 1024 px, sans transparence, en clair, sombre et teintée.
  await p.setViewportSize({ width: 1024, height: 1024 });
  const jeu = path.join(__dirname, "..", "appli-ios", "ios", "App", "App", "Assets.xcassets", "AppIcon.appiconset");
  for (const [n, v] of [["AppIcon-512@2x.png", "clair"], ["AppIcon-sombre.png", "sombre"], ["AppIcon-teintee.png", "teintee"]]) {
    await p.setContent(`<style>html,body{margin:0}svg{width:1024px;height:1024px;display:block}</style>${svg(1, v)}`);
    await p.screenshot({ path: path.join(jeu, n) });
  }
  await b.close();
})();
