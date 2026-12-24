# V3 : contre-vérification appli web, données, envois
Essais : scénarios propres dans /tmp/v3 (Chromium + Playwright, faux plugin natif, faux Mistral, faux Claude, faux relais). Chromium n'est pas WebKit : ce qui dépend d'iOS est marqué. Trois correctifs ont été essayés sur une copie (WEB-02, WEB-03, LAT-08).

## WEB-01, LAT-01, ERG-01 Si Claude échoue ou si on annule, la dictée disparaît
- Verdict : CONFIRMÉ (reproduit : réseau coupé, erreur 400, annulation, Demande)
- Gravité révisée : haute ; occasionnel (réseau faible, crédit, surcharge, annulation par un appui)
- Preuve indépendante : js/app.js `finir()` vide le coffre avant `goAction()`. Après l'échec : coffre vide, Historique vide, texte seulement dans `raw`, caché en écriture directe. Après relance : caché aussi, sans message. Une Demande ne va même pas dans le brouillon.
- Correctif retenu : n'oublier la dictée au coffre qu'après une réponse utilisable de Claude ; sinon `proposerRenvoi` (les morceaux ont déjà leur texte : seul Claude est rappelé). Trois points à ne pas oublier : (1) `reprendreCoffre` ignore les dictées dont tout est déjà en texte, il faut l'élargir, sinon elles restent au coffre sans jamais être proposées ; (2) `goAction`/`demandeAction` doivent rendre un résultat à `finir` (réussi ou non) ; (3) ranger `demande` et la durée. Sur annulation volontaire : pas de bandeau rouge, juste « Renvoyer » discret. Ne pas ajouter en plus une entrée « Pas lissée » dans l'Historique (risque de doublon) : le coffre suffit. Effort moyen ; risque faible ; iPhone appli, Android appli, PC (page commune). Le clavier est déjà protégé.
- Aperçu à montrer : oui (bandeau existant, nouveau texte) ; choix à demander : non

