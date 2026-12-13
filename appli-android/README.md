# PerfecType sur Android (appli + clavier)

Une coque [Capacitor](https://capacitorjs.com) autour de l'appli web, comme sur iPhone, faite pour le Fairphone 5 (12/12/2026).
L'appli web à la racine du dépôt reste la seule source : `npm run sync` la recopie dans `www/`, puis dans le projet Android (`android/`).

## Compilation et installation

GitHub compile l'APK tout seul (workflow « Appli Android ») à chaque modif de l'appli, l'essaie sur un Android virtuel,
et sur `main` le publie dans la release « android » du dépôt, à une adresse fixe :

https://github.com/Shopatat/PerfecType/releases/download/android/PerfecType.apk

Sur le téléphone : ouvrir ce lien, télécharger, ouvrir le fichier et autoriser l'installation (une seule fois pour le navigateur).
Pas de Play Store ni de compte. Ensuite l'appli se met à jour seule : au plus toutes les 6 h, elle lit `android-version.json`
dans la même release, télécharge le nouvel APK et propose « Installer » (Android demande toujours une confirmation).

Une fusion sur `main` qui ne change rien pour Android peut porter `[sans android]` dans son message.

## Signature

Android n'installe une mise à jour que si elle est signée par la même clé. La clé est créée par le workflow au premier passage
et rangée dans une release en **brouillon** « cle-android-privee » (visible seulement avec un accès en écriture au dépôt).
Ne pas publier ni supprimer ce brouillon : sans lui, il faudrait désinstaller puis réinstaller l'appli (et perdre ses données).

## Clavier

`ClavierService` est un clavier Android (InputMethodService) dans la même appli. Contrairement à l'iPhone, Android laisse un clavier
utiliser le micro : il écoute lui-même (`Session`, `Enregistreur`), transcrit (Voxtral, Groq en secours, `IA`) et appelle Claude
avec les prompts que la page lui donne (`configurerClavier()` dans `js/app.js`, méthode `configurer` du plugin). Même geste que
l'iPhone : appui simple = dicter, maintenu = Demande. Il connaît directement l'appli où l'on écrit (`EditorInfo.packageName`),
utilisé par la forme Auto.

Pour l'activer : dans l'appli, Réglages › Clavier › Activer (liste des claviers d'Android), puis Choisir.
La première dictée demande l'accès au micro.

## À la main, sur un ordinateur avec Android Studio

```sh
cd appli-android
npm ci
npm run sync
npx cap open android
```
