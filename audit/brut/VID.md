# VID : clavier vide un instant, thème qui ne suit pas (iPhone), thème de l'appli

KVC = appli-ios/ios/App/Clavier/KeyboardViewController.swift. Rien n'a été essayé sur iPhone ni sur simulateur (pas de Mac ici) : la confiance porte sur « c'est bien la cause de ce que Fabien voit ». Ce qui est lu dans le code est certain, ce qui dépend d'iOS est marqué « à mesurer ».

## Chronologie d'un aller-retour (lue dans le code)
1. Micro touché, pas de session : `lancer()` → `passerParAppli()` (KVC:665) note `attendDepuis`, ouvre `perfectype://dicter`. Aucune vue du clavier n'est modifiée.
2. L'hôte passe derrière : `viewWillDisappear` (KVC:410) → `apparu = false`, horloge arrêtée. L'extension est ensuite suspendue par iOS.
3. Appli : `ouvrirDepuisClavier` (Session.swift:84) allume le micro sur le fil principal, écrit « ecoute », `EcranClavier.montrer()`, puis `RetourAuto.lancerEssais()` à 0,03 / 0,12 / 0,22 s…
4. L'hôte revient. iOS réaffiche sa fenêtre ; la place du clavier existe avant que l'extension ait dessiné. Soit le même contrôleur est remontré, soit un nouveau est créé.
5. `viewDidLoad` (si nouveau) → `viewWillAppear` : `appliquerTheme()`, `verifier()` (qui ouvre déjà le voile), `HoteArbitre.apparition()`, `verifierCorrections()`. À cet instant la vue n'est pas dans la fenêtre : taille et thème non à jour (doc Apple).
6. iOS donne à la vue une ou plusieurs tailles provisoires, puis 292.
7. `viewDidAppear`, +0,15 s : thème relu, insertion autorisée. Ensuite plus aucune relecture du thème au repos, sauf changement de traits ou de texte.

Écarté : pas d'`alpha`/`isHidden` qui cacherait les touches au repos (seuls voile, éventail, croix, ↶, halo et arc changent) ; `fermerVoile` interrompu par le changement d'appli finit quand même par cacher le voile (KVC:767) ; dégradés du micro et du logo identiques en clair et sombre (voulu) ; voile recoloré (KVC:1139) ; `overrideUserInterfaceStyle` jamais utilisé.

