# V5 : contre-vérification PC (24/12/2026)
Sources relues aux versions du Cargo.lock : handy-keys 0.3.6, enigo 0.6.1, tao 0.38.0, wry 0.58.2, tauri 2.13.0 (et son installeur NSIS), reqwest 0.12.28. Aucun PC Windows ici : « reproduit » veut dire rejoué avec le vrai code des modules ou de la page, pas sur un vrai PC.
Rappel : 12 fiches reçues, 9 confirmées telles quelles, 3 confirmées en partie (07, 09, 12), aucune réfutée ; 1 ajout (NEW-01).

## PC-01 Demande sur une sélection : le texte sélectionné devient « c »
- Verdict : CONFIRMÉ (reproduit : `mesures/V5-raccourci.rs`, vraies fonctions du module et boucle d'attente de lib.rs, 4 ordres d'appui et de relâchement × 5 écarts). À revoir une fois sur un vrai PC.
- Gravité révisée : haute (texte écrasé, Ctrl+Z le rend). Pas systématique : il faut lâcher EN PREMIER la touche appuyée en premier, et l'autre plus de ~50 ms après. 2 ordres sur 4 sont sains quel que soit l'écart.
- Preuve indépendante : écart 0 et 30 ms → « Ctrl+C » ; 60, 120 et 400 ms → « C » seul. Ctrl lâché d'abord : en plus un 2e « Pressed », donc `orbClick()` arrête l'écoute. Cause : la 2e touche du raccourci est cachée à Windows (`swallow_modifier_event`), donc `touche_tenue()` (lib.rs:279, 292) la croit lâchée ; le Ctrl simulé est ensuite avalé.
- Correctif retenu : PLUS SIMPLE que la fiche, et il enlève la cause : ne plus cacher de touche du tout. `KeyboardListener::new()` (sans blocage, public) au lieu de `HotkeyManager::new_with_blocking()`, et dès que Ctrl + Win est complet, envoyer nous-mêmes une touche neutre (0xE8, appui + relâchement) pour que le menu Démarrer ne s'ouvre pas : c'est le procédé d'AutoHotkey, et déjà celui de handy-keys. `GetAsyncKeyState` redevient juste, la boucle actuelle marche, et PC-03 est réglé du même coup. Rejoué : 20 cas sur 20 donnent « Ctrl+C », un seul « Pressed ».
- À prévoir avec : (1) remplacer la boucle `try_recv` + 8 ms par `recv_timeout`, pour que la touche neutre parte avant le relâchement de Win ; (2) si les touches sont encore tenues après 2 s, abandonner la capture ; (3) même attente (1 s au plus) avant Ctrl+V dans `coller` ; (4) ne compter comme raccourci ni les touches simulées par nous (drapeau pendant l'envoi) ni Ctrl + Win avec Maj ou Alt.
- Effort moyen ; risque moyen (cœur du raccourci). Essai obligatoire sur PC : les 4 ordres, appui très bref, menu Démarrer fermé à chaque fois, clavier AZERTY avec AltGr. Repli si le menu Démarrer s'ouvre : version de la fiche (écoute avec blocage, attendre l'état réel). PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-02 Claude échoue, fenêtre fermée : le message de la pastille disparaît aussitôt
- Verdict : CONFIRMÉ (reproduit de bout en bout : `mesures/V5-erreur-claude.mjs`, page réelle avec le correctif NEW-01 de V4, Claude qui refuse la clé, états rejoués dans la vraie pastille)
- Gravité révisée : haute avec NEW-01 de V4 : sans ce complément, NEW-01 ne sert à rien pour les erreurs de Claude.
- Preuve indépendante : « message » puis « idle » dans la même milliseconde (js/app.js `runClaude`, `catch` puis `finally`) ; pastille cachée 221 ms après. Avec le correctif : 4 221 ms.
- Correctif retenu : première ligne de l'écouteur de pastille.html : si `p.etat === "idle"` et `etat === "message"`, ne rien faire. Testé. Remettre aussi `etat = "idle"` dans `cacher()`, sinon l'état reste « message » après coup. À livrer dans le même changement que NEW-01. Effort petit ; risque très faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-03 Ctrl + Win + flèche ne change plus de bureau et lance une dictée
- Verdict : CONFIRMÉ (reproduit avec le même essai)
- Gravité révisée : moyenne si Fabien ou un proche utilisent ces raccourcis, sinon nulle. Plus gênant que la fiche ne le dit : l'autre appli reçoit une combinaison amputée. Ctrl puis Win puis F4 → elle reçoit Ctrl+F4 (ferme l'onglet ou le document) ; Entrée → Ctrl+Entrée (envoie le mail dans beaucoup de messageries). Win puis Ctrl puis → : Win+→ (la fenêtre se range à droite).
- Preuve indépendante : appli reçoit « Ctrl+→ » ou « Win+→ », jamais les trois ; événements « Pressed, Released », donc « court », donc dictée.
- Correctif retenu : celui de PC-01 : Windows reçoit la combinaison entière (rejoué), pas besoin du « second temps » de la fiche. En plus : une autre touche (clavier, pas souris) pendant l'appui → ni « court » ni « long ». La page n'a rien à faire : le micro préchauffé s'éteint seul après 1,5 s (`prechauffer`). Si « long » est déjà parti, envoyer « annule », à ajouter côté page (`micro.annuler()`, session vidée, pastille « idle »). Limite gardée : ce geste pendant une écoute l'arrête (appui immédiat).
- Effort petit une fois PC-01 fait ; risque faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-04 Une espace en trop au début du message suivant
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne en fréquence (chaque dictée après la première dans la même fenêtre, pendant 10 min), basse en dégât.
- Preuve indépendante : lib.rs:381-383 : seuls la fenêtre et le délai comptent. L'espace est aussi dans le presse-papiers.
- Correctif retenu : en deux temps. (1) Avec l'écoute de PC-01, noter seulement « Entrée, Tab ou clic gauche depuis le dernier collage » (un oui/non, jamais les touches) → pas d'espace. Petit, règle l'essentiel. Contrepartie : cliquer dans le même texte puis dicter recolle les phrases (« parle ?Ouais »). (2) Plus tard, lecture du caractère avant le curseur par UI Automation, juste avant de coller et non pendant « Je polis… » (le curseur peut bouger) ; attention, Chromium ne répond qu'au 2e essai (45 à 80 ms, lecture.rs:14).
- Effort petit pour (1), moyen pour (2) ; risque faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-05 Monter un seul des numéros de version ferait se réinstaller les PC en boucle
- Verdict : CONFIRMÉ (lu dans le code) ; dormant : les 6 versions sorties depuis la mise à jour automatique avaient les deux numéros égaux
- Gravité révisée : basse aujourd'hui, haute si ça arrive. À faire AVANT la prochaine montée de version. Dans l'autre sens (Cargo.toml seul monté) : aucune mise à jour, sans rien dire.
- Preuve indépendante : tag lu dans tauri.conf.json (appli-pc.yml, étape Version), comparaison avec `CARGO_PKG_VERSION` (lib.rs:492) ; nouvel essai 20 s après chaque lancement (`surveiller_maj`).
- Correctif retenu : `app.package_info().version` dans `chercher_maj` et `version()` (vérifié : tauri-codegen la prend dans tauri.conf.json), plus un contrôle d'égalité au début d'appli-pc.yml, à côté de celui de DON-04. Marqueur « déjà essayée aujourd'hui » : garder, il protège aussi d'un installeur bloqué par l'antivirus. Effort petit ; risque très faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-06 La mise à jour ferme la fenêtre qu'on utilise, ou en ouvre une par-dessus
- Verdict : CONFIRMÉ (lu dans le code) ; prise de la frappe par la fenêtre relancée : PLAUSIBLE, à voir sur PC
- Gravité révisée : moyenne, seulement les jours de nouvelle version. Le cas (b) ne touche que PerfecType ouvert par son icône : lancé avec Windows, `--cache` est conservé.
- Preuve indépendante : `libre()` (js/app.js:1490) ignore le focus et `demarrage` ; lib.rs:530-538 ; installeur 2.13 lignes 510-517 : `/ARGS` rejoué tel quel.
- Correctif retenu : celui de la fiche. Condition : 2 min sans clavier ni souris (`GetLastInputInfo`), pas de focus, `session` et `demarrage` vides. `installerSiLibre` repasse déjà toutes les 30 s : aucune limite à ajouter, une journée comporte toujours une pause de 2 min. Relance avec `--cache` si la fenêtre était cachée. Un message « Renvoyer » affiché ne doit PAS bloquer : l'audio est au coffre et sera proposé au retour.
- Effort petit ; risque faible ; PC. Attention : ce correctif ne vaut qu'à partir de la mise à jour SUIVANTE, la version installée aujourd'hui garde son comportement pour recevoir celle-ci.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-07 Dictée oubliée ou PC verrouillé : ça enregistre sans fin
- Verdict : CONFIRMÉ (lu dans le code) pour l'absence de limite ; PLAUSIBLE pour le micro encore ouvert écran verrouillé (à mesurer : dicter, Win + L, 1 min, déverrouiller, lire le chrono)
- Gravité révisée : moyenne ; rare, encore plus une fois PC-03 réglé.
- Preuve indépendante : js/ia.js `enregistreur()` : aucun plafond ; tout morceau de plus de 1000 octets part, silence compris.
- Correctif retenu : d'abord le garde-fou de SES-06 dans la page, même règle que l'iPhone : 3 min sans voix → arrêt, transcription gardée, sans collage (Historique et presse-papiers). `niveau()` existe déjà. Un seul code pour appli et PC. Le verrouillage Windows ne vient qu'après la mesure : le silence couvre l'essentiel. Ne pas écarter les morceaux silencieux avant l'envoi : un micro faible y perdrait des mots.
- Effort petit ; risque faible ; PC, iPhone appli, Android appli.
- Aperçu à montrer : non ; choix à demander à Fabien : celui de SES-06, à ne poser qu'une fois

