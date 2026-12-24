# DON : données, synchronisation, relais, envois (main 2c8d286)
Mesures : `mesures/DON-fusion.mjs` (propriétés de la fusion et appareils simulés), `mesures/DON-appareils.cjs` (deux appareils avec la vraie page, faux relais), `mesures/DON-pbkdf2.cjs`. Les trois lisent une copie de js/ et index.html dans /tmp/DON.

## DON-01 Restaurer une sauvegarde quand la synchro est active : rien ne revient, et des données récentes sont effacées sur tous les appareils
- Type : bug
- Gravité : haute (perte de données sur tous les appareils)
- Où : js/app.js, `$("bkImport").onclick` (section Sauvegarde) ; js/synchro.js `suppressionsLocales`, `fusionner`
- Ce que Fabien voit : après « Restaurer », les mots et textes sont là ; quelques secondes après le redémarrage, ce qu'il avait effacé par erreur redisparaît. Et tout ce qui a été ajouté depuis la sauvegarde (même sur le PC) disparaît partout.
- Scénario : synchro active sur iPhone et PC, sauvegarde faite, puis un mot effacé et un autre ajouté sur PC, puis Restaurer sur iPhone.
- Preuve : Restaurer remplace dico, style et hist, mais pas `pt-synchroBase` ni `pt-synchroTraces`. Au passage suivant : (a) tout ce que la base connaît et qui manque dans la sauvegarde est pris pour une suppression faite maintenant, donc effacé partout ; (b) ce que la sauvegarde ramène porte une vieille date, donc la trace de suppression l'emporte. Reproduit avec la vraie page : sauvegarde [Garde, Vieux], « Garde » effacé, « NeufSurPC » ajouté sur le PC, Restaurer → [Garde, Vieux] un instant, puis [Vieux] sur les deux appareils.
- Correctif proposé : à la restauration, remettre base à null (plus aucune fausse suppression) ET redonner aux entrées ramenées une date plus récente que leur trace (t des mots et du style, m de l'historique, infosT), comme si elles venaient d'être ajoutées. Le résultat devient une union (sauvegarde + ce que les autres appareils ont de plus) : à dire dans le texte de confirmation, qui promet « Les données actuelles seront remplacées ». Remettre base à null seul ne suffit pas : il règle (a), pas (b). Effort : petit ; Risque : faible, à couvrir par DON-appareils.cjs.
- Visible à l'écran (aperçu à montrer) : seulement la phrase de confirmation
- Confiance : 98 %

## DON-02 Une modification faite pour l'iPhone peut ne jamais partir sur TestFlight (ou Android)
- Type : bug (envois)
- Gravité : moyenne
- Où : .github/workflows/testflight.yml et appli-android.yml, `concurrency` en tête de fichier
- Ce que Fabien voit : une correction fusionnée n'arrive pas, sans message d'erreur (le run est seulement « cancelled »).
- Scénario : trois envois rapprochés. A tourne, B attend, C arrive : GitHub annule B. (1) Si C porte « [sans iphone] », C est sauté à son tour : ni B ni C ne partent. (2) Android : le groupe `appli-android` est le même pour main et toutes les branches claude/**, donc un simple commit de branche peut annuler la publication de main en attente.
- Preuve : docs GitHub, un seul run en attente par groupe par défaut, le nouveau remplace l'ancien (https://github.com/github/docs/blob/main/data/reusables/actions/actions-group-concurrency.md) ; le groupe est pris avant le `if:` du job (cas décrit dans https://github.com/legendu-net/podman/pull/77). Des runs TestFlight « cancelled » existent les 01, 02 et 03/12 ; je n'ai pas vérifié leur cause, et je n'ai pas trouvé de version réellement perdue.
- Aggravant : le job « famille » (attente d'Apple, 1 h max) est dans le même groupe et retient l'envoi suivant. Le 20/12 : 2 min environ seulement.
- Correctif proposé : `concurrency` au niveau du job, groupe Android par branche (`appli-android-${{ github.ref }}`), « famille » hors du groupe. Effort : petit ; Risque : faible (garder un seul job de main à la fois ; la clé de signature Android existe déjà, donc pas de double création).
- Visible à l'écran : non
- Confiance : 85 %

## DON-03 Si Cloudflare hoquette pendant un envoi, l'appli part sans relais
- Type : bug (envois)
- Gravité : moyenne (peu probable, mais l'appli de un proche ne marcherait plus du tout)
- Où : étape « Relais des proches » de testflight.yml, appli-android.yml et appli-pc.yml ; étape « Espace de stockage » de relais.yml
- Ce que Fabien voit : un proche, sans clé, ne peut plus dicter ; la synchro disparaît des Réglages sur tous les appareils mis à jour. Tout est vert côté GitHub.
- Scénario : l'appel à api.cloudflare.com échoue une fois (panne, 5xx, délai) pendant l'envoi.
- Preuve : un seul `curl -s` sans réessai, puis `[ -n "$sous" ] || { echo "::warning::… appli envoyée sans relais."; exit 0; }`. « Famille » pousse ensuite cette version automatiquement. Même forme dans relais.yml : si l'espace KV n'est pas lu, le relais est déployé sans synchronisation (503 pour tous).
- Correctif proposé : `curl --retry 5 --retry-all-errors --fail`, et échec du workflow si les secrets sont là mais que l'adresse manque. Effort : petit ; Risque : nul (un envoi raté se relance).
- Visible à l'écran : non
- Confiance : 90 % sur le code, probabilité faible

## DON-04 Le PC est resté à la page de la v53 : les nouveautés 1.54 et 1.55 n'y arrivent pas
- Type : bug (envois)
- Gravité : moyenne
- Où : .github/workflows/appli-pc.yml (« Publier la release »), appli-pc/src-tauri/tauri.conf.json (0.3.4), `chercher_maj` dans lib.rs
- Ce que Fabien voit : sur PC, « En réponse à » n'a pas Effacer / Remettre, et la Demande n'a pas la règle « réorganiser ne retire aucune information ».
- Scénario : toute modification de js/ ou css/ fusionnée sans monter la version PC.
- Preuve : l'appli ne se met à jour que si `tag > CARGO_PKG_VERSION`. La release pc-v0.3.4 date du 16/12, mais son .exe a été remplacé le 20/12 à 08:13 (build de la 1.55) sous le même numéro : une installation neuve a la 1.55, un PC déjà en 0.3.4 reste en 1.53. `git diff aae2649 HEAD -- js/app.js` : 26 lignes, dont ces deux points.
- Correctif proposé : monter la version PC à chaque changement de l'appli web (numéro calculé par le workflow, ou contrôle qui échoue si js/, css/ ou index.html ont changé sans nouvelle version). Dans l'immédiat, publier une 0.3.5. Effort : petit ; Risque : une mise à jour PC par version web (silencieuse, relance automatique).
- Visible à l'écran : non
- Confiance : 95 % (versions installées sur les PC non vues)

## DON-05 Un vieux texte désépinglé revient épinglé
- Type : bug
- Gravité : basse
- Où : js/synchro.js `fusionner` (plafond de 80 appliqué sans laisser de trace)
- Ce que Fabien voit : il désépingle un vieux texte, plus tard il est de nouveau épinglé.
- Scénario : synchro sur deux appareils, texte épinglé plus vieux que les 80 derniers, désépinglé sur l'un.
- Preuve : la version désépinglée tombe sous le plafond et disparaît du bloc ; l'autre appareil, qui a encore la version épinglée, la remet. Reproduit dans DON-fusion.mjs. C'est la seule entorse trouvée : commutative et idempotente toujours ; associative toujours sous les plafonds (20 000 essais), presque jamais quand l'historique dépasse 80 avec des textes épinglés (1 492 échecs sur 1 500, tous dans `hist`, jeu volontairement extrême).
- Correctif proposé : quand un texte au-delà des 80 est écarté alors qu'il porte une date de retouche `m`, laisser une trace datée de `m`. Effort : petit ; Risque : faible, à repasser dans le test.
- Visible à l'écran : non
- Confiance : 95 %

## DON-06 « Mes infos » : à la première synchro, une des deux versions est perdue sans avertissement
- Type : bug
- Gravité : basse (une fois, à l'activation)
- Où : js/synchro.js, fin de `fusionner` ; js/app.js `infosT`
- Ce que Fabien voit : la signature tapée sur un appareil est remplacée par celle de l'autre.
- Scénario : Mes infos remplies sur deux appareils avant d'activer la synchro. La plus récente gagne ; pour des textes écrits avant la v48 (sans date), c'est la dernière dans l'ordre alphabétique.
- Preuve : reproduit, « Signature longue tapée sur iPhone » remplacée par « ancienne note PC » des deux côtés. Un texte vide daté peut aussi effacer un texte plus ancien.
- Correctif proposé : à la première synchro (base null), si les deux textes sont non vides et différents, les garder l'un sous l'autre. Effort : petit ; Risque : doublon à nettoyer une fois.
- Visible à l'écran : non
- Confiance : 95 %

## DON-07 Groupe Famille : une seule erreur passagère d'Apple et la version n'est jamais proposée
- Type : bug (envois)
- Gravité : basse
- Où : .github/workflows/famille.yml, `get()` et `/betaAppReviewSubmissions`
- Ce que Fabien voit : un proche reste sur l'ancienne version ; run en échec à relancer à la main.
- Scénario : une réponse 429/5xx ou une coupure pendant l'attente (jusqu'à 60 lectures). Autre cas possible, à confirmer : version envoyée alors que la précédente est encore en vérification bêta.
- Preuve : `if r.status_code != 200: sys.exit(...)` et aucun `try` autour de `requests.get`. Pour le second cas, fastlane prévoit la situation (« Another build is already in review ») et retire l'ancienne ; ici tout code autre que 200, 201 ou 409 arrête. Je n'ai pas trouvé le code exact renvoyé par Apple.
- Correctif proposé : réessayer 5 fois sur erreur réseau, 429 et 5xx ; si une autre version est en vérification, réessayer plus tard. Effort : petit ; Risque : nul.
- Visible à l'écran : non
- Confiance : 85 % (premier cas), 50 % (second)

## DON-08 Horloges décalées, ou suppression synchronisée tard : un mot remis disparaît
- Type : bug
- Gravité : basse
- Où : js/synchro.js `suppressionsLocales` (la trace prend l'heure de la synchro, pas celle de la suppression)
- Ce que Fabien voit : un mot remis au dictionnaire sur l'iPhone s'efface après l'ouverture du PC.
- Scénario : mot supprimé sur le PC hors ligne, remis sur l'iPhone, puis PC reconnecté ; ou PC avec une horloge en avance.
- Preuve : simulé avec 1 h d'avance, mot remis 2 min après : perdu.
- Correctif proposé : noter la date au moment de la suppression (croix du mot, corbeille, Effacer l'historique). Ne règle pas l'horloge fausse, rare (Windows et iOS se mettent à l'heure seuls). Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 90 % (rare)

## DON-09 Activer la synchro fige l'écran environ une seconde
- Type : fluidité
- Gravité : basse (une fois par appareil)
- Où : js/synchro.js `deriver` (`pbkdf2` synchrone, 200 000 tours)
- Preuve : Chromium : 0,3 s sans ralentissement, 1,1 à 1,3 s en CPU ×4, 1,7 s en ×6 ; tout le calcul est d'un seul bloc. À mesurer sur iPhone. Ensuite plus rien : la clé est gardée, chiffrer et déchiffrer 180 Ko prend environ 20 ms.
- Correctif proposé : `pbkdf2Async` de @noble/hashes (rend la main régulièrement, même clé), à ajouter au paquet noble.mjs. Ne pas baisser le nombre de tours (les appareils déjà reliés ne se retrouveraient plus). Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 95 %

## DON-10 Le bloc de synchro grossit : chaque dictée au-delà de 80 laisse une trace pendant 90 jours
- Type : latence, données mobiles
- Gravité : basse
- Où : js/app.js `addHistory` et `historiqueClavier` (coupe à 80) + `suppressionsLocales`
- Ce que Fabien voit : rien pour l'instant.
- Preuve : une dictée poussée dehors par le plafond passe pour une suppression. Simulation à 50 dictées par jour : 65 Ko au jour 7, 177 Ko au jour 90 (4 420 traces), envoyés à chaque dictée et relus toutes les 10 min.
- Correctif proposé : ne pas créer de trace pour un texte non épinglé plus vieux que le 80e de la liste. À faire avec DON-05 (même endroit). Effort : petit ; Risque : moyen, repasser le test.
- Visible à l'écran : non
- Confiance : 95 % (volume de dictées supposé)

## DON-11 Hors ligne, l'état de la synchro s'affiche en anglais
- Type : ergonomie
- Gravité : basse
- Où : js/app.js `synchroniser()`, `.catch(e => { synchroErreur = e.message …`
- Ce que Fabien voit : « Load failed » (iPhone) ou « Failed to fetch » (PC) en rouge dans Sauvegarde et données.
- Preuve : lecture du code, l'erreur brute de `fetch` est affichée telle quelle ; non reproduit.
- Correctif proposé : « Pas de connexion » pour une TypeError. Effort : petit ; Risque : nul.
- Visible à l'écran : oui (un mot)
- Confiance : 90 %

## Vérifié, rien à signaler
- Écritures croisées de deux appareils au même moment (le relais garde la dernière) : 500 essais au hasard avec 3 appareils et écritures écrasées, aucune perte une fois que chacun est repassé.
- Quota gratuit KV : 1 000 écritures et 100 000 lectures par jour, 1 écriture par seconde sur la même clé, 1 Go, 25 Mo par valeur (https://developers.cloudflare.com/kv/platform/limits/). Une dictée = environ une écriture (attente de 4 s, l'appareil qui ne fait que lire n'écrit pas) : 50 à 100 par jour en usage normal.
- Historique du clavier en deux temps (lire, ranger, oublier) : cohérent sur iPhone et Android. Plafond de 50 : voir SES-09.
- `Corrections` et `SelectionLue` : relus, pas de bug trouvé ; pas exécutés (pas de Swift ici).
