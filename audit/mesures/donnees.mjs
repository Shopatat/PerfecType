// Données d'essai inventées : 80 dictées (dont le champ « contexte »), 200 mots, 12 exemples de style, 120 jours d'activité.
const M = "bonjour réunion dossier demain rendez-vous projet client devis facture livraison équipe semaine planning message photo maison voiture enfants école train billet hôtel vacances travail appli clavier texte version bouton écran liste courses pain lait café merci bientôt possible matin soir après-midi avant ensuite parce vraiment simplement peut-être toujours".split(" ");
let g = 7; const r = () => (g = (g * 16807) % 2147483647) / 2147483647;
export const phrase = n => { let s = ""; for (let i = 0; i < n; i++) s += (i ? " " : "") + M[Math.floor(r() * M.length)] + (i % 12 === 11 ? "." : ""); return s[0].toUpperCase() + s.slice(1) + "."; };
export function donnees(){
  g = 7; const now = Date.now(), hist = [], days = {};
  for (let i = 0; i < 80; i++) { const n = i % 10 === 0 ? 400 : 20 + Math.floor(r() * 90); hist.push({ id: "h" + i, t: phrase(n), raw: "euh " + phrase(Math.round(n * 1.2)), ctx: i % 3 ? "" : phrase(120), mode: "dicter", tone: i % 2 ? "Clavier · Auto (Claude)" : "Auto", d: now - i * 5400e3, pin: i % 25 === 3, ...(i % 15 === 2 ? { doutes: [{ t: "projet" }] } : {}) }); }
  for (let i = 0; i < 120; i++) { const x = new Date(now - i * 864e5); days[x.getFullYear() + "-" + String(x.getMonth() + 1).padStart(2, "0") + "-" + String(x.getDate()).padStart(2, "0")] = Math.floor(r() * 900); }
  return {
    settings: { auto: true, copy: false, lists: true, learn: true, lang: "fr", app: "auto", mode: "dicter", appearance: "light", targets: ["en"], target: "en", model: "claude-sonnet-5-5", stt: "mistral", direct: true, sons: true, haptique: "moyen", autoV1: true, sonnetV1: true, totauxClavierV1: true, infos: "Camille Essai\n1 rue des Tests, Lyon\ncamille@exemple.fr" },
    cles: { claude: "sk-factice", mistral: "factice" },
    dico: Array.from({ length: 200 }, (_, i) => ({ w: M[i % M.length][0].toUpperCase() + M[i % M.length].slice(1) + i, auto: i % 2 === 0, t: now - i * 1e6 })),
    style: Array.from({ length: 12 }, (_, i) => ({ raw: phrase(60), out: phrase(50), app: "auto", t: now - i * 1e7 })),
    hist, totals: { min: 900, count: 1500, words: 90000, tics: 4000, days, sec: 30000, motsSec: 70000 }, onb: true, draft: "Bonjour, ceci est un essai.", ctx: ""
  };
}
