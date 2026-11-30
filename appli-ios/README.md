# PerfecType sur iPhone (appli native)

Une coque [Capacitor](https://capacitorjs.com) autour de l'appli web : la même appli, mais installée comme une vraie appli iPhone, sans Safari.
L'appli web à la racine du dépôt reste la seule source. `npm run sync` la recopie dans `www/`, puis dans le projet Xcode (`ios/`).

## Compilation

GitHub la compile tout seul sur un Mac (workflow « Appli iPhone ») à chaque modif de l'appli sur `main`, et sur les PR.
Le résultat, `PerfecType-non-signe.ipa`, se télécharge dans l'onglet **Actions** du dépôt, en bas de la page du run.

Il n'est pas signé : pour l'installer, il faut le signer avec un identifiant Apple (Sideloadly ou AltStore, gratuit mais à refaire tous les 7 jours), ou passer par un compte Apple Developer (TestFlight, 99 €/an).

## À la main, sur un Mac

```sh
cd appli-ios
npm ci
npm run sync
npx cap open ios
```
