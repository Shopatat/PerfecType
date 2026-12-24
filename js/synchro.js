/* Synchronisation entre appareils (08/12/2026, demande de Fabien) : dictionnaire, style appris, Mes infos et historique,
   partagés entre l'iPhone et le PC d'une même personne par le relais (relais/worker.js, GET/PUT /synchro).

   Chiffrement de bout en bout : tout est chiffré ici avant de partir (XChaCha20-Poly1305), avec une clé tirée d'une
   phrase secrète tapée sur chaque appareil (PBKDF2-SHA256, 200 000 tours). Le relais ne reçoit qu'un bloc illisible
   et un jeton tiré de la même phrase (qui ne permet pas de retrouver la clé). La phrase n'est gardée nulle part.
   Cryptographie en JavaScript pur (@noble/ciphers et @noble/hashes, empaquetés dans js/vendor/noble.mjs avec esbuild),
   pas crypto.subtle, dont la présence n'est pas garantie dans la coque iPhone (capacitor://).

   Fusion sans perte, la même sur chaque appareil (donc les appareils tombent d'accord et arrêtent d'écrire) :
   union des deux côtés, la version la plus récente d'une même entrée gagne (t pour les mots et le style, m || d pour
   l'historique), une suppression laisse une trace datée (« supprimes ») qui l'emporte sur toute version plus ancienne.
   Les suppressions sont notées au moment du geste (noterSuppression). */

let noble = null;
const charger = () => noble ? Promise.resolve(noble) : import("./vendor/noble.mjs").then(m => (noble = m));

export const hex = b => Array.from(b, x => x.toString(16).padStart(2, "0")).join("");
const deHex = h => new Uint8Array((h.match(/../g) || []).map(x => parseInt(x, 16)));
export const normPhrase = p => String(p || "").normalize("NFC").trim().replace(/\s+/g, " ").toLowerCase();

export async function deriver(phrase){
  const n = await charger(), enc = new TextEncoder();
  const k = n.pbkdf2(n.sha256, enc.encode(normPhrase(phrase)), enc.encode("perfectype-synchro-v1"), { c: 200000, dkLen: 64 });
  return { cle: hex(k.slice(0, 32)), jeton: hex(k.slice(32)) };
}
export async function chiffrer(cle, texte){
  const n = await charger(), nonce = n.randomBytes(24);
  const ct = n.xchacha20poly1305(deHex(cle), nonce).encrypt(new TextEncoder().encode(texte));
  const b = new Uint8Array(24 + ct.length); b.set(nonce); b.set(ct, 24); return b;
}
export async function dechiffrer(cle, b){
  const n = await charger();
  return new TextDecoder().decode(n.xchacha20poly1305(deHex(cle), b.slice(0, 24)).decrypt(b.slice(24)));
}

/* ---------- Fusion ---------- */
const GARDE_TRACES = 90 * 864e5; // une trace de suppression sert 90 jours, le temps que chaque appareil soit passé
const LISTES = {
  mots:  { cle: d => String(d.w || "").toLowerCase(), date: d => d.t || 0, rang: d => d.t || 0 },
  style: { cle: x => String(x.out || ""), date: x => x.t || 0, rang: x => x.t || 0 },
  hist:  { cle: h => String(h.id || ""), date: h => h.m || h.d || 0, rang: h => h.d || 0 } // rangé par date de dictée, pas de retouche
};
const valide = { mots: d => d && typeof d.w === "string" && d.w.trim(), style: x => x && typeof x.out === "string" && x.out, hist: h => h && h.id && typeof h.t === "string" };
const json = x => JSON.stringify(x);
// Ordre total et identique partout : rang décroissant, puis clé, puis contenu (pas d'aller-retour sans fin entre deux appareils)
const ordre = (L, a, b) => (L.rang(b) - L.rang(a)) || (L.cle(a) < L.cle(b) ? -1 : L.cle(a) > L.cle(b) ? 1 : 0) || (json(a) < json(b) ? -1 : json(a) > json(b) ? 1 : 0);

/* Une suppression est notée au moment du geste, avec son heure (24/12). Avant, on la devinait en comparant avec les entrées
   connues à la dernière synchro : un texte écarté par le plafond de 80 passait pour supprimé, et l'autre appareil l'effaçait
   même s'il venait d'y être épinglé. */
