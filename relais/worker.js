/* Relais PerfecType (Cloudflare Workers, offre gratuite).
   Pour les proches de Fabien, qui n'ont pas de clés API : l'appli envoie son code d'invitation à la place d'une clé,
   le relais vérifie le code, met la vraie clé (gardée en secret chez Cloudflare) et transmet tel quel à Claude,
   Groq ou Mistral. Rien n'est stocké ni journalisé : l'audio et le texte passent, c'est tout.

   Secrets (posés par .github/workflows/relais.yml) :
     CODES          codes d'invitation acceptés, séparés par des virgules
     CLE_ANTHROPIC  clé Claude (idéalement une clé à part, dans un espace de travail avec plafond de dépenses)
     CLE_GROQ       clé Groq
     CLE_MISTRAL    clé Mistral
   Adresses : /anthropic/v1/messages, /groq/openai/v1/audio/transcriptions, /mistral/v1/audio/transcriptions */

const SERVICES = {
  anthropic: { hote: "https://api.anthropic.com", chemins: ["/v1/messages"], cle: "CLE_ANTHROPIC" },
  groq: { hote: "https://api.groq.com", chemins: ["/openai/v1/audio/transcriptions"], cle: "CLE_GROQ" },
  mistral: { hote: "https://api.mistral.ai", chemins: ["/v1/audio/transcriptions"], cle: "CLE_MISTRAL" }
};
// Garde-fous de coût : pas d'Opus par le relais, et des réponses bornées (la dictée la plus longue en demande 8000).
const MODELES_CLAUDE = ["claude-sonnet-5-5", "claude-haiku-5-5"];
const JETONS_MAX = 8000;
const AUDIO_MAX = 25 * 1024 * 1024;

function cors(req, h = new Headers()) {
  h.set("Access-Control-Allow-Origin", "*");
  h.set("Access-Control-Allow-Methods", "POST, OPTIONS");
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

export default {
  async fetch(req, env) {
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(req) });
    const url = new URL(req.url);
    if (req.method === "GET" && url.pathname === "/") return new Response("PerfecType", { headers: cors(req) });
    if (req.method !== "POST") return erreur(req, 405, "Méthode refusée.");

    const [, nom, ...reste] = url.pathname.split("/");
    const s = SERVICES[nom], chemin = "/" + reste.join("/");
    if (!s || !s.chemins.includes(chemin)) return erreur(req, 404, "Adresse inconnue.");

    // Le code arrive là où l'appli mettrait une clé : x-api-key pour Claude, Authorization: Bearer pour les autres.
    const code = (req.headers.get("x-api-key") || (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "")).trim();
    const codes = String(env.CODES || "").split(",").map(c => c.trim()).filter(c => c.length >= 12);
    if (!code || !codes.some(c => memeTexte(c, code))) return erreur(req, 401, "Code d'invitation refusé.");
    const cle = env[s.cle];
    if (!cle) return erreur(req, 503, "Service pas configuré sur le relais.");

    const h = new Headers();
    for (const [k, v] of req.headers) {
      const n = k.toLowerCase();
      if (n === "content-type" || n.startsWith("anthropic-")) h.set(k, v);
    }
    let corps = req.body;
    if (nom === "anthropic") {
      h.set("x-api-key", cle);
      let j; try { j = await req.json(); } catch { return erreur(req, 400, "Requête illisible."); }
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
