# FLU : fluidité de l'interface web (mesures du 24/12/2026)
Chromium 143+ (Playwright), écran 393×852 ×3, CPU ralenti ×4 sauf mention, coque iPhone imitée, 80 dictées, 200 mots, 12 exemples de style ; médianes. Scripts : `/home/user/audit/mesures/` (`node 1-lancement.mjs <dossier de l'appli>`, etc.). Les durées sont celles d'une machine d'essai : l'ordre de grandeur et l'avant/après comptent, pas la valeur exacte sur l'iPhone.

## FLU-01 L'appli reste blanche tant que Google n'a pas répondu
- Type : latence
- Gravité : moyenne
- Où : index.html:26-27 (feuille de polices Google), index.html:314 (secours à 4 s), js/app.js (fin de l'init)
- Ce que Fabien voit : avec un réseau lent (métro, Wi-Fi qui cherche), écran vide au lancement, parfois plusieurs secondes, alors que l'appli est entièrement sur le téléphone. Sur PC, si Windows démarre avant que le réseau réponde, le raccourci Ctrl + Win ne fait rien pendant ce temps (son écouteur est posé par app.js).
- Scénario : lancer l'appli après plus de 24 h (la feuille de Google n'est gardée qu'un jour) sur un réseau qui répond mal.
- Preuve : la feuille bloque l'affichage ET le petit script placé en bas de page, donc le secours de 4 s n'est même pas armé. Mesuré (html.pret) : polices immédiates 359 ms ; +300 ms → 611 ms ; +2 s → 2303 ms ; +8 s → 8357 ms. En-tête de Google : `cache-control: private, max-age=86400`. Pas de service worker dans les applis natives. Hors ligne franc (échec immédiat) : pas de retard (380 ms).
- Correctif proposé : mettre dans le dépôt les 2 fichiers latins (Inter 48 Ko, Manrope 25 Ko, variables, licence libre OFL), `@font-face` dans style.css, retirer les liens Google ; ajouter le dossier à sw.js et aux trois `copier-web.mjs`. Essai : 382 à 447 ms quel que soit le réseau. Effort : petit ; Risque : faible (oublier un `copier-web.mjs` donnerait la police système).
- Visible à l'écran (aperçu à montrer) : non (mêmes polices)
- Confiance : 95 % (blocage reproduit dans Chromium ; WebKit suit la même règle, à confirmer sur iPhone)

## FLU-02 Historique : à-coup à l'ouverture, et la recherche clignote à chaque lettre
- Type : fluidité
- Gravité : moyenne
- Où : js/app.js:843-877 (renderHistory, histItem), css .hitem / .fade
- Ce que Fabien voit : petit blocage en ouvrant l'onglet ; en cherchant, la liste entière disparaît et réapparaît à chaque lettre et la frappe traîne. Pareil en épinglant ou supprimant.
- Scénario : 80 dictées, onglet Historique, taper « projet ».
- Preuve : tout est reconstruit à chaque lettre (80 cartes, 320 boutons, dates reformatées une à une) et chaque carte rejoue son fondu : opacité mesurée 0 juste après chacune des 6 lettres (1 après correctif). Plus longue tâche, avant → après essai : ouverture 232-248 → 59 ms ; recherche 242-315 → 53 ms (images perdues 51-94 → 8) ; épingler 126-184 → 34 ms. Défilement : déjà fluide, inchangé.
- Correctif proposé : `content-visibility:auto; contain-intrinsic-size:auto 130px` sur `.hitem`, pas de `fade` par carte (l'onglet a déjà le sien), recherche lancée 160 ms après la dernière lettre, formats de date créés une fois, cartes gardées en mémoire d'un dessin à l'autre. ATTENTION : sans ces cartes gardées, supprimer une dictée fait sauter la liste de 359 px (constaté) ; avec, 0 px. Effort : petit ; Risque : faible (bouton « Sûr ? » à remettre à zéro sur une carte réutilisée ; iOS 17 et moins ignore content-visibility, sans dommage).
- Visible à l'écran (aperçu à montrer) : non (captures avant/après identiques)
- Confiance : 95 %

## FLU-03 Pendant l'écoute, les barres du son font recalculer la page 60 fois par seconde
- Type : batterie
- Gravité : moyenne
- Où : js/app.js:1057-1082 (boucleEcoute), css `.veil-wave i{transition:height}`
- Ce que Fabien voit : rien de net ; téléphone qui chauffe et se vide un peu plus sur les longues dictées dans l'appli, moins de marge pour rester fluide.
- Scénario : dictée de plusieurs minutes dans l'appli (pas le clavier).
- Preuve : hauteur de 15 barres changée à chaque image, plus une transition par barre. Sur 3 s, CPU ×4 : 167-180 mises en page, fil principal occupé 2,5 à 2,6 s sur 3 ; après essai 9 mises en page et 1,4 s. Sans ralentissement : 171 → 80 ms de travail par seconde.
- Correctif proposé : dessiner les barres dans un petit canvas (même taille, même arrondi, lissage calculé). L'essai cache aussi la barre d'onglets une fois le voile plein : elle reste floutée dessous pour rien ; les deux ensemble, travail graphique 513 → 370 (dessin logiciel, comparaison seulement). Elle doit revenir au tout début de la fermeture. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : non (captures identiques, mouvement à regarder une fois)
- Confiance : 90 % sur la charge, gain de batterie à mesurer sur appareil

## FLU-04 PC : la lueur du micro continue de s'animer fenêtre fermée, toute la journée
- Type : batterie
- Gravité : moyenne
- Où : css `.micbtn .halo` (animation sans fin) ; appli-pc/src-tauri/src/lib.rs:32 (ARGS_WEBVIEW) et :673 (`w.hide()`)
- Ce que Fabien voit : processeur et carte graphique jamais au repos à cause de PerfecType en arrière-plan ; portable qui tient moins longtemps.
- Scénario : PerfecType démarre caché avec Windows ou on ferme sa fenêtre ; il reste près de l'horloge.
- Preuve : au repos l'appli dessine 60 images/s, uniquement à cause du halo (0 sans lui). Or `hide()` de Tauri cache la fenêtre sans prévenir la page : dans tauri-runtime-wry 2.13.0 (version du Cargo.lock) `WindowMessage::Hide => window.set_visible(false)`, sans `SetIsVisible` ; Tauri avait ajouté cet appel puis l'a retiré (éclairs blancs). La doc Microsoft dit de le faire à la main pour que la page ralentisse. Et nos arguments WebView2 coupent exprès les ralentissements.
- Correctif proposé : halo en pause quand la fenêtre n'a pas le focus (`blur`/`focus` + `document.hasFocus()` au départ, classe sur body, `animation-play-state:paused`). Essai de la pause : 60 → 0 image/s, reprise correcte. Pas de changement Rust. Effort : petit ; Risque : faible (lueur figée quand la fenêtre est visible mais qu'on travaille ailleurs).
- Visible à l'écran (aperçu à montrer) : non en pratique
- Confiance : 85 %, à mesurer sur PC (Gestionnaire des tâches, fenêtre fermée)
- À vérifier au passage par l'agent PC : si `document.hidden` reste faux fenêtre fermée, `setStatus` et `proposerRenvoi` (`pc && document.hidden`) n'affichent jamais leur message sur la pastille.
- Sources : https://dotnet.territoriali.olinfo.it/en-us/dotnet/api/microsoft.web.webview2.core.corewebview2controller.isvisible (copie de la doc Microsoft), https://www.github.com/tauri-apps/tauri/commit/f22ea2998619cc09c2d426f7b42211a80eed578e

## FLU-05 iPhone : la lueur du micro empêche l'écran de se reposer tant que l'appli est ouverte
- Type : batterie
- Gravité : basse
- Où : css `.halo`, `.tabs` et `.tabbar::before` (flous)
- Ce que Fabien voit : rien ; un peu de batterie quand l'appli reste ouverte sans rien faire (relire un texte).
- Scénario : appli ouverte, immobile.
- Preuve : 60 images/s au repos ; sans halo 0. Le halo est DANS la barre floutée : le flou est refait à chaque image (travail graphique relatif : 132 avec flou, 37 sans, 0 sans halo).
- Correctif proposé : garder la lueur (choix de Fabien) mais la laisser respirer environ 20 s après le dernier toucher, puis la figer allumée ; elle repart au toucher. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : oui (légèrement) : à demander à Fabien
- Confiance : 90 % sur les 60 images/s, coût réel sur iPhone à mesurer sur appareil

## FLU-06 Lancement : un tiers du démarrage sert à dessiner l'onglet Activité, caché
- Type : latence
- Gravité : basse
- Où : js/app.js:966-1003 (renderActivity), appelé à l'init et après chaque dictée
- Ce que Fabien voit : ouverture un peu moins vive.
- Scénario : tout lancement ; et à chaque fin de dictée, ce calcul passe avant la copie du texte.
- Preuve : profil : renderActivity 52 à 136 ms sur 166 à 302 ms de script (112 dates formatées par `toLocaleDateString`). A/B alterné, 12 essais, CPU ×4 : html.pret 398 → 321 ms, première image 450 → 378 ms (inclut les polices locales de FLU-01). `go("activite")` le redessine déjà à l'ouverture.
- Correctif proposé : sortir tout de suite si `#v-activite` est caché ; un seul format de date. Effort : petit ; Risque : très faible.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## FLU-07 Pendant « Je peaufine… », les petites barres coûtent plus que nécessaire
- Type : fluidité
- Gravité : basse
- Où : css `@keyframes bar` (anime `height`) sur `.orb.on~.wave i`
- Ce que Fabien voit : rien de net ; moins de marge pendant la descente du micro.
- Scénario : chaque dictée dans l'appli, entre l'arrêt et le texte.
- Preuve : 60 mises en page/s ; en animant l'échelle : 1/s, fil principal 78 → 10 ms/s.
- Correctif proposé : animer `transform:scaleY` au lieu de `height`. Effort : petit ; Risque : très faible (bouts un peu moins ronds quand la barre est basse, 3 px de large).
- Visible à l'écran (aperçu à montrer) : non en pratique
- Confiance : 95 %

## Vérifié et sain (rien à faire)
- Envol du micro et vague : 1 image en retard sur ~90 (CPU ×4), 3 à 4 au retour. Au toucher, l'allumage du son prend 45 ms (×4), bouton immobile, comme prévu en v16-v17.
- Autres onglets, éventail, choix de forme, saisie (texte de 400 mots, « En réponse à »), ajout au dictionnaire, défilement : 0 à 1 image en retard.
- Rangement de l'historique (159 Ko) : 2 à 4 ms. SDK Claude préchargé : pas de tâche longue. Synchronisation chiffrée (189 Ko) : pas de tâche > 50 ms.

## Refaire l'avant/après
`bash /home/user/audit/mesures/essai-preparer.sh` crée la copie corrigée dans /tmp/flu/apres (FLU-01 à 04 et 06 ; le dépôt n'est pas touché), puis lancer les scripts 1 à 11 sur les deux dossiers. FLU-07 : CSS passé en 3e argument de `7-ecoute-attente.mjs`. FLU-05 : comparaison dans `4-repos.mjs`.
Pas couvert : vrai WKWebView et vrai WebView2 (coût graphique réel), écran 120 Hz, pastille PC.
