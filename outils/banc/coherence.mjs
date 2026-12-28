/* Banc d'essai de la relecture de cohérence (28/12) : des dictées et des demandes avec un passage mal entendu, et des
   phrases témoins, bizarres mais justes, qu'il ne faut pas « corriger ». Chaque façon de relire passe plusieurs fois.
   Une réponse est bonne si elle contient le mot attendu et plus le mot mal entendu (coherence.json) : pas de juge.
   node outils/banc/coherence.mjs <ancien app.js> <nouveau app.js> [passages]
   Clé : ANTHROPIC_API_KEY. Textes écrits à la main, rien de personnel : le dépôt est public. */
import { readFileSync, writeFileSync } from "node:fs";
import Anthropic from "../../js/vendor/anthropic.mjs";
import { prompts } from "./prompts.mjs";

const [ancienChemin, nouveauChemin, passages = "3", fichier = "coherence"] = process.argv.slice(2);
if (!ancienChemin || !nouveauChemin || !process.env.ANTHROPIC_API_KEY) { console.error("Usage : ANTHROPIC_API_KEY=… node coherence.mjs ancien.js nouveau.js [passages]"); process.exit(2); }
const client = new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY, dangerouslyAllowBrowser: true, maxRetries: 4 });
const MODELE = "claude-sonnet-5-5", PRIX = { entree: 2, ecrit: 2.5, lu: 0.1, sortie: 10 }, PRIX_OPUS = { entree: 4, ecrit: 5, lu: 0.2, sortie: 20 }; // $ par million de jetons
const ancien = prompts(ancienChemin), nouveau = prompts(nouveauChemin);
const lire = f => JSON.parse(readFileSync(new URL(`./${f}.json`, import.meta.url), "utf8"));
const cas = fichier === "fuites" ? [...lire("coherence"), ...lire("difficile")] : lire(fichier);
/* « fuites » (28/12, Fabien : « Hmm… » n'a rien à faire là) : tous les cas, et dix fois de plus ceux où Claude a déjà pensé tout haut
   dans le texte livré. L'effort bas, où il le faisait le plus, sert d'épreuve : il n'est pas utilisé dans l'appli. */
const PIEGES = ["sens-sang", "gite-jeep", "crois-broye", "crois-broye-2", "tete-assez", "sine-die", "trempes", "demande-ordre", "demande-calissons"];

// Essayé le 28/12 et écarté : une vérification à part, dans un second appel (pas plus juste, plus lente, elle abîmait les demandes)
const VARIANTES = fichier === "difficile" ? [
  // Le mode « précision » : qu'est-ce qui fait mieux que le réglage de base, sur des phrases plus dures ?
  { nom: "de base (Sonnet, moyen)", v: nouveau },
  { nom: "Sonnet, haut", v: nouveau, effort: "high" },
  { nom: "Sonnet, très haut", v: nouveau, effort: "xhigh" },
  { nom: "Opus, moyen", v: nouveau, effort: "medium", modele: "claude-opus-5-5" },
  { nom: "Opus, haut", v: nouveau, effort: "high", modele: "claude-opus-5-5" }
] : fichier === "fuites" ? [
  { nom: "de base (moyen)", v: nouveau },
  { nom: "épreuve (bas)", v: nouveau, effort: "low", pieges: true }
] : [
  { nom: "avant", v: ancien },
  { nom: "nouveau, effort haut", v: nouveau, effort: "high" },
  { nom: "nouveau", v: nouveau }
];

const PLAFOND = fichier === "fuites" ? 0.45 : 1.6; // $ : le compte est prépayé (vidé par un banc le 28/12), au-delà plus aucun appel ne part
let depense = 0;

async function appel(systeme, message, effort, modele = MODELE) {
  if (depense >= PLAFOND) throw new Error(`Plafond de ${PLAFOND} $ atteint`);
  const P = modele === MODELE ? PRIX : PRIX_OPUS;
  const t0 = Date.now(); let premier = 0;
  const s = client.beta.messages.stream({ model: modele, max_tokens: 16000, output_config: { effort }, betas: ["server-side-fallback-2026-07-01"], fallbacks: "default",
    system: [{ type: "text", text: systeme, cache_control: { type: "ephemeral" } }], messages: [{ role: "user", content: message }] });
  s.on("text", () => { premier ||= Date.now() - t0; });
  const m = await s.finalMessage(), u = m.usage;
  const cout = (u.input_tokens * P.entree + (u.cache_creation_input_tokens || 0) * P.ecrit + (u.cache_read_input_tokens || 0) * P.lu + u.output_tokens * P.sortie) / 1e6;
  depense += cout;
  return { texte: m.content.filter(b => b.type === "text").map(b => b.text).join("").trim(), ms: Date.now() - t0, sortie: u.output_tokens, cout };
}
async function essai(va, c) {
  const v = va.v, e = v.esc4xml;
  let r;
  if (c.demande) {
    const p = c.texte ? v.promptDemandeClavier(c.brut, c.texte) : v.promptDemande(c.brut, "", false);
    r = await appel(p.systeme, "<maintenant>lundi 28 décembre 2026, 17h00</maintenant>\n\n" + p.message, va.effort || p.effort, va.modele);
  } else {
    v.choisir("auto");
    r = await appel(v.systemeDicter(false), (c.appli ? `<appli>${e(c.appli)}</appli>\n\n` : "") + `<transcription>\n${e(c.brut)}\n</transcription>`, va.effort || v.buildPrompt("dicter", c.brut, "").effort, va.modele);
  }
  const { texte, doutes } = v.extraireDoutes(v.livrer(r.texte)), plat = texte.replace(/\s+/g, " ").replace(/’/g, "'");
  const ok = new RegExp(c.bon, "i").test(plat) && !(c.mauvais && new RegExp(c.mauvais, "i").test(plat));
  // Claude qui pense tout haut dans le texte livré (« Wait, let me correct that », « Correction : … », du texte autour des balises d'une demande)
  const bavard = /<\/?(texte|remplace|consigne)\b/i.test(plat) || /\b(wait|let me|hmm|correction :|je dois rendre|réflexion|je ne suis pas sûr|transcription)\b/i.test(plat) || !c.demande && plat.length > c.brut.length * 1.8 + 60;
  // Écrit quelque chose hors des balises, ou plusieurs balises : la réflexion a eu lieu, mais elle n'est pas livrée
  const rattrape = !/^<(texte|remplace)>(?:(?!<\/?\1>)[\s\S])*<\/\1>$/.test(r.texte.trim());
  return { ...r, entier: r.texte, texte: plat, doutes, bavard, rattrape, ok };
}