## VID-01 Contenu accroché en haut et rogné : hors champ pendant les tailles provisoires d'iOS
- Type : bug
- Gravité : moyenne
- Où : KVC:96-99 (hauteur 999, `clipsToBounds = true`), KVC:231, 238, 245 (forme, indication, micro attachés à `view.topAnchor`), rangée du bas attachée à `view.bottomAnchor`
- Ce que Fabien voit : le clavier vide (fond d'iOS seul, transparent depuis la v34), puis les touches apparaissent.
- Scénario : revenir de l'appli, ou faire réafficher le clavier.
- Preuve :
  - Des développeurs ont mesuré les tailles données par iOS au lancement, avec la même contrainte sur `view` que nous : 0×0, puis 440×956 vers 295 ms, 440×452, enfin 268 vers 390 ms (https://developer.apple.com/forums/thread/813579). dictus-ios a mesuré 932 puis 504 pendant ~500 ms, puis 276 (son analyse du bug n° 92).
  - Chez nous, à 956 de haut le micro est centré à 140 et la forme à 29 depuis le haut, alors que la zone du clavier est tout en bas : on n'y voit que la rangée du bas. À hauteur nulle, `clipsToBounds` coupe tout. Un fil décrit justement un « double fantôme » du clavier en haut de l'écran (https://developer.apple.com/forums/thread/845726).
  - Contre : dictus pense que le 504 vient de `self.inputView = …`, que nous ne faisons pas ; et un développeur du fil 813579 dit que c'est corrigé chez lui en iOS 27. D'où la confiance limitée.
- Correctif proposé : une vue `boite` de hauteur fixe 292 attachée au BAS de `view` (bas, gauche, droite obligatoires, pas d'attache en haut), tout le contenu et le voile dedans, `view.clipsToBounds = false`. C'est la solution de giellakbd-ios et de dictus (contenu ancré en bas). Garder la contrainte 999 sur `view`. Ne PAS essayer (échecs notés par dictus) : `allowsSelfSizing`, `preferredContentSize`, fond opaque, alpha 0 sur la vue racine. Effort : petit/moyen ; Risque : faible (même rendu à 292).
- Vérifier : voir « Vérification » ; le tri se fait sur une image : seule la rangée du bas (étincelles, espace, retour) visible = VID-01 ; absolument rien = VID-05.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 45 % (défaut du code certain ; que ce soit LE vide de Fabien : à mesurer)

## VID-02 Thème : une valeur sombre périmée suffit à rendre le clavier sombre
- Type : bug
- Gravité : moyenne
- Où : KVC:1137 `sombre = textDocumentProxy.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark`
- Ce que Fabien voit : touches sombres sur fond clair d'iOS, jusqu'à ce qu'il tape quelque chose.
- Scénario : passer d'un champ qui demande un clavier sombre à un champ normal ; ou revenir de l'appli pendant qu'iOS n'a pas encore mis à jour l'une des deux valeurs.
- Preuve :
  - Avec le « ou », le clavier n'est clair que si les DEUX valeurs sont à jour. Or rien ne prévient quand `keyboardAppearance` change : elle n'est relue qu'à l'apparition, à +0,15 s et dans `textDidChange`. Si elle est périmée à +0,15 s, l'erreur reste affichée.
  - Un champ qui demande explicitement `.light` dans un iPhone sombre est ignoré.
  - `keyboardAppearance` est inutile ici : quand un champ demande un clavier sombre, iOS met lui-même les traits de l'extension en sombre (constaté par KeyboardKit, https://github.com/KeyboardKit/KeyboardKit/issues/305). dictus-ios n'utilise que les traits (`Theme.current(for:)`). Et les traits, eux, préviennent (`traitCollectionDidChange`).
  - dictus-ios a aussi vu dans ses journaux les traits passer brièvement en sombre sur un iPhone en clair pendant l'aller-retour : c'est iOS, pas notre code.
- Correctif proposé : `sombre = (viewIfLoaded?.window?.traitCollection ?? traitCollection).userInterfaceStyle == .dark`, sans `keyboardAppearance`. Effort : petit ; Risque : faible ; un champ sombre dans un iPhone clair est à regarder une fois (Spotlight ou une appli toujours sombre).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 65 % (faille logique certaine, fréquence chez Fabien à mesurer)

## VID-03 Thème et état lus trop tôt, et jamais relus au retour de l'appli
- Type : bug
- Gravité : moyenne
- Où : KVC:382-393 (`viewWillAppear`), KVC:402 (une seule relecture à +0,15 s), KVC:729-737 (relectures à 0,5 et 1,5 s, seulement si le voile s'ouvre)
- Ce que Fabien voit : clavier au mauvais thème pendant un instant, puis qui change d'un coup.
- Scénario : l'iPhone change de thème pendant qu'on est ailleurs, ou aller-retour par l'appli.
- Preuve : la doc d'Apple de `viewIsAppearing(_:)` dit que dans `viewWillAppear` ni les traits ni la géométrie ne sont à jour, et qu'ils le sont dans `viewIsAppearing` (iOS 13+). Les deux passent dans la même image : aucun flash ajouté. https://developer.apple.com/documentation/uikit/uiviewcontroller/viewisappearing(_:)
  Le correctif du 03/12 (« voile sombre en plein jour ») a ajouté des minuteries seulement à l'ouverture du voile, pas au repos.
- Correctif proposé : déplacer `appliquerTheme()` et `verifier()` dans `viewIsAppearing` ; relire le thème aussi à la notification `NSExtensionHostDidBecomeActive` (retour de l'hôte sans nouvelle apparition) et dans la boucle déjà présente à 0,4 / 0,9 / 1,8 s ; ignorer les changements de traits quand `view.window == nil`. À faire avec VID-02. Effort : petit ; Risque : faible (vérifier que l'éventail et le voile s'ouvrent pareil).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 70 %

## VID-04 Un ancien clavier caché peut répondre à la place du clavier visible
- Type : bug
- Gravité : moyenne (haute si le texte est concerné ; il reste dans le presse-papiers et l'Historique)
- Où : KVC:818 (chaque contrôleur écoute `notifEtat`), KVC:852 (`verifier` sans contrôle de présence à l'écran), KVC:402 (`apparu = true` différé, non annulé), KVC:827 (horloge)
- Ce que Fabien voit : message d'erreur jamais affiché, voile qui reste ouvert jusqu'à ce qu'on le touche, rarement un texte non inséré.
- Scénario : après l'aller-retour, iOS garde l'ancien contrôleur en mémoire en plus du nouveau. L'appli signale une erreur : l'ancien reçoit la notification aussi, met `attendDepuis = 0` et affiche le message sur sa vue cachée. Le visible voit alors `attend = false`, l'état « erreur » n'est ni « repos » ni une session fermée : aucune branche ne ferme son voile.
- Preuve : lecture de `verifier()` (branche « erreur » sans test `apparu`). iOS garde bien plusieurs contrôleurs : 2 lors d'un lancement normal selon les journaux de dictus-ios, davantage par moments ; leur code se protège par « ma vue est-elle dans une fenêtre ? ». De plus, si le clavier disparaît moins de 0,15 s après être apparu, le bloc différé remet `apparu = true` sur un clavier déjà parti, qui peut alors marquer le texte comme inséré. Enfin, une notification peut relancer l'horloge 20 fois/s d'un clavier caché après son `viewWillDisappear`.
- Correctif proposé : en tête de `verifier()`, `guard viewIfLoaded?.window != nil else { arreterHorloge(); return }` (possible seulement une fois VID-03 fait, car dans `viewWillAppear` la fenêtre est encore nil) ; dans le bloc à +0,15 s, même test avant `apparu = true` ; dans `viewWillDisappear`, `confirmation = nil`. Effort : petit ; Risque : moyen, chemin de l'insertion : à relire avec soin.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 60 % (logique certaine, nombre de claviers gardés sur l'iPhone de Fabien à mesurer)

## VID-05 Part du vide due au démarrage : alléger ce qu'on fait avant la première image
- Type : latence
- Gravité : basse
- Où : KVC:94-293 (`viewDidLoad`), KVC:391-392 (`HoteArbitre.apparition()`, `verifierCorrections()` dans `viewWillAppear`)
- Ce que Fabien voit : rien du tout pendant un court instant quand iOS doit relancer le clavier (processus arrêté pendant qu'on était dans l'appli, ou après la capture d'écran plein écran).
- Scénario : retour de l'appli après un moment, ou fermeture de l'aperçu de capture.
- Preuve : tant que l'extension n'a pas dessiné, iOS montre son propre fond ; avec un fond transparent (v34, choix de Fabien) rien ne l'habille. Cette part ne se supprime pas depuis notre code. On y ajoute la connexion à l'arbitre, la lecture du texte du champ et la comparaison mot à mot de `verifierCorrections` (refaite à chaque apparition pendant 30 min si le texte a changé sans correction reconnue, car `vu` n'est posé qu'en cas de mots trouvés). Le lien avec la capture d'écran n'est confirmé par aucune source trouvée.
- Correctif proposé : déplacer `verifierCorrections()` à +0,5 s après `viewDidAppear`, avec test de fenêtre. Laisser `HoteArbitre.apparition()` où il est (le retour auto en dépend). Ne pas remettre de fond opaque (dictus : pire à l'œil). Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 35 % sur le gain visible

## VID-06 Halo, anneaux et arc figés après un aller-retour
- Type : bug
- Gravité : basse
- Où : KVC:290 (`respirer()` appelé une seule fois), KVC:317 (anneaux créés une seule fois), KVC:943 (`commencerTravail` sort si `travail` est déjà vrai)
- Ce que Fabien voit : le halo du micro ne respire plus, pas de cercles autour du rond pendant l'écoute, ou l'arc de « Je lisse… » immobile comme si c'était bloqué.
- Scénario : revenir de l'appli avec le même clavier conservé par iOS, ou changer d'appli pendant « Je lisse… ».
- Preuve : iOS retire les animations des calques quand l'appli passe en arrière-plan (https://developer.apple.com/forums/thread/15796) ; aucune n'est relancée chez nous.
- Correctif proposé : fonction `relancerAnimations()` appelée dans `viewIsAppearing`, à `NSExtensionHostDidBecomeActive` et à l'ouverture du voile : si `layer.animation(forKey:) == nil`, remettre halo, anneaux et, si `travail`, arc et lignes. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : non (retour au comportement voulu)
- Confiance : 75 % (à mesurer dans une extension)

## VID-07 Bouton ↶, croix et texte d'attente oubliés quand le thème change
- Type : bug
- Gravité : basse
- Où : KVC:1135-1173 (`appliquerTheme`) contre KVC:582 (↶) et KVC:661 (croix)
- Ce que Fabien voit : le rond ↶ reste gris clair sur un clavier sombre (ou l'inverse) ; « Je polis… » garde l'ancien violet jusqu'à 2,2 s.
- Scénario : une dictée insérée (↶ visible 10 min), puis l'iPhone passe en sombre avec le clavier ouvert.
- Preuve : ces couleurs ne sont posées que dans `majAnnuler`/`majCroix`, que `appliquerTheme` n'appelle pas ; au repos l'horloge est arrêtée, donc rien ne les corrige avant le prochain événement. `if !travail` saute le texte d'attente.
- Correctif proposé : à la fin de `appliquerTheme()`, appeler `majCroix()` et recolorer `indication` aussi pendant le travail. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 90 %

## VID-08 Chaque changement de texte refait tout le thème et ramène l'éventail à sa place
- Type : fluidité
- Gravité : basse
- Où : KVC:416 → 1135 → 1166 `afficherForme()` → `scrollRectToVisible` et `poserEventail(…, anime: false)`
- Ce que Fabien voit : l'éventail des formes, défilé à la main, revient d'un coup sur la forme active dès que le texte change ; petits à-coups avec ⌫ maintenu.
- Scénario : ouvrir l'éventail avec plus de 4 formes, faire défiler, toucher espace.
- Preuve : aucun test « le thème a-t-il changé ? » ; à chaque fois : images recréées, plusieurs `layoutIfNeeded`, ombres et couleurs reposées.
- Correctif proposé : `appliquerTheme(force: false)` qui sort tout de suite si `sombre` n'a pas changé ; `force: true` à l'apparition ; ne plus l'appeler dans `textDidChange` une fois VID-02 et VID-03 faits. Effort : petit ; Risque : faible (garder la mise à jour des formes à l'apparition).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 85 %

## VID-09 Appli en sombre : écran clair avant la première image
- Type : bug
- Gravité : basse
- Où : appli-ios/capacitor.config.json (`"backgroundColor": "#F7F4FA"`)
- Ce que Fabien voit : un éclair lilas clair au lancement quand l'iPhone est en sombre.
- Scénario : appli fermée, iPhone en sombre, ouvrir l'appli.
- Preuve : Capacitor 8.6.3 (`CAPBridgeViewController.swift`) pose cette couleur fixe sur la page et son défilement jusqu'à ce que la page se dessine. L'écran de lancement, lui, suit le thème (image transparente sur `systemBackgroundColor`). La page est bien sombre dès sa première image (mesuré : rgb(13, 9, 21)).
- Correctif proposé : dans `PerfecTypeViewController.capacitorDidLoad`, une couleur dynamique `UIColor { $0.userInterfaceStyle == .dark ? #0D0915 : #F7F4FA }` sur `webView` et `webView.scrollView`. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 75 % (durée à mesurer)

## VID-10 Apparence forcée (Clair ou Sombre) : mauvais thème au lancement
- Type : bug
- Gravité : basse
- Où : js/app.js:1776 (`applyAppearance()` à la fin de l'init), index.html:14 (script de tête sans thème)
- Ce que Fabien voit : le fond de l'autre thème, puis bascule. Seulement si Apparence n'est pas sur Auto.
- Scénario : iPhone en sombre, Apparence = Clair, ouvrir l'appli.
- Preuve : mesuré avec Chromium (`app.js` retardé exprès de 300 ms) : fond sombre de 24 à 377 ms, puis clair. En Auto : aucune bascule, et le changement en direct suit bien.
- Correctif proposé : dans le script de tête, lire `pt-settings` et poser `data-theme` avant le premier dessin (dans un `try`). Effort : petit ; Risque : faible. Profite aussi au PC et à Android.
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## VID-11 Apparence forcée : heure et réseau illisibles dans l'appli iPhone
- Type : bug
- Gravité : basse
- Où : js/app.js:1009 (`applyAppearance` ne prévient pas l'appli native) ; barre d'état en style « default » (Info.plist, Capacitor)
- Ce que Fabien voit : heure noire sur fond presque noir (contraste ~1,07), ou blanche sur lilas clair (~1,09). En thème clair, l'heure est aussi noire sur le violet de l'écoute.
- Scénario : iPhone en clair, Apparence = Sombre.
- Preuve : en « default » la barre suit le thème de l'iPhone, pas celui de la page. `theme-color` et `black-translucent` ne concernent que la version Safari. Capacitor 8 embarque déjà `SystemBars.setStyle` (enregistré d'office dans `CapacitorBridge.swift`).
- Correctif proposé : dans `applyAppearance()`, sur iPhone natif : `Capacitor.Plugins.SystemBars.setStyle({ style: { system: "DEFAULT", light: "LIGHT", dark: "DARK" }[settings.appearance] })` (« DARK » = texte clair). En option, « DARK » pendant que le voile est ouvert. Effort : petit ; Risque : faible ; vérifier que `Plugins.SystemBars` existe bien dans la page (pas d'empaquetage ici).
- Visible à l'écran (aperçu à montrer) : oui pour l'option du voile, non pour le reste
- Confiance : 85 %

## VID-12 Écran violet du passage par l'appli : toujours vif, même en sombre
- Type : ergonomie
- Gravité : basse
- Où : appli-ios/ios/App/App/EcranClavier.swift:60 (couleurs claires fixes)
- Ce que Fabien voit : la nuit, violet vif en plein écran, puis voile sombre dans le clavier ; toujours violet même en Demande, alors que le reste est bleu nuit.
- Scénario : iPhone en sombre, première dictée de la session depuis le clavier.
- Preuve : les couleurs sont celles de `couleursVoile(demande: false)` en clair, sans lecture du thème ni du mode ; Fabien a demandé un voile plus sombre en mode sombre (19/11).
- Correctif proposé : mettre `couleursVoile(demande:sombre:)` dans un fichier commun et l'utiliser ici avec le mode et les traits de la fenêtre. Effort : petit ; Risque : faible.
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 90 %

# Vérification
**Sans appareil (Mac de GitHub, gratuit).** Une petite cible de test dans le simulateur qui crée `KeyboardViewController`, met sa vue dans une fenêtre et enregistre des images :
1. hauteurs 0, 956, 504, 292 : la zone des 292 points du bas doit être identique à chaque fois (échoue aujourd'hui, réussit avec VID-01) ;
2. thème clair → sombre → clair, au repos, avec ↶ visible et voile ouvert : comparer à un clavier créé directement dans ce thème (VID-02, 07) ;
3. retirer puis remettre la vue : animations présentes (VID-06) ;
4. deux contrôleurs dont un hors fenêtre, état « erreur » écrit : seul le visible doit réagir (VID-04).
Limite : ne reproduit pas les tailles et retards réels d'iOS.

**Un seul essai sur l'iPhone.** Ajouter dans la même version un petit journal (40 dernières lignes, App Group, sans texte dicté) : heure, événement (`viewDidLoad`, `viewWillAppear`, `viewIsAppearing`, tailles successives, `viewDidAppear`, traits), numéro du contrôleur, nombre de contrôleurs vivants, hauteur, thème des traits, `keyboardAppearance`, dans une fenêtre ou non. Fabien fait un enregistrement d'écran : une dictée avec aller-retour, une capture d'écran, un changement clair/sombre au Centre de contrôle, puis copie le journal depuis Réglages. Une vidéo + un journal suffisent à trancher :
- rangée du bas seule visible, hauteur ≠ 292 → VID-01 ;
- rien, et `viewDidLoad` tardif → VID-05 (iOS relance le clavier) ;
- rien, alors que la hauteur vaut 292 dans une fenêtre → côté iOS, pas de correctif chez nous ;
- traits clairs mais `keyboardAppearance` sombre → VID-02 ; traits sombres en plein jour → iOS, corrigé par la relecture de VID-03.

Bug d'iOS voisin à ne pas confondre : bande vide de 17 points au-dessus des claviers tiers après un retour d'appli (iOS 26 à 27.2, sans solution connue, https://developer.apple.com/forums/thread/843093).

Ordre conseillé : VID-02 + 03 + 07 + 08 ensemble (même fonction), puis VID-01, VID-04, VID-06.
