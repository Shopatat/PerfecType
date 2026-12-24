# LAT : de « j'arrête de parler » à « le texte est là », et robustesse des appels

## Le temps, étape par étape (clavier iPhone, dictée courte)
| Étape | Durée | Source |
|---|---|---|
| Appui → ordre reçu, fichier fermé, envoi lancé | < 0,1 s | lecture du code (notification Darwin, file `audio`), pas mesuré |
| Connexion à Mistral (DNS + TLS) si elle est retombée | 0,1 à 0,4 s | estimation (3 à 4 allers-retours en 4G) |
| Envoi du son (AAC, 4 Ko/s) | ~0,1 s à 5 Mbit/s | calcul : 20 s = 80 Ko |
| Voxtral Small sur le dernier morceau | **~4 s** | banc de Fabien, CLAUDE.md v44 (3,9 s) |
| Connexion à Claude si elle est retombée | 0,1 à 0,4 s | estimation |
| Claude Sonnet 5.5, effort low, réponse complète | 1,5 à 4 s | estimation, dépend de la longueur ; jamais mesuré dans l'appli |
| Texte déposé → inséré | ≤ 0,05 s | le clavier regarde 20 fois par seconde (`KeyboardViewController.swift:829`) |

Voxtral est donc le plus gros poste connu. Voxtral puis Claude doivent rester l'un après l'autre (Claude a besoin de tout le texte).
Tous les gains en secondes ci-dessous sont des estimations sauf mention « mesuré ».

## LAT-01 Dans l'appli, si Claude ne répond pas, la dictée disparaît
- Type : bug
- Gravité : haute (perte de texte)
- Où : js/app.js:1362-1366 (`finir`), 733-754 (`runClaude`), 764-765 (`goAction`), 349-350 (`demandeAction`)
- Ce que Fabien voit : « Pas de connexion à Claude. », un cadre « Résultat » vide, et rien d'autre. Ni la transcription, ni bouton Renvoyer, ni ligne dans l'Historique.
- Scénario : dicter dans l'appli (iPhone ou PC, écriture directe, le réglage par défaut) ; Voxtral répond ; Claude échoue (réseau coupé entre les deux, 529, plafond atteint, refus) ou on touche le micro pendant « Je polis… ».
- Preuve : reproduit dans Chromium (coque native simulée, api.anthropic.com coupé). Après l'échec : `raw` = « Bonjour ceci est le morceau numero 1. » mais champ et bouton « Peaufiner » invisibles (`raw.hidden = d; goRow.hidden = d`, renderMode), `out` vide, `pt-hist` = null, coffre IndexedDB = 0. Le texte ne survit que dans le brouillon caché `pt-draft`, écrasé par la dictée suivante. En Demande, il n'est même pas dans le brouillon. Le clavier, lui, garde la dictée (`EnAttente`).
- Correctif proposé : n'appeler `coffre.oublier` qu'après la réussite de Claude (les morceaux y sont déjà en texte : le renvoi ne repaie pas Voxtral) ; sinon `proposerRenvoi`, qui existe déjà. Penser au mode Demande (`sess.demande`), au redémarrage (`reprendreCoffre` ne reprend que les morceaux sans texte) et à l'annulation volontaire. ; Effort : petit à moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : oui (bloc Renvoyer / Oublier déjà existant)
- Confiance : 98 % (reproduit)

