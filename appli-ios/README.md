# PerfecType sur iPhone (appli native)

Une coque [Capacitor](https://capacitorjs.com) autour de l'appli web : la même appli, mais installée comme une vraie appli iPhone, sans Safari.
L'appli web à la racine du dépôt reste la seule source. `npm run sync` la recopie dans `www/`, puis dans le projet Xcode (`ios/`).

## Compilation

GitHub la compile tout seul sur un Mac (workflow « Appli iPhone ») à chaque modif de l'appli sur `main`, et sur les PR.
Le résultat, `PerfecType-non-signe.ipa`, se télécharge dans l'onglet **Actions** du dépôt, en bas de la page du run.

Il n'est pas signé : pour l'installer, il faut le signer avec un identifiant Apple (Sideloadly ou AltStore, gratuit mais à refaire tous les 7 jours), ou passer par un compte Apple Developer (TestFlight, 99 €/an).

## TestFlight

Le workflow « TestFlight » signe l'appli et l'envoie sur TestFlight à chaque modif sur `main` (ou à la main depuis Actions), sans Mac : Apple gère la signature grâce à une clé API App Store Connect.
Il lui faut 4 secrets dans GitHub (Settings > Secrets and variables > Actions) : `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`. Tant qu'ils manquent, il ne fait rien.

## Clavier

L'appli embarque un clavier (`ios/App/Clavier/`). Pour l'activer sur l'iPhone : Réglages › Général › Clavier › Claviers › Ajouter un clavier › PerfecType, puis toucher PerfecType et activer « Autoriser l'accès complet ».
Le clavier ne peut pas utiliser le micro : la première fois, il ouvre l'appli, qui ouvre une session d'écoute en arrière-plan (10 min après la dernière dictée). Ensuite le clavier la pilote par l'App Group `group.fr.shopatat.perfectype` : l'appli écoute, transcrit, peaufine avec Claude et renvoie le texte, que le clavier insère.
Chez Apple, il faut l'App Group et l'identifiant `fr.shopatat.perfectype.clavier`, avec le groupe coché sur les deux identifiants.

## À la main, sur un Mac

```sh
cd appli-ios
npm ci
npm run sync
npx cap open ios
```
