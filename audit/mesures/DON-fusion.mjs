// Test de propriétés de la fusion (js/synchro.js). Lancer : node DON-fusion.mjs
import { fusionner, suppressionsLocales, cles } from "/tmp/DON/js/synchro.js";
const J = JSON.stringify, N = 1_800_000_000_000;
let g = 1; const rnd = n => { g = (g + 0x6D2B79F5) | 0; let t = Math.imul(g ^ (g >>> 15), 1 | g); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) % n; }; // mulberry32
const vide = { mots: {}, style: {}, hist: {} };
function doc(nb, max) {
  const d = { mots: [], style: [], hist: [], infos: { v: "i" + rnd(4), t: rnd(3) }, supprimes: { mots: {}, style: {}, hist: {} } };
  for (let i = 0; i < nb; i++) {
    d.mots.push({ w: "mot" + rnd(max), auto: !!rnd(2), t: N - rnd(50) });
    d.style.push({ out: "s" + rnd(max), raw: "r", t: N - rnd(50) });
    const k = rnd(max); d.hist.push({ id: "h" + k, t: "x" + rnd(3), pin: !rnd(3), d: N - k * 10, ...(rnd(2) ? { m: N - rnd(50) } : {}) });
  }
  for (const n of ["mots", "style", "hist"]) if (rnd(2)) d.supprimes[n][{ mots: "mot", style: "s", hist: "h" }[n] + rnd(max)] = N - rnd(50);
  return norm(d);
}
const norm = d => fusionner(d, null, d.supprimes, N);
const F = (a, b) => fusionner(a, b, a.supprimes, N);
function essai(nom, nb, max, tours) {
  const r = { commutative: 0, idempotente: 0, associative: 0 }; let ex = {};
  for (let i = 0; i < tours; i++) {
    const a = doc(nb, max), b = doc(nb, max), c = doc(nb, max);
    if (J(F(a, b)) !== J(F(b, a))) r.commutative++;
    if (J(F(a, a)) !== J(a)) r.idempotente++;
    const x = F(F(a, b), c), y = F(a, F(b, c));
    if (J(x) !== J(y)) { r.associative++; for (const k of Object.keys(x)) if (J(x[k]) !== J(y[k])) ex[k] = (ex[k] || 0) + 1; }
  }
  console.log(nom, `échecs sur ${tours} :`, r, ex);
}
essai("Petites listes (sous les plafonds 12 / 80)", 5, 9, 20000);
essai("Grosses listes (plafonds atteints)", 150, 260, 1500);

// Appareil simulé, comme synchroniser() dans app.js
class App { constructor() { this.d = { mots: [], style: [], hist: [], infos: { v: "", t: 0 } }; this.base = null; this.tr = null; }
  sync(srv, t) { const tr = suppressionsLocales(this.d, this.base, this.tr, t), o = fusionner(this.d, srv.v, tr, t);
    this.d = JSON.parse(J(o)); this.base = cles(o); this.tr = o.supprimes; const ch = J(o) !== J(srv.v); if (ch) { srv.v = JSON.parse(J(o)); srv.n++; } return ch; } }
const H = (id, d, p = {}) => ({ id, t: "texte " + id, d, pin: false, ...p });
const srv = () => ({ v: null, n: 0 });
{ // Désépingler un vieux texte
  const s = srv(), a = new App(), b = new App();
  a.d.hist = [...Array(80)].map((_, i) => H("n" + i, N - i)); a.d.hist.push(H("vieux", N - 1e6, { pin: true, m: N }));
  a.sync(s, N); b.sync(s, N);
  const v = a.d.hist.find(h => h.id === "vieux"); v.pin = false; v.m = N + 10;
  a.sync(s, N + 11); b.sync(s, N + 20); a.sync(s, N + 30);
  console.log("Désépinglé sur A au-delà des 80 -> après passage de B, sur A :", J(a.d.hist.find(h => h.id === "vieux")));
}
{ // Restauration d'une vieille sauvegarde, synchro active
  const s = srv(), a = new App(), b = new App();
  a.d.mots = [{ w: "Vieux", t: N - 9e8 }, { w: "Garde", t: N - 9e8 }]; a.d.hist = [H("h1", N - 9e8)]; a.sync(s, N); b.sync(s, N);
  const sauvegarde = JSON.parse(J(a.d));
  a.d.mots = a.d.mots.filter(m => m.w !== "Vieux"); a.d.mots.unshift({ w: "Neuf", t: N + 1 }); a.d.hist = [H("h2", N + 1)]; // h1 et Vieux effacés par erreur
  a.sync(s, N + 2); b.d.hist.unshift(H("h3-de-B", N + 3)); b.sync(s, N + 4); a.sync(s, N + 5);
  a.d.mots = sauvegarde.mots; a.d.hist = sauvegarde.hist; // bouton Restaurer : base et traces pas touchées
  a.sync(s, N + 100); b.sync(s, N + 110);
  console.log("Restauration : mots A", a.d.mots.map(m => m.w), "hist A", a.d.hist.map(h => h.id), "| hist B", b.d.hist.map(h => h.id), "mots B", b.d.mots.map(m => m.w));
}
{ // Horloge en avance de 1 h sur l'appareil qui supprime
  const s = srv(), a = new App(), b = new App(); a.d.mots = [{ w: "Adeline", t: N - 9 }]; a.sync(s, N); b.sync(s, N);
  b.d.mots = []; b.sync(s, N + 36e5); a.sync(s, N + 60e3); a.d.mots = [{ w: "Adeline", t: N + 120e3 }]; a.sync(s, N + 130e3);
  console.log("Horloge +1 h, mot remis 2 min après :", a.d.mots.map(m => m.w), "(vide = remise perdue)");
}
{ // Poids des traces laissées par le plafond des 80 : 50 dictées par jour pendant 90 jours
  const s = srv(), a = new App(); let t = N, poids = {};
  for (let j = 0; j < 90; j++) { for (let k = 0; k < 50; k++) { t += 864e5 / 50; a.d.hist = [H("mb" + t.toString(36).slice(-6) + (k + 1000).toString(36), t, { t: "x".repeat(300), raw: "y".repeat(350) }), ...a.d.hist].slice(0, 80); a.sync(s, t); } if ([0, 6, 29, 89].includes(j)) poids[j + 1] = [J(s.v).length, Object.keys(s.v.supprimes.hist).length]; }
  console.log("Jour -> [octets du bloc, traces] :", J(poids), "écritures KV :", s.n);
}
{ // Trois appareils hors ligne, écritures croisées au hasard, sans plafond : rien ne se perd ?
  let pertes = 0; for (let e = 0; e < 500; e++) { const s = srv(), A = [new App(), new App(), new App()], tous = new Set(); let t = N;
    for (let i = 0; i < 40; i++) { t += 1000; const a = A[rnd(3)]; if (rnd(2)) { const id = "e" + e + "i" + i; a.d.hist.unshift(H(id, t)); tous.add(id); }
      else if (rnd(3) === 0) { const vieux = s.v && JSON.parse(J(s.v)); a.sync(s, t); if (vieux && rnd(2)) s.v = vieux; /* écriture écrasée par une autre */ } else a.sync(s, t); }
    for (let k = 0; k < 2; k++) A.forEach(a => a.sync(s, ++t));
    if (A.some(a => a.d.hist.length !== tous.size)) pertes++; }
  console.log("Écritures croisées KV : essais avec perte :", pertes, "/ 500"); }
