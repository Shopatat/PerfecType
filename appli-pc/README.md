# PerfecType pour PC (Windows)

Même appli que sur iPhone, dans une coque [Tauri 2](https://v2.tauri.app) : l'appli web à la racine du dépôt reste la seule source
(`copier-web.mjs` la recopie dans `www/` à chaque build, avec `pastille/pastille.html`).

Ce que la coque ajoute (`src-tauri/src/lib.rs`) :

- **Raccourci global** Ctrl + Win (crochet clavier bas niveau via `handy-keys`, menu Démarrer bloqué) : appui court = dicter,
  maintenu 0,65 s = Demande, appui pendant l'écoute = arrêter. Événements `raccourci` (`appui`, `court`, `long`) vers la page.
- **Pastille d'écoute** : petite fenêtre transparente au-dessus de la barre des tâches, toujours devant, qui ne prend jamais
  le focus (`focusable(false)` + `SWP_NOACTIVATE`). La page lui passe son état (`orbState` → commande `pastille`).
- **Collage** dans l'appli au premier plan : presse-papiers puis Ctrl+V (touche virtuelle VK_V, indépendante de l'AZERTY).
  Le texte reste dans le presse-papiers, en filet.
- **Voxtral** (Mistral refuse les appels d'une page, CORS) : commande `transcrire_mistral`, même requête que l'appli iPhone.
- Micro accordé sans fenêtre de demande, fenêtre principale qui se cache au lieu de se fermer, icône près de l'horloge,
  démarrage avec Windows (caché, `--cache`), une seule instance.

Modèle vérifié : [Handy](https://github.com/cjpais/Handy), appli de dictée Tauri qui fait la même chose sous Windows.

## Compiler

Sur GitHub : workflow « Appli PC » (`.github/workflows/appli-pc.yml`, PC Windows gratuit, dépôt public), installeur dans les
artefacts du run. En local sous Windows : `npm ci` puis `npx tauri build` dans ce dossier.

L'installeur n'est pas signé : la première fois, « Windows a protégé votre ordinateur » → Informations complémentaires →
Exécuter quand même. Les données (clés, réglages, historique) sont dans le profil WebView2 de l'appli et ne passent pas par
l'appli web du navigateur : exporter une sauvegarde depuis l'iPhone et la restaurer dans Réglages.
