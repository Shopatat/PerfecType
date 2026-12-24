# V1 : session du clavier iPhone (contre-vérification)
Relu en entier : Session.swift, IA.swift, SceneDelegate, ClavierPlugin ; en partie : KeyboardViewController.swift, EcranClavier, Partage, Session/IA/Reglages/Enregistreur/ClavierService.java. Pas de Mac : aucune exécution, « lu dans le code » partout. S. = appli-ios/ios/App/App/Session.swift, I. = …/App/IA.swift, K. = …/Clavier/KeyboardViewController.swift, A. = dossier Java d'Android.

## SES-01, CLA-01 Une dictée gardée « touche ici pour réessayer » est effacée par la dictée suivante
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : haute. Fréquence : à chaque fois qu'on redicte avant de réessayer, donc quasiment à chaque coupure réseau non rattrapée tout de suite.
- Preuve indépendante : S.612, 634, 667 appellent `EnAttente.oublier()` sans regarder `premiere` (seul usage de `premiere` : S.678) ; `oublier()` vide tout le dossier (S.843-849). Échec de Voxtral = pas de ligne d'Historique (S.547-552). `garder()` supprime aussi les fichiers de la dictée d'avant (S.836-839). Android identique : A.Session.java:236, 254, 282, Reglages.java `garderAttente`.
- Correctif retenu : `if !premiere` seul NE SUFFIT PAS : si B échoue pendant que le renvoi de A tourne, `garder(B)` efface l'audio que A est en train de lire, puis la réussite de A efface B. Donner un identifiant à chaque dictée gardée (un sous-dossier + une fiche), `oublier(id)`, garder les 5 dernières ; « Réessayer » les reprend une par une, la plus ancienne d'abord. Migrer l'ancienne fiche unique. Le ✕ : pendant « Je polis… », annuler seulement le travail en cours (aujourd'hui K.647 remet `cleAttente` à 0 et S.519-523 efface tout) ; hors travail, supprimer la dictée affichée. L'avis du clavier reste une date (la plus récente gardée). Penser à S.132 (`cleAttente == 0` efface tout à l'ouverture). Effort moyen ; risque faible à moyen. Plateformes : clavier iPhone, Android.
- Aperçu à montrer : non ; choix à demander à Fabien : non (✕ garde son sens pour la dictée affichée)

## SES-02 Un appel, une alarme ou Siri pendant la dictée fait abandonner le texte
- Verdict : CONFIRMÉ (lu dans le code) pour un appel décroché ; PLAUSIBLE pour sonnerie refusée, alarme, Siri (à mesurer : essayer chacun et lire `cleFin`)
- Gravité révisée : haute quand ça arrive, fréquence rare (quelques fois par an à quelques fois par mois).
- Preuve indépendante : interruption → `arreter()` (S.298) puis, au battement suivant, `reprendre()` → `allumerVeille()` échoue → `fermer()` (S.220) sans regarder `travaux`. Doc Apple de `setActive` : une session playAndRecord activée pendant qu'une autre appli tient un appel « fails with the error InsufficientPriority » (https://developer.apple.com/documentation/avfaudio/avaudiosession/setactive:error:.md). `fermer` met `cleVue` à 0 → K.919-929 met `attendDepuis = 0` : texte plus jamais inséré. Aucun `beginBackgroundTask` dans le projet (grep).
- Correction de la preuve d'origine : le fil 813278 porte sur l'erreur `!int` (cannotInterruptOthers), que la doc réserve aux sessions NON mixables ; la nôtre est `mixWithOthers`. Il ne prouve donc rien ici ; la doc de `setActive` ci-dessus, si.
- Nuance : les tâches ne sont pas annulées par `fermer()`. Si iOS laisse quelques secondes, le texte arrive dans l'Historique et le presse-papiers. « Jamais » n'arrive que si l'appli est suspendue avant.
- Correctif retenu : (1) `beginBackgroundTask` dès l'interruption et dans `lancerTravail` (~30 s d'après Apple, à demander AVANT d'en avoir besoin) ; à l'expiration, ranger dans la file de SES-01 et rendre la tâche. (2) `reprendre()` : si `travaux > 0` ou dictée en cours, ne pas fermer (`fermerApres`), et continuer à écrire `cleVue`. Attention : `travaux` ne passe à 1 qu'après un tour par la file audio, d'où le test « ou dictée en cours ». (3) drapeau « interrompu » : ne rien retenter tant qu'il est levé, MAIS le lever aussi au bout de ~2 min, à la prochaine dictée et au premier plan : la fin d'interruption n'est pas garantie (Apple dit que l'ancienne notification peut rester bloquée ; iOS 27 a `resumptionRecommendationNotification`, à écouter en plus). (4) Ajout simple : `setPrefersNoInterruptionsFromSystemAlerts(true)` pendant l'écoute, prévu par Apple pour que la sonnerie n'interrompe pas l'enregistrement (https://developer.apple.com/documentation/avfaudio/handling-audio-interruptions.md). (5) côté clavier, à la fermeture pendant « travail », garder l'attente du texte encore 60 s. Effort moyen ; risque moyen, essai réel obligatoire. Plateforme : clavier iPhone.
- Aperçu à montrer : non ; choix : non

