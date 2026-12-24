# CLA : clavier iPhone (KeyboardViewController.swift, Partage.swift)
Abréviations : KVC = appli-ios/ios/App/Clavier/KeyboardViewController.swift ; Session = appli-ios/ios/App/App/Session.swift. Pas de Mac : tout est lu dans le code, rien n'a tourné sur iPhone.

## CLA-01 Une dictée gardée « à réessayer » est effacée dès qu'une autre dictée réussit
- Type : bug
- Gravité : haute (perte de texte)
- Où : Session:612, 634, 667 (`EnAttente.oublier()` dans `lisser`), 519-521 (`abandonner`) ; KVC:640-655 (`tapCroix`)
- Ce que Fabien voit : « Une dictée attend : touche ici pour réessayer » disparaît, et cette dictée n'existe plus nulle part (ni Historique, si la transcription avait échoué).
- Scénario : dictée A dans un tunnel → « Dictée gardée ». Sans toucher le message, dictée B courte, qui réussit → A est supprimée. Même effet si B donne « Je n'ai rien entendu », ou si on touche ✕ pendant « Je polis… » de B.
- Preuve : `lisser()` appelle `EnAttente.oublier()` après chaque réponse de Claude et quand `brut` est vide, sans regarder `premiere` (faux seulement pour un renvoi). `oublier()` efface la fiche, tous les fichiers audio et `cleAttente`. L'Historique « Pas lissée » n'est écrit que si c'est Claude qui échoue, pas Voxtral.
- Correctif proposé : `oublier()` seulement quand on traite la dictée gardée elle-même (`!premiere`) ; ✕ pendant une mise au propre n'annule que celle-ci. Ensuite, garder plusieurs dictées au lieu d'une (`garder` remplace aussi A si B échoue). Effort : petit (premier point), moyen (file) ; Risque : faible.
- Visible à l'écran : non
- Confiance : 95 %

## CLA-02 À l'arrêt, le voile violet peut se rouvrir une fraction de seconde
- Type : bug / fluidité
- Gravité : moyenne (geste fait à chaque dictée)
- Où : KVC:716-725 (`toucherVoile`), 834-849 (`tic`), 916-918 (`verifier`)
- Ce que Fabien voit : au moment d'arrêter, le violet se coupe net puis flashe plein écran avant de disparaître, de temps en temps.
- Scénario : toucher le voile. Le clavier le ferme et passe en travail, mais l'horloge tourne à 20 Hz et l'état partagé vaut encore « ecoute » tant que l'appli n'a pas reçu l'ordre, fermé le fichier audio, lu la config puis écrit « travail ». Si un tic tombe avant, `attend, etat == "ecoute", !voileOuvert` est vrai → `ouvrirVoile()`. « travail » arrive → `fermerVoile()` de nouveau, qui repart de `plein` opacité 1.
- Preuve : aucune garde sur `travail` ni sur l'arrêt demandé à la ligne 916 ; `terminerDictee()` fait `envoyerMorceau()` AVANT `ecrireEtat("travail")`. Un tic toutes les 50 ms : si l'appli met L ms à répondre, risque d'environ L/50 par arrêt. L à mesurer sur appareil.
- Correctif proposé : noter `arretDemande = maintenant` dans `toucherVoile` et ignorer un état « ecoute » dont `cleDateEtat` est antérieur ; en plus, écrire « travail » avant `envoyerMorceau()`. Effort : petit ; Risque : faible.
- Visible à l'écran : non (retire un défaut)
- Confiance : 85 % sur le code, fréquence à mesurer

