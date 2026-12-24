# PC : appli Windows (24/12/2026)
Lu en entier : lib.rs, lecture.rs, tauri.conf.json, pastille.html, appli-pc.yml, parties PC de js/app.js. Relu aussi le code des modules utilisés, aux versions de Cargo.lock (handy-keys 0.3.6, enigo 0.6.1, arboard 3.7.0, tao 0.38.0, wry 0.58.2) et le modèle d'installeur de Tauri 2.13. Pas de Windows ici : rien n'a été essayé sur un vrai PC.

## PC-01 Demande sur une sélection : un « c » peut remplacer le texte sélectionné, et l'écoute s'arrête
- Type : bug
- Gravité : haute (texte sélectionné écrasé ; Ctrl+Z le rend)
- Où : appli-pc/src-tauri/src/lib.rs:288-310 (`capturer_selection`), même défaut possible dans `coller` (395-399)
- Ce que Fabien voit : il sélectionne un texte, maintient Ctrl + Win, relâche : le texte sélectionné devient « c » et, si Ctrl est lâché avant Win, la pastille s'arrête aussitôt sans l'écouter.
- Scénario : appuyer Ctrl puis Win ; tenir 0,65 s ; lâcher Ctrl d'abord et Win plus de ~50 ms après. Même frappe « c » dans l'ordre Win puis Ctrl, Win lâché d'abord (sans l'arrêt de l'écoute).
- Preuve : la 2e touche du raccourci est cachée à Windows par handy-keys (`swallow_modifier_event`), donc `GetAsyncKeyState` la dit relâchée alors qu'elle est tenue (écrit dans le commentaire de `swallowed_modifiers`, listener.rs). La boucle d'attente (l. 292) la croit lâchée, attend 40 ms, puis envoie Ctrl+C. Le crochet voit le Ctrl simulé : avec Win encore tenu, « Ctrl + Win » est de nouveau complet, il avale ce Ctrl et émet un nouvel appui ; le C passe seul. Rejoué avec les vraies fonctions du module (mesures/PC-raccourci.rs, à ajouter à une copie de handy-keys, `cargo test`) : « Ctrl (injecté) vu par l'appli : false, événement Pressed ; C vu par l'appli : true ». Côté page, « appui » pendant l'écoute → `orbClick()` arrête (js/app.js:1474).
- Limite : le crochet réel n'a pas tourné ici. Il ne filtre pas les touches simulées (aucun test LLKHF_INJECTED), sauf son propre masque.
- Correctif proposé : remplacer `HotkeyManager` par `KeyboardListener::new_with_blocking` (public dans le même module) : il donne l'état réel des modificateurs. Attendre que Ctrl et Win soient tous deux relâchés d'après lui, et ignorer le raccourci pendant nos frappes simulées (drapeau atomique). Abandonner la capture si les touches sont encore tenues après 2 s (aujourd'hui, elle part quand même). Même garde avant Ctrl+V. Effort : moyen ; Risque : moyen (cœur du raccourci, à essayer dans les deux ordres).
- Visible à l'écran : non
- Confiance : 88 %

## PC-02 Erreur de Claude fenêtre fermée : le message de la pastille serait effacé aussitôt (complète NEW-01 de V4)
- Type : bug
- Gravité : haute (le correctif retenu pour NEW-01 ne suffit pas pour ce cas)
- Où : js/app.js:747 et 751 (`runClaude`), appli-pc/pastille/pastille.html (écouteur `etat`)
- Ce que Fabien voit : même après le correctif `hasFocus`, si Claude échoue, la pastille montre le message moins d'un quart de seconde puis disparaît ; rien n'est collé.
- Scénario : dicter dans une autre appli, Claude surchargé ou clé refusée.
- Preuve : le `catch` appelle `setStatus(...)` → pastille « message », puis le `finally` appelle `orbState("idle")` → pastille « idle » → `cacher()`, qui annule les 4 s. Essai de pastille.html avec un faux Tauri : `cacher_pastille` appelé environ 220 ms après le message. Les erreurs de Mistral et du micro ne sont pas touchées : là, `idle` passe avant le message.
- Correctif proposé : dans pastille.html, ignorer « idle » tant qu'un message est affiché (il se ferme seul après 4 s ou au toucher). Un nouvel état d'écoute ou de travail le remplace toujours. Effort : petit ; Risque : très faible.
- Visible à l'écran : non (message déjà prévu)
- Confiance : 95 %

## PC-03 Ctrl + Win + flèche (changer de bureau) ne marche plus et lance une dictée
- Type : bug
- Gravité : moyenne
- Où : lib.rs:43-107
- Ce que Fabien voit : les raccourcis de Windows en Ctrl + Win (flèches et D : bureaux virtuels, F4 : fermer un bureau, Entrée : Narrateur) ne font rien, ou autre chose, et la pastille se met à écouter.
- Scénario : Ctrl, Win, → puis relâcher. Pendant une dictée, le même geste l'arrête ; pendant « Je polis… », il l'annule.
- Preuve : rejoué avec le code du module : appui dès Ctrl + Win, la flèche ne produit aucun événement, le relâchement donne « court » → dictée. Win n'est jamais vu par Windows, qui reçoit Ctrl + →.
- Correctif proposé : avec le `KeyboardListener` de PC-01, une autre touche pendant l'appui émet « annule » (la page relâche le micro préchauffé, sans dicter). Pour l'arrêt et l'annulation, agir au relâchement serait plus sûr mais retarde l'arrêt de ~100 ms : garder l'appui immédiat pour l'arrêt. Redonner à Windows la combinaison entière demande de renvoyer Win + la touche : à faire dans un second temps. Effort : moyen (petit une fois PC-01 fait) ; Risque : moyen.
- Visible à l'écran : non
- Confiance : 90 % (dictée lancée), 85 % (raccourci Windows bloqué)

## PC-04 Une espace en trop au début du message suivant
- Type : bug
- Gravité : moyenne
- Où : lib.rs:381-383
- Ce que Fabien voit : après une première dictée, toute dictée faite dans la même fenêtre dans les 10 minutes commence par une espace, même dans un message neuf, un autre onglet ou un nouveau paragraphe.
- Scénario : dicter dans Claude ou WhatsApp, Entrée, dicter à nouveau : « ⎵Bonjour… ». Dans Word : Entrée puis dicter → paragraphe décalé. Certains sites retirent l'espace à l'envoi ; Word et les mails, non.
- Preuve : `suite` ne regarde que le numéro de fenêtre et le délai de 600 s. Chrome entier est une seule fenêtre.
- Correctif proposé : demander à Windows le caractère avant le curseur (UI Automation, déjà dans lecture.rs : sélection → `MoveEndpointByUnit(Start, Character, -1)` → `GetText(1)`) : début de champ, espace ou retour à la ligne → pas d'espace. Si on ne peut pas lire, ne mettre l'espace que si aucune touche Entrée, Tab ou clic n'est passé depuis le dernier collage. Effort : moyen ; Risque : faible. Attention au délai : 80 ms max, à lancer pendant « Je polis… ».
- Visible à l'écran : non
- Confiance : 97 % sur le comportement

## PC-05 Si un seul des deux numéros de version est monté, les PC se réinstallent en boucle
- Type : bug (dormant)
- Gravité : moyenne, haute le jour où ça arrive (chez Fabien et un proche)
- Où : lib.rs:492 et 542 ; appli-pc.yml (étape Version)
- Ce que Fabien voit : 20 secondes après chaque lancement, PerfecType se ferme, se réinstalle, se relance, sans fin.
- Scénario : monter `tauri.conf.json` et oublier `Cargo.toml` (oubli facile avec la montée de version que DON-04 demande).
- Preuve : le tag de la release vient de `tauri.conf.json` (`jq -r .version`), la comparaison se fait avec `CARGO_PKG_VERSION`, qui vient de `Cargo.toml`. Rien ne vérifie qu'ils sont égaux. Aujourd'hui ils le sont (0.3.4). Aucune mémoire d'une version déjà installée.
- Correctif proposé : comparer avec `app.package_info().version` (celle de tauri.conf.json), contrôle d'égalité dans appli-pc.yml, et ne pas réessayer la même version plus d'une fois par jour (fichier marqueur). Effort : petit ; Risque : très faible.
- Visible à l'écran : non
- Confiance : 95 %

## PC-06 La mise à jour peut fermer la fenêtre qu'on utilise, ou en ouvrir une par-dessus le travail
- Type : ergonomie
- Gravité : moyenne (à chaque nouvelle version)
- Où : js/app.js:1490-1493 ; lib.rs:530-538 et 627 (`--cache`)
- Ce que Fabien voit : (a) il corrige un texte dans PerfecType, la fenêtre se ferme d'un coup, la correction est perdue ; (b) il écrit dans une autre appli, la fenêtre de PerfecType surgit et peut prendre la frappe.
- Scénario : (a) version prête pendant qu'on écrit dans la fenêtre ; (b) PerfecType lancé par son icône, puis fenêtre fermée ; la mise à jour le relance avec les mêmes arguments, donc sans `--cache`.
- Preuve : `libre()` ne regarde que micro, transcription et Claude. `args.extend(std::env::args().skip(1))` puis `/ARGS` relance avec ces arguments ; sans `--cache`, `creer_fenetres(..., true)`. Une correction à la main n'est pas gardée (WEB-15).
- Correctif proposé : installer seulement si `!document.hasFocus()`, aucun message « Renvoyer » affiché, `demarrage` et `session` vides, et aucune touche ni souris depuis 2 minutes (`GetLastInputInfo`) ; ajouter `--cache` si la fenêtre était cachée au moment de l'installation, l'enlever sinon. Effort : petit ; Risque : faible (prévoir une limite, par exemple installer quand même au prochain démarrage).
- Visible à l'écran : non
- Confiance : 92 % (prise de la frappe par la fenêtre : à voir sur PC)

## PC-07 Dictée oubliée ou PC verrouillé : ça enregistre et transcrit sans fin
- Type : bug
- Gravité : moyenne (rare ; coût Mistral, puis texte collé là où est le curseur)
- Où : js/ia.js:120-128, lib.rs (rien sur le verrouillage) ; même famille que SES-06, qui ne couvre que l'iPhone
- Ce que Fabien voit : il lance l'écoute sans le vouloir (voir PC-03) ou verrouille le PC en parlant ; un morceau part chez Mistral toutes les 20 à 45 s, même en silence, jusqu'à l'arrêt.
- Scénario : Ctrl + Win, puis Win + L et départ.
- Preuve : aucune durée maximale dans `enregistreur()` ni arrêt sur silence ; aucun écouteur de session Windows dans lib.rs. Micro encore actif sous écran verrouillé : à mesurer sur appareil.
- Correctif proposé : au verrouillage (WTS_SESSION_LOCK) la coque prévient la page, qui arrête l'enregistrement, transcrit, range dans l'Historique et le presse-papiers, sans coller. Même traitement après 3 minutes sans voix. Un long morceau entièrement silencieux ne devrait pas partir. Effort : moyen ; Risque : faible.
- Visible à l'écran : non
- Confiance : 85 %

## PC-08 Fenêtre lancée en administrateur : rien ne se colle et rien ne le dit
- Type : bug
- Gravité : moyenne quand ça arrive, rare
- Où : lib.rs:374-409
- Ce que Fabien voit : dans une appli « en tant qu'administrateur » (installeur, Gestionnaire des tâches, certains outils), le raccourci ne répond pas ; s'il a dicté avant d'y passer, la pastille finit normalement et rien n'apparaît.
- Scénario : dicter, cliquer pendant « Je polis… » dans une fenêtre administrateur.
- Preuve : Windows interdit à une appli normale d'envoyer des touches à une fenêtre administrateur, et la doc de SendInput dit que ni la valeur rendue ni l'erreur ne l'indiquent (https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-sendinput). `coller` rend donc `Ok`. D'autres applis de dictée ont le même défaut signalé (https://github.com/AshiqIqbal1/Whisperlet/issues/67) et la même réponse, le presse-papiers (https://github.com/MSKazemi/yazses/pull/619).
- Correctif proposé : avant Ctrl+V, comparer le niveau de la fenêtre au premier plan au nôtre (`TokenElevation` ; accès refusé = administrateur) ; si c'est le cas, laisser le texte copié et rendre une erreur : la pastille dit déjà « Copié : Ctrl+V pour coller. » Ne pas lancer PerfecType en administrateur. Attention : dans ce chemin, la page recopie avec `navigator.clipboard`, refusé sans focus ; le texte est déjà copié par la coque, donc sans conséquence ici. Effort : petit ; Risque : faible.
- Visible à l'écran : non (message déjà prévu)
- Confiance : 90 %

## PC-09 Demande sans sélection dans un terminal : le programme en cours est interrompu
- Type : bug
- Gravité : basse à moyenne (selon l'usage d'un terminal ou d'un éditeur de code)
- Où : lib.rs:302-310
- Ce que Fabien voit : dans un terminal, une Demande arrête la commande en cours (Ctrl+C). Dans VS Code, sans rien sélectionner, la ligne entière est prise pour une sélection et la réponse l'ajoute en double.
- Scénario : appui long, curseur dans un terminal ou un éditeur, rien de sélectionné.
- Preuve : Ctrl+C est envoyé sans vérifier qu'il y a une sélection. Ctrl+C sans sélection = interruption dans une console, copie de la ligne dans VS Code (comportement connu, non essayé ici).
- Correctif proposé : ne pas copier si la fenêtre est un terminal (classes `ConsoleWindowClass`, `CASCADIA_HOSTING_WINDOW_CLASS`) ; ailleurs, si UI Automation répond « sélection vide », ne pas copier non plus ; s'il ne sait pas, copier comme aujourd'hui. Effort : petit ; Risque : faible (vérifier que Chromium ne dit pas « vide » pendant que son accessibilité s'allume).
- Visible à l'écran : non
- Confiance : 85 %

## PC-10 Connexion à Mistral refaite à chaque morceau
- Type : latence
- Gravité : basse (à chaque dictée)
- Où : lib.rs:437
- Ce que Fabien voit : une fraction de seconde de trop entre l'arrêt et le texte.
- Scénario : toute dictée.
- Preuve : `reqwest::Client::builder()...build()` dans `transcrire_mistral` : client neuf, donc adresse, connexion et chiffrement refaits à chaque appel. Un client partagé garde la connexion 90 s, et les morceaux partent toutes les 20 à 45 s. Gain estimé 100 à 300 ms, à mesurer sur PC.
- Correctif proposé : un `static OnceLock<reqwest::Client>`, et une requête légère au moment de l'appui pour ouvrir la connexion pendant qu'il parle. Effort : petit ; Risque : faible (une connexion fermée par Mistral est rouverte toute seule dans la plupart des cas ; il reste 3 essais).
- Visible à l'écran : non
- Confiance : 90 % (cause), 60 % (gain)

## PC-11 Juste après le démarrage de Windows, la pastille reste invisible tant que Google ne répond pas
- Type : bug
- Gravité : basse
- Où : appli-pc/pastille/pastille.html:9 (complète FLU-01, dont le correctif ne cite pas ce fichier)
- Ce que Fabien voit : PC allumé, Wi-Fi pas encore prêt : il appuie sur Ctrl + Win, l'écoute démarre peut-être mais rien ne s'affiche.
- Scénario : premier usage pendant que le réseau traîne ; hors réseau franc, l'échec est immédiat et tout va bien.
- Preuve : la police Google bloque le script placé après elle. Mesuré (mesures/PC-pastille.cjs) : Google muet 6 s → la pastille n'écoute les états qu'à 6 022 ms. Les états reçus avant sont perdus.
- Correctif proposé : la même police locale que FLU-01 (copier `polices/` et changer aussi ce lien). Effort : petit ; Risque : nul.
- Visible à l'écran : non
- Confiance : 95 %

## PC-12 Deux écrans à des échelles différentes : pastille décalée au premier affichage
- Type : bug
- Gravité : basse (seulement avec deux écrans réglés à des échelles différentes)
- Où : lib.rs:130-131
- Ce que Fabien voit : en passant d'un écran à 100 % à un écran à 150 %, la pastille apparaît une fois trop à droite et trop bas ; correcte la fois suivante.
- Scénario : portable + écran externe, souris sur l'autre écran, Ctrl + Win.
- Preuve : la taille est donnée en pixels de l'écran d'arrivée alors que la fenêtre est encore sur l'ancien ; en arrivant, tao la remet à l'échelle une 2e fois (`WM_DPICHANGED`, event_loop.rs:1920-1926 : 354 × 96 devient 531 × 144). À mesurer sur appareil.
- Correctif proposé : `set_position` d'abord, puis `set_size`, puis `set_position` à nouveau. Effort : petit ; Risque : nul.
- Visible à l'écran : non
- Confiance : 70 %

# Vérifié et écarté
- Touches coincées après veille ou Win + L : handy-keys 0.3.6 remet l'état à zéro et repose ses crochets au réveil et au déverrouillage.
- Sons et barres muets sans geste dans la fenêtre : nos arguments WebView2 font bien perdre `--autoplay-policy=no-user-gesture-required` (wry ne l'ajoute que sans arguments), mais Chromium autorise le son dès que le micro tourne (mesures/PC-son-sans-geste.cjs). Le rajouter ne coûte rien, sans urgence.
- Installeur incomplet : taille et « MZ » vérifiés avant lancement ; en cas d'échec, nouvel essai 6 h après.
- Deux instances : le second lancement montre la fenêtre déjà ouverte.
- Démarrage avec Windows : corrigé en 0.3.1, rien trouvé de plus.
- Image ou fichier copié remplacé par le texte dicté : voulu (« le texte reste dans le presse-papiers, en filet »).
- Texte collé dans la fenêtre qui est devant à la fin, pas celle du début : voulu d'après le code (« là où est le curseur »).
- Petit défaut noté sans fiche : le nom de l'appli est cherché n'importe où dans le titre du navigateur ; une page « Claude Monet » compte pour Claude, « Notions de base » pour Notion (essayé). Ne regarder que le dernier morceau du titre suffirait.
# Pas couvert (il faut un PC Windows)
Mémoire et processeur après plusieurs jours, plantage de WebView2 fenêtre cachée, plein écran exclusif (jeux), collage réel dans Word, Outlook et Teams, chaîne complète d'une mise à jour, casque Bluetooth.