## SES-03 Le micro reste branché toute la nuit si la dernière dictée a fini par un message
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne ; fréquence modérée (un appui par erreur le soir suffit).
- Preuve indépendante : S.286 exige l'état « repos » ; « erreur » est écrit par S.536/759 (y compris « Consigne gardée », S.637, et « rien entendu ») ; seuls S.410, 522, 750 et K.902 (session muette seulement) réécrivent « repos ».
- Correctif retenu : dans `battre()`, fermer après 1 h si `dictee == nil` et `travaux == 0`, sans lire l'état. Effort petit ; risque très faible (`nouvelleEnCours` fait un `audio.sync` : ne le lire qu'une fois l'heure passée). Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## SES-04, CLA-08 Si iOS arrête PerfecType pendant l'écoute, tout est perdu, sans un mot (et le voile peut clignoter)
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : haute pour la perte, rare ; le clignotement, moyen et très rare.
- Preuve indépendante : morceaux dans `temporaryDirectory` (S.425), textes seulement en mémoire (S.61), audio supprimé dès transcrit (S.481), fiche écrite seulement après échec (S.549, 677). K.933-936 : `fermerVoile()` sans `dire` ni `attendDepuis = 0`. Boucle suivie pas à pas : toucher le voile → travail = vrai, l'état mort reste « ecoute » ; K.916 rouvre, K.933 referme au tic suivant (le `debutLocal` repris date de plus de 2 s), et l'horloge ne s'arrête pas car `travail` est vrai : ~10 alternances/s jusqu'aux 15 min. Sans toucher : un seul éclair à chaque réapparition du clavier.
- Correctif retenu : petit, tout de suite : K.916 exige `sessionOuverte(r)` ; fermeture forcée = `attendDepuis = 0`, `finirTravail()`, message. Attention : au retour depuis l'appli, `cleVue` doit déjà être frais ; il l'est (`battre()` appelé dans `ouvrir()` avant `demarrer`). Moyen, avec SES-01 : fiche « en cours » dans la file, mise à jour à chaque morceau (audio dans Application Support, texte dès reçu), effacée quand le texte est DÉPOSÉ ; fiche orpheline au lancement = « Une dictée attend ». Le morceau courant reste perdu (m4a sans index). Écrire le premier morceau en CAF/WAV en plus : inutile pour l'instant. Risque faible. Plateforme : clavier iPhone. Sur Android la dictée se passe dans le clavier lui-même : même perte si le processus meurt, à faire dans un second temps.
- Aperçu : non (un message) ; choix : non

