# V4 : contre-vérification fluidité et ergonomie (24/12/2026)
Mesures refaites dans Chromium (Playwright, 393×852 ×3, processeur ralenti ×4 sauf mention) sur une copie du dépôt et la copie corrigée. WebKit n'a pas pu être installé ici : aucun chiffre ci-dessous ne vient d'un moteur d'iPhone. Les scripts d'origine mesurent bien ce qu'ils disent, sauf deux limites : `10-verif.mjs` compare des captures sans figer l'heure ni les animations (elles ne prouvent pas « identique »), et `9-halo-pause.mjs` met la pause à la main (il ne teste pas la perte de focus). Remplacés par `mesures/V4-captures.mjs` + `V4-pixels.py` (heure, halo et niveau du son figés), `V4-pc.mjs` et `V4-ergonomie.mjs`.

## FLU-01 L'appli reste blanche tant que Google n'a pas répondu
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : moyenne ; seulement au premier lancement après plus de 24 h ou après nettoyage du cache, avec un réseau lent. Hors ligne franc : aucun retard.
- Preuve indépendante : html.pret 404 ms → 651 (+300 ms) → 2330 (+2 s) → 8357 ms (+8 s) ; copie corrigée 304 à 354 ms dans tous les cas. index.html:27 bloque aussi le secours de 4 s (index.html:314). En-tête Google relu ce jour : `private, max-age=86400`, sans tolérance. Même règle de blocage dans WebKit d'après la norme, à confirmer sur iPhone.
- Correctif retenu : les 2 fichiers latins (73 Ko) dans `polices/`, `@font-face` + préchargement, liens Google retirés ; ajouter `polices` aux trois `copier-web.mjs` et à `FICHIERS` de sw.js (dont la règle Google devient inutile). Garder aussi l'`unicode-range` latin de Google et, si on veut zéro différence, les 2 fichiers « latin-ext » : sans eux, un nom comme Dvořák ou Łukasz prend la police du système pour ces lettres. Joindre la licence OFL. Effort petit ; risque faible ; plateformes : iPhone appli, Android, PC, Safari (pas les claviers natifs).
- Rendu : Texte, Activité, Réglages, clair et sombre : 0 pixel de différence (18 captures).
- Aperçu à montrer : non ; choix à demander à Fabien : non

