/* Relais PerfecType (Cloudflare Workers, offre gratuite).
   Pour les proches de Fabien, qui n'ont pas de clés API : l'appli envoie son code d'invitation à la place d'une clé,
   le relais vérifie le code, met la vraie clé (gardée en secret chez Cloudflare) et transmet tel quel à Claude
   ou à Mistral (Voxtral, seul service de transcription depuis le 15/12 : plus de Groq). Rien n'est stocké ni journalisé : l'audio et le texte passent, c'est tout.

   Secrets (posés par .github/workflows/relais.yml) :
     CODES          codes d'invitation acceptés, séparés par des virgules
     CLE_ANTHROPIC  clé Claude (idéalement une clé à part, dans un espace de travail avec plafond de dépenses)
     CLE_MISTRAL    clé Mistral
   Adresses : /anthropic/v1/messages, /mistral/v1/audio/transcriptions

   Synchronisation entre appareils (08/12) : GET/PUT /synchro, avec l'en-tête x-synchro (64 caractères hexadécimaux,
   tirés de la phrase secrète sur l'appareil). Le relais garde un bloc déjà chiffré par l'appli (XChaCha20-Poly1305) :
   il ne peut pas le lire. Rangé dans KV (liaison SYNCHRO) sous l'empreinte SHA-256 du jeton, jamais le jeton lui-même.
   Pas de code d'invitation ici : Adeline n'en a pas, et sans la phrase on ne trouve ni ne lit rien. */

const SERVICES = {
  anthropic: { hote: "https://api.anthropic.com", chemins: ["/v1/messages"], cle: "CLE_ANTHROPIC" },
  mistral: { hote: "https://api.mistral.ai", chemins: ["/v1/audio/transcriptions"], cle: "CLE_MISTRAL" }
};
// Garde-fous de coût : pas d'Opus par le relais, et des réponses bornées (la dictée la plus longue en demande 16000, réflexion comprise).
const MODELES_CLAUDE = ["claude-sonnet-5-5", "claude-haiku-5-5"];
const JETONS_MAX = 16000;
const AUDIO_MAX = 25 * 1024 * 1024;
const TEXTE_MAX = 1024 * 1024;
// Seuls les champs que l'appli envoie passent (js/ia.js, IA.swift, IA.java) : un nouveau champ doit être ajouté ici aussi
const CHAMPS_CLAUDE = ["model", "max_tokens", "system", "messages", "output_config", "stream"];
const ENTETES = ["content-type", "anthropic-version", "anthropic-beta", "anthropic-dangerous-direct-browser-access"];
const BETAS = ["server-side-fallback-2026-07-01"];
// Trop de demandes en une minute (bien au-delà d'une dictée) : on refuse. Sans la liaison (essai en local), on laisse passer.
const trop = async (limite, cle) => limite ? !(await limite.limit({ key: cle })).success : false;

function cors(req, h = new Headers()) {
  h.set("Access-Control-Allow-Origin", "*");
  h.set("Access-Control-Allow-Methods", "GET, PUT, POST, OPTIONS");
  h.set("Access-Control-Allow-Headers", req.headers.get("Access-Control-Request-Headers") || "*");
  h.set("Access-Control-Max-Age", "86400");
  return h;
}
const erreur = (req, status, message) => new Response(JSON.stringify({ type: "error", error: { type: "relais", message } }),
  { status, headers: cors(req, new Headers({ "content-type": "application/json" })) });

// Comparaison à durée constante, pour ne rien laisser deviner du code par le temps de réponse.
function memeTexte(a, b) {
  if (a.length !== b.length) return false;
  let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

const SYNCHRO_MAX = 1024 * 1024;            // le bloc pèse quelques dizaines de Ko
const SYNCHRO_DUREE = 180 * 86400;          // sans écriture pendant 6 mois, il est oublié ; chaque appareil garde ses données et le recrée
async function synchro(req, env) {
  if (!env.SYNCHRO) return erreur(req, 503, "Synchronisation pas configurée sur le relais.");
  const jeton = (req.headers.get("x-synchro") || "").trim().toLowerCase();
  if (await trop(env.LIMITE_SYNCHRO, req.headers.get("cf-connecting-ip") || "")) return erreur(req, 429, "Trop de synchronisations, réessaie dans une minute.");
  if (!/^[0-9a-f]{64}$/.test(jeton)) return erreur(req, 401, "Jeton de synchronisation manquant.");
  const empreinte = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(jeton)))].map(b => b.toString(16).padStart(2, "0")).join("");
  const cle = "s/" + empreinte;
  if (req.method === "GET") {
    const v = await env.SYNCHRO.get(cle, "arrayBuffer");
    if (!v) return new Response(null, { status: 204, headers: cors(req) });
    return new Response(v, { headers: cors(req, new Headers({ "content-type": "application/octet-stream", "cache-control": "no-store" })) });
  }
  if (req.method === "PUT") {
    if (Number(req.headers.get("content-length") || 0) > SYNCHRO_MAX) return erreur(req, 413, "Données trop grosses.");
    const corps = await req.arrayBuffer();
    if (corps.byteLength > SYNCHRO_MAX) return erreur(req, 413, "Données trop grosses.");
    if (corps.byteLength < 41) return erreur(req, 400, "Données illisibles."); // nonce (24) + étiquette (16) au minimum
    await env.SYNCHRO.put(cle, corps, { expirationTtl: SYNCHRO_DUREE });
    return new Response(null, { status: 204, headers: cors(req) });
  }
  return erreur(req, 405, "Méthode refusée.");
}