## WEB-02 Micro coupé pendant l'écoute : bloqué sur « Je déchiffre… »
- Verdict : CONFIRMÉ (reproduit en terminant la piste audio) ; cause réelle sur iPhone PLAUSIBLE (à mesurer : appel entrant, AirPods retirés)
- Gravité révisée : haute quand ça arrive ; rare (surtout PC, micro USB ou casque débranché)
- Preuve indépendante : js/ia.js `couper()` attend `onstop` d'un enregistreur déjà `inactive`. 6 s après l'arrêt : toujours bloqué ; nouvel appui : bouton parti au centre et coincé, `session` jamais libérée.
- Correctif retenu : dans `couper()`, si `r.state === "inactive"`, rendre aussitôt le son déjà reçu. **Essayé : le texte arrive, l'appui suivant refonctionne.** Ajouter l'écoute de `ended` sur la piste pour arrêter tout seul (sinon le chrono tourne dans le vide). Effort petit ; risque faible ; iPhone appli, Android appli, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-03 « Remettre » un mot douteux écrase la dictée précédente dans l'Historique
- Verdict : CONFIRMÉ (reproduit)
- Gravité révisée : haute (texte perdu, propagé par la synchro) ; peu fréquent (il faut un doute, et le toucher)
- Preuve indépendante : `goAction` appelle `poserDoutes(doutes)` (qui prend `hist[0]`) avant `addHistory`. « Premier message. » est devenu « Je veux un clavier à pli. », et la nouvelle entrée garde « appli » et sa vague.
- Correctif retenu : appeler `poserDoutes(doutes)` juste après `addHistory`. **Essayé : la bonne entrée est corrigée, l'ancienne intacte.** Effort petit ; risque très faible ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-04, ERG-02 Plusieurs dictées en attente : une seule survit à la relance
- Verdict : CONFIRMÉ (reproduit : 4 au coffre, 1 après relance ; bandeau effacé dès que le doigt touche le micro)
- Gravité révisée : haute (l'appli promet « Dictée conservée ») ; occasionnel (sans réseau)
- Preuve indépendante : `reprendreCoffre()` : `restes.slice(1).forEach(x => coffre.oublier(x.id))` ; `prechauffer()` : `setStatus("")`.
- Correctif retenu : ne rien supprimer ; un seul bandeau « N dictées en attente », renvoi de la plus ancienne à la plus récente, chaque texte rangé dans l'Historique (seul le dernier reste à l'écran et au presse-papiers) ; bandeau remontré après chaque prise tant qu'il en reste. « Oublier » doit dire s'il en jette une ou toutes. Pas de purge automatique sans le dire. À faire avec WEB-01 et WEB-14. Effort moyen ; risque faible ; appli iPhone, Android, PC (sur PC, ne pas coller ces vieux textes dans l'appli au premier plan : `pcColler` partirait).
- Aperçu à montrer : oui ; choix à demander : non

## WEB-05 Première dictée ratée puis renvoyée après relance : effacée
- Verdict : CONFIRMÉ (reproduit : 0 appel à Claude, coffre 0, Historique 0)
- Gravité révisée : moyenne ; très rare (aucune dictée encore réussie dans l'appli). Possible chez un proche qui n'utilise que le clavier. Le bouton qui vide le brouillon est caché en écriture directe : pas d'autre chemin courant.
- Preuve indépendante : `goAction` : `if (isExample) { leaveExample(); … return; }`, alors que le coffre vient d'être vidé.
- Correctif retenu : `leaveExample()` au clic sur « Renvoyer ». Effort petit ; risque nul ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-06, DON-01 Restaurer une sauvegarde avec la synchro active efface des textes partout
- Verdict : CONFIRMÉ (reproduit avec deux vraies pages et un faux relais : ce que ramène la sauvegarde ET ce qui a été ajouté depuis disparaissent, 0 texte et 0 mot sur les deux appareils)
- Gravité révisée : haute ; rare (restauration)
- Preuve indépendante : `bkImport` ne touche ni `pt-synchroBase` ni `pt-synchroTraces`. Testé avec les vraies fonctions : base à null seul garde le récent mais pas le restauré ; base à null + dates garde tout.
- Correctif retenu : base à null, et redater **seulement** les entrées dont la trace locale est plus récente (`m` pour l'historique, `t` pour mots et style). Ne pas tout redater comme proposé dans WEB-06 : une vieille version passerait devant une correction plus récente faite sur l'autre appareil. Même chose pour Mes infos (`infosT`) si le texte diffère. Garder les traces pour le reste. Effort petit ; risque faible, avec test à deux appareils ; iPhone, Android, PC.
- Aperçu à montrer : la phrase de confirmation (« s'ajouteront » au lieu de « seront remplacées » quand la synchro est active) ; choix à demander : non (l'union ne perd rien)

## NEW-01 Un texte épinglé sur le PC peut être effacé partout par l'iPhone
- Verdict : CONFIRMÉ (reproduit avec deux vraies pages)
- Gravité révisée : haute (perte d'un texte que l'on voulait justement garder) ; rare mais réaliste : historique plein (80), on épingle sur un appareil un des textes les plus anciens, puis on ouvre l'autre après quelques dictées au clavier
- Preuve indépendante : au lancement, l'iPhone range d'abord les dictées du clavier (0,6 s) et coupe à 80, la synchro ne vient qu'après (2,5 s). `suppressionsLocales` prend l'éviction pour une suppression datée de maintenant, donc plus récente que l'épingle. Essai : « h75 » épinglé sur PC, 10 dictées clavier sur iPhone : disparu des deux côtés. Même effet sur une correction (« Remettre »), puis sur les retouches une fois WEB-15 fait.
- Correctif retenu : même endroit que DON-10 : une éviction par le plafond ne laisse pas de trace (noter les vraies suppressions au moment du geste, ce qui règle aussi l'essentiel de DON-08). Effort petit à moyen ; risque moyen : sans trace, l'autre appareil peut ramener l'entrée, mais le plafond de 80 de `fusionner` la recoupe aussitôt ; rejouer les tests de fusion. iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## DON-05 Un vieux texte désépinglé revient épinglé
- Verdict : CONFIRMÉ (reproduit avec les vraies fonctions)
- Gravité révisée : basse ; rare
- Preuve indépendante : js/synchro.js `fusionner` coupe à 80 sans trace ; l'autre appareil remet sa version épinglée.
- Correctif retenu : trace datée de `m` (pas de maintenant) quand un texte désépinglé est écarté par le plafond. À traiter avec NEW-01 et DON-10, dans le même changement. Effort petit ; risque faible ; tous.
- Aperçu à montrer : non ; choix à demander : non

## DON-08 Suppression synchronisée tard : un mot remis disparaît
- Verdict : CONFIRMÉ (reproduit avec les vraies fonctions)
- Gravité révisée : basse ; très rare
- Preuve indépendante : `suppressionsLocales` date la trace de l'heure de la synchro.
- Correctif retenu : dater au moment du geste (règle aussi NEW-01). Effort petit ; risque faible ; tous.
- Aperçu à montrer : non ; choix à demander : non

## DON-10 Le bloc de synchro grossit avec les dictées évincées
- Verdict : CONFIRMÉ (simulé : 50 dictées par jour, 90 jours : 169 Ko, 4 420 traces)
- Gravité révisée : basse seul, mais même cause que NEW-01, qui le rend prioritaire
- Preuve indépendante : chaque texte au-delà de 80 devient une trace gardée 90 jours.
- Correctif retenu : voir NEW-01.
- Aperçu à montrer : non ; choix à demander : non

## DON-06 « Mes infos » : une des deux versions perdue à l'activation de la synchro
- Verdict : CONFIRMÉ (reproduit : « Signature iPhone » remplacée par « ancienne » des deux côtés)
- Gravité révisée : basse ; une fois, sans doute déjà passée chez Fabien
- Preuve indépendante : fin de `fusionner`, à dates égales l'ordre alphabétique décide.
- Correctif retenu : à la première synchro (base null), textes différents et non vides : les garder l'un sous l'autre. Attention : le correctif de DON-01 met aussi la base à null, il faut un signal distinct, sinon Mes infos se dédouble après chaque restauration. Effort petit ; risque faible ; tous.
- Aperçu à montrer : non ; choix à demander : non

## DON-09 Activer la synchro fige l'écran environ une seconde
- Verdict : CONFIRMÉ (lu dans le code ; 0,48 s mesurée ici, sans ralentissement) ; durée sur iPhone à mesurer
- Gravité révisée : basse ; une fois par appareil, avec « … » déjà affiché
- Preuve indépendante : `deriver` appelle `pbkdf2` synchrone.
- Correctif retenu : `pbkdf2Async`, en dernier : refaire le paquet noble.mjs pour une seconde une fois ne presse pas. Effort petit ; risque faible.
- Aperçu à montrer : non ; choix à demander : non

## DON-11 Hors ligne, l'état de la synchro s'affiche en anglais
- Verdict : CONFIRMÉ (reproduit : « Failed to fetch »)
- Gravité révisée : basse
- Preuve indépendante : `synchroErreur = e.message` dans `synchroniser()`.
- Correctif retenu : `TypeError` → « Pas de connexion. » Effort petit ; risque nul ; iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-07 Après « Remettre », « Revenir à la dictée » ou ↶, le presse-papiers garde l'ancienne version
- Verdict : CONFIRMÉ (reproduit dans les trois cas)
- Gravité révisée : moyenne ; à chaque usage de ces boutons
- Preuve indépendante : copie conditionnée à `settings.copy` (faux par défaut) pour Remettre, absente pour les deux autres. Écran « à pli », presse-papiers « appli ».
- Correctif retenu : `if (settings.copy || isDirect()) copyText(…, true)` aux trois endroits. On est dans un geste : iOS accepte la copie. Pour ↶, garder un seul message (« Copié » remplacerait « Version précédente »). Effort petit ; risque nul ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-08, ERG-03 Copie automatique refusée : aucun signe
- Verdict : silence CONFIRMÉ (reproduit) ; fréquence PLAUSIBLE (à mesurer sur iPhone : dictée courte, puis de 40 s, regarder si « Copié » apparaît)
- Gravité révisée : moyenne, haute si la mesure le confirme
- Preuve indépendante : `copyText` : `if (silent) return`. La copie part après Voxtral et Claude, loin du geste ; WebKit refuse après un appel asynchrone (bugs.webkit.org 222262 et 244812).
- Correctif retenu : méthode `copier` dans les plugins iPhone et Android, essayée avant `navigator.clipboard`, avec repli vers le navigateur si la coque est plus ancienne ; « Touche Copier » si tout échoue. Trancher la contradiction entre WEB et ERG : la copie automatique doit être marquée comme « la nôtre » (`clePresseNotre`), pour que la Demande du clavier ne la prenne pas pour un texte copié ; le bouton « Copier » et l'Historique, gestes volontaires, ne le sont pas. Effort petit ; risque faible ; iPhone, Android.
- Aperçu à montrer : non ; choix à demander : non

## WEB-09, LAT-03 Réponse vide de Claude : texte perdu, et dans l'appli presse-papiers vidé
- Verdict : appli CONFIRMÉ (reproduit : « Copié », presse-papiers vide, écran vidé, entrée vide dans l'Historique, compté dans Activité) ; claviers CONFIRMÉ (lu)
- Gravité révisée : moyenne ; occasionnel (bruit, « hum »), rare avec de vrais mots
- Preuve indépendante : `goAction` ne teste pas `res` ; Session.swift : `EnAttente.oublier()` puis `deposer` sort sur `guard !texte.isEmpty` ; Session.java, même sortie « Je n'ai rien entendu. »
- Correctif retenu : vide → garder l'ancien texte, ne rien copier, compter ni ranger, dire « Aucune parole détectée. » ; si le brut a 4 mots utiles ou plus (hors « euh »), le ranger « Pas lissée » dans l'Historique. Même seuil dans les trois codes. Effort petit ; risque faible ; tous.
- Aperçu à montrer : non ; choix à demander : non

## WEB-10 Retoucher le résultat d'une Demande apprend un mauvais exemple de style
- Verdict : CONFIRMÉ (reproduit, et l'exemple repart bien dans le prompt suivant) ; effet sur les textes PLAUSIBLE (non mesuré)
- Gravité révisée : moyenne ; chaque Demande retouchée
- Preuve indépendante : `learnFromEdit` ne regarde pas `viaDemande`.
- Correctif retenu : si `viaDemande`, pas de style ni de mot (comparer deux versions d'un texte écrit par Claude n'est pas une erreur d'écoute). Attention : `open()` de l'Historique ne remet jamais `viaDemande` à jour ; le poser selon `h.mode === "demande"`. Effort petit ; risque nul ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-11, ERG-11 Rouvrir un vieux texte change « En réponse à »
- Verdict : CONFIRMÉ (reproduit : Claude reçoit le mail de Paul au lieu de celui de Marie ; le champ est vidé même si l'ancien texte n'avait pas de contexte)
- Gravité révisée : moyenne ; peu fréquent
- Preuve indépendante : `ctx.value = h.ctx || ""` dans `open()`. Le message collé reste dans `pt-ctx` : il réapparaît à la relance.
- Correctif retenu : ne pas toucher au champ du tout (plus simple que la version ERG, et évite de répondre au mauvais message). Effort petit ; risque nul ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-12 Micro resté allumé si son ouverture tarde
- Verdict : CONFIRMÉ (reproduit), mais le scénario annoncé est RÉFUTÉ : pour la première question d'autorisation, le micro s'ouvre dès la réponse, donc avant le second appui, et il est bien éteint (essai témoin : pistes `ended, ended`)
- Gravité révisée : basse ; très rare : premier appui perdu (doigt qui glisse) ET micro toujours pas ouvert après 1,5 s (Bluetooth lent) ET second appui à ce moment-là
- Preuve indépendante : `demarrageClique` partagé ; dans `enregistreur()`, `flux` et `garde` écrasés par le second `demarrer`.
- Correctif retenu : un jeton par démarrage, dans `prechauffer` et dans `demarrer`. Effort petit ; risque faible ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## WEB-13, ERG-07 Erreurs affichées sur un onglet qu'on ne regarde pas
- Verdict : CONFIRMÉ (reproduit : micro refusé depuis Historique, échec de Claude depuis Historique, clé Claude manquante)
- Gravité révisée : moyenne ; occasionnel
- Preuve indépendante : `#status` n'existe que dans `#v-dicter`, `statutVu: false` et aucun toast dans les trois cas.
- Correctif retenu : dans `setStatus`, si `#v-dicter` est caché, toast de 3 s avec le même message ; dans `proposerRenvoi`, qui n'utilise pas `setStatus`, toast « Dictée conservée, onglet Texte ». Pas de changement d'onglet forcé. En natif, « Réglages › PerfecType › Micro » au lieu de « Safari ». Effort petit ; risque nul ; appli iPhone, Android, PC.
- Aperçu à montrer : non (toast existant) ; choix à demander : non

## WEB-14 Une Demande redevient une simple dictée
- Verdict : CONFIRMÉ (reproduit dans les deux cas : renvoi après relance, et Safari)
- Gravité révisée : basse ; rare pour Fabien (il utilise l'appli native)
- Preuve indépendante : `coffreSauver` n'enregistre pas `demande` ; `navDictee.onFin` appelle toujours `goAction`.
- Correctif retenu : `demande` au coffre (avec WEB-01/04) ; en Safari, lire `body.demande` **au début** de l'écoute, car la fermeture du voile retire cette classe. Effort petit ; risque faible.
- Aperçu à montrer : non ; choix à demander : non

## WEB-15, ERG-06 Un texte corrigé à la main n'est pas gardé dans l'Historique
- Verdict : CONFIRMÉ (reproduit : presse-papiers « 16 h », Historique « 15 h » ; « Rouvrir » écrase la retouche avec ↶ désactivé)
- Gravité révisée : moyenne ; à chaque retouche
- Preuve indépendante : `learnFromEdit` ne touche pas `hist` ; `open()` fait `versions = []`.
- Correctif retenu : garder l'`id` de l'entrée affichée (pas l'objet : `appliquerSynchro` peut le remplacer), mettre à jour `t` et `m` au `blur`, à la copie et quand l'appli passe en arrière-plan, même si « Apprendre » est éteint ; ne pas vider l'entrée si le champ est effacé. À faire après WEB-03 et avec NEW-01. Remettre le dernier texte au lancement : pas nécessaire, l'Historique suffit alors. Effort petit ; risque faible ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## ERG-04 Android : « Sauvegarde exportée » sans fichier
- Verdict : fausse réussite CONFIRMÉE (reproduit) ; absence de fichier CONFIRMÉ (lu dans le code), dernier contrôle à faire sur le Fairphone
- Gravité révisée : haute (on peut désinstaller en croyant avoir une sauvegarde) ; Android seulement, chaque export
- Preuve indépendante : `navigator.canShare` absent → `a.click()` sur `blob:` puis message de succès sans contrôle. Aucun `DownloadListener` dans appli-android ni dans @capacitor/android 8.7.2 (paquet relu).
- Correctif retenu : méthode native `enregistrerFichier` (ACTION_CREATE_DOCUMENT), succès affiché après écriture ; annulation silencieuse. Effort moyen ; risque faible ; Android.
- Aperçu à montrer : non ; choix à demander : non

## LAT-04 Réponse de Claude coupée en route
- Verdict : CONFIRMÉ (reproduit dans l'appli : « Une phrase qui s'arr » affiché et « Copié ») ; natif CONFIRMÉ (lu : seul `refusal` est testé en Swift et Java)
- Gravité révisée : basse à moyenne ; très rare (plus de 8 000 jetons, soit plus de 20 000 caractères)
- Preuve indépendante : js/ia.js, IA.swift, IA.java ; extraction qui accepte `|$`.
- Correctif retenu : `max_tokens` traité comme un échec clair (« Texte trop long pour une seule fois »), dictée gardée, rien de remplacé. Ne pas proposer un simple « Renvoyer » qui échouerait pareil : garder le brut dans l'Historique « Pas lissée ». Effort petit ; risque faible ; tous.
- Aperçu à montrer : non ; choix à demander : non

## LAT-08 Dans l'appli, les morceaux partent l'un après l'autre
- Verdict : CONFIRMÉ (mesuré : 6,55 s après l'arrêt au lieu de 4 s, Voxtral simulé à 4 s)
- Gravité révisée : basse ; seulement les dictées de plus de 20 s arrêtées peu après une coupe
- Preuve indépendante : `sess.chaine = sess.chaine.then(…)`.
- Correctif retenu : deux envois à la fois. **Essayé : 4,05 s**, ordre du texte conservé. Même chose dans « Renvoyer ». Effort petit ; risque faible ; appli iPhone, Android, PC.
- Aperçu à montrer : non ; choix à demander : non

## DON-02 Une version peut ne jamais partir (TestFlight, Android)
- Verdict : CONFIRMÉ (lu dans les fichiers, règle confirmée par GitHub) ; jamais arrivé : aucun run TestFlight ni Android de `main` annulé. Les runs « cancelled » des 01 et 03/12 étaient des essais lancés à la main depuis une branche, ce n'est pas un indice du bug.
- Gravité révisée : basse ; rare (trois envois rapprochés, le dernier avec « [sans iphone] », ou une branche Android au mauvais moment)
- Preuve indépendante : `concurrency` en tête de testflight.yml et appli-android.yml, groupe `appli-android` commun à toutes les branches.
- Correctif retenu : plus simple que proposé : `queue: max` dans les deux blocs `concurrency` (nouveauté GitHub du 07/05/2026, jusqu'à 100 en attente, compatible avec `cancel-in-progress: false`) ; plus rien n'est annulé. Groupe Android par branche en option. Effort petit ; risque très faible.
- Aperçu à montrer : non ; choix à demander : non

## DON-03 Si Cloudflare hoquette pendant un envoi, l'appli part sans relais
- Verdict : CONFIRMÉ (commande rejouée en local), avec une nuance : une page d'erreur HTML fait déjà échouer l'envoi ; une coupure réseau ou une erreur JSON laisse partir l'appli sans relais. Sur PC, la coupure réseau échoue aussi (`pipefail`), pas l'erreur JSON.
- Gravité révisée : moyenne ; très rare, mais un proche ne pourrait plus dicter
- Preuve indépendante : `[ -n "$sous" ] || { … exit 0; }` dans testflight.yml, appli-android.yml, appli-pc.yml ; relais.yml déploie sans SYNCHRO si l'espace KV n'est pas lu.
- Correctif retenu : `curl --fail --retry 5 --retry-all-errors`, puis `exit 1` si les secrets existent et que l'adresse manque ; idem pour l'espace KV. Effort petit ; risque nul.
- Aperçu à montrer : non ; choix à demander : non

## DON-04 Le PC reste à la page de la v53
- Verdict : CONFIRMÉ (release pc-v0.3.4 publiée le 16/12, installeur remplacé le 20/12 sous le même numéro ; `chercher_maj` exige un numéro supérieur)
- Gravité révisée : moyenne ; à chaque version web sans numéro PC. Tous les correctifs de cet audit seraient bloqués de la même façon.
- Preuve indépendante : 26 lignes de js/app.js diffèrent entre aae2649 et 2c8d286 ; version toujours 0.3.4.
- Correctif retenu : monter la version PC avec ce lot, et un contrôle dans appli-pc.yml (sur `main`) qui échoue si js/, css/ ou index.html ont changé depuis la release du même numéro. Un contrôle plutôt qu'un numéro automatique : trois fichiers portent la version. Effort petit ; risque faible ; PC.
- Aperçu à montrer : non ; choix à demander : non

## DON-07 Groupe Famille : une erreur passagère d'Apple arrête tout
- Verdict : CONFIRMÉ (lu dans le code) pour l'erreur passagère ; PLAUSIBLE pour « une autre version déjà en vérification » (code d'Apple inconnu)
- Gravité révisée : basse ; rare, le run est rouge et relançable
- Preuve indépendante : famille.yml, `get()` : tout code autre que 200 → `sys.exit`, pas de `try`.
- Correctif retenu : 5 essais sur coupure, 429 et 5xx, pour `get` et `post` (un `post` rejoué qui rend 409 est déjà accepté pour la vérification, à accepter aussi pour l'ajout au groupe). Effort petit ; risque nul ; iPhone des proches.
- Aperçu à montrer : non ; choix à demander : non

## Ordre conseillé
1. WEB-03, WEB-02, WEB-05, WEB-07, WEB-09, WEB-10, WEB-11 (petits, sûrs). 2. WEB-01 + WEB-04 + WEB-14 ensemble. 3. DON-01 + NEW-01 + DON-05 + DON-08 + DON-10 ensemble, avec test à deux appareils, puis WEB-15. 4. Copie native, export Android. 5. Envois, avec une nouvelle version PC.