## CLA-03 Demande et ↶ après une retouche : le mauvais nombre de caractères est effacé
- Type : bug
- Gravité : haute (perte de texte)
- Où : KVC:1070-1077 (`viserTexte`), 1094-1101 (`remplacer`), 603-618 (`tapAnnuler`)
- Ce que Fabien voit : la Demande « mets au propre » ignore les corrections qu'il vient de faire dans le haut du texte, et mange quelques caractères écrits avant la dictée (ou en laisse au début).
- Scénario : dicter un message de plusieurs paragraphes ; corriger un mot du premier avec le clavier d'Apple ; remettre le curseur à la fin ; revenir à PerfecType (moins de 30 min) ; maintenir le micro.
- Preuve : iOS ne montre que la fin ; si elle colle à la fin de `dernierInsere`, le code vise tout l'ancien texte (`"effacer": dicte.count`) puis fait `dicte.count` retours arrière sans jamais vérifier le début, qui a changé de longueur. Claude reçoit aussi l'ancienne version. ↶ remet l'ancienne version, pas la corrigée. `tapAnnuler` fait pareil (`a.nouveau.hasSuffix(avant)`). C'est l'« effacement à l'aveugle » que `toutEffacer` s'interdit.
- Correctif proposé : effacer par morceaux visibles, en vérifiant à chaque palier que ce qu'iOS montre est bien la fin de ce qui reste attendu ; au premier écart, remettre ce qui a été effacé et ajouter la nouvelle version à la suite. Effort : moyen ; Risque : moyen (délais d'iOS, à essayer sur iPhone).
- Visible à l'écran : non
- Confiance : 85 %