## LAT-02 Clavier : si Mistral refuse la demande pour une autre raison que le son, l'audio est supprimé
- Type : bug
- Gravité : haute (perte de texte), mais rare
- Où : IA.swift:248-250, Session.swift:561-570 ; Android IA.java (400/422 → `illisible()`), Session.java `envoyerMorceau`
- Ce que Fabien voit : « Je n'ai rien entendu. » alors qu'il a parlé, sans « Réessayer ».
- Scénario : Mistral renvoie 400 ou 422 pour un paramètre (modèle ou champ modifié de leur côté, langue, vocabulaire). iPhone : le m4a refusé est renvoyé en WAV, refusé aussi, donc `illisible: true`. `retranscrire` efface alors le fichier et compte le morceau comme vide. Android : dès le premier refus. Si le refus est général, toutes les dictées y passent, une par une.
- Preuve : `if code == 400 || code == 422 { let wav = … ; throw ErreurIA(…, definitif: wav, illisible: wav, …) }` puis `catch let e as ErreurIA where e.illisible { try? FileManager.default.removeItem(at: f); return "" }`. Le message de Mistral n'est pas regardé (sauf « too long »). Côté page, l'audio reste dans le coffre.
- Contre-vérification : la règle vient du bug du 03/12 (fichier vide qui bouclait). Les fichiers de moins de 1 Ko sont déjà traités à part (ligne 563), et ✕ permet maintenant d'abandonner : la suppression automatique n'est plus nécessaire dans le cas général.
- Correctif proposé : ne déclarer illisible que si le son est vide, très court ou impossible à ouvrir par `AVAudioFile` ; sinon garder en attente avec le vrai message. ; Effort : petit ; Risque : faible (✕ évite la boucle)
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 % pour le chemin de code ; aucun cas réel constaté

## LAT-03 Réponse de Claude vide : la transcription est jetée
- Type : bug
- Gravité : moyenne (perte de texte, rare)
- Où : Session.swift:663-672 et 735 ; même ordre dans Session.java `lisser`
- Ce que Fabien voit : « Je n'ai rien entendu. », et rien dans l'Historique.
- Scénario : Voxtral rend un texte confus ou très court ; le prompt dit « Si la transcription est vide ou inintelligible, renvoie une chaîne vide » ; Claude obéit. Même effet si la réponse ne contient aucun bloc de texte.
- Preuve : `EnAttente.oublier()` est appelé avant de regarder si le texte est vide, puis `deposer` s'arrête sur `guard !texte.isEmpty` sans rien ranger. À ce stade `brut` n'est jamais vide (gardé ligne 612).
- Correctif proposé : si Claude rend du vide alors que `brut` contient au moins quelques mots, ranger `brut` dans l'Historique (« Pas lissée ») et le dire. ; Effort : petit ; Risque : un bruit transcrit (« Merci. ») apparaîtrait dans l'Historique, d'où le seuil
- Visible à l'écran (aperçu à montrer) : non (message seulement)
- Confiance : 90 % (chemin), fréquence inconnue

