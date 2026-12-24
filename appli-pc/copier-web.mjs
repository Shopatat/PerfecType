// Copie l'appli web (racine du dépôt) dans www/, que Tauri embarque dans l'appli PC, avec la pastille d'écoute.
// L'appli web reste la seule source : on ne modifie rien ici, on recopie (comme appli-ios/copier-web.mjs).
import { cpSync, rmSync, mkdirSync, existsSync } from "node:fs";

const racine = new URL("../", import.meta.url);
const www = new URL("./www/", import.meta.url);
const aCopier = ["index.html", "manifest.webmanifest", "css", "js", "icons", "polices", "sons"];

rmSync(www, { recursive: true, force: true });
mkdirSync(www);
for (const nom of aCopier) cpSync(new URL(nom, racine), new URL(nom, www), { recursive: true });
cpSync(new URL("./pastille/pastille.html", import.meta.url), new URL("pastille.html", www));
// Adresse du relais des proches (posée par appli-pc.yml, jamais dans le dépôt) : sans code, le code est tapé dans l'appli
const relais = new URL("./relais.json", import.meta.url);
if (existsSync(relais)) cpSync(relais, new URL("relais.json", www));
console.log("Appli web copiée dans www/ :", aCopier.join(", "), "+ pastille.html");