export default {
  async fetch(req, env) {
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
    const url = new URL(req.url);
    if (req.method === "GET" && url.pathname === "/") return new Response("PerfecType", { headers: cors(req) });
    if (url.pathname === "/synchro") return synchro(req, env);
    if (req.method !== "POST") return erreur(req, 405, "Méthode refusée.");

    const [, nom, ...reste] = url.pathname.split("/");
    const s = SERVICES[nom], chemin = "/" + reste.join("/");
    if (!s || !s.chemins.includes(chemin)) return erreur(req, 404, "Adresse inconnue.");

    // Le code arrive là où l'appli mettrait une clé : x-api-key pour Claude, Authorization: Bearer pour les autres.
    const code = (req.headers.get("x-api-key") || (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "")).trim();
    const codes = String(env.CODES || "").split(",").map(c => c.trim()).filter(c => c.length >= 12);
    if (!code || !codes.some(c => memeTexte(c, code))) return erreur(req, 401, "Code d'invitation refusé.");
    if (await trop(env.LIMITE_IA, code)) return erreur(req, 429, "Trop de demandes, réessaie dans une minute.");
    const cle = env[s.cle];
    if (!cle) return erreur(req, 503, "Service pas configuré sur le relais.");

    const h = new Headers();
    for (const [k, v] of req.headers) {
      const n = k.toLowerCase();
      if (n === "anthropic-beta") { const b = v.split(",").map(x => x.trim()).filter(x => BETAS.includes(x)); if (b.length) h.set(k, b.join(",")); }
      else if (ENTETES.includes(n)) h.set(k, v);
    }
    let corps = req.body;
    if (nom === "anthropic") {
      h.set("x-api-key", cle);
      const brut = await req.text();
      if (brut.length > TEXTE_MAX) return erreur(req, 413, "Texte trop long.");
      let recu; try { recu = JSON.parse(brut); } catch { return erreur(req, 400, "Requête illisible."); }
      if (!recu || typeof recu !== "object") return erreur(req, 400, "Requête illisible.");
      const j = {}; for (const c of CHAMPS_CLAUDE) if (recu[c] !== undefined) j[c] = recu[c];
      if (recu.fallbacks === "default") j.fallbacks = "default";
      if (!MODELES_CLAUDE.includes(j.model)) j.model = MODELES_CLAUDE[0];
      j.max_tokens = Math.min(Number(j.max_tokens) || 1000, JETONS_MAX);
      corps = JSON.stringify(j);
    } else {
      h.set("authorization", "Bearer " + cle);
      if (Number(req.headers.get("content-length") || 0) > AUDIO_MAX) return erreur(req, 413, "Morceau trop gros.");
      // Lu en entier (quelques centaines de Ko) : le service reçoit une longueur connue, comme depuis l'appli.
      corps = await req.arrayBuffer();
      if (corps.byteLength > AUDIO_MAX) return erreur(req, 413, "Morceau trop gros.");
    }

    let rep;
    try { rep = await fetch(s.hote + chemin, { method: "POST", headers: h, body: corps }); }
    catch { return erreur(req, 502, "Le service ne répond pas."); }
    // Une clé du relais refusée ne doit pas passer pour un code refusé : l'appli dirait « clé refusée » et arrêterait tout.
    const statut = rep.status === 401 || rep.status === 403 ? 502 : rep.status;
    const hr = cors(req, new Headers(rep.headers));
    return new Response(rep.body, { status: statut, headers: hr });
  }
};
