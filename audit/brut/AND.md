# AND : appli et clavier Android (24/12/2026)
J. = appli-android/android/app/src/main/java/fr/shopatat/perfectype/. Pas de téléphone ni d'Android virtuel ici : code relu, plus le code source d'Android 13 à 15.

## AND-01 Le clavier Android plante dès qu'on dicte dans un champ qui contient déjà du texte
- Type : bug
- Gravité : haute (plantage ; la dictée ne démarre pas)
- Où : J.IA.java:59 (`cherche`), appelé par `termes` (IA.java:87) depuis J.Session.java:82-83 et J.ClavierService.java:542
- Ce que Fabien voit : (un proche, sur le Fairphone) on appuie sur le micro, le clavier disparaît. Ça marche dans un champ vide, plus dès qu'un mot est déjà écrit avant le curseur. Pareil pour la Demande sur un texte.
- Scénario : 1. appli Android 1.53 ou plus récente. 2. WhatsApp, écrire « Coucou ». 3. Appuyer sur le micro du clavier PerfecType.
- Preuve : `Pattern.compile(motif, Pattern.UNICODE_CHARACTER_CLASS)`. Android ne connaît pas cette option et lève une exception : `if ((f & UNICODE_CHARACTER_CLASS) != 0) throw new IllegalArgumentException("UNICODE_CHARACTER_CLASS flag not supported")` (libcore Android 14, ojluni/…/regex/Pattern.java:1382 ; Android 13 : « Unsupported flags: 256 », ligne 1414). Le premier appel est fait pour chaque mot, sans condition (IA.java:87), sur le fil principal, sans `try` autour. Introduit par la v53 (commit aae2649, 16/12). L'essai automatique ne l'a pas vu : il dicte dans un champ vide.
- Correctif proposé : retirer l'option (Android traite toujours l'Unicode) et préparer les motifs une seule fois. Ajouter à `outils/essai-emulateur.sh` une dictée dans un champ déjà rempli. Par sûreté, entourer `termes` d'un `try` : le contexte est un bonus, il ne doit jamais empêcher de dicter. Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 97 % (lu dans le code des deux côtés, pas rejoué sur un téléphone)