## FLU-02, ERG-09 (clignotement) Historique : à-coup à l'ouverture, recherche qui clignote
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : moyenne ; à chaque usage de l'Historique bien rempli.
- Preuve indépendante : tâche la plus longue avant → après : ouverture 247 → 57 ms, recherche 252 → 45, épingler 164 → 38 ; opacité des cartes 0 après chacune des 6 lettres, 1 après correctif. Défilement identique. js/app.js `renderHistory`, `histItem`.
- iPhone : `content-visibility` n'existe qu'à partir d'iOS 18 ; Fabien (iOS 27) l'a. Sans lui, mesuré : 136 / 106 / 105 ms, donc encore moitié mieux. Le gain exact dans WKWebView reste à mesurer ; la fin du clignotement est certaine partout.
- Correctif retenu : celui proposé, avec les cartes gardées en mémoire (0 px de saut à la suppression, vérifié). Remettre « Sûr ? » à zéro : la minuterie actuelle ne le fait que si la carte est encore affichée (`del.isConnected`), donc une carte filtrée par la recherche peut revenir déjà armée. Effort petit ; risque faible ; iPhone appli, Android, PC.
- Rendu : pas strictement identique, contrairement à la fiche : décalage d'un tiers de point sur certaines lignes (arrondi), invisible à l'œil. À l'ouverture, un seul fondu au lieu de deux superposés.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## FLU-03 Pendant l'écoute, les barres font recalculer la page 60 fois par seconde
- Verdict : CONFIRMÉ (reproduit) pour la charge ; PLAUSIBLE pour la batterie (à mesurer sur iPhone : dictée de 5 min dans l'appli, jauge d'énergie ou chauffe)
- Gravité révisée : basse ; dictées dans l'appli seulement, pas de saccade constatée, et l'écran reste redessiné 60 fois/s de toute façon (lueur et cercles).
- Preuve indépendante : sans ralentissement, mises en page 60 → 3 par seconde, fil principal 151 → 84 ms/s, travail graphique 507 → 356 ms/s (dessin logiciel, comparaison seulement). js/app.js `boucleEcoute`, `.veil-wave i{transition:height}`.
- Correctif retenu : canvas, mais l'essai fourni CHANGE LE RENDU : l'ombre du cercle du micro passe par-dessus les barres hautes, qui deviennent grises en haut (constaté en pixels : 235,223,240 au lieu de 248,236,251). Ajouter `position:relative` au canvas : couleur identique, 34 pixels d'écart. Autre piège : `roundRect` demande iOS 16, or l'appli accepte iOS 15, où il arrêterait la boucle (barres et chrono figés) : prévoir un tracé avec `arc`. Cacher la barre d'onglets sous le voile : la remontrer dès le début de la fermeture, et regarder sur iPhone que son flou ne clignote pas. Effort petit ; risque faible à moyen ; iPhone appli, Android, PC.
- Aperçu à montrer : non (mouvement à regarder une fois sur l'iPhone) ; choix à demander à Fabien : non

## FLU-04 PC : la lueur du micro s'anime fenêtre fermée, toute la journée
- Verdict : CONFIRMÉ (lu dans le code) ; coût réel PLAUSIBLE, à mesurer sur PC (Gestionnaire des tâches, fenêtre fermée puis PerfecType quitté)
- Gravité révisée : moyenne ; tous les jours chez Fabien et un proche si confirmé.
- Preuve indépendante : sources téléchargées de tauri-runtime-wry 2.13.0 (src/lib.rs:3546) et wry 0.58.2 : `Hide` fait `window.set_visible(false)`, sans `SetIsVisible`, et la vue naît toujours « visible » même au démarrage caché. `ARGS_WEBVIEW` (lib.rs:32) coupe exprès la détection de fenêtre masquée. Au repos : 60 images/s, 0 sans halo.
- Correctif retenu : classe sur `body` selon `blur`/`focus`/`hasFocus()`, seulement sur PC. Testé avec un faux Tauri : 0 image/s au démarrage sans focus, 60 au retour, 0,5 à la perte. Ne pas utiliser `SetIsVisible(false)` : risque pour le micro et le raccourci fenêtre fermée. En plus : pendant une dictée fenêtre fermée, le grand voile continue à 60 images/s sans être vu ; ajouter la même pause aux animations du voile. Effort petit ; risque faible ; PC.
- Aperçu à montrer : non (lueur figée quand la fenêtre est visible mais inactive) ; choix à demander à Fabien : non

## FLU-05 iPhone : la lueur empêche l'écran de se reposer, appli ouverte
- Verdict : PLAUSIBLE (à mesurer sur iPhone : 10 min appli ouverte immobile, avec et sans halo)
- Gravité révisée : basse ; l'appli reste rarement ouverte sans rien faire, l'écran allumé domine la dépense.
- Preuve indépendante : 60 images/s au repos, 0 sans halo ; travail graphique 139 ms/s avec le flou, 30 sans. Dans WKWebView, l'animation est confiée au système (Core Animation), le fil principal n'est presque pas touché : le chiffre du fil principal ne se transpose pas, seul le flou refait compte.
- Correctif retenu : ne rien changer avant la mesure. Sinon, figer après 20 s sans toucher, à la fin d'un cycle pour éviter un arrêt net. Effort petit ; risque faible ; iPhone appli, Android.
- Aperçu à montrer : oui ; choix à demander à Fabien : oui (lueur qui se calme après 20 s, ou qui respire toujours comme aujourd'hui)

## FLU-06 Lancement : l'onglet Activité est dessiné alors qu'il est caché
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : basse ; à chaque lancement.
- Preuve indépendante : effet isolé (une seule ligne changée, 10 essais alternés) : prêt 354 → 301 ms, première image 404 → 350 ms. Le titre « un tiers » est exagéré : environ 50 ms sur 350, soit 15 %, processeur ralenti ×4.
- Correctif retenu : `if ($("v-activite").hidden) return;` en tête de `renderActivity`. Sans danger : `go()` montre l'onglet avant de le dessiner (js/app.js:1026-1028). Effort petit ; risque très faible ; iPhone appli, Android, PC. Rendu : 0 pixel de différence.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## FLU-07 Pendant « Je peaufine… », les petites barres coûtent trop
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : basse ; quelques secondes par dictée dans l'appli.
- Preuve indépendante : 60 → 1 mise en page/s, fil principal 110 → environ 11 ms/s. L'avantage devrait valoir aussi dans WebKit, où `transform` est animé hors du fil principal et `height` non.
- Correctif retenu : ne pas poser l'échelle sur `.wave i` partout : sans écriture directe, la boucle d'écoute fixe la hauteur des mêmes barres et elles seraient écrasées. Donc `.orb.on~.wave i{height:18px;transform:scaleY(.22)}` et `.stage.live .wave i{transform:none}` (variante mesurée). Effort petit ; risque très faible ; iPhone appli, Android, PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## LAT-13 Android envoie le son 8 fois plus lourd que l'iPhone
- Verdict : CONFIRMÉ (lu dans le code) pour le poids ; gain PLAUSIBLE (à mesurer sur le Fairphone : même phrase en Wi-Fi puis en 4G faible)
- Gravité révisée : basse en Wi-Fi ou bonne 4G, moyenne en réseau faible. Les morceaux partent pendant qu'on parle : seul le dernier fait attendre. Pour 10 s de voix (320 Ko contre 40) : 0,5 s contre 0,06 à 5 Mbit/s, 2,6 s contre 0,3 à 1 Mbit/s.
- Preuve indépendante : `Session.envoyerMorceau` écrit toujours `IA.wav(pcm)`, 16 kHz 16 bits = 32 Ko/s ; iPhone : `Session.swift` `reglagesAAC`, 32 kbit/s. `IA.envoyer` : `setReadTimeout` ne couvre pas l'écriture, donc un envoi bloqué n'a pas de délai propre.
- Correctif retenu : AAC par MediaCodec + MediaMuxer (disponibles dès l'Android minimum de l'appli), avec trois pièges absents de la fiche : `IA.transcrire` nomme le fichier « dictee.wav » en dur et calcule la durée sur le poids WAV ; un refus de format en .m4a n'est pas « illisible », il faut renvoyer le même son en WAV, donc garder le PCM ; `renvoyer()` traite un fichier de 1024 octets ou moins comme vide. À faire après les correctifs de perte de texte. Effort moyen ; risque moyen (encodeur du téléphone) ; Android.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## ERG-05 Après une correction, le premier appui sur « Copier » tombe à côté
- Verdict : CONFIRMÉ (reproduit) sur Android et PC ; iPhone PLAUSIBLE (à essayer : corriger un nom, toucher Copier une fois)
- Gravité révisée : moyenne ; seulement quand l'encart « Ajouter au dictionnaire » apparaît (mot à majuscule ou à chiffre ajouté, et pas déjà appris tout seul), donc de temps en temps.
- Preuve indépendante : souris et doigt : 60 px de décalage, 0 clic reçu, presse-papiers inchangé. js/app.js `out` « blur » → `learnFromEdit`.
- Correctif retenu : MIEUX que déplacer l'encart (qui sert aussi à « Le texte a beaucoup raccourci · Revenir à la dictée », à garder bien en vue) : `mousedown` → `preventDefault()` sur la rangée Copier / Version précédente. Le champ ne perd plus le focus avant le clic. Testé : 1 clic reçu, bon texte copié, au doigt et à la souris. Fermer ensuite le clavier par `out.blur()` après la copie. Effort petit ; risque très faible ; iPhone appli, Android, PC.
- Aperçu à montrer : non (plus rien ne change à l'écran) ; choix à demander à Fabien : non

## ERG-08 Micro muet ou message trompeur sans clé ou sans autorisation
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : basse pour Fabien, moyenne pour un proche sur Android ou PC au premier usage. L'iPhone des proches reçoit le code avec l'appli.
- Preuve indépendante : sans clé, appui → aucun message, aucun voile. Micro refusé avec la coque iPhone imitée : « À autoriser dans les réglages de Safari. ». `keyTest` passe `cles.claude` sans `cleDe`/`adresseDe` : avec un code seul, le test échoue toujours.
- Correctif retenu : appui sans clé dans une appli native → page des clés (le raccourci PC le fait déjà) avec une phrase ; message micro selon l'appareil ; Tester par `cleDe`/`adresseDe`. Dans Safari, garder le comportement actuel. Effort petit ; risque faible ; iPhone appli, Android, PC.
- Aperçu à montrer : oui (textes) ; choix à demander à Fabien : non

## ERG-09 Historique : accents, apostrophe et date des épinglés
- Verdict : CONFIRMÉ (reproduit) ; le clignotement est compté dans FLU-02
- Gravité révisée : moyenne ; dès qu'on cherche sans accent.
- Preuve indépendante : « reunion » 0, « réunion » 1, « foret » 0, « l’été » 0, « l'été » 1. Texte épinglé vieux de 9 jours : seulement « 11:44 · Dictée · Auto ».
- Correctif retenu : comparer sans accents, apostrophes unifiées des deux côtés (texte et dictée brute) ; jour devant l'heure pour les épinglés. Texte préparé une fois par carte pour ne pas ralentir la recherche. Effort petit ; risque nul ; iPhone appli, Android, PC.
- Aperçu à montrer : non (dire la date) ; choix à demander à Fabien : non

## ERG-10 Trois suppressions immédiates, sans retour
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : moyenne pour le style et une forme perso (rares mais longs à refaire), basse pour un mot.
- Preuve indépendante : un appui chacun : 12 exemples → 0, 1 forme → 0, 200 mots → 199. js/app.js:725, 494, 716.
- Correctif retenu : double appui « Confirmer » pour le style et les formes ; pour un mot, message avec Remettre. Attention : la bulle actuelle ne reçoit pas les touchers (`.toast{pointer-events:none}`), à permettre dans ce cas ; et remettre un mot avec une date neuve, sinon la synchro le supprime encore. Effort petit ; risque faible ; iPhone appli, Android, PC.
- Aperçu à montrer : oui (léger) ; choix à demander à Fabien : non

## ERG-12 Boutons trop petits ou coupés
- Verdict : CONFIRMÉ (reproduit), sauf les interrupteurs : RÉFUTÉ (48 × 28 est proche de la taille de ceux d'iOS, rien à changer)
- Gravité révisée : moyenne pour la rangée de l'Historique (Supprimer à 2 px d'Épingler, mais protégé par « Sûr ? ») ; basse pour « Retour haptique ».
- Preuve indépendante : actions 30 × 28 px tous les 32 px, croix 22 × 22, Coller 50 × 25. « Retour haptique » rogné de 7 px à 375 px de large, entier à 393 : ne touche que les écrans de moins d'environ 383 px.
- Correctif retenu : hauteur sensible portée à 44 px par un `::after` transparent, sans changer le dessin. La largeur de 40 px par action est un vrai changement : 32 px de moins pour la ligne « heure · forme », déjà coupée. Ne pas rendre toute la ligne d'un réglage sensible (appuis par erreur en défilant). Croix des mots : zone de 32 px au plus, sinon elle recouvre le mot voisin. Sous 383 px, choix haptiques resserrés. Effort petit ; risque faible ; iPhone appli, Android, PC.
- Aperçu à montrer : oui (Historique) ; choix à demander à Fabien : oui (actions plus larges avec la ligne d'infos raccourcie, ou seulement plus hautes)

## ERG-13 Petits textes gris trop pâles
- Verdict : CONFIRMÉ (calcul refait)
- Gravité révisée : basse ; gêne surtout en plein soleil.
- Preuve indépendante : clair 3,05 sur blanc, 2,80 sur le fond, 2,60 sur lilas ; sombre 3,70, 3,94 et 3,42 (la fiche citait la pire valeur). Repère 4,5.
- Correctif retenu : clair `#776B88` (4,95 sur blanc, 4,54 sur le fond), sombre `#8D7FA0` (4,99 et 5,32), réservés aux textes ; garder `--faint` pour icônes, poignées et décor. Effort petit ; risque : goût ; iPhone appli, Android, PC.
- Aperçu à montrer : oui, clair + sombre (règle de Fabien) ; choix à demander à Fabien : oui (teinte actuelle ou un cran plus lisible)

## ERG-14 Présentation périmée et deux réglages sans effet
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse ; première ouverture d'un proche.
- Preuve indépendante : `ONB` page 3 annonce des onglets cachés depuis la v26 ; aucun texte affiché ne parle de l'appui long. `settings.auto` n'est lu qu'avec `|| isDirect()` ; `settings.copy` ne compte seul que pour « Remettre » et les retouches rapides.
- Correctif retenu : page 3 → « Appuie pour dicter, maintiens pour demander » (phrase déjà validée dans le clavier) ; cacher les deux lignes quand l'écriture directe est allumée, et copier après « Remettre » dans ce cas (voir WEB-07). Réduire à 3 pages n'est pas nécessaire. Effort petit ; risque nul ; iPhone appli, Android, PC.
- Aperçu à montrer : oui ; choix à demander à Fabien : non

## ERG-15 VoiceOver et touche Tab : boutons fantômes
- Verdict : CONFIRMÉ (reproduit) pour Tab et les attributs ; VoiceOver PLAUSIBLE (à écouter sur iPhone)
- Gravité révisée : basse ; sur PC, 9 appuis sur Tab dans des boutons invisibles avant d'arriver au texte.
- Preuve indépendante : éventail fermé, `visibility: visible`, `opacity: 0` ; ordre de Tab relevé : Auto, Message, Email… Document, puis le bouton. Ni `aria-expanded` ni `role` sur `#status`.
- Correctif retenu : `.fan{visibility:hidden;transition:opacity .2s,visibility 0s .42s}` et `visibility:visible` sans délai à l'ouverture, pour garder l'animation de fermeture ; attributs proposés. Effort petit ; risque très faible ; iPhone appli, Android, PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## NEW-01 PC : une dictée ratée fenêtre fermée ne prévient pas
- Verdict : CONFIRMÉ (lu dans le code, suite reproduite avec un faux Tauri) ; à voir une fois sur un vrai PC
- Gravité révisée : haute ; chaque erreur (Mistral, Claude, réseau, micro) pendant l'usage normal du raccourci Ctrl + Win.
- Ce que Fabien vit : il dicte dans une autre appli, la pastille disparaît, rien n'est collé, aucun message. La dictée attend dans PerfecType sans qu'il le sache.
- Preuve indépendante : `setStatus` (js/app.js:113) et `proposerRenvoi` (1369) ne préviennent la pastille que si `document.hidden`, qui reste faux fenêtre fermée (FLU-04). Essai clé refusée : pastille « listening », « busy », « idle », puis plus rien ; le message n'existe que dans la page.
- Correctif retenu : remplacer `document.hidden` par `!document.hasFocus()` à ces deux endroits, comme `pcColler` le fait déjà en partie. Même cause, moins grave : `visibilitychange` ne part sans doute jamais sur PC, donc pas de synchro au retour dans la fenêtre (toutes les 10 min seulement) : écouter aussi `focus`. Effort petit ; risque très faible ; PC.
- Aperçu à montrer : non (messages déjà prévus) ; choix à demander à Fabien : non

## Ordre conseillé
NEW-01, FLU-01, FLU-02 + ERG-09, ERG-05, FLU-04, ERG-10, ERG-08, FLU-06, FLU-07, ERG-15, ERG-14, FLU-03 (avec les deux corrections), puis ce qui demande un aperçu (ERG-12, ERG-13), LAT-13, et FLU-05 seulement après mesure.
