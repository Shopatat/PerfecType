# V2 : contre-vérification du clavier iPhone (VID-01 à 12 ; CLA-02 à 06 et 11 à 15)
KVC = appli-ios/ios/App/Clavier/KeyboardViewController.swift ; Session, Partage, EcranClavier = appli-ios/ios/App/App/. Rien n'a tourné sur iPhone. « Reproduit » = simulation du calcul ou page dans Chromium, précisé à chaque fois.

## Clavier vide et thème : ce qu'on sait vraiment avant de corriger
- Le seul signalement (20/12, version 1.54) suit une CAPTURE D'ÉCRAN, avec un passage du mode sombre au mode clair au même moment, puis retour à la normale. « Au retour de l'appli » est notre reformulation.
- L'iPhone de Fabien est sous iOS 27.2.1. Le fil Apple qui fonde VID-01 (813579) mesure iOS 17, 18 et 26.2, et un développeur y écrit « fixed for me in iOS 27 ». La cause VID-01 est donc moins probable chez lui que ne le dit la fiche (45 % → environ 20 %).
- Conclusion : aucun correctif ne peut être annoncé comme « le vide est réglé ». On peut livrer des défauts sûrs, vérifiés par des tests, avec un journal qui tranchera au prochain cas. À dire tel quel à Fabien.

### Test d'images au simulateur dans GitHub Actions
Deux tests différents ; la fiche VID ne voyait que le premier.
- A. Banc d'essai du contrôleur (cible de test qui installe `KeyboardViewController` dans une fenêtre). À FAIRE. Prouve : les 292 points du bas identiques à 0, 504, 956 et 292 de haut ; couleurs identiques à un clavier neuf après clair → sombre → clair (repos, ↶ visible, voile) ; animations présentes après retrait et remise ; clavier hors fenêtre muet. Ne prouve pas que c'est le vide vu par Fabien. Coût : 0 € (dépôt public), estimation 5 à 10 min de Mac par passage, effort moyen (pas de cible de test aujourd'hui ; prévoir une entrée de test pour `hasFullAccess` et l'App Group). Exiger que le test échoue sur le code actuel avant de valider le correctif.
- B. Vrai clavier installé dans un simulateur. Faisable : dictus-ios le fait (docs/agents/simulator.md) en écrivant `AppleKeyboards` + `AppleKeyboardsExpanded = 1` simulateur éteint, puis appui long sur le globe avec `axe` ; un appui simple saute les claviers tiers. Le fil 813579 dit que les tailles provisoires se voient aussi au simulateur. Limites : dictus ne l'a fait que sur un Mac local et dit que ce n'est pas prêt pour la CI ; l'image `macos-26` n'offre que des simulateurs iOS 26.0 à 26.5, pas iOS 27 ; Mac virtuel lent (durées sans valeur) ; pas de geste de capture d'écran de l'iPhone. Il dirait « le défaut existe et disparaît sous iOS 26.5 », rien sur 27.2.1. Coût 0 €, effort gros, fragile. À garder en option manuelle, pas comme barrière.
- C. Journal dans l'appli : la seule preuve sur le vrai iPhone. À mettre dans la même version que les correctifs sûrs.

