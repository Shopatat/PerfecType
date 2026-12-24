// Copie l'appli web (racine du dépôt) dans www/, que Capacitor embarque dans l'appli Android.
// L'appli web reste la seule source : on ne modifie rien ici, on recopie (comme appli-ios et appli-pc).
import { cpSync, rmSync, mkdirSync, existsSync } from "node:fs";

const racine = new URL("../", import.meta.url);
const www = new URL("./www/", import.meta.url);
const aCopier = ["index.html", "manifest.webmanifest", "css", "js", "icons", "polices", "sons"];

rmSync(www, { recursive: true, force: true });
mkdirSync(www);
for (const nom of aCopier) cpSync(new URL(nom, racine), new URL(nom, www), { recursive: true });
// Adresse du relais des proches (posée par appli-android.yml, jamais dans le dépôt) : sans code, le code est tapé dans l'appli
const relais = new URL("./relais.json", import.meta.url);
if (existsSync(relais)) cpSync(relais, new URL("relais.json", www));
console.log("Appli web copiée dans www/ :", aCopier.join(", "));