## CLA-04 Tout effacer : ↶ ne rend pas toujours tout
- Type : bug
- Gravité : haute (perte de texte)
- Où : KVC:1361-1377, 1394 (`dejaEfface`)
- Ce que Fabien voit : ⌫ maintenu, tout part, ↶ remet le texte avec un trou vers la fin (retour à la ligne et fin du paragraphe d'avant).
- Scénario : message finissant par une ligne courte (« Fabien ») ; maintenir ⌫ 1,5 s puis ↶.
- Preuve : la rafale efface environ 14 caractères (1 + 1,05 s / 0,08 s) avant « tout effacer », mais `dejaEfface = effaceAvant.suffix(effaceRafale)` ne contient que ce qu'iOS montrait au départ. Si iOS montrait « Fabien » (6), les 8 autres caractères effacés ne sont gardés nulle part. Autre cas : du texte sélectionné au départ est effacé d'un coup, n'est pas gardé, et un caractère non effacé est ajouté à sa place. La rafale relâchée avant 1,5 s n'a pas de ↶ du tout.
- Correctif proposé : garder chaque caractère au moment où il part (lire la fin du contexte avant chaque `deleteBackward`) et la sélection de départ quand elle est lisible en entier. Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 85 % (dépend de ce qu'iOS montre dans chaque appli)

## CLA-05 Tout effacer peut s'arrêter après le premier morceau
- Type : bug
- Gravité : moyenne
- Où : KVC:1403-1425 (`etape`)
- Ce que Fabien voit : sur un long texte, seul le dernier paragraphe disparaît.
- Scénario : long texte, ⌫ maintenu.
- Preuve : après les retours arrière, on relit 60 ms plus tard ; si le contexte est vide, `finir()` tout de suite, sans attendre. L'attente (10 × 60 ms) n'existe que si le contexte est resté identique. Or la copie locale d'iOS baisse d'un caractère par retour arrière et n'est rafraîchie que plus tard (mesures de dictus-ios, issue 530 : fenêtre de 491 tombée à 11 après 480 effacements ; écarts observés de 10 ms à 6 s) : elle est donc vide juste après. Autre cas : deux morceaux identiques de suite (lignes vides) sont pris pour « pas encore à jour ».
- Correctif proposé : contexte vide → réessayer jusqu'à ~1 s (petit `adjustTextPosition` ou `hasText`) avant de conclure ; `hasText` vrai = il en reste. Effort : petit ; Risque : faible, à essayer sur iPhone.
- Visible à l'écran : non
- Confiance : 65 %, à mesurer sur appareil (Messages, Mail, Notes)
- Source : https://github.com/getdictus/dictus-ios/issues/530

## CLA-06 Dicter par-dessus une sélection : ↶ ne rend pas le texte remplacé
- Type : bug
- Gravité : moyenne (perte de texte)
- Où : KVC:998-1004 (`inserer`), 869-885
- Ce que Fabien voit : il sélectionne une phrase, redicte ; ↶ retire la dictée mais la phrase d'origine ne revient pas.
- Scénario : ci-dessus. Aussi : une Demande sur sélection dont la vérification échoue → message « nouvelle version ajoutée », alors qu'`insertText` a remplacé la sélection encore active, sans ↶ possible.
- Preuve : `inserer` appelle toujours `proposerAnnulation(ancien: "", …)` sans lire `selectedText` ; `insertText` remplace la sélection.
- Correctif proposé : lire `selectedText` avant d'insérer. Une seule phrase → la mettre dans `ancien`. Plusieurs (iOS ne montre que les bouts) → prévenir « Copie d'abord ta sélection », comme en Demande, ou insérer après. Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 90 %

## CLA-07 « Je polis… » peut tourner jusqu'à 15 minutes pour rien
- Type : bug
- Gravité : moyenne (blocage, seul ✕ en sort)
- Où : KVC:716-725, 919 ; 895-907 ; Session `lireOrdre`, `terminerDictee`
- Ce que Fabien voit : l'arc tourne et les mots défilent sans fin ; le micro ne répond plus.
- Scénario : (a) appui sur le micro puis toucher presque aussitôt, alors que la session est endormie ; (b) double appui très rapide : l'ordre « arreter » écrase « dicter » (une seule case) avant que l'appli l'ait lu ; (c) « touche ici pour réessayer », session muette, puis iOS n'ouvre pas l'appli.
- Preuve : `toucherVoile` met `confirmation = nil` puis `commencerTravail()`. L'appli n'a pas de dictée → `terminerDictee` sort sans rien écrire. L'état lu reste « repos » ; or le garde-fou de la ligne 919 ne vaut que pour « travail », et la dernière sortie exige `!attend` (15 min). En (c), le clavier écrit lui-même « repos » et ne fait pas `finirTravail()`.
- Correctif proposé : si `travail` depuis plus de 2 s et état toujours « repos » sans nouveau texte → `finirTravail()` + « Retouche le micro. » ; `finirTravail()` avant `passerParAppli`. Côté appli, écrire « repos » quand on arrête sans dictée. Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 85 %

## CLA-08 Appli arrêtée pendant l'écoute : le voile se ferme sans un mot (ou clignote)
- Type : bug
- Gravité : moyenne (la dictée est perdue, sans explication)
- Où : KVC:916-936 ; Session `nouveauMorceau` (fichier dans le dossier temporaire)
- Ce que Fabien voit : le violet se ferme tout seul en pleine dictée, retour au micro, aucun message, aucun texte.
- Scénario : iOS tue l'appli (mémoire) ou elle plante pendant qu'on parle. 3,5 s plus tard, `sessionOuverte` est faux → `fermerVoile()` seulement. S'il touche le voile dans ces 3,5 s : l'état reste « ecoute » pour toujours et l'horloge tourne (travail) → une fois ce délai passé, le voile s'ouvre et se ferme en boucle, environ 10 fois par seconde, jusqu'à 15 min.
- Preuve : ligne 936 sans `dire(...)` ni `attendDepuis = 0` ; ligne 916 ne teste pas `sessionOuverte`. Les sons des morceaux déjà finis et du morceau en cours restent dans `temporaryDirectory`, jamais relus au lancement suivant.
- Correctif proposé : ligne 916, exiger `sessionOuverte(r)` ; à la fermeture forcée, `attendDepuis = 0` + « PerfecType a été arrêtée. » (petit). Mieux : écrire la fiche `EnAttente` au fil des morceaux pour proposer « Réessayer » (moyen ; un .m4a pas fermé est illisible, donc seul le morceau en cours serait perdu). Risque : faible.
- Visible à l'écran : oui (un message)
- Confiance : 85 %

## CLA-09 Clavier fermé pendant l'écoute : le micro enregistre sans limite
- Type : bug / batterie
- Gravité : haute (enregistrement oublié, blocage après 15 min)
- Où : KVC:410-414 ; Session `battre()`, `demarrer()` (`guard self.dictee == nil`)
- Ce que Fabien voit : point orange qui reste, batterie qui baisse, crédit Mistral consommé ; puis le micro du clavier rouvre l'appli à chaque appui sans jamais afficher l'écoute.
- Scénario : lancer une dictée, changer d'appli ou verrouiller sans arrêter, revenir plus de 15 min après et toucher le micro.
- Preuve : `viewWillDisappear` ne coupe que l'horloge ; la fermeture « 1 h sans dictée » exige l'état « repos » ; aucune durée maximale. Au retour, `attend` est faux (15 min) → pas de voile. Un appui envoie « dicter », l'appli ignore (dictée déjà en cours) sans réécrire « ecoute » → l'état daté d'avant l'appui est lu « repos » → 0,9 s après, passage par l'appli, même refus, retour. Seule sortie : ouvrir l'appli à la main et toucher l'écran violet.
- Correctif proposé : (1) `demarrer()` avec dictée en cours → réécrire « ecoute » (le voile revient, un toucher arrête) ; (2) arrêt automatique et texte gardé après X min clavier fermé (à choisir avec Fabien, il change peut-être d'appli exprès en parlant). Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 85 %

## CLA-10 Dictée de plus de 15 minutes, ou traitement lent : le texte n'arrive pas dans le champ
- Type : bug
- Gravité : moyenne (le texte reste dans l'Historique et le presse-papiers)
- Où : KVC:860 (`attend` < 15 min), 919 (150 s)
- Ce que Fabien voit : après une très longue dictée, « Je polis… » s'éteint et rien ne s'écrit. Ou, en réseau faible, « PerfecType ne répond plus » alors que l'appli travaille encore.
- Scénario : parler 15 min ; ou réseau lent en fin de dictée.
- Preuve : `attendDepuis` est posé au départ et jamais renouvelé à l'arrêt. Et un seul morceau peut prendre 3 essais de 25 à 32 s (`transcrireAvecEssais`), repris une fois dans `finir`, puis Claude 90 s × 2 : bien plus que 150 s.
- Correctif proposé : `toucherVoile` note l'heure d'arrêt et `attend` se compte à partir d'elle ; tant que le battement de session est vivant, patienter jusqu'à ~6 min (✕ reste là), ou battre l'état à chaque étape. Effort : petit ; Risque : faible.
- Visible à l'écran : non
- Confiance : 90 %

## CLA-11 Un texte en retard s'insère dans une autre appli
- Type : bug / ergonomie
- Gravité : moyenne (texte privé écrit au mauvais endroit)
- Où : KVC:863-885, 87-90 (`attendDepuis` partagé entre toutes les applis)
- Ce que Fabien voit : il dicte dans WhatsApp, part pendant « Je polis… », ouvre le clavier dans Notes ou une autre conversation dans les 15 min : le texte s'y écrit tout seul.
- Preuve : la seule condition d'insertion est la date ; l'hôte est pourtant connu (`cleAppli`, `cleHote`).
- Correctif proposé : si le champ est réapparu depuis la demande ET que l'hôte connu diffère, ne pas insérer : « Ta dictée est prête : touche ici pour l'écrire ». Garder l'insertion automatique dans la même appli ou si l'hôte est inconnu (sinon on casse le retour auto). Effort : moyen ; Risque : moyen.
- Visible à l'écran : oui
- Confiance : 85 % (autre conversation de la même appli : non détectable simplement)

## CLA-12 Les messages importants sont coupés
- Type : ergonomie
- Gravité : moyenne
- Où : KVC:101-107, 238-240 (`indication`, une ligne, réduction à 75 % au plus)
- Ce que Fabien voit : « Pas de connexion à Mistral. Dictée gardée : touche ici pour rée… ». Pour quelqu'un qui installe : « Active « Autoriser l'accès complet » : Réglages › PerfecType… » sans la fin.
- Preuve : largeur mesurée avec Inter Medium (proche de la police d'iOS), au plus petit (75 %) : 335 à 360 pt pour les trois messages « Dictée gardée… », 339 pt pour l'accès complet, contre 313 pt disponibles sur un iPhone de 393 pt et 295 pt sur un SE. Les autres messages tiennent.
- Correctif proposé : deux lignes (`numberOfLines = 2`) en 13 pt, ou textes plus courts : « Pas de réseau. Touche ici pour réessayer ». Il y a 34 pt entre la rangée du haut et le micro. Effort : petit ; Risque : faible.
- Visible à l'écran : oui
- Confiance : 90 %

## CLA-13 ↶ refuse d'annuler quand le texte finit par une ligne courte
- Type : bug
- Gravité : moyenne
- Où : KVC:603-615
- Ce que Fabien voit : il dicte un mail finissant par « Fabien », touche ↶ : « Le texte a bougé : rien n'a été touché », alors que rien n'a bougé, et ↶ disparaît.
- Preuve : quand iOS ne montre que le dernier paragraphe, il faut `avant.count >= min(nouveau.count, 20)` ; « Fabien » = 6 → refus et `annulable = nil`.
- Correctif proposé : à traiter avec CLA-03 : effacement par paliers vérifiés, qui rend ce seuil inutile. Effort : moyen ; Risque : moyen.
- Visible à l'écran : non
- Confiance : 70 % (selon ce que chaque appli montre, à mesurer)

## CLA-14 Halo, cercles et arc figés au retour dans le clavier
- Type : fluidité
- Gravité : basse
- Où : KVC:787-814 (`ajouterAnneau`, `respirer`), 951-969 (`commencerTravail`)
- Ce que Fabien voit : après l'aller-retour par l'appli, le micro ne respire plus, pas de cercles pendant l'écoute, l'arc de « Je polis… » ne tourne pas.
- Preuve : iOS retire les animations des calques au passage en arrière-plan (forum Apple 15796) ; ici elles ne sont posées qu'une fois (`viewDidLoad`, ou `commencerTravail` que `guard !travail` empêche de rejouer) avec `isRemovedOnCompletion` par défaut, et rien ne les remet dans `viewWillAppear`. Ne se voit que si iOS réutilise le même clavier au lieu d'en recréer un.
- Correctif proposé : `isRemovedOnCompletion = false` sur ces animations en boucle, et les reposer dans `viewWillAppear` si elles manquent. Effort : petit ; Risque : nul.
- Visible à l'écran : non (retire un défaut)
- Confiance : 60 %, à mesurer sur appareil
- Source : https://developer.apple.com/forums/thread/15796

## CLA-15 Paysage et VoiceOver
- Type : ergonomie
- Gravité : basse
- Où : KVC:13 et 96 (`HAUTEUR` 292 fixe), 295-298 (voile)
- Ce que Fabien voit : téléphone couché, le clavier prend 292 pt sur 375 à 430 : le champ est presque caché. Avec VoiceOver, le voile n'est pas un élément accessible (simple vue avec un geste) : rien à activer pour arrêter, et les touches cachées dessous restent annoncées.
- Preuve : aucune contrainte selon `verticalSizeClass` ; aucun `isAccessibilityElement`/`accessibilityViewIsModal` sur `voile`.
- Correctif proposé : hauteur ~200 en paysage avec micro de 64 pt et touches sur une ligne (moyen, aperçu à montrer) ; voile accessible « Arrêter la dictée » (petit). Risque : faible.
- Visible à l'écran : oui (paysage)
- Confiance : 95 % sur le code ; utile seulement si Fabien ou un proche s'en sert

## Vérifié, rien à signaler
- SE (375 pt, globe visible) : ↶ tient entre globe et micro (9 pt d'écart), l'éventail ne touche pas la marque. iPad : l'appli est iPhone seulement.
- Observateur Darwin retiré dans `deinit`, minuteries en `weak self` : pas de fuite trouvée par lecture. Mémoire : aucune image ni tampon lourd ; à confirmer avec Instruments.
- À surveiller : si iOS garde deux claviers vivants, l'instance cachée réagit aussi aux états, peut consommer une erreur (`attendDepuis = 0`) avant que la visible l'affiche, et relancer son horloge. Remède simple : `verifier()` sort si le clavier n'est pas affiché. Pas prouvé sur appareil.