## VID-01 Contenu du clavier accroché en haut : hors champ si iOS donne d'abord une mauvaise hauteur
- Verdict : CONFIRMÉ (lu dans le code) pour le défaut ; PLAUSIBLE, faible, comme cause du vide de Fabien (à mesurer : hauteurs du journal, image du vide).
- Gravité révisée : moyenne ; fréquence inconnue, peut-être nulle sous iOS 27
- Preuve indépendante : KVC:96-99 et contraintes `forme`/`micro` sur `view.topAnchor`, seule la rangée du bas sur `bottomAnchor`. À 956 de haut, le micro est à 140 du haut, donc hors de la zone du clavier. Le code actuel de dictus-ios ancre bien son contenu en bas, vue transparente et sans rognage (son KeyboardViewController.swift, « #92 fix »).
- Correctif retenu : vue `boite` de 292 fixée en bas/gauche/droite de `view`, sans attache en haut, contenu et voile dedans, `view.clipsToBounds = false`. Ne pas y ajouter la hauteur posée plus tard (`viewDidLayoutSubviews`) comme dictus sans l'avoir vue utile au test B. À savoir : chez dictus, quatre variantes ont échoué parce que la zone grise venait d'une vue d'iOS. Effort petit/moyen ; risque faible (rendu identique à 292) ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-02, VID-03 Clavier resté sombre alors que l'iPhone est repassé en clair
- Verdict : CONFIRMÉ (lu dans le code) pour la fragilité ; PLAUSIBLE comme explication du cas de Fabien (à mesurer : traits de la vue, de la fenêtre et `keyboardAppearance` au même instant).
- Gravité révisée : moyenne, rare (un cas signalé le 03/12, un le 20/12)
- Preuve indépendante :
  - KVC `appliquerTheme` : un « ou » entre `keyboardAppearance` et les traits, donc une seule valeur périmée suffit. Rien ne prévient d'un changement de `keyboardAppearance`.
  - La doc d'Apple de `viewIsAppearing` confirme que les traits et la géométrie ne sont pas à jour dans `viewWillAppear`, et que les deux appels sont dans la même image.
  - iOS bascule lui-même clair/sombre quand une appli passe derrière (FB8734191).
  - Contre VID-02 seul : le récit parle du TÉLÉPHONE qui a changé de thème, pas d'un champ sombre. Si les traits eux-mêmes étaient périmés, enlever le « ou » ne suffit pas. Les deux fiches doivent partir ensemble.
- Correctif retenu : une seule source, `(viewIfLoaded?.window?.traitCollection ?? traitCollection).userInterfaceStyle` ; relue dans `viewIsAppearing`, `traitCollectionDidChange`, `textDidChange`, au toucher du micro et dans les relectures existantes à 0,15 / 0,4 / 0,9 / 1,8 s, avec sortie immédiate si rien n'a changé. `keyboardAppearance` seulement dans le journal. `NSExtensionHostDidBecomeActive` en bonus : je n'ai pas trouvé de preuve qu'un clavier la reçoit, ne pas s'appuyer dessus. Garantit que le clavier suit ce qu'iOS lui annonce ; ne garantit pas qu'iOS annonce juste. Effort petit ; risque faible (regarder une fois un champ toujours sombre dans un iPhone clair) ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-04 Un ancien clavier caché peut avaler un message d'erreur
- Verdict : CONFIRMÉ (lu dans le code) pour la logique ; PLAUSIBLE pour la fréquence (à mesurer : nombre de contrôleurs vivants)
- Gravité révisée : moyenne, rare
- Preuve indépendante : `ecouterEtat` par contrôleur, `verifier()` branche « erreur » sans test de présence, `attendDepuis` commun (`UserDefaults.standard`). Le texte, lui, est protégé par `apparu`, sauf si le clavier disparaît moins de 0,15 s après son apparition (bloc différé non annulé). dictus-ios décrit dans son code des contrôleurs gardés par iOS qui répondent encore après avoir quitté la fenêtre. Conséquence en plus : chaque clavier caché peut ouvrir son voile et relancer son horloge à 20 Hz.
- Correctif retenu : celui de la fiche (test `viewIfLoaded?.window != nil` en tête de `verifier()` et dans le bloc à +0,15 s, `confirmation = nil` à la disparition), OBLIGATOIREMENT avec le passage de `verifier()` dans `viewIsAppearing`. Garder aussi l'appel de `viewDidAppear`, pour que l'insertion ne dépende pas d'un seul rappel. Effort petit ; risque moyen (chemin de l'insertion) ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-05 Vide total un instant quand iOS relance le clavier (cas de la capture d'écran)
- Verdict : PLAUSIBLE, l'explication qui colle le mieux au récit, mais non prouvée (à mesurer : `viewDidLoad` juste après la capture ?). Le correctif proposé n'a pas de gain visible démontré.
- Gravité révisée : basse, rare
- Preuve indépendante : KVC `viewWillAppear` appelle `HoteArbitre.apparition()` et `verifierCorrections()` avant la première image ; ce dernier compare jusqu'à (n+4) × n mots. C'est bref pour une dictée normale. Le reste du délai est chez iOS.
- Correctif retenu : déplacer `verifierCorrections()` à +0,5 s après `viewDidAppear` si la vue est dans une fenêtre (il reste appelé dans `lancer`). Ne pas remettre de fond opaque. Présenter comme un allègement, pas comme le correctif du vide. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-06, CLA-14 Halo, cercles et arc figés après un passage par l'appli
- Verdict : CONFIRMÉ (lu dans le code), effet PLAUSIBLE (seulement si iOS garde le même clavier)
- Gravité révisée : basse ; un arc figé peut faire croire à un blocage
- Preuve indépendante : `respirer()` et `ajouterAnneau()` appelés une fois depuis `viewDidLoad` ; `commencerTravail` sort par `guard !travail` ; aucun `isRemovedOnCompletion = false` sur ces boucles. Un ingénieur d'Apple écrit que toutes les animations des calques sont retirées au passage en arrière-plan (fil 15796).
- Correctif retenu : `isRemovedOnCompletion = false` sur les boucles (halo, cercles, arc, masque des lignes) ET `relancerAnimations()` dans `viewIsAppearing` et à l'ouverture du voile, qui repose celles qui manquent. Le seul drapeau ne suffit pas à garantir le retour. Effort petit ; risque très faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-07 Le bouton ↶, la croix et « Je polis… » gardent l'ancien thème
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse, rare
- Preuve indépendante : les couleurs de ↶ et ✕ ne sont posées que dans `majAnnuler`/`majCroix`, qu'`appliquerTheme` n'appelle pas ; `if !travail` saute le texte d'attente. En plus, `viewWillAppear` appelle `majAnnuler` AVANT `appliquerTheme` (rattrapé ensuite par `verifier()`).
- Correctif retenu : recolorer ↶, ✕ et le texte d'attente à la fin d'`appliquerTheme()` ; `majAnnuler` après le thème. Avec VID-02/03. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-08 L'éventail des formes revient tout seul à sa place dès que le texte change
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse, visible seulement éventail ouvert avec plus de 4 formes
- Preuve indépendante : `textDidChange` → `appliquerTheme` → `afficherForme` → `scrollRectToVisible` puis `poserEventail(…, anime: false)`, sans test de changement ; en rafale ⌫, environ 12 fois par seconde.
- Correctif retenu : sortie immédiate si le thème n'a pas changé, forcé à l'apparition (liste des formes à jour). Correction de la fiche : GARDER l'appel dans `textDidChange`, devenu presque gratuit ; c'est un filet de plus pour VID-02/03. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-09 Éclair clair au lancement de l'appli quand l'iPhone est en sombre
- Verdict : CONFIRMÉ (lu dans le code) ; durée à mesurer sur iPhone
- Gravité révisée : basse, à chaque lancement à froid en sombre
- Preuve indépendante : capacitor.config.json `backgroundColor #F7F4FA` ; Capacitor 8.6.3, CAPBridgeViewController.swift:308-310, pose cette couleur fixe sur la page et son défilement.
- Correctif retenu : couleur dynamique (#0D0915 / #F7F4FA) dans `capacitorDidLoad` (ClavierPlugin.swift). Effort petit ; risque faible ; iPhone appli.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-10 Apparence forcée : l'appli démarre dans l'autre thème
- Verdict : CONFIRMÉ (reproduit dans Chromium, `app.js` retardé exprès de 300 ms)
- Gravité révisée : basse, seulement si Apparence n'est pas sur Auto
- Preuve indépendante : système sombre, Apparence Clair : fond rgb(13,9,21) à 39 ms, rgb(247,244,250) à 395 ms. Le script de tête d'index.html ne touche pas au thème.
- Correctif retenu : poser `data-theme` dans le script de tête, hors du `if (navigator.standalone)`, dans un `try`, pour « light » et « dark » seulement. Le fond natif de VID-09 suit, lui, le thème du téléphone : un bref écart peut rester. Effort petit ; risque faible ; iPhone appli, Android, PC.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## VID-11 Apparence forcée : heure et réseau illisibles
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse, seulement iPhone et appli dans des thèmes opposés
- Preuve indépendante : `applyAppearance` (js/app.js:1009) ne prévient pas l'appli native ; `CAPSystemBarsPlugin` est chargé d'office (CapacitorBridge.swift:334) avec le style DEFAULT, qui suit le téléphone.
- Correctif retenu : correction de la fiche : passer par `Capacitor.nativePromise("SystemBars", "setStyle", { style })`, comme l'appli le fait déjà pour le plugin Clavier, ce qui lève le doute sur `Plugins.SystemBars`. « DARK » donne le texte clair. iPhone seulement (`estNatif() && !android`). Effort petit ; risque faible ; iPhone appli.
- Aperçu à montrer : oui, seulement pour l'option « heure blanche pendant l'écoute » ; choix à demander à Fabien : non

## VID-12 Écran violet vif la nuit, et violet même en Demande
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse ; bref, première dictée d'une session
- Preuve indépendante : EcranClavier.swift `init` : quatre couleurs claires fixes, ni thème ni mode.
- Correctif retenu : `couleursVoile(demande:sombre:)` commune (Partage.swift n'importe que Foundation : y mettre les valeurs hexadécimales, pas UIColor). Passer le mode à `montrer(mode:)`. Effort petit ; risque faible ; iPhone appli.
- Aperçu à montrer : oui ; choix à demander à Fabien : non

## CLA-02 À l'arrêt, le voile violet se referme, se rouvre et se referme
- Verdict : CONFIRMÉ (lu dans le code) ; fréquence à mesurer sur appareil
- Gravité révisée : moyenne (geste fait à chaque dictée)
- Preuve indépendante : `toucherVoile` ferme et lance le travail, mais `verifier()` rouvre dès que `attend, etat == "ecoute", !voileOuvert`, sans tester `travail`, et l'horloge tourne à 20 Hz. Session `terminerDictee` ferme le fichier son et relit la config avant `ecrireEtat("travail")`.
- Correctif retenu : `arretDemande` noté au toucher ; un « ecoute » daté d'avant est ignoré PENDANT 2 s au plus (ajout à la fiche) : si l'ordre s'est perdu, le voile revient et on peut re-toucher, au lieu de rester sur « Je polis… ». Côté appli, `ecrireEtat("travail")` avant `envoyerMorceau()`. Effort petit ; risque faible ; clavier iPhone + session.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## CLA-03, CLA-13 Demande et ↶ : effacement de la mauvaise longueur, ou refus à tort
- Verdict : CONFIRMÉ (reproduit par simulation du calcul, un champ dont iOS ne montre que le dernier paragraphe) ; sur appareil, dépend de ce que chaque appli montre
- Gravité révisée : CLA-03 haute mais rare (longue dictée, retouche du début avec un autre clavier, puis Demande dans les 30 min ; pour ↶, seulement si iOS a gardé le même clavier). CLA-13 moyenne et plus fréquente : tout mail signé.
- Preuve indépendante : `viserTexte` vise `dicte.count` sur la seule foi de la fin ; `remplacer` et `tapAnnuler` effacent en boucle sans relire. Simulation : mot raccourci de 4 caractères → 4 caractères d'avant la dictée mangés (« Avant la dict ») ; mot allongé → « Bonjour » laissé. Fin « Fabien » : 6 < 20, ↶ refusé puis perdu.
- Correctif retenu : une fonction commune `effacerVerifie(attendu)` pour Demande, ↶ et « tout effacer » : efface ce qu'iOS montre si c'est bien la fin de ce qui reste attendu, attend la relecture, recommence ; au premier écart, remet ce qu'elle a effacé et ajoute la nouvelle version à la suite. Elle rend le seuil de 20 inutile. La logique doit être séparée d'UIKit et vérifiée en CI avec un faux champ (paragraphe seul, fenêtre de 490, contexte vide tardif), comme `verif-selection.swift`. Pendant l'effacement, bloquer les autres touches. Effort moyen ; risque moyen ; un essai réel dans Messages, Mail et Notes ; clavier iPhone. Android : chemin à relire par son vérificateur.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## CLA-04 « Tout effacer » puis ↶ : il manque la fin du paragraphe d'avant
- Verdict : CONFIRMÉ (reproduit par simulation du calcul)
- Gravité révisée : haute (perte de texte), fréquence moyenne : tout message qui finit par une ligne de moins de 14 caractères, si iOS ne montre que le paragraphe
- Preuve indépendante : la rafale efface 14 caractères avant 1,5 s, mais `dejaEfface = effaceAvant.suffix(effaceRafale)` ne contient que le dernier paragraphe. Simulation : « …jeudi matin.⏎Fabien » revient « …jeudiFabien », 8 caractères perdus. Avec un seul paragraphe, rien n'est perdu.
- Correctif retenu : noter le dernier caractère montré AVANT chaque effacement de la rafale. Manque dans la fiche : quand le contexte devient vide au passage d'un paragraphe, ne pas effacer au tour suivant tant qu'iOS n'a pas remis à jour (1 s au plus, sinon passer la main à `effacerVerifie`), sinon le même trou revient. Sélection au départ : la garder si elle tient en une phrase, sinon ne pas proposer un ↶ incomplet. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## CLA-05 « Tout effacer » peut s'arrêter après le premier paragraphe
- Verdict : PLAUSIBLE (à mesurer sur appareil : contexte lu 60, 200, 500 et 1000 ms après l'effacement du morceau, dans Messages, Mail et Notes)
- Gravité révisée : moyenne ; rien n'est perdu, ↶ rend ce qui est parti
- Preuve indépendante : `etape()` : contexte vide → `finir()` tout de suite ; l'attente n'existe que si le contexte est identique. L'issue 530 de dictus-ios mesure bien une copie locale qui baisse d'un caractère par effacement et se remet à jour en 10 ms à 6 s. Elle ne montre toutefois PAS ce qui se passe à zéro : la fiche l'extrapole.
- Correctif retenu : même fonction que CLA-03 ; contexte vide → relire jusqu'à 1 s avant de conclure. Ne pas se fier à `hasText` seul (rien trouvé qui le garantisse pour un clavier). Effort petit une fois CLA-03 fait ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## CLA-06 Dicter par-dessus une sélection : ↶ ne rend pas le texte remplacé
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne, occasionnel
- Preuve indépendante : `inserer()` ne lit jamais `selectedText` et propose toujours `ancien: ""`. Et si `remplacer()` échoue alors qu'une sélection est active, `inserer()` la remplace en annonçant « nouvelle version ajoutée ».
- Correctif retenu : une phrase sélectionnée → gardée dans `ancien`. Plusieurs phrases → la dictée remplace comme avec tout clavier, mais PAS de ↶ trompeur. Je n'approuve pas le refus « Copie d'abord ta sélection » pour une simple dictée : il bloquerait un geste courant. Après un `remplacer()` raté avec sélection active : ne rien insérer, texte copié et message clair. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : non ; choix à demander à Fabien : non

## CLA-11 Un texte en retard s'écrit dans une autre appli
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : moyenne, rare (il faut partir pendant « Je polis… » et rouvrir ce clavier ailleurs avant 15 min)
- Preuve indépendante : `verifier()` n'exige que des dates ; `attendDepuis` est commun à toutes les applis.
- Correctif retenu : la fiche ne marcherait pas telle quelle. L'insertion part à +0,15 s, or l'hôte n'est souvent connu que vers 0,2 s (commentaire de `viewDidAppear`) et la table repart de zéro à chaque apparition : on lirait « inconnu » et on insérerait quand même. Il faut, si le clavier a réapparu depuis la demande, attendre l'hôte jusqu'à environ 0,6 s ; différent → « Ta dictée est prête : touche ici » ; identique ou inconnu → insérer. L'hôte d'origine est à noter dans une clé à part (`cleAppli` est vide en Demande). Autre conversation de la même appli : non détectable. Effort moyen ; risque moyen (retour automatique à revérifier) ; clavier iPhone.
- Aperçu à montrer : oui ; choix à demander à Fabien : oui (texte arrivé dans une autre appli : l'écrire tout seul comme aujourd'hui, ou attendre un toucher ?)

## CLA-12 Les messages qui disent quoi faire sont coupés
- Verdict : CONFIRMÉ (mesuré avec Inter 500, proche de la police d'iOS)
- Gravité révisée : moyenne : la partie coupée est justement l'action (« touche ici pour réessayer »)
- Preuve indépendante : une ligne, réduction à 75 % au plus, 313 pt disponibles sur 393 pt : « Pas de connexion à Mistral. Dictée gardée… » 349 pt au plus petit, « Autoriser l'accès complet » 354 pt. Les autres messages mesurés tiennent.
- Correctif retenu : raccourcir d'abord (« Pas de réseau. Touche ici pour réessayer » : 206 à 275 pt), puis `numberOfLines = 2` pour le message d'accès complet seulement. Deux lignes de 13 pt ne tiennent pas telles quelles : 31 pt pour 26 pt libres au-dessus du halo ; remonter le texte de 8 pt. Bug voisin inclus : la zone à toucher ne fait que la hauteur du texte (environ 17 pt) ; la porter à 44 pt sans recouvrir le micro. Effort petit ; risque faible ; clavier iPhone.
- Aperçu à montrer : oui ; choix à demander à Fabien : non

## CLA-15 Téléphone couché et VoiceOver
- Verdict : CONFIRMÉ (lu dans le code)
- Gravité révisée : basse
- Preuve indépendante : `HAUTEUR` 292 sans condition ; `voile` est une `UIView` avec un geste, sans élément accessible.
- Correctif retenu : voile accessible (« Arrêter la dictée », bouton, `accessibilityViewIsModal`) : petit, sans risque. Paysage : hauteur réduite, moyen, à ne faire que si Fabien s'en sert ; si oui, la `boite` de VID-01 doit prévoir une hauteur variable. Clavier iPhone.
- Aperçu à montrer : oui (paysage) ; choix à demander à Fabien : oui (dictes-tu parfois téléphone couché ?)

# Ordre et preuve
1. Banc A écrit d'abord, rouge sur le code actuel, puis VID-02/03/07/08, VID-01, VID-06/CLA-14, VID-04, VID-05.
2. `effacerVerifie` avec son faux champ en CI : CLA-03, 13, 04, 05, 06.
3. CLA-02, CLA-12, puis VID-09 à 12.
4. Journal dans la même version : 40 lignes, App Group, aucun texte dicté : heure, événement (`viewDidLoad`, `viewIsAppearing`, `viewDidAppear`, changement de traits), numéro et nombre de contrôleurs, hauteurs, traits vue/fenêtre, `keyboardAppearance`, `hasWindow`. Lecture : `viewDidLoad` juste après la capture → relance par iOS (VID-05), rien de plus à tenter ; même contrôleur et hauteur autre que 292 → VID-01 ; 292 dans une fenêtre et vide → côté iOS ; traits fenêtre faux → côté iOS.
À dire à Fabien : une seule version, aucun essai à l'aveugle, le vide n'est pas promis corrigé.

Sources : developer.apple.com/forums/thread/813579, 843093, 15796 ; doc Apple `viewIsAppearing(_:)` ; openradar FB8734191 ; github.com/KeyboardKit/KeyboardKit/issues/305 ; github.com/getdictus/dictus-ios (code, docs/agents/simulator.md, issue 530) ; github.com/actions/runner-images (macos-26) ; Capacitor 8.6.3.