export function noterSuppression(traces, liste, elements, quand){
  const t = { mots: {}, style: {}, hist: {}, ...(traces || {}) };
  t[liste] = { ...t[liste] };
  elements.forEach(x => { const k = LISTES[liste].cle(x); t[liste][k] = Math.max(t[liste][k] || 0, quand); });
  return t;
}
/* 80 textes non épinglés au plus. Un texte écarté qui avait été modifié (désépinglé) laisse une trace à la date de sa
   modification : sinon l'autre appareil ramène sa vieille version épinglée. Une épingle plus récente l'emporte toujours. */
export function plafonner(hist, traces){
  const L = LISTES.hist, tri = (x, y) => ordre(L, x, y), reste = hist.filter(h => !h.pin).sort(tri), ecartes = reste.slice(80).filter(h => h.m);
  for (const h of ecartes) traces = noterSuppression(traces, "hist", [h], h.m);
  return { hist: hist.filter(h => h.pin).concat(reste.slice(0, 80)).sort(tri), traces };
}
/* Sauvegarde restaurée alors que la synchro est active : tout s'ajoute. Seul ce qui avait été supprimé depuis est redaté, sinon
   les traces l'effaceraient aussitôt partout ; le reste garde sa date (une vieille version ne passe pas devant une plus récente). */
export function restaurerAvecSynchro(sauvegarde, local, traces, maintenant){
  const r = {};
  for (const n of Object.keys(LISTES)) {
    const L = LISTES[n], tr = (traces && traces[n]) || {};
    r[n] = (sauvegarde[n] || []).filter(valide[n]).map(x => tr[L.cle(x)] >= L.date(x) ? { ...x, [n === "hist" ? "m" : "t"]: maintenant } : x);
  }
  r.infos = sauvegarde.infos && sauvegarde.infos !== local.infos.v ? { v: sauvegarde.infos, t: maintenant } : local.infos;
  return fusionner(r, local, traces, maintenant);
}
/* Première synchro d'un appareil : deux « Mes infos » différentes sont gardées l'une sous l'autre. */
export function infosPremiere(ici, la, maintenant){
  const a = String((ici && ici.v) || "").trim(), b = String((la && la.v) || "").trim();
  if (!a || !b || a === b) return ici;
  return { v: a.includes(b) ? a : b.includes(a) ? b : b + "\n\n" + a, t: maintenant };
}

export function fusionner(local, distant, traces, maintenant){
  distant = distant || {};
  const supp = {};
  for (const n of Object.keys(LISTES)) {
    const a = (traces && traces[n]) || {}, b = (distant.supprimes && distant.supprimes[n]) || {}, m = {};
    for (const k of Object.keys(a).concat(Object.keys(b)).sort()) {
      const t = Math.max(a[k] || 0, b[k] || 0);
      if (maintenant - t < GARDE_TRACES) m[k] = t;
    }
    supp[n] = m;
  }
  const doc = { v: 1 };
  for (const n of Object.keys(LISTES)) {
    const L = LISTES[n], par = new Map();
    for (const x of (local[n] || []).concat(distant[n] || [])) {
      if (!valide[n](x)) continue;
      const k = L.cle(x), p = par.get(k);
      if (!p || L.date(x) > L.date(p) || (L.date(x) === L.date(p) && json(x) > json(p))) par.set(k, x);
    }
    let l = [...par.values()].filter(x => !(supp[n][L.cle(x)] >= L.date(x))).sort((x, y) => ordre(L, x, y));
    if (n === "style") l = l.slice(0, 12);
    if (n === "hist") {
      const p = plafonner(l, null); l = p.hist;
      if (p.traces) { // même ordre de clés partout, pour que les appareils écrivent le même bloc
        const t = { ...supp.hist, ...p.traces.hist };
        supp.hist = Object.fromEntries(Object.keys(t).sort().filter(k => maintenant - t[k] < GARDE_TRACES).map(k => [k, t[k]]));
      }
    }
    doc[n] = l;
  }
  const ia = local.infos || { v: "", t: 0 }, ib = distant.infos || { v: "", t: 0 };
  doc.infos = (ib.t > ia.t || (ib.t === ia.t && String(ib.v) > String(ia.v))) ? { v: String(ib.v || ""), t: ib.t || 0 } : { v: String(ia.v || ""), t: ia.t || 0 };
  doc.supprimes = supp;
  return doc;
}
