# V6 : contre-vérification de AND.md (Android)
Relu en entier : ClavierService, Session, IA, Enregistreur, Maj, Reglages (en partie), ClavierPlugin, Corrections, Presse, manifeste, essai-emulateur.sh, appli-android.yml. J. = appli-android/android/app/src/main/java/fr/shopatat/perfectype/. Code d'Android lu sur les miroirs GitHub (LineageOS libcore 20, 21 et 22.2 = Android 13, 14 et 15 ; aosp-mirror android15-release). Pas de téléphone ni d'Android virtuel ici.

## AND-01 Le clavier Android plante dès qu'on dicte avec du texte déjà écrit, ou une deuxième fois dans la même appli
- Verdict : CONFIRMÉ (lu dans le code des deux côtés ; rejoué en Java avec un constructeur qui refuse l'option comme Android 14/15). Pas vu sur un vrai téléphone.
- Gravité révisée : haute, la première à corriger ; quasi à chaque usage depuis la 1.53 (publiée le 16/12). PLUS LARGE que la fiche : un champ vide ne protège que la première dictée. Après une dictée réussie, la suivante dans la même appli moins de 15 min après passe `<precedente>` à `termes()` et plante aussi, sauf si ce texte est encore dans le champ (auquel cas c'est le champ qui fait planter). Le plantage efface cette mémoire : une dictée sur deux environ passe, d'où un bug qui a l'air aléatoire.
- Preuve indépendante :
  - Android : 13 → `Unsupported flags: 256` (Pattern.java:1412-1414) ; 14 et 15 → `UNICODE_CHARACTER_CLASS flag not supported` (1382-1383). Le commentaire d'Android le dit : « UNICODE_CHARACTER_CLASS causes IllegalArgumentException on Android ». La doc de `compile` ne la compte pas parmi les options acceptées. Aucun rapport public retrouvé avec ce message exact : la preuve repose sur le code source.
  - Chemin : `toucherMicro` ACTION_UP (ClavierService:494), l'appui long (487) ou le bouton étincelles (195) → `lancer` (542) → `Session.demarrer` (82-83) → `termes` → `cherche` (IA:87, appelé pour CHAQUE mot, sans condition) → exception. Tout est sur le fil principal, sans aucun `try/catch` de bout en bout, et sans gestionnaire d'exceptions dans l'appli : c'est un vrai plantage, ni silence ni message. Il arrive AVANT `vue.etat("ecoute")` et avant l'ouverture du micro : vibration, éventuellement le son de début, pas de vague, puis le clavier disparaît et Android le relance. Clavier et appli partagent le même processus : l'appli ouverte derrière tombe aussi. Rien d'enregistré, donc aucun texte dicté perdu.
  - Rejoué : vide ou espaces → passe ; « a », « Coucou », un émoji seul → exception. Sans l'option : aucun plantage, les bons noms trouvés.
- Correctif retenu : retirer l'option. Effet nul sur le résultat : les 7 motifs concernés n'utilisent que `\p{L}`, `\p{Lu}`, `\p{N}` et de la ponctuation, toujours Unicode. Motifs en constantes `static final` ; `try` autour du calcul du contexte dans `demarrer` (contexte vide en cas d'erreur, dictée assurée). À livrer avec le point privé V6-P1. Effort petit ; risque nul. Android seul (Swift et JS ne sont pas touchés).
- Essai automatique (essai-emulateur.sh, Android 14) : il l'aurait vu, car il échoue déjà sur le journal « crash », mais son champ reste vide et, sans clés, aucune dictée ne réussit, donc pas de `<precedente>`. À ajouter après la capture 5 : `adb shell input text "Coucou%sMarie"`, appui sur le micro, 3 s, capture, appui pour arrêter ; puis la même chose en appui long. Vérifier aussi que l'écoute s'est ouverte (capture violette) et tester le journal « crash » juste après chaque étape, pour dire laquelle a planté. Un test Java sur le serveur (JUnit, même Robolectric) ne servirait à RIEN : le Java du PC accepte l'option. En plus, un contrôle d'une ligne avant la compilation : refuser `UNICODE_CHARACTER_CLASS`, `CANON_EQ` et `(?U)` dans le code.
- Aperçu à montrer : non ; choix à demander à Fabien : non. À lui dire : un proche doit OUVRIR l'appli PerfecType pour recevoir la correction (AND-06).

### Autres différences entre Java et Android : cherchées, rien d'autre qui plante
- Les 24 expressions régulières littérales du code ont été compilées avec ICU 74, le moteur qu'Android utilise : toutes acceptées. Les motifs construits (`extraire`, balises fixes) ne contiennent rien de particulier.
- `\s` et `\S` sont Unicode sur Android (espace insécable compris), pas dans le Java du PC : Android se comporte donc comme la page, c'est bien.
- `optString` rend le mot « null » sur Android si le champ vaut null : aucun champ de ce genre envoyé par la page ; `garderAttente` teste `isNull`. Rien à corriger.
- Aucun appel à une fonction Java trop récente (`readAllBytes`, `isBlank`, `List.of`…). Appels Android récents protégés par un test de version.

## AND-02 L'écran s'éteint pendant une longue dictée au clavier, et la dictée s'arrête
- Verdict : CONFIRMÉ (lu dans le code) pour l'extinction ; PLAUSIBLE pour l'arrêt de la dictée : à mesurer, veille à 30 s, parler 45 s, regarder le texte et l'Historique
- Gravité révisée : haute pour les longues dictées (30 s est un réglage de veille courant)
- Preuve indépendante : aucun `keepScreen` ni `WakeLock` dans le Java. À l'extinction, Android prévient le champ (`handleSetInteractive` → `setInteractive(false)`), la saisie se termine, `onFinishInputView` → `arreterEcoute()` (ClavierService:133). La suite est double : le texte dicté se dépose alors sans champ, donc cas AND-03.
- Correctif retenu : `voile.setKeepScreenOn(true)` une seule fois dans `construire()` suffit : Android ne compte que les vues VISIBLES (le voile est caché hors écoute) et la vue refaite après rotation est couverte. Pas de WakeLock. Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-03 Texte dicté introuvable si on a quitté le champ pendant « Je polis… »
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne, occasionnel : le texte est toujours dans l'Historique (rangé AVANT le dépôt, Session:303), donc pas perdu ; mais rien ne le dit et « Coller » ne donne rien
- Preuve indépendante : `commitText` rend vrai dès que l'envoi est fait (IRemoteInputConnectionInvoker:324-331) et l'appli jette le texte sans le dire (« commitText on inactive InputConnection », RemoteInputConnectionImpl:608-610). Sans champ ouvert, `getCurrentInputConnection()` rend la connexion de secours, non nulle (InputMethodService:2088-2093). `deposer` ne compare jamais `hote` à l'appli de départ.
- Correctif retenu : celui de la fiche, avec trois précisions. (1) Drapeau « champ ouvert » mis dans `onStartInput`/`onFinishInput`, pas dans `…InputView` : clavier replié mais champ actif, l'écriture marche. (2) Relire le champ après l'écriture ne prouve rien si l'appli transforme le texte : copier en plus, sans message d'erreur, pour ne pas affirmer à tort que rien n'a été écrit. (3) Passer l'appli de départ dans la dictée (`d.appli`), pas dans une variable du clavier. « Réessayer » : comparer au moment du toucher, pas à l'appli de la vieille dictée. Effort petit à moyen ; risque faible. Android seul.
- Aperçu à montrer : non ; choix à demander à Fabien : oui, le même que CLA-11 (texte arrivé dans une autre appli : l'écrire ou attendre un toucher ?)

## AND-04 « Je polis… » reste affiché alors que le texte est arrivé, et cache les messages utiles
- Verdict : CONFIRMÉ (lu dans le code, y compris `withEndAction` d'Android)
- Gravité révisée : moyenne ; environ 7 % des attentes de plus de 2,2 s
- Preuve indépendante : `finTravail` (724-729) ne touche pas au fondu lancé ligne 713 ; `setAlpha` n'arrête pas un `animate()`. Rotation ou mode sombre : Android refait la vue en gardant la saisie (`resetStateForNewConfiguration`, « restarting = true ») → `commencerMots` écrase `motSuivant` et la première boucle ne s'arrête plus ; chrono remis à zéro ligne 571.
- Correctif retenu : CORRECTION : appeler `finTravail()` au début de `commencerMots`, comme proposé, casserait l'attente : il arrête l'arc du micro et cache le ✕, que `etat("travail")` vient d'allumer (576-577). Créer `arreterMots()` (retire `motSuivant`, `indication.animate().cancel()`, alpha 1), appelée par `finTravail`, `commencerMots` et `dire`. Chrono : ne pas reposer `debutEcoute` si on était déjà en écoute (vue refaite). Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-05 Après ✕, la dictée suivante attend que l'ancienne ait fini
- Verdict : CONFIRMÉ (lu dans le code) ; la mesure de la fiche en Java est cohérente
- Gravité révisée : moyenne, rare (réseau bloqué ou Claude très lent, puis ✕)
- Preuve indépendante : file unique (Session:53), `cancel(true)` (123) sans effet sur une lecture réseau ; 90 s × 2 essais (IA:219-221). Précision : si ✕ tombe pendant la transcription, la file se libère tout de suite, mais les deux places de transcription restent prises, jusqu'à 25 s × 3 essais.
- Correctif retenu : connexion gardée par dictée et fermée sur ✕, PAS sur le fil d'affichage (fermer une connexion chiffrée y est interdit et peut faire planter l'appli) ; test de la génération avant chaque essai ; `dormir` interrompu = on sort. Avec cela, un fil par dictée devient inutile. Effort petit ; risque faible. À faire avec LAT-10. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-06 Mises à jour : « Plus tard » ne sert à rien, et rien n'arrive si on n'utilise que le clavier
- Verdict : CONFIRMÉ (lu dans le code et dans la doc d'Android)
- Gravité révisée : haute dans l'immédiat, car la correction de AND-01 passe par là ; moyenne ensuite
- Preuve indépendante : Maj:47 propose et sort avant tout test de date ; seul appel : `MainActivity.onResume`. Conséquence de plus : si la 1.53 ou la 1.54 attend déjà sur le téléphone, c'est CETTE version défectueuse qui est proposée, et la correction seulement après son installation. `setRequireUserAction` : la doc (PackageInstaller:3461-3500) exige bien `UPDATE_PACKAGES_WITHOUT_USER_ACTION`, absente du manifeste ; « Updating itself » est accepté et l'appli vise un Android assez récent.
- Correctif retenu : chercher plus récent même si un fichier est prêt, et le remplacer ; « Plus tard » = 24 h ; permission ajoutée ; vérification et téléchargement aussi depuis `onStartInputView` (au plus toutes les 6 h, au repos, fil à part) avec une ligne « Nouvelle version : touche ici » qui ouvre l'appli. Garder « Installer » : l'installation ferme le clavier. Le premier passage sans confirmation ne vaut qu'à partir de la mise à jour SUIVANTE. Téléchargement sur Wi-Fi seulement ou poids à vérifier : à décider au codage. Effort petit à moyen ; risque faible. Android seul.
- Aperçu à montrer : oui (ligne dans le clavier) ; choix à demander à Fabien : non

## AND-07 Demande sur une très longue sélection : elle peut être remplacée par autre chose
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : haute quand ça arrive, rare
- Preuve indépendante : ClavierService:555 écarte la sélection de plus de 6000 caractères et vise le texte d'avant ; au retour `remplacer` refuse (633), puis `inserer` fait `commitText` (615), qui remplace la sélection active. Même effet si on change la sélection pendant l'attente.
- Correctif retenu : à traiter avec NEW-01, même endroit. Sélection trop longue : pas d'écoute, « Sélection trop longue » (monter la limite à 20 000 ferait dépasser les 8000 jetons de réponse, texte coupé : ne pas le faire). Au dépôt, sélection active différente de la cible : ne rien écrire, copier, le dire. Seulement pour une Demande : en dictée simple, remplacer la sélection est le comportement attendu. Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-08 Ni « annuler / remettre » ni « tout effacer » dans le clavier Android
- Verdict : CONFIRMÉ (lu dans le code) : manque de fonction, pas un bug
- Gravité révisée : moyenne ; il rend AND-07 et NEW-01 irréversibles
- Preuve indépendante : aucune annulation dans le Java ; `toucherEffacer` : 90 puis 45 ms par caractère (444), un aller-retour et une vibration chacun.
- Correctif retenu : celui de la fiche, avec un garde-fou : relire et comparer le texte juste avant `deleteSurroundingText`, et ne rien toucher en cas d'écart. Bouton caché hors usage, comme sur iPhone. Attention : `deleteSurroundingText` compte en unités Java, ce qui est cohérent avec `length()`, donc bon pour les émojis lus en entier. Effort moyen ; risque faible à moyen (WhatsApp, Gmail, Chrome). Android seul.
- Aperçu à montrer : oui ; choix à demander à Fabien : non (même règles que l'iPhone), sauf la place du ↶, à valider sur l'aperçu

## AND-09 Le geste Retour quitte l'appli au lieu de revenir à la page d'avant
- Verdict : CONFIRMÉ (lu : aucun traitement du retour dans @capacitor/android 8.7.2, paquet téléchargé et fouillé ; ni `popstate` ni `pushState` dans la page)
- Gravité révisée : moyenne, fréquent. Nuance : depuis Android 12, l'appli passe à l'arrière-plan sans être fermée ; la page est retrouvée telle quelle.
- Correctif retenu : `OnBackPressedCallback` ajouté dans `MainActivity` après `super.onCreate`, actif seulement quand la page a quelque chose à fermer (elle le signale au plugin) : ainsi, à l'accueil, Android garde son geste et son animation normaux. Plus fiable que de demander à la page à chaque retour. Effort petit ; risque faible. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-10 À-coup au début de l'écoute : travail lourd avant et pendant l'ouverture du voile
- Verdict : CONFIRMÉ (lu) pour le travail en trop ; PLAUSIBLE pour l'à-coup visible : à mesurer sur le Fairphone (`adb shell dumpsys gfxinfo`, 10 appuis, avant et après)
- Gravité révisée : basse à moyenne
- Preuve indépendante : configuration lue ligne 521, puis Session:71 où `c` ne sert plus à rien ; micro ouvert ligne 97, juste après la vague, sur le fil d'affichage.
- Correctif retenu : supprimer tout de suite la deuxième lecture ; motifs en constantes (AND-01) ; configuration en mémoire, vidée par `garderConfig`. Ouvrir le micro sur son fil est bien, mais avec un piège : `actif` est mis à vrai à la fin de `demarrer` ; un arrêt pendant l'ouverture serait écrasé et le micro resterait allumé. Mettre `actif` à vrai avant de lancer le fil et le revérifier après l'ouverture, et envoyer quand même le « dernier morceau » vide, sinon `finir` attend 2 s. Effort petit à moyen ; risque faible. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-11 Le halo du micro s'anime sans fin, même clavier fermé
- Verdict : CONFIRMÉ (lu) pour l'animation jamais arrêtée ; PLAUSIBLE pour la batterie : à mesurer, `adb shell top` sur l'appli, clavier fermé, écran allumé
- Gravité révisée : basse
- Preuve indépendante : `respirer()` (345-357), aucune pause. Android met en pause les animations d'une appli cachée d'après `mAppVisible` (ViewRootImpl:2205), qui ne suit pas forcément la fermeture d'un clavier. Écran éteint : aucune image calculée, donc pas de coût la nuit.
- Correctif retenu : celui de la fiche ; utile sans attendre la mesure. Ajouter : `respirer()` est relancé par une vue refaite pendant l'écoute, donc remettre en pause si le voile est ouvert. Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## AND-12 Changer de clavier juste après une dictée : le texte n'est pas écrit et rien ne le dit
- Verdict : CONFIRMÉ (lu) pour le texte non écrit et l'absence de message ; PLAUSIBLE pour le plantage (dernier morceau refusé par la file arrêtée) : à essayer en changeant de clavier en pleine écoute
- Gravité révisée : moyenne ; haute si le changement tombe pendant la transcription, car la dictée peut alors n'être nulle part
- Preuve indépendante : `onDestroy` → `fermer()` → `shutdownNow()` (Session:350-353). Pendant la lecture d'une réponse réseau, l'interruption n'a pas d'effet : le travail finit et le texte va à l'Historique, puis au presse-papiers. Pendant l'attente d'un morceau, `t.get()` est interrompu alors que la génération n'a pas changé : second envoi du même son. Plantage : `onFinishInputView` arrête le micro, puis `onDestroy` ferme la file ; si le fil du micro (lecture par 32 ms) arrive après, `transcriptions.submit` (Session:130 ou 140) est refusé hors de tout `try`.
- Correctif retenu : `shutdown()` seul NE SUFFIT PAS : un envoi arrivé après l'arrêt est refusé pareil. Files statiques, attachées à l'appli et jamais arrêtées, et une session qui ne parle plus au clavier détruit (vue remplacée par « copier + bulle Android »). Limite restante : sans clavier ni appli visible, Android peut geler PerfecType au bout de quelques secondes ; garder l'audio jusqu'au texte (SES-01) est la vraie protection. Effort moyen ; risque faible. Android seul.
- Aperçu à montrer : non ; choix : non

## NEW-01 Demande sur une sélection : « réponds à ce message » efface le message
- Verdict : CONFIRMÉ (lu dans le code), oublié par la fiche AND
- Gravité révisée : haute quand ça arrive (texte effacé, pas de ↶ sur Android) ; plausible à l'usage : dès que Claude choisit d'ajouter à la suite plutôt que de remplacer
- Preuve indépendante : réponse `<texte>` (« à la suite, sans toucher au texte actuel ») → `deposer(…, remplace = false)` (Session:265) → `inserer` → `commitText`, qui remplace la sélection. L'iPhone gère ce cas exprès (KeyboardViewController.swift:875-883, « la sélection est gardée telle quelle ») et le PC se place après ; Android a été oublié.
- Correctif retenu : comme l'iPhone : si la sélection est encore celle qui était visée, écrire « sélection + espace éventuel + nouveau texte ». Avec AND-07. Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## NEW-02 Si le clavier s'arrête brutalement pendant l'écoute, l'appli croit qu'il écoute encore
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse, rare ; dure jusqu'à la dictée suivante au clavier
- Preuve indépendante : `clavierEcoute` est écrit sur le disque (ClavierService:567) et jamais remis à faux au démarrage. Tant qu'il est vrai : mise à jour jamais proposée (Maj:95) et « Écouter dès l'ouverture » muet (js/app.js:1439).
- Correctif retenu : le remettre à faux dans `onCreate` du clavier et au démarrage de l'appli (même processus : une variable en mémoire suffirait). Effort petit ; risque nul. Android seul.
- Aperçu à montrer : non ; choix : non

## NEW-03 En 2027, Android voudra que l'auteur de l'appli soit enregistré chez Google
- Verdict : PLAUSIBLE (annoncé par Google ; date exacte pour la France non donnée, sort des mises à jour d'une appli déjà installée non précisé)
- Gravité révisée : à prévoir, rien d'urgent. Déjà en place depuis le 30/09/2026 au Brésil, en Indonésie, à Singapour et en Thaïlande ; reste du monde « en 2027 ».
- Preuve indépendante : https://developer.android.com/developer-verification : compte gratuit « distribution limitée », jusqu'à 50 appareils, sans pièce d'identité. Sans lui, installation possible seulement par un parcours long (24 h d'attente, d'après Android Authority).
- Correctif retenu : créer ce compte gratuit début 2027 et y déclarer `fr.shopatat.perfectype` avec la clé de signature actuelle. Rien dans le code.
- Aperçu à montrer : non ; choix à demander à Fabien : non, un geste de sa part le moment venu

## Ordre conseillé
1. Tout de suite, une seule version : AND-01 (avec V6-P1 privé), essai automatique complété, AND-02, AND-04, NEW-01 + AND-07, NEW-02, et dans AND-06 au moins « chercher plus récent » et la permission.
2. AND-03 + AND-12 ensemble (avec CLA-11 et SES-01), AND-05, reste de AND-06.
3. AND-09, AND-10, AND-11, puis AND-08 sur aperçu.
