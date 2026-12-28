import { readFileSync } from "node:fs";
/* Les prompts d'une version de l'appli : constantes APPS et LANG_FOR_PROMPT, puis toute la section « Prompts »,
   évaluées avec un faux environnement (réglages par défaut de Fabien : Auto, listes, français, sans dictionnaire ni style). */
export function prompts(chemin){
  const src = readFileSync(chemin, "utf8");
  const apps = src.match(/  const APPS = \[[\s\S]*?\n  \];/)[0];
  const langues = src.match(/  const LANG_FOR_PROMPT = .*;/)[0];
  const debut = src.indexOf("/* ================= Prompts"), fin = src.indexOf("/* ================= Modes & chips");
  if (debut < 0 || fin < 0) throw new Error("Section Prompts introuvable dans " + chemin);
  const corps = `${apps}\n${langues}
    const allApps = () => APPS.concat(customApps.map(a => Object.assign({ custom: true }, a)));
    const appById = id => allApps().find(a => a.id === id) || APPS[0];
    ${src.slice(debut, fin)}
    return { buildPrompt, systemeDicter, promptDemande, promptDemandeClavier, esc4xml, extraireDoutes, livrer: typeof sansBrouillon === "function" ? sansBrouillon : t => t, choisir: f => { settings.app = f; } };`;
  const env = { settings: { app: "auto", lists: true, lang: "fr", target: "en", infos: "" }, dico: [], styleSamples: [], customApps: [],
    hist: [], ctx: { value: "" }, $: () => ({ hidden: true, set onclick(_) {} }), toast(){}, setStatus(){} };
  return new Function(...Object.keys(env), corps)(...Object.values(env));
}