## AND-02 L'écran s'éteint pendant une longue dictée au clavier, et la dictée s'arrête
- Type : bug
- Gravité : moyenne à haute (dictée coupée au milieu, la suite n'est pas enregistrée)
- Où : J.ClavierService.java:733 (`ouvrirVoile`) et 129-135 (`onFinishInputView`)
- Ce que Fabien voit : on parle sans toucher l'écran ; au bout du délai de veille (30 s à 1 min selon le réglage), l'écran s'éteint. Au retour, seul le début est là.
- Scénario : 1. Paramètres › Affichage › Mise en veille à 30 s. 2. Dicter 45 s sans toucher. 3. L'écran s'éteint vers 30 s.
- Preuve : aucun `keepScreenOn`, `FLAG_KEEP_SCREEN_ON` ni `WakeLock` dans le Java (recherche faite ; la permission WAKE_LOCK est déclarée mais pas utilisée). L'appli web et l'iPhone, eux, gardent l'écran allumé pendant l'écoute. Écran éteint → clavier fermé → `onFinishInputView` → `arreterEcoute()`.
- Correctif proposé : `voile.setKeepScreenOn(true)` dans `ouvrirVoile`, `false` au début de `fermerVoile`. Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 % (extinction certaine ; l'arrêt de la dictée à l'extinction est à voir sur l'appareil)

## AND-03 Texte perdu en silence si on a quitté le champ pendant « Je polis… »
- Type : bug
- Gravité : haute quand ça arrive (texte ni écrit ni copié, il faut penser à l'Historique) ; occasionnel
- Où : J.ClavierService.java:598-618 (`deposer`, `inserer`), J.Session.java:306-309
- Ce que Fabien voit : on dicte, on repasse à l'accueil ou dans une autre appli en attendant ; le texte n'est nulle part, et « Coller » ne donne rien. Ou bien il s'écrit dans le champ d'une autre appli.
- Scénario : 1. Dicter dans WhatsApp, arrêter. 2. Accueil pendant « Je polis… ». 3. Revenir et coller : rien.
- Preuve : le filet du presse-papiers ne sert que si l'insertion rend « faux ». Or Android rend « vrai » dès que la demande est partie : `RemoteInputConnection.commitText` rend `mInvoker.commitText(…)` sans attendre l'appli, et l'appli jette le texte (« commitText on inactive InputConnection », RemoteInputConnectionImpl, Android 15). De plus `getCurrentInputConnection()` rend une connexion de secours quand aucun champ n'est ouvert (`mInputConnection` de `bindInput`), donc rarement `null`. Rien ne compare l'appli d'arrivée à celle de départ (`hote`).
- Correctif proposé : au dépôt, n'écrire que si un champ est ouvert (drapeau posé dans `onStartInput`/`onFinishInput`, `inputType` non nul) et que `packageName` est celui du départ ; sinon copier et le dire par une bulle Android (Toast), visible clavier fermé. Pour un champ resté ouvert, relire `getTextBeforeCursor` après l'écriture et copier si le texte n'y est pas. Effort : petit à moyen ; Risque : faible (une appli qui ne laisse pas relire son champ : une copie en trop)
- Visible à l'écran (aperçu à montrer) : non. Même choix à faire que CLA-11 (texte arrivé dans une autre appli)
- Confiance : 85 % (code Android lu ; à essayer sur appareil)

## AND-04 « Je polis… » reste affiché alors que le texte est arrivé, et cache les messages utiles
- Type : bug
- Gravité : moyenne (environ 1 dictée sur 15)
- Où : J.ClavierService.java:708-729 (`commencerMots`, `finTravail`), 115
- Ce que Fabien voit : le texte est écrit mais le clavier affiche encore « Je peaufine… ». Pire, ce mot remplace « Dictée gardée : touche ici pour réessayer » ou « À vérifier : … ».
- Scénario : la réponse arrive pendant le fondu entre deux mots (150 ms toutes les 2,2 s, soit 7 % du temps).
- Preuve : `indication.animate().alpha(0).setDuration(150).withEndAction(() -> { indication.setText(MOTS_TRAVAIL[…]) … })`. `finTravail` retire `motSuivant` et remet l'alpha, mais n'arrête pas ce fondu : son action de fin écrit un mot par-dessus le message. Deuxième cas : téléphone tourné ou passage en mode sombre pendant « Je polis… » → `onCreateInputView` rappelle `etat("travail")` → une deuxième boucle démarre et la première, dont la référence est perdue, change le texte toutes les 2,2 s sans fin. Même endroit : pendant l'écoute, tourner le téléphone remet le chrono à 0:00 (`debutEcoute` reposé ligne 571).
- Correctif proposé : `indication.animate().cancel()` dans `finTravail` (l'action de fin n'est pas lancée après une annulation), `finTravail()` au début de `commencerMots`, et ne poser `debutEcoute` qu'au vrai début. Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 92 %

## AND-05 Après ✕, la dictée suivante attend que l'ancienne ait fini
- Type : bug
- Gravité : moyenne (jusqu'à 3 minutes de « Je polis… », juste quand le réseau va mal)
- Où : J.Session.java:53, 110, 119-126 ; J.IA.java:219-240, 274
- Ce que Fabien voit : ça traîne, on touche ✕, on redicte : ça traîne encore, même si le réseau est revenu.
- Scénario : 1. Réseau qui se bloque pendant « Je polis… ». 2. ✕. 3. Nouvelle dictée.
- Preuve : tous les travaux passent dans une seule file (`newSingleThreadExecutor`). ✕ fait `cancel(true)`, qui n'interrompt pas une lecture réseau. Rejoué en Java (serveur muet, délai de 5 s, ✕ à 0,5 s) : la nouvelle dictée ne démarre qu'à 5,03 s. Dans l'appli le délai est de 90 s, avec deux essais. Les deux places de transcription restent prises de la même façon (25 s, trois essais).
- Correctif proposé : garder la connexion en cours et la fermer sur ✕ (`disconnect()`), vérifier la génération avant chaque nouvel essai, et donner un fil à chaque dictée. Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 %

## AND-06 Mises à jour : « Plus tard » ne sert à rien, et rien n'arrive si on n'utilise que le clavier
- Type : bug / ergonomie
- Gravité : moyenne ; importante ici, car le correctif de AND-01 doit parvenir au téléphone
- Où : J.Maj.java:42-48, 93-103, 119 ; J.MainActivity.java:14-18 ; AndroidManifest.xml
- Ce que Fabien voit : après « Plus tard », la même fenêtre revient à chaque retour dans l'appli. Et si elle n'ouvre jamais l'appli, le clavier garde son ancienne version sans le dire.
- Scénario : 1. Mise à jour téléchargée, « Plus tard ». 2. Quitter puis rouvrir l'appli : la fenêtre revient.
- Preuve : `if (pret != null) { proposer(a, pret); return; }` passe avant le test des 6 h, alors que « Plus tard » ne fait que noter `majVerifiee`. Ce `return` empêche aussi de chercher une version plus récente que celle déjà téléchargée. `Maj.verifier` n'est appelée que par `MainActivity.onResume`. Enfin `USER_ACTION_NOT_REQUIRED` est demandé, mais Android exige aussi la permission `UPDATE_PACKAGES_WITHOUT_USER_ACTION` (doc de `setRequireUserAction`), absente du manifeste : d'où une confirmation à chaque fois.
- Correctif proposé : date « Plus tard » respectée 24 h ; continuer à chercher plus récent ; vérification aussi depuis le clavier (au plus toutes les 6 h, hors dictée) avec une ligne « Nouvelle version : touche ici » ; ajouter la permission (sans confirmation pour une appli qui se met à jour elle-même, Android 12+), en gardant le bouton « Installer » puisque l'installation ferme le clavier. Effort : petit à moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : oui (ligne dans le clavier)
- Confiance : 95 % (« Plus tard », clavier seul), 80 % (sans confirmation, à essayer)

## AND-07 Demande sur une très longue sélection : elle peut être remplacée par autre chose
- Type : bug
- Gravité : haute mais rare (plus de 6000 caractères sélectionnés ; ou sélection changée pendant l'attente)
- Où : J.ClavierService.java:552-561 (`viserTexte`), 603 (`remplacer(…) || inserer(…)`)
- Ce que Fabien voit : tout un long document sélectionné, « corrige les fautes » : le document entier est remplacé par une réponse qui n'a pas lu le texte.
- Scénario : 1. Tout sélectionner (plus de 6000 caractères). 2. Appui long, « résume ». 3. La réponse s'écrit à la place de toute la sélection.
- Preuve : au-delà de `MAX_CIBLE`, la sélection est ignorée sans un mot et on vise le texte d'avant elle (souvent vide). Au retour, `remplacer` rend faux, puis `inserer` fait `commitText`, qui remplace toujours la sélection active. Il n'y a pas de ↶ sur Android. Le cas iPhone de la v54 (première et dernière phrase seulement) n'existe en revanche pas ici : `getSelectedText` rend le texte réel ; rien à porter.
- Correctif proposé : sélection trop longue → pas d'écoute et « Sélection trop longue » (ou monter la limite à 20 000) ; si une sélection est active au dépôt et n'est pas la cible, ne rien écrire : copier et le dire. Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 92 %

## AND-08 Ni « annuler / remettre » ni « tout effacer » dans le clavier Android
- Type : ergonomie
- Gravité : moyenne : le clavier n'a pas de lettres, donc reprendre une dictée ratée veut dire changer de clavier ou tenir ⌫ longtemps
- Où : J.ClavierService.java:437-464 (`toucherEffacer`), 598-642
- Ce que Fabien voit : l'iPhone 1.55 a ↶ et « ⌫ maintenu 1,5 s = tout effacer » ; Android n'a rien. Effacer 500 caractères prend 22 s (un toutes les 45 ms).
- Scénario : Demande « plus court » sur un message, le résultat déplaît : l'original est perdu.
- Preuve : aucune trace d'annulation dans le Java. Chaque cran de ⌫ fait en plus un aller-retour avec l'appli (`getSelectedText`) et une vibration.
- Correctif proposé : même bouton et mêmes règles que l'iPhone (10 min, oublié si le texte a bougé, sélection remplacée gardée dans l'ancien texte). Plus simple qu'iOS : `getTextBeforeCursor`/`getTextAfterCursor` rendent une longueur choisie, donc vérifier la fin du champ, puis `deleteSurroundingText` + `commitText` entre `beginBatchEdit`/`endBatchEdit`. Tout effacer : lire avant et après, garder, effacer en une fois ; au-delà d'une limite (20 000 caractères), s'arrêter là. Place du ↶ : à gauche il y a le globe, utile sur Android ; entre le globe et le micro, comme sur les iPhone à bouton. Effort : moyen ; Risque : faible à moyen (essais dans WhatsApp, Gmail, Chrome)
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 95 %

## AND-09 Le geste Retour quitte l'appli au lieu de revenir à la page d'avant
- Type : ergonomie
- Gravité : moyenne (geste le plus naturel sur Android, à chaque passage dans une sous-page)
- Où : js/app.js (aucun `popstate` ni `pushState`), J.MainActivity.java
- Ce que Fabien voit : dans Clés API et modèles, Sauvegarde ou une fenêtre ouverte, glisser depuis le bord ferme l'appli. Pendant l'écoute aussi, au lieu d'arrêter la dictée.
- Scénario : Réglages › Clés API et modèles › geste Retour → écran d'accueil.
- Preuve : la page ne pose jamais d'étape d'historique et ne reçoit pas le retour ; `BridgeActivity` de Capacitor 8.7.2 ne le traite pas (recherche `onBackPressed`/`OnBackPressed` : rien), et le module `@capacitor/app` qui le fait n'est pas installé.
- Correctif proposé : un `OnBackPressedCallback` dans `MainActivity` qui demande à la page : écoute en cours → arrêter ; fenêtre ou sous-page ouverte → la fermer ; autre onglet → Texte ; sinon mettre l'appli en arrière-plan. Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 85 %

## AND-10 À-coup au début de l'écoute : travail lourd avant et pendant l'ouverture du voile
- Type : fluidité
- Gravité : basse à moyenne, à mesurer sur le Fairphone
- Où : J.ClavierService.java:512-543, 361-367 ; J.Session.java:71, 82-97 ; J.Enregistreur.java:38-59
- Ce que Fabien voit : un petit retard entre l'appui et la vague, puis des images sautées ; le clavier met un instant de plus à s'ouvrir.
- Scénario : appuyer sur le micro dans un champ avec du texte.
- Preuve : sur le fil d'affichage : la configuration entière est relue et analysée deux fois par appui (`lancer`, puis `demarrer`, où le résultat `c` n'est même pas utilisé) et une fois à chaque ouverture du clavier. Mesuré avec la page réelle et un dictionnaire vide : 131 Ko de JSON. `termes()` recompile 5 à 8 motifs par mot. Puis `micro.demarrer()` ouvre `AudioRecord` juste après le lancement de la vague de 420 ms, contrairement à la règle de l'appli (« rien de lourd pendant un mouvement »).
- Correctif proposé : configuration gardée en mémoire (relue seulement quand la page en envoie une), motifs préparés une fois (avec AND-01), `termes` et ouverture du micro sur le fil du micro. Dans ce cas, compter les 300 ms du son de début à partir de l'ouverture réelle. Effort : petit à moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 85 % (le travail en trop), 60 % (qu'on le voie)

## AND-11 Le halo du micro s'anime sans fin, même clavier fermé
- Type : batterie
- Gravité : basse, à mesurer
- Où : J.ClavierService.java:345-357 (`respirer`), 129
- Ce que Fabien voit : rien, sinon un peu de batterie en moins tant que PerfecType est le clavier choisi.
- Scénario : choisir PerfecType, l'ouvrir une fois, le fermer, continuer à utiliser le téléphone.
- Preuve : `setRepeatCount(INFINITE)`, jamais mis en pause : ni dans `onFinishInputView`, ni dans `onWindowHidden`, ni dans `onDestroy`. Android 13+ sait mettre en pause les animations d'une appli cachée (`AnimationHandler.requestAnimatorsEnabled`), mais d'après la visibilité « appli » de la fenêtre ; pour une fenêtre de clavier cachée, je n'ai pas pu le vérifier.
- Mesure : `adb shell top -p <pid>` clavier fermé, avant et après.
- Correctif proposé : `respiration.pause()` à la fermeture et sous le voile, `resume()` dans `onStartInputView`, `cancel()` dans `onDestroy`. Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 60 %

## AND-12 Changer de clavier juste après une dictée : le texte n'est pas écrit et rien ne le dit
- Type : bug / ergonomie
- Gravité : moyenne (geste naturel : PerfecType n'a pas de lettres, on repasse vite à l'autre clavier)
- Où : J.ClavierService.java:102-107 (`onDestroy`), J.Session.java:349-358 (`fermer`), 110-115, 163-164
- Ce que Fabien voit : on dicte, on touche le globe pendant « Je polis… » ; le texte n'arrive pas dans le champ. Au mieux il est au presse-papiers, sans message.
- Scénario : 1. Dicter, arrêter. 2. Globe tout de suite. 3. Attendre.
- Preuve : Android arrête le service du clavier qu'on quitte → `fermer()` → `shutdownNow()` sur les deux files. L'attente d'un morceau est alors interrompue (`t.get()` → `null`) et le son repart une deuxième fois ; si des morceaux attendaient encore leur tour, leur résultat n'arrive jamais. Si la dictée survit, elle finit dans l'Historique et, sans champ, au presse-papiers, en silence. Autre risque : si le dernier morceau arrive après `shutdownNow` (clavier changé pendant l'écoute par le bouton de la barre d'Android), `transcriptions.submit` lève `RejectedExecutionException` hors de tout `try`, ce qui ferme l'appli.
- Correctif proposé : `shutdown()` au lieu de `shutdownNow()` (le travail en cours va au bout), session rattachée à l'appli et non au clavier, et bulle Android « Texte copié : colle-le ». Mieux : `globe` désactivé ou grisé pendant « Je polis… » n'est PAS proposé, il bloquerait un geste courant. Effort : petit à moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 75 % (à essayer : le délai exact d'arrêt du service dépend d'Android)

## Vérifié, rien à signaler
- Bluetooth : micro du téléphone utilisé, la musique garde sa qualité (pas de passage en mode appel).
- Marges de l'appli bord à bord : traitées par Capacitor 8.7.2 (WebView récentes et anciennes) ; le clavier ajoute la hauteur de la barre de navigation.
- Remplacement d'une cible de moins de 6000 caractères : le texte est relu et comparé avant d'effacer.
- Émojis avec ⌫, vibrations, service sans plantage dans l'essai automatique (champ vide seulement).

## Pas couvert
- Aucun essai réel : rotation dans chaque appli, appel décroché pendant l'écoute (lu : l'écran d'appel ferme le clavier, donc la dictée se termine ; une bannière d'appel non touchée ne change rien), clavier à trois boutons ou à gestes, polices agrandies, téléphone couché (hauteur fixe de 286, laisse environ 100 à 120 dp à l'appli).
- Code source d'Android 13 à 15 lu sur les miroirs GitHub (LineageOS pour libcore, aosp-mirror pour le reste).