## LAT-04 Réponse coupée en route : elle remplace quand même le texte
- Type : bug
- Gravité : moyenne (perte de la fin du texte ; seulement sur de très longs textes)
- Où : IA.swift:303-306, js/ia.js:54-56, IA.java `claude`, Session.swift:711, js/app.js:352-353
- Ce que Fabien voit : un long texte qui s'arrête au milieu d'une phrase, sans avertissement. En Demande sur une sélection, la fin de son texte d'origine disparaît du champ (↶ ou l'annulation la rend pendant un temps).
- Scénario : résultat de plus de 8000 jetons (réflexion comprise), soit en gros 20 000 à 24 000 caractères.
- Preuve : seul `stop_reason == "refusal"` est lu ; `max_tokens` est ignoré. L'extraction accepte une balise jamais fermée (`(?:</remplace>|$)`) : essayé, `<remplace>…qui s'arr` rend « …qui s'arr ». La doc Anthropic dit de traiter `max_tokens` comme une réponse coupée.
- Correctif proposé : lire `stop_reason`. En Demande : ne rien remplacer et le dire. En dictée : garder aussi le brut. Monter la limite native (128 000 possibles) demande de passer en flux, et le relais plafonne à 8000 (`JETONS_MAX`). ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non (message seulement)
- Confiance : 95 %

## LAT-05 Les longues dictées du clavier sont coupées au premier creux de 0,1 s, donc en pleine phrase
- Type : bug (qualité du texte)
- Gravité : moyenne
- Où : Session.swift:455-461 ; Enregistreur.java (`duree > min && niveau < SEUIL_SILENCE`)
- Ce que Fabien voit : au-delà de 20 s, un mot abîmé, un point ou une majuscule en trop vers 20 s, 40 s…
- Scénario : dictée de plus de 20 s au clavier. Passé 20 s, le premier tampon calme suffit. Dans un endroit bruyant (voiture) il n'y en a jamais : coupe sèche à 45 s, au milieu d'un mot.
- Preuve : la page exige 500 ms de silence (`js/ia.js` : `t > MIN && silence >= 500`). L'iPhone n'exige qu'un seul tampon : 2048 images demandées, mais Apple annonce une plage de 100 à 400 ms. Android : 512 échantillons, soit 32 ms, plus court que la fermeture d'un « p » ou d'un « t » : la coupe peut tomber dans un mot. Aucun chevauchement entre morceaux dans les deux cas natifs.
- Doublons aux coutures : pas de risque en natif (aucun recouvrement) ; dans la page, recouvrement de quelques millisecondes, sans effet attendu.
- Correctif proposé : exiger ~500 ms de silence cumulé après 20 s, puis ~200 ms après 35 s ; à 45 s, couper au point le plus calme des 2 dernières secondes. Compter en images reçues. ; Effort : petit (sans la coupe à 45 s) ; Risque : morceaux un peu plus longs
- Comment mesurer : lire un même texte de 90 s, garder les morceaux, comparer le brut autour des coutures avant et après.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 % pour la règle de coupe ; effet sur les mots à mesurer sur appareil

## LAT-06 Gagner 0,5 à 1,5 s : transcrire pendant que le doigt va vers le bouton
- Type : latence
- Gravité : moyenne (plus gros gain possible sans changer de modèle)
- Où : Session.swift `recevoir` / `envoyerMorceau` ; js/ia.js `enregistreur`
- Ce que Fabien voit : « Je polis… » plus court sur presque chaque dictée.
- Scénario : une dictée de moins de 20 s n'envoie rien avant l'arrêt. Or on finit de parler, puis on touche : ce blanc est perdu.
- Preuve : aucun morceau ne part avant `MORCEAU_MIN` = 20 s ; Voxtral ~4 s ensuite.
- Correctif proposé : après ~0,6 s de silence, envoyer à l'avance une copie du morceau en cours. Si rien n'a été dit ensuite, utiliser cette réponse à l'arrêt ; sinon la jeter. Le plafonner à un essai toutes les 5 s environ. ; Effort : moyen (il faut garder le son en mémoire pour écrire une copie fermée) ; Risque : plus d'appels à Mistral (coût des minutes jouées en double), et ne jamais utiliser la copie si un mot a suivi
- Gain estimé : le temps entre le dernier mot et l'appui, moins 0,6 s. Nul si on touche en parlant encore.
- Comment mesurer : noter « dernier son fort → appui » sur une semaine (LAT-15) avant de coder ; si la médiane est sous 0,8 s, ne pas le faire.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 65 %

## LAT-07 Piste : Voxtral en direct (Realtime), jusqu'à 3 s de moins
- Type : latence
- Gravité : basse (piste déjà notée dans CLAUDE.md, ici chiffrée)
- Où : IA.swift, Session.swift
- Ce que Fabien voit : à l'arrêt, la transcription serait presque prête.
- Preuve : doc Mistral : `voxtral-mini-transcribe-realtime-3`, WebSocket, PCM 16 bits par blocs de 100 ms, délai réglable de 80 à 1200 ms (480 conseillé), « sub-500ms », contexte accepté s'il est donné avant le premier son. Prix affiché : 0,008 $/min, contre 0,003 $/min pour Mini hors direct.
- Réserve : il n'existe qu'en Mini, alors que Fabien a choisi Small pour sa justesse ; les délais courts font plus d'erreurs d'après Mistral. À essayer à l'aveugle sur ses propres dictées avant tout. Garder l'envoi actuel en filet, toujours chez Mistral.
- Gain estimé : 4 s → 0,5 à 1 s sur l'étape Voxtral. Effort : gros ; Risque : justesse, coupures de WebSocket en mobilité
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 60 %

## LAT-08 Dans l'appli, les morceaux partent l'un après l'autre
- Type : latence
- Gravité : basse
- Où : js/app.js:1291 (`sess.chaine = sess.chaine.then(…)`)
- Ce que Fabien voit : parfois jusqu'à ~4 s d'attente en plus à la fin d'une longue dictée ; bien plus si un morceau rame.
- Scénario : on arrête moins de 4 s après une coupe, ou un morceau du milieu réessaie (jusqu'à 25 s et plus par essai) : le dernier attend son tour.
- Preuve : mesuré dans Chromium avec Voxtral simulé à 4 s, arrêt 2,5 s après une coupe : texte complet 5,56 s après l'arrêt au lieu de ~4 s, soit **1,5 s perdue**. Le contexte envoyé à Voxtral ne dépend pas du morceau précédent, et le clavier envoie déjà en parallèle.
- Correctif proposé : une promesse par morceau, 2 ou 3 à la fois, puis `Promise.all` ; faire de même dans le renvoi. ; Effort : petit ; Risque : faible (textes remis dans l'ordre par leur numéro)
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 % (mesuré)

## LAT-09 Échec sûr, mais longue attente avant de le dire
- Type : latence
- Gravité : moyenne
- Où : IA.swift:258-267, Session.swift:542-544 ; mêmes règles dans IA.java / Session.java
- Ce que Fabien voit : « Je polis… » pendant 18 s à plus d'une minute, pour finir sur « Dictée gardée ».
- Scénario : mode avion, métro, ou plus de crédit chez Mistral.
- Preuve : pauses de 1,5 + 3 + 4,5 s, y compris **après le dernier essai**, où elle ne sert à rien. Puis `finir` recommence les 3 essais, morceau par morceau, en série. Calcul, échec immédiat du réseau : 1 morceau 18 s ; 3 morceaux 36 s ; 6 morceaux 63 s ; 10 morceaux 99 s. Le 402 (« plus de crédit ») n'est pas `definitif` : il est réessayé 6 fois. Complète SES-11 (qui voit la pause en trop) : ici, l'attente se multiplie par le nombre de morceaux.
- Correctif proposé : pas de pause après le dernier essai ; reprise finale en parallèle, un seul essai chacun ; 402 définitif mais dictée gardée ; hors réseau (`NWPathMonitor`), garder tout de suite. ; Effort : petit ; Risque : faible
- Gain : 18 s → ~5 s (un morceau), 99 s → ~5 s (dix). À vérifier en mode avion.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## LAT-10 Une connexion qui se bloque coûte 90 s, et le clavier abandonne avant le deuxième essai
- Type : latence
- Gravité : moyenne
- Où : IA.swift:281 et 294-311 ; IA.java (`envoyer(…, 90, "Claude")`) ; KeyboardViewController.swift:919 ; js/ia.js:22
- Ce que Fabien voit : « Je polis… » interminable en passant du Wi-Fi à la 4G, puis « PerfecType ne répond plus ».
- Preuve : `timeoutInterval: 90`, 2 essais, pauses de 2 et 4 s (la dernière inutile) : ~186 s au pire, alors que le clavier abandonne à 150 s. Le texte arrive ensuite dans l'historique sans être inséré. Une dictée normale répond en quelques secondes. Côté page, le délai du SDK est de 60 s ; je n'ai pas vérifié s'il couvre un flux qui se fige en cours de route.
- Correctif proposé : délai selon la longueur, par exemple 15 s + 1 s par 100 caractères dictés (plafond 90), puis nouvel essai aussitôt sur une connexion neuve. Voxtral a déjà un délai calculé (25 s au moins) : le garder. ; Effort : petit ; Risque : un délai trop court paie deux fois ; à caler sur LAT-15
- Gain : rare, mais 90 s → ~20 s quand ça arrive.
- Comment mesurer : Network Link Conditioner (100 % de perte pendant 10 s à l'arrêt de la dictée).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 85 %

## LAT-11 Claude surchargé ou plafond atteint : réessais aveugles et message qui n'aide pas
- Type : ergonomie
- Gravité : basse
- Où : IA.swift:298-311, IA.java `claude`, js/ia.js:62-65
- Ce que Fabien voit : « Claude a renvoyé une erreur (529) » ou « (400) ».
- Preuve : doc Anthropic : suivre `retry-after` et `x-should-retry` ; 529 = surcharge passagère ; 402 = facturation ; **un plafond de dépenses que l'on s'est fixé revient en 400**, et un 429 de plafond mensuel n'a pas de `retry-after` et échoue tant que l'accès n'est pas rétabli. Le code natif réessaie tout de la même façon, après 2 s, et ne lit pas le message d'erreur. Le SDK de la page suit déjà ces en-têtes.
- Correctif proposé : lire `error.type` et `error.message` ; ne réessayer que 408, 409, 429, 5xx, en suivant l'en-tête (plafonné à ~5 s) ; messages « Claude est surchargé » et « Plafond de dépenses Claude atteint ». Option, à demander à Fabien car il a choisi Sonnet : sur 529 répété, un essai avec Haiku 5.5. ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non (textes de messages)
- Confiance : 90 %

## LAT-12 Préparer Claude pendant qu'on parle
- Type : latence
- Gravité : basse
- Où : Session.swift `demarrer` ; js/app.js `prechauffer` ; relais/worker.js (`JETONS_MAX`)
- Ce que Fabien voit : 0,2 à 0,6 s de moins sur une dictée isolée (estimation).
- Preuve : le cache dure 5 min à partir du **début** de l'appel (doc Anthropic) : après une pause plus longue, tout est relu, et la connexion est sans doute à refaire. La doc prévoit un appel `max_tokens: 0` qui remplit le cache et rend la main sans rien générer.
- Le cache marche-t-il ? D'après le code, oui : minimum 512 jetons pour Sonnet 5.5, Haiku 5.5 et Opus 5.5 (doc) ; prompt Auto 9138 caractères, autres formes ~5300, Demande ~3100 à 3700, sans dictionnaire ni exemples, donc tous très probablement au-dessus (jetons non comptés). Préfixe stable : deux constructions identiques à l'octet près, date et appli mises dans le message. Il change quand on ajoute un mot, un exemple de style, une consigne, ou qu'on change de forme. Reste à confirmer par `cache_read_input_tokens`, que rien ne lit aujourd'hui.
- Correctif proposé : au début de l'écoute, si le dernier appel date de plus de 4 min, envoyer la même requête (même modèle, système, effort) avec `max_tokens: 0`, sans flux, et ignorer toute erreur. ; Effort : petit ; Risque : compatibilité de `fallbacks` avec `max_tokens: 0` non documentée, à essayer ; coût quasi nul (l'écriture du cache aurait été payée de toute façon), sauf dictée annulée ; inutile si la dictée dépasse 5 min
- **Attention, relais** : `Number(j.max_tokens) || 1000` change 0 en 1000 : l'appel générerait une vraie réponse. À corriger avant, ou ne pas le faire par le relais.
- Comment mesurer : 20 dictées espacées de 10 min, une sur deux préparée ; comparer le temps Claude et `cache_read_input_tokens`.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 75 % sur le principe, 50 % sur le gain

## LAT-13 Android envoie le son 8 fois plus lourd que l'iPhone
- Type : latence
- Gravité : moyenne (Fairphone, réseau moyen)
- Où : Session.java `envoyerMorceau`, Enregistreur.java, IA.java `transcrire`
- Ce que l'on voit : attente plus longue en 4G faible.
- Preuve : WAV 16 kHz = 32 Ko/s ; l'iPhone est passé en AAC 4 Ko/s depuis la v35. Calcul pour 20 s de son : à 5 Mbit/s 1,0 s contre 0,13 s ; à 1 Mbit/s 5,1 s contre 0,6 s. Le délai de lecture (25 s) ne couvre pas la durée d'envoi.
- Correctif proposé : `MediaCodec` + `MediaMuxer` (AAC 32 kbit/s, .m4a), WAV si l'encodeur échoue ou si Mistral refuse le format. ; Effort : moyen ; Risque : encodeurs différents selon les téléphones, à essayer sur le Fairphone
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 % (poids), gain réel selon le réseau

## LAT-14 Claude réfléchit peut-être pour rien avant d'écrire
- Type : latence
- Gravité : basse (à mesurer d'abord)
- Où : IA.swift:273-280, js/ia.js:38-46, IA.java ; règle 4 du prompt (« relis-le »)
- Preuve : sur Sonnet 5.5 la réflexion est active par défaut ; à l'effort low il la saute « sur la plupart des demandes simples » (doc), donc pas toujours, et la règle 4 lui demande de se relire. La réflexion est invisible et compte dans l'attente. On peut la couper avec `thinking: {type: "between_tools"}` : Sonnet 5.5 seulement, 400 sur les autres modèles.
- Correctif proposé : compter d'abord la part de réponses qui commencent par un bloc `thinking`. Si elle est notable, passer les deux réglages au banc `banc-lissage.yml`, qui note déjà `ms` et fait juger la qualité. Ne rien changer sans ce résultat : la relecture des homophones y gagne peut-être. ; Effort : petit ; Risque : qualité, et compatibilité avec `fallbacks` à vérifier
- Gain estimé : 0 à 2 s sur les dictées concernées, 0 sur les autres.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 50 %

## LAT-15 À faire en premier : chronométrer chaque étape
- Type : latence
- Gravité : basse (mais conditionne LAT-06, 07, 10, 12, 14)
- Où : Session.swift `finir` / `lisser`, IA.swift `claude`, js/app.js `finir` / `goAction`
- Preuve : aucune durée n'est notée nulle part (seulement celle de l'écoute, pour Activité) ; `usage` de Claude est ignoré.
- Correctif proposé : garder en local, pour les 50 dernières dictées, dernier son → appui, Voxtral, Claude, total, nombre de morceaux, essais, jetons lus en cache, réflexion ou non, `stop_reason`. Aucun texte dicté. À mettre dans l'export de sauvegarde, sans écran. Regarder la médiane et le pire cas sur 10. ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## Vérifié, rien à signaler
- Modèles : `voxtral-small-transcribe-3` et `voxtral-mini-transcribe-3` sont dans la doc Mistral actuelle ; `claude-sonnet-5-5` toujours servi. Sonnet 5.6 existe au même prix, mais la réflexion ne s'y coupe pas : pas d'argument de vitesse pour changer.
- Requête Claude : version `2026-10-21`, `output_config.effort`, `fallbacks: "default"` avec l'en-tête `server-side-fallback-2026-07-01`, et son retrait pour Haiku : conformes.
- `context_bias` : 141 entrées, espaces et phrases acceptés en version 3 ; l'ancienne limite de 100 vient d'une page classée obsolète. (Le PC s'arrête à 100 et peut donc perdre la phrase d'avant si le dictionnaire est plein.)
- Envoi des morceaux en parallèle sur iPhone ; par deux sur Android.
- Le flux n'apporterait rien au clavier, puisque le texte arrive d'un coup par choix.
- Répondre à la dictée au lieu de la mettre au propre : règle 1, balises neutralisées, cas prévus dans le banc. Rien trouvé dans le code ; aucun essai réel fait (appels payants interdits).
- Relais : transmet l'erreur et les en-têtes ; seul `max_tokens: 0` pose problème (LAT-12).
