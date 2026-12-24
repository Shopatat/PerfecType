// Copie l'appli web (racine du dépôt) dans www/, que Capacitor embarque dans l'appli iPhone.
// L'appli web reste la seule source : on ne modifie rien ici, on recopie.
import { cpSync, rmSync, mkdirSync } from "node:fs";

const racine = new URL("../", import.meta.url);
const www = new URL("./www/", import.meta.url);
const aCopier = ["index.html", "manifest.webmanifest", "sw.js", "css", "js", "icons", "polices", "sons"];

rmSync(www, { recursive: true, force: true });
mkdirSync(www);
for (const nom of aCopier) cpSync(new URL(nom, racine), new URL(nom, www), { recursive: true });
console.log("Appli web copiée dans www/ :", aCopier.join(", "));