## PC-08 Fenêtre « administrateur » : rien ne se colle et rien ne le dit
- Verdict : CONFIRMÉ (lu dans le code et la doc Microsoft de SendInput) ; à voir une fois sur PC
- Gravité révisée : basse ; rare. Le texte est déjà dans le presse-papiers et dans l'Historique.
- Preuve indépendante : enigo ne rend une erreur que si SendInput annonce moins de touches que prévu (win_impl.rs:52) ; la doc dit que ce blocage n'est pas annoncé. `coller` rend donc `Ok`.
- Correctif retenu : comparer le niveau d'intégrité de la fenêtre visée au nôtre avant Ctrl+V ; plus haut ou illisible → erreur, la pastille affiche déjà « Copié : Ctrl+V pour coller. » Effort petit ; risque faible ; PC. À faire en dernier.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-09 Demande sans sélection : commande arrêtée dans un terminal, ligne en double dans un éditeur
- Verdict : CONFIRMÉ (lu dans le code) pour l'envoi de Ctrl+C sans vérification ; effet dans l'appli PLAUSIBLE (comportements connus, non essayés ici)
- Gravité révisée : basse, sauf usage régulier d'un terminal. Obsidian copie aussi la ligne entière sans sélection, comme VS Code (https://forum.obsidian.md/t/ctrl-c-with-no-text-selected-copies-the-current-line-to-the-clipboard/8508).
- Preuve indépendante : lib.rs:302-318 : seul le changement du presse-papiers est regardé, après coup.
- Correctif retenu : terminal (classe de fenêtre) : ne pas copier. Éditeurs : la réponse « sélection vide » d'UI Automation ne suffira pas, VS Code n'y répond en général pas. Plus sûr : dans Code, Cursor, Visual Studio et Obsidian, un texte copié d'une seule ligne finie par un retour à la ligne = pas de sélection. Effort petit ; risque faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-10 Connexion à Mistral refaite à chaque morceau
- Verdict : CONFIRMÉ (lu dans le code) ; gain PLAUSIBLE (à mesurer sur PC : dix dictées courtes avant et après)
- Gravité révisée : basse ; à chaque dictée, sans doute 0,1 à 0,3 s.
- Preuve indépendante : client construit dans `transcrire_mistral` (lib.rs:437) ; reqwest garde une connexion 90 s, donc utile seulement avec un client partagé.
- Correctif retenu : client partagé (`OnceLock`). L'ouverture au moment de l'appui est ce qui sert aux dictées courtes, un seul morceau : une requête sans facturation, au plus une par minute, résultat ignoré. Une connexion morte n'est pas toujours rejouée (envoi de fichier) : le 2e essai de la page prend 1,5 s de pause. Garder donc `pool_idle_timeout` à 60 s. Effort petit ; risque faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-11 Au démarrage de Windows, pastille invisible tant que Google ne répond pas
- Verdict : CONFIRMÉ (reproduit : essai relancé, pastille prête à 6 022 ms avec Google muet 6 s)
- Gravité révisée : basse ; rare (réseau lent, pas réseau coupé).
- Preuve indépendante : pastille.html:9, feuille de style placée avant le script.
- Correctif retenu : avec FLU-01, même police locale. `copier-web.mjs` doit placer `polices/` à côté de pastille.html. Effort petit ; risque nul ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## PC-12 Deux écrans à des échelles différentes : pastille mal placée la première fois
- Verdict : PLAUSIBLE (à mesurer : portable à 150 % et écran à 100 %, passer de l'un à l'autre, dans les deux sens)
- Gravité révisée : basse ; sans objet avec un seul écran. Dans l'autre sens (150 → 100 %), la pastille serait trop petite, donc rognée : 236 × 64 devient 157 × 43.
- Preuve indépendante : lib.rs:130-131 taille puis position ; tao, `WM_DPICHANGED` (event_loop.rs:1841-1927), remet la taille à l'échelle.
- Correctif retenu : position, taille, position. Sans danger même si la mesure ne montre rien. Effort petit ; risque nul ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## NEW-01 PC : la fin du contexte donné à Voxtral est coupée quand le dictionnaire est grand
- Verdict : CONFIRMÉ (lu dans le code) ; ne se produit qu'avec 60 mots ou plus au dictionnaire
- Gravité révisée : basse ; noms propres un peu moins bien entendus, sur PC seulement.
- Preuve indépendante : la page envoie jusqu'à 100 mots + 40 termes + la phrase d'avant (`biaisVoxtral`, js/app.js:193-195), dans cet ordre ; la coque s'arrête à 100 (`.take(100)`, lib.rs:445). La phrase, placée à la fin, saute la première. Rejoint une remarque de LAT.md, sans fiche.
- Correctif retenu : `.take(141)`, le nombre que la page peut envoyer ; la page sait déjà renvoyer avec le dictionnaire seul en cas de refus « too long ». Effort petit ; risque très faible ; PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## Ordre conseillé des correctifs PC (avec FLU-04 et NEW-01 de V4, DON-04 de V3)
1. Avant toute nouvelle version : PC-05 et le contrôle de DON-04, ensemble dans appli-pc.yml.
2. Lot « messages et confort », petit et sûr : NEW-01 de V4 + PC-02 (inséparables), FLU-04, PC-11 avec FLU-01, PC-06, PC-10, PC-12, NEW-01 ci-dessus.
3. Lot « raccourci » : PC-01 + PC-03 ensemble, puis PC-04 (1) et PC-09. Commit séparé, facile à retirer.
4. PC-07 avec SES-06 ; PC-08 ; PC-04 (2).
Publication : une seule version 0.3.5 pour les lots 1 à 3 si Fabien peut essayer l'installeur du lot 3 avant (artefact de la branche, sans release). Sinon, 0.3.5 = lots 1 et 2, et 0.3.6 = lot 3 : un raccourci cassé partirait aussi chez un proche, tout seul.