const res = [];
await Promise.all(VARIANTES.map(async va => {
  const file = fichier !== "fuites" ? cas.flatMap(c => Array.from({ length: Number(passages) }, () => c))
    : cas.flatMap(c => Array.from({ length: (va.pieges ? 0 : 2) + (PIEGES.includes(c.id) ? 10 : 0) }, () => c));
  const faire = async c => { try { res.push({ variante: va.nom, id: c.id, temoin: !!c.temoin, demande: !!c.demande, ...await essai(va, c) }); } catch (e) { res.push({ variante: va.nom, id: c.id, erreur: String(e && e.message || e).slice(0, 200) }); } };
  await faire(file.shift()); // le premier met le prompt en cache
  await Promise.all(Array.from({ length: 10 }, async () => { while (file.length) await faire(file.shift()); }));
}));
// Longues dictées (2 min et 6 min environ) : le temps, et combien de passages mal entendus sont réparés en chemin
const abimes = cas.filter(c => !c.demande && !c.temoin), sains = cas.filter(c => !c.demande && c.temoin).map(c => c.brut);
const melange = n => abimes.slice(0, n).map((c, i) => c.brut + " et sinon " + sains[i % sains.length]).join(" bon et puis ");
const longues = await Promise.all(VARIANTES.map(async va => (await Promise.all((fichier === "fuites" ? [] : fichier === "difficile" ? [10] : [10, 10, 23, 23]).map(async n => {
  if (depense >= PLAFOND) return "pas essayé (plafond)";
  const brut = (melange(n) + (n > 10 ? " bon et puis " + sains.join(" et après ") : "")), r = await essai(va, { brut, bon: "." });
  const faits = abimes.slice(0, n).filter(c => new RegExp(c.bon, "i").test(r.texte)).length;
  return `${brut.split(" ").length} mots en ${(r.ms / 1000).toFixed(1)} s, ${faits}/${n} réparés`;
}))).join(" ; ")));
writeFileSync(new URL("./resultats-coherence.json", import.meta.url), JSON.stringify(res, null, 1));

const quantile = (l, q) => { const t = [...l].sort((a, b) => a - b); return t.length ? t[Math.min(t.length - 1, Math.floor(q * t.length))] : 0; };
const taux = l => `${l.filter(x => x.ok).length}/${l.length}`;
let md = `## Relecture de cohérence (${MODELE}, ${passages} passages)\n\n| Variante | Dictées réparées | Demandes réparées | Témoins intacts | Doutes sur témoins | Temps médian | 9 fois sur 10 sous | Coût pour 1000 | Pense tout haut | Hors balises (pas livré) | Erreurs |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n`;
for (const va of VARIANTES) {
  const l = res.filter(r => r.variante === va.nom && !r.erreur), t = l.filter(r => r.temoin), s = l.map(r => r.ms);
  md += `| ${va.nom} | ${taux(l.filter(r => !r.temoin && !r.demande))} | ${taux(l.filter(r => !r.temoin && r.demande))} | ${taux(t)} | ${t.filter(r => r.doutes.length).length} | ${(quantile(s, .5) / 1000).toFixed(1)} s | ${(quantile(s, .9) / 1000).toFixed(1)} s | ${(l.reduce((a, r) => a + r.cout, 0) / (l.length || 1) * 1000).toFixed(2)} $ | ${l.filter(r => r.bavard).length} | ${l.filter(r => r.rattrape).length} | ${res.filter(r => r.variante === va.nom && r.erreur).length} |\n`;
}
md += `\nCoût total : ${depense.toFixed(2)} $\n\n${VARIANTES.map((va, i) => `Longues dictées, ${va.nom} : ${longues[i]}`).join("\n\n")}\n\n### Ratés\n\n`;
for (const r of res) if (!r.ok || r.bavard) md += `- ${r.variante} · ${r.id} : ${r.erreur || r.texte}${r.doutes && r.doutes.length ? " · doute " + JSON.stringify(r.doutes) : ""}\n`;
md += `\n### Réponses entières avec du texte hors des balises\n\n`;
for (const r of res) if (r.rattrape && r.variante !== "avant") md += `- ${r.variante} · ${r.id} : ${r.entier.replace(/\s+/g, " ")}\n`;
md += `\n### Un exemple par cas (${VARIANTES.at(-1).nom})\n\n`;
for (const c of cas) { const r = res.find(x => x.variante === VARIANTES.at(-1).nom && x.id === c.id); if (r) md += `- ${c.id} : ${r.erreur || r.texte}\n`; }
console.log(md);