## SES-05 Avec des AirPods, la musique reste en qualité « téléphone » jusqu'à une heure après une dictée
- Verdict : PLAUSIBLE, très probable (à mesurer : AirPods + musique, une dictée, écouter après l'arrêt ; lire `currentRoute`)
- Gravité révisée : moyenne ; à chaque dictée si AirPods.
- Preuve indépendante : S.146 `.allowBluetooth` (mains-libres), S.203-205 : le micro n'est que mis en sourdine, le moteur tourne donc la route reste. 
- Correctif : l'option moderne `bluetoothHighQualityRecording` (iOS 26) est EXCLUE : Apple précise qu'elle n'est « pas prise en charge dans l'Union européenne » (https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/bluetoothhighqualityrecording.md). Reste `.allowBluetoothA2DP` à la place de `.allowBluetooth`, avec `setPreferredInput(micro intégré)`. Son efficacité n'est pas acquise : le fil 784318 signale que le son capté vient encore des AirPods malgré ce réglage, sans réponse. S.145 doit alors comparer toutes les options, sinon une session déjà en place garde l'ancienne. À essayer sur un build TestFlight, sans promettre. Effort petit ; risque moyen (AirPods, voiture, casque). Plateforme : clavier iPhone.
- Aperçu : non ; choix : OUI : « dicter avec le micro de l'iPhone même AirPods aux oreilles, pour garder la bonne qualité de musique ? »

## SES-06, CLA-09 Dictée oubliée : elle enregistre sans fin, et le micro du clavier semble cassé
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : haute (blocage, micro ouvert, minutes Mistral payées) ; fréquence faible à modérée (il faut plus de 15 min d'oubli ; avant 15 min, le voile revient tout seul).
- Preuve indépendante : K.410-414 ne prévient pas la session ; S.387 sort sans réécrire l'état ; K.859 lit alors « repos » ; K.898 → passage par l'appli → `demarrer()` muet à nouveau. Android n'a pas le problème : `onFinishInputView` arrête la dictée (ClavierService.java:129-133).
- Précision : « ouvrir l'appli à la main et toucher l'écran violet » ne marche pas toujours : cet écran n'est créé que par une ouverture depuis le clavier (`EcranClavier.montrer`, S.90-116) ; et `appliAuPremierPlan` ne ferme pas la session quand une dictée tourne.
- Correctif retenu : (a) `demarrer()` avec dictée en cours : ne pas rejouer le son, réécrire « ecoute » avec son vrai `cleMode` et `cleDebut` ; à faire AVANT `allumerMicro`/`jouer`. (b) garde-fou : arrêter et garder le texte après 3 min sans voix (niveau sous le seuil), sans limite tant qu'on parle ; compter le silence dans `recevoir()`. En lieu bruyant le silence n'est jamais vu : plafond de 30 min clavier fermé. Effort petit ; risque faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : OUI, léger : « si tu quittes le clavier en parlant, je continue (comme aujourd'hui) et j'arrête après 3 min de silence, d'accord ? »

## SES-07 Morceaux du milieu : fichier son peut-être envoyé avant d'être refermé
- Verdict : PLAUSIBLE, sérieux (à mesurer : valeur de `mistralWav` sur l'iPhone de Fabien, ou un journal des 400)
- Gravité révisée : basse à moyenne ; concernerait toute dictée de plus de 20 s.
- Preuve indépendante : `let f = fichier` (S.442) vit encore quand S.459-460 lancent l'envoi puis créent un autre fichier. Règle Swift 5.7+ : la libération d'un objet n'est pas avancée au-delà d'un appel externe (https://forums.swift.org/t/what-is-the-current-status-of-lexical-lifetimes/76587), et `nouveauMorceau()` en fait. Apple : `close()` (iOS 18+) ne sert que pour maîtriser « quand l'en-tête est mis à jour ». `outils/verif-aac.swift` ne teste que le cas simple (`f = nil` sans autre référence). Dans `terminerDictee()`, aucun autre détenteur : pas de souci.
- Effet réel : l'envoi se fait pendant qu'on parle, donc pas d'attente visible ; le vrai coût est `mistralWav = true` pour toujours (I.164), dernier morceau compris (son 8 fois plus lourd). Si Mistral répond autre chose que 400/422, simple nouvel essai.
- Correctif retenu : sortir l'écriture dans une petite fonction (`ecrire(sortie)`) pour que plus rien ne retienne le fichier, et `if #available(iOS 18, *) { fichier?.close() }` avant `fichier = nil`. Préférer cela à un envoi différé. Remettre `mistralWav` à faux une fois. Effort petit ; risque très faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## SES-08 La toute fin du dernier mot peut être coupée
- Verdict : CONFIRMÉ pour la perte d'un bout de son (lu dans le code + doc), PLAUSIBLE pour l'effet entendu (à mesurer : dernier mot fort, toucher aussitôt, 20 fois)
- Gravité révisée : basse ; il faut toucher moins de ~0,1 s après le mot.
- Preuve indépendante : Apple : tampons du tap « supported range is [100, 400] ms » (https://developer.apple.com/documentation/avfaudio/avaudionode/installtaponbus:buffersize:format:error:block:.md) : les 2048 demandés donnent donc ~0,1 s ; S.473 met `fichier = nil`, S.442 jette le paquet suivant.
- Correctif retenu : à l'arrêt, écrire l'état « travail » tout de suite, puis `terminerDictee()` 0,15 s après sur la file audio. Pièges : passer par un drapeau « arrêt demandé » (deuxième arrêt ignoré ; « dicter » reçu pendant ces 0,15 s = terminer d'abord) ; sourdine seulement après, et seulement si aucune nouvelle dictée ; pas de marge si c'est une interruption. Effort petit ; risque faible à moyen. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## SES-09 Après 50 dictées sans ouvrir l'appli, les plus anciennes manquent dans l'Historique et Activité
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse ; il faut 50 dictées sans que la page ait pu ranger une seule fois.
- Preuve indépendante : S.782 `suffix(50)`. Android pareil : Reglages.java:97. `ajouter()`/`oublier()` sans verrou sur iPhone (sur Android ils sont `synchronized`).
- Correctif retenu : plafond 300 et file série sur iPhone ; plafond 300 sur Android. L'Historique n'en garde que 80, mais Activité compte tout. Effort petit ; risque nul. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## SES-10 Batterie pendant l'heure de veille
- Verdict : PLAUSIBLE pour la consommation, gain du correctif douteux (à mesurer : une heure de veille, Réglages › Batterie, avant/après)
- Gravité révisée : basse
- Preuve indépendante : deux moteurs et un battement par seconde tournent bien (S.134, 166, 193). Mais `niveau()` lit un échantillon sur 4 dix fois par seconde (paquets de 0,1 s) : coût négligeable. Le poids vient du micro et de l'audio maintenus, choix nécessaire.
- Correctif retenu : ne pas toucher à la taille des tampons (risque de coupure pour un gain non prouvé). Seulement : sortie immédiate de `recevoir()` si `fichier == nil`, tolérance de 0,3 s sur le minuteur. SES-03 et SES-06 sont les vraies économies. Effort petit ; risque très faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## SES-11, LAT-09 Hors réseau : 18 s à plus d'une minute de « Je polis… » avant « Dictée gardée »
- Verdict : CONFIRMÉ (lu dans le code ; calcul refait : 9 s par passage, 2 passages, le second morceau par morceau : 9 + 9 × n)
- Gravité révisée : moyenne ; à chaque dictée sans réseau.
- Preuve indépendante : I.260-265 dort aussi après le 3e essai ; S.542-544 en série ; 402 sans `definitif` (I.237) ; Claude dort 4 s après son dernier essai (I.310). Android : mêmes règles (IA.java:149, 174, Session.java:168).
- Correctif retenu : pas de pause après le dernier essai ; rattrapage final à un essai par morceau, en parallèle ; 402 `definitif` (la dictée est bien gardée quand même : `retranscrire` rend `nil`). Conserver `definitif` distinct d'`illisible`. `NWPathMonitor` : inutile. Résultat hors réseau ~4,5 s quel que soit le nombre de morceaux. Effort petit ; risque faible. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## SES-12 Vibrations du clavier peut-être coupées pendant la session
- Verdict : PLAUSIBLE, faible (à mesurer : touches du clavier session fermée puis ouverte)
- Gravité révisée : basse
- Preuve indépendante : Apple : dès qu'une session capte du son, « iOS automatically disables haptics as well as other system sounds by default » (https://developer.apple.com/forums/thread/672371). Rien ne dit si cela touche un AUTRE processus (le clavier), et Fabien a validé les vibrations de la v41 sans signaler de manque.
- Correctif retenu : `try? s.setAllowHapticsAndSystemSoundsDuringRecording(true)` après `setCategory`, sans danger, à joindre au lot. Effort petit ; risque très faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## LAT-02 Mistral refuse la demande : l'audio est jeté et le clavier dit « Je n'ai rien entendu »
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne aujourd'hui (aucun cas connu), haute si Mistral change un paramètre : toutes les dictées seraient perdues.
- Preuve indépendante : I.248-250 (`illisible` sur tout 400/422 en WAV) → S.568-570 supprime le fichier, rend "" → S.612 « rien entendu » et efface aussi la dictée gardée. Sur une longue dictée : trou silencieux au milieu. Android dès le premier refus (WAV) : IA.java:181-183, Session.java:147-148.
- Correctif retenu : illisible seulement si fichier < 1 Ko, impossible à ouvrir ou de durée < 0,3 s ; sinon garder avec le message de Mistral. Android : son toujours valide au-dessus de 0,3 s, donc ne plus jamais jeter sur un refus. Garder `definitif` pour ne pas réessayer 6 fois. ✕ et la file de SES-01 évitent la boucle du 03/12. Effort petit ; risque faible. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## LAT-05 Longues dictées du clavier : coupe au premier creux venu
- Verdict : CONFIRMÉ pour la règle ; PLAUSIBLE pour l'effet (à mesurer : même texte de 90 s, comparer le brut aux coutures)
- Gravité révisée : basse sur iPhone, moyenne sur Android.
- Preuve indépendante : S.456-458, un seul paquet sous 0,04 ; sur iPhone il dure ~0,1 s (doc du tap ci-dessus), donc plutôt entre deux mots : un point en trop, que Claude répare souvent. Android : 32 ms (Enregistreur.java:67, 89), assez court pour tomber dans un mot. Page : 500 ms (js/ia.js:125-126).
- Correctif retenu : silence cumulé ≥ 0,4 s après 20 s, ≥ 0,2 s après 35 s, coupe sèche à 45 s inchangée ; cumuler la durée réelle des paquets. Effort petit ; risque faible. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## LAT-06 Transcrire à l'avance pendant que le doigt va vers le bouton
- Verdict : PLAUSIBLE (à mesurer avec LAT-15 : temps entre le dernier son fort et l'appui)
- Gravité révisée : basse (amélioration)
- Preuve indépendante : rien ne part avant 20 s (S.14, 458) : l'idée est juste. Mais le gain ne vaut que si le silence avant l'appui dépasse 0,6 s, et un essai aussi long que 4 s de Voxtral ne rend qu'une partie du temps.
- Correctif : ne pas coder avant les mesures ; double une partie des minutes payées. Effort moyen à gros ; risque moyen (texte sans le dernier mot).
- Aperçu : non ; choix : oui, plus tard (coût contre vitesse)

## LAT-07 Voxtral en direct (Realtime)
- Verdict : PLAUSIBLE (piste ; à juger sur ses propres dictées)
- Gravité révisée : basse
- Preuve indépendante : doc Mistral relue : `voxtral-mini-transcribe-realtime-3`, 0,008 $/min, PCM 16 kHz, délai 80 à 1200 ms ou 2400, 480 conseillé, `context_bias` accepté. Nouveau : une version 3.1 existe en aperçu public (`voxtral-mini-transcribe-realtime-3-1`), avec vidage à la demande, utile au moment de l'arrêt ; prix non affiché.
- Correctif : essai à l'aveugle d'abord. Toujours Mini, pas Small que Fabien a choisi pour sa justesse. Effort gros ; risque moyen. Plateforme : clavier iPhone d'abord.
- Aperçu : non ; choix : oui (justesse contre vitesse)

## LAT-10, CLA-10 Réseau bloqué ou très longue dictée : « Je polis… » s'éteint et le texte ne s'écrit pas
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne ; rare (Wi-Fi vers 4G, ou plus de 15 min de dictée). Le texte reste dans l'Historique et le presse-papiers.
- Preuve indépendante : I.281 (90 s) × 2 + 2 + 4 = 186 s, contre 150 s dans K.919. Et `attendDepuis` n'est jamais renouvelé à l'arrêt (K.716-725) : passé 15 min, K.937 éteint « Je polis… » au tic suivant et K.863 n'insère plus.
- Correctif retenu : (a) `toucherVoile` pose un nouveau repère d'attente (heure d'arrêt), sans toucher à la date qui sert à ignorer les vieux états : comparer `dateTexte` à l'heure d'arrêt est juste, la garder séparée pour K.859. (b) la session réécrit la date de l'état « travail » à chaque étape (transcrit, essai) et le clavier patiente tant que le battement vit, 6 min au plus. (c) délai de Claude : la formule proposée (15 s + 1 s par 100 caractères DICTÉS) CASSERAIT les Demandes, où trois mots peuvent produire une longue lettre, et ferait payer deux fois. Première étape sûre : 45 s pour une dictée courte (< 1000 caractères), 90 s sinon et pour toute Demande. Vraie solution, plus tard : réponse en flux, coupure après 20 s sans aucun octet ; elle règle aussi NEW-01. Effort petit pour a, b et c simple, moyen pour le flux ; risque faible. Plateformes : clavier iPhone (a, b), + Android (c).
- Aperçu : non ; choix : non

## LAT-11 Claude surchargé ou plafond atteint : message qui n'aide pas
- Verdict : CONFIRMÉ (lu dans le code), détail corrigé
- Gravité révisée : basse
- Preuve indépendante : I.298-311 ne lit ni `error.type` ni `retry-after` et réessaie tout sauf 401/403/404. Doc Anthropic (référence locale) : 529 = surcharge, 402 = facturation, plafond mensuel = 429 avec `error.details.error_code = "enforced_spend_limit_reached"`. Le « plafond choisi soi-même = 400 » n'y figure pas : lire le message, ne pas se fier au seul code.
- Correctif retenu : 400, 402, 413 et plafond = définitifs, avec un message clair, dictée gardée ; réessayer 408, 409, 429, 5xx, 529 selon `retry-after` (5 s au plus). Pas de bascule sur Haiku (choix du modèle tranché par Fabien). Effort petit ; risque faible. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## LAT-12 Préparer Claude pendant qu'on parle
- Verdict : PLAUSIBLE, gain faible (à mesurer avec LAT-15)
- Gravité révisée : basse
- Preuve indépendante : `max_tokens: 0` existe bien (cache rempli, rien de généré) ; refusé avec `stream`, mais l'appel natif n'en a pas ; `fallbacks` n'est ni dans la liste refusée ni confirmé. La même doc dit d'éviter le préchauffage quand le prompt est petit : ici ~2 000 à 3 000 jetons, la relecture coûte peu. Le gain vient surtout de la connexion déjà ouverte. relais/worker.js:95 : `Number(0) || 1000` = 1000, piège confirmé.
- Correctif : après mesures seulement ; exclure le relais. Effort petit ; risque faible.
- Aperçu : non ; choix : non

## LAT-14 Claude réfléchit peut-être pour rien
- Verdict : PLAUSIBLE (à mesurer : part des réponses contenant un bloc `thinking`)
- Gravité révisée : basse
- Preuve indépendante : aucun `thinking` envoyé (I.273-280), donc réflexion adaptative par défaut sur Sonnet 5.5 ; `between_tools` la coupe bien, Sonnet 5.5 seulement, 400 ailleurs. L'interaction avec `fallbacks: "default"` (secours sur un autre modèle qui refuserait ce champ) est un vrai risque, non documenté.
- Correctif : ne rien changer sans le banc (`banc-lissage.yml`, appels payants : accord de Fabien). Effort petit ; risque moyen (homophones).
- Aperçu : non ; choix : oui (lancer le banc payant)

## LAT-15 Chronométrer chaque étape (partie native et réseau)
- Verdict : CONFIRMÉ (lu dans le code) : aucune durée ni `usage` lus dans S. et I.
- Gravité révisée : basse, mais à faire en premier : débloque LAT-06, 07, 12, 14, SES-07 et SES-08
- Correctif retenu : anneau de 50 fiches en local (dernier son → appui, Voxtral, Claude, total, morceaux, essais, codes d'erreur, cache lu, réflexion, `stop_reason`, `mistralWav`, raison de fin de session). Aucun texte ni nom d'appli. Inclus dans l'export de sauvegarde, pas d'écran. Effort petit à moyen (passage natif → page) ; risque nul. Plateformes : clavier iPhone, Android ; appli ensuite.
- Aperçu : non ; choix : non (le lui dire)

## CLA-07 « Je polis… » tourne dans le vide jusqu'à 15 minutes
- Verdict : CONFIRMÉ (lu dans le code) pour (a) toucher presque aussitôt avec une session endormie et (c) réessayer quand l'appli ne s'ouvre pas ; PLAUSIBLE pour (b) double appui (il faut que les deux ordres tombent avant une lecture)
- Gravité révisée : moyenne ; rare. ✕ en sort.
- Preuve indépendante : K.719 annule `confirmation`, K.724 lance le travail ; S.491 `terminerDictee()` sort sans rien écrire ; K.859 rend « repos » ; aucune branche de K.895-939 ne traite « travail affiché + repos + attend ». `lireOrdre` n'a qu'une case (S.311-312). Pour (c), K.904 ferme le voile mais ne fait pas `finirTravail()` ; K.670-672 dit « Impossible d'ouvrir » puis continue de tourner.
- Correctif retenu : clavier : si `travail`, état « repos » depuis 2 s APRÈS l'arrêt et pas de texte neuf → `finirTravail()`, `attendDepuis = 0`, « Retouche le micro. ». Le compteur part de l'heure d'arrêt, pas de `attendDepuis`. Appli : arrêt sans dictée → écrire « repos », sauf si `travaux > 0` (sinon un second arrêt couperait un vrai « Je polis… »). Avant `passerParAppli`, `finirTravail()`. Effort petit ; risque faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## NEW-01 Très long texte : Claude dépasse 90 s, on paie deux fois et rien n'arrive
- Verdict : PLAUSIBLE (à mesurer : Demande sur ~20 000 caractères, chronométrer)
- Gravité : moyenne ; très rare
- Preuve : I.281, appel sans flux ; `timeoutInterval` compte le silence, or sans flux rien n'arrive avant la fin. 8000 jetons prennent plus de 90 s dès que Claude écrit à moins de ~90 jetons/s. Résultat : « Pas de connexion à Claude. », second essai identique, puis « Réessayer » qui échoue pareil. Android : même 90 s (IA.java:221).
- Correctif retenu : réponse en flux avec délai d'inactivité de 20 à 30 s (voir LAT-10), à faire avec LAT-04 (`max_tokens`). Effort moyen ; risque faible à moyen. Plateformes : clavier iPhone, Android.
- Aperçu : non ; choix : non

## NEW-02 Brancher des AirPods peut encore faire planter la session (iOS 27 offre un remède)
- Verdict : PLAUSIBLE (reste théorique : aucun plantage connu depuis la v35)
- Gravité : basse (filet)
- Preuve : S.189 `installTap` lève toujours une exception impossible à rattraper si la route change entre le contrôle (S.186) et l'appel. iOS 27 ajoute `installTapOnBus:…error:block:`, qui rend une erreur (doc Apple citée en SES-08).
- Correctif retenu : `if #available(iOS 27, *)`, si le SDK de `macos-26` le connaît ; sinon attendre. L'erreur suit alors le chemin existant (5 essais). Effort petit ; risque faible. Plateforme : clavier iPhone.
- Aperçu : non ; choix : non

## Ordre conseillé
1. Lot sûr : SES-03, SES-06a, SES-11/LAT-09, LAT-02, CLA-07, CLA-08 (partie clavier), LAT-10a/b, SES-07, SES-09, SES-12, LAT-15.
2. Lot « ne jamais perdre » : file de dictées (SES-01) + fiche en cours (SES-04) + SES-02, ensemble, essais réels obligatoires.
3. Après mesures : SES-08, LAT-05, SES-05 (choix), LAT-06, 07, 12, 14.
