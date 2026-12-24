# Ergonomie de l'appli (ERG)
Essais faits dans Chromium (Playwright) sur une copie, avec un faux plugin natif et de fausses réponses Mistral/Claude : iPhone SE (375 px), iPhone 16 Pro (402 px, encoche simulée), Android 412 px, fenêtre PC. Captures : /home/user/audit/captures/ERG/. Pas de vrai iPhone ici : ce qui dépend d'iOS est marqué.

## ERG-01 Si Claude échoue (ou si on annule), la dictée disparaît de l'écran
- Type : bug
- Gravité : haute
- Où : js/app.js:1362 (coffre vidé avant Claude), 733-757 (`runClaude`), 760-769 (`goAction` : `if (brutClaude == null) return`), 418 (`raw.hidden = d`)
- Ce que Fabien voit : il parle, puis « Pas de connexion à Claude. », champ Résultat vide, aucun bouton pour réessayer. Sa dictée n'est nulle part, ni dans l'Historique.
- Scénario : écriture directe (par défaut), dicter, Mistral répond, Claude échoue (réseau, 429, surcharge, clé). Même chose en touchant le micro pendant « Je polis… ».
- Preuve : reproduit. Après l'erreur : `out=""`, historique 0 entrée, coffre vide, texte présent seulement dans `raw`, invisible en écriture directe. Après relance : toujours invisible, sans aucun message. Captures err-claude-reseau.png, annule-claude.png, err-claude-apres-relance.png. La dictée suivante écrase `raw`/`pt-draft`. Seule façon de la revoir : éteindre « Écriture directe ». Le clavier iPhone a déjà ce filet depuis la v35 (« Pas lissée » + réessai), pas l'appli. Une Demande qui échoue est perdue de la même manière (`demandeAction`, `if (res == null) return`).
- Correctif proposé : quand Claude échoue, ranger la transcription dans l'Historique (« Pas lissée », hors compteurs) et afficher « Pas de connexion à Claude. Dictée conservée. » avec Renvoyer (relance Claude seul). Sur annulation : la même entrée d'historique, sans bandeau. ; Effort : petit/moyen ; Risque : ne pas créer de doublon quand le renvoi réussit (remplacer l'entrée).
- Visible à l'écran (aperçu à montrer) : oui (même bandeau que l'échec Mistral)
- Confiance : 97 %

## ERG-02 Plusieurs dictées hors réseau : une seule survit à la relance
- Type : bug
- Gravité : haute
- Où : js/app.js:1383 (`restes.slice(1).forEach(x => coffre.oublier(x.id))`), 1281 (`coffreSauver` sans `demande`), `prechauffer` (`setStatus("")`)
- Ce que Fabien voit : l'appli dit trois fois « Dictée conservée. ». À l'ouverture suivante, elle n'en propose qu'une ; les autres sont effacées sans un mot.
- Scénario : sans réseau, dicter 3 fois, fermer l'appli, la rouvrir.
- Preuve : reproduit. Coffre avant relance : 3 dictées ; après : 1 (la dernière). De plus, commencer une nouvelle dictée cache le bandeau Renvoyer de la précédente, qui ne revient pas avant la prochaine relance (vérifié). Et une Demande gardée repart comme une dictée ordinaire : `demande` n'est pas enregistré (mode « dicter » constaté dans l'historique après renvoi).
- Correctif proposé : ne rien supprimer ; proposer toutes les dictées en attente (« 3 dictées à renvoyer »), les renvoyer dans l'ordre vers l'Historique ; remontrer le bandeau après une dictée réussie s'il en reste ; enregistrer `demande`. ; Effort : moyen ; Risque : prévoir une purge (par ex. 7 jours) pour ne pas accumuler l'audio.
- Visible à l'écran (aperçu à montrer) : oui (texte du bandeau)
- Confiance : 97 %

## ERG-03 La copie automatique peut échouer en silence sur iPhone
- Type : bug
- Gravité : moyenne (haute si confirmé sur appareil)
- Où : js/app.js:822-827 (`copyText`, `if (silent) return`), appelée en 781 et 365
- Ce que Fabien voit : il dicte dans l'appli, passe dans une autre, colle… et c'est l'ancien presse-papiers. Aucun message n'a signalé que la copie n'avait pas eu lieu.
- Scénario : dictée dans l'appli dont la réponse arrive plus de quelques secondes après l'appui d'arrêt (Voxtral ~4 s + Claude).
- Preuve : WebKit n'accepte `writeText` que peu après un geste : https://bugs.webkit.org/show_bug.cgi?id=222262 (toujours ouvert) et https://bugs.webkit.org/show_bug.cgi?id=258068 (environ 5 s visées, parfois moins). Ici la copie part après deux appels réseau. En cas de refus, le code sort sans rien dire ; le seul indice est l'absence de « Copié ». Le plugin natif iPhone (`ClavierPlugin.swift`) n'a pas de méthode de copie. **À mesurer sur appareil** : dictée courte, puis de 40 s, regarder si « Copié » s'affiche.
- Correctif proposé : méthode `copier` dans les plugins iPhone et Android (`UIPasteboard` / `Presse.java`, sans condition de geste), utilisée avant `navigator.clipboard` ; si tout échoue, toast « À copier : touche Copier ». ; Effort : petit ; Risque : faible (la copie de l'appli ne doit pas être marquée comme la copie de filet du clavier sans y réfléchir).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 100 % sur l'échec silencieux dans le code, 60 % sur sa fréquence réelle

## ERG-04 Android : « Sauvegarde exportée » alors qu'aucun fichier n'est écrit
- Type : bug
- Gravité : haute (fausse sauvegarde, puis données perdues à la désinstallation)
- Où : js/app.js:1674-1683
- Ce que Fabien voit : sur le Fairphone, Exporter affiche « Sauvegarde exportée (…json) », mais le fichier n'existe nulle part.
- Scénario : appli Android, Réglages › Sauvegarde et données › Exporter.
- Preuve : sans partage de fichiers, la page fait `a.click()` sur une adresse `blob:` puis affiche toujours le succès (message reproduit avec `navigator.share` absent). Une WebView Android n'a pas de téléchargement sans `DownloadListener` : il n'y en a ni dans `appli-android/…/java`, ni dans Capacitor Android 8.7.2 (paquet npm fouillé). Voir https://proandroiddev.com/blob-downloads-not-working-in-android-web-view-heres-the-real-fix-243144a2a426. Reste à confirmer sur le téléphone.
- Correctif proposé : sur Android, méthode native qui ouvre le partage ou « Enregistrer sous » (ACTION_CREATE_DOCUMENT) ; n'afficher le succès qu'après écriture. ; Effort : petit/moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 88 %

## ERG-05 Après une correction, le premier appui sur « Copier » tombe à côté
- Type : bug
- Gravité : moyenne (l'ancien texte reste dans le presse-papiers)
- Où : js/app.js:673-706 (`learnFromEdit` au `blur`, affiche `#learn` au-dessus des boutons) ; index.html, `#learn` placé avant la rangée Copier
- Ce que Fabien voit : il corrige un nom, touche Copier : le bouton saute vers le bas au même moment, rien n'est copié. Il colle ailleurs : c'est la version non corrigée.
- Scénario : dicter ; remplacer un nom par un nom propre nouveau ; toucher Copier en une fois.
- Preuve : reproduit sur fenêtre PC (souris) et Android 412 px (doigt) : bouton déplacé de 60 px entre l'appui et le relâchement, 0 clic reçu, presse-papiers encore à l'ancien texte. Même cause pour « Version précédente » quand un encart se ferme. Captures pc-copier-rate.png, and-copier-rate.png. iPhone : iOS envoie l'appui et le clic ensemble, donc sans doute épargné, à mesurer.
- Correctif proposé : placer `#learn` sous la rangée de boutons (rien ne bouge au-dessus). ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 95 % (PC, Android)

## ERG-06 Le texte corrigé à la main n'est jamais gardé
- Type : ergonomie
- Gravité : moyenne
- Où : js/app.js:673 (`learnFromEdit` ne touche pas `hist`), 830 (`addHistory` avant retouche), démarrage : `out` n'est jamais restauré
- Ce que Fabien voit : il corrige une dictée et la copie. Plus tard dans l'Historique : l'ancienne version, avec les fautes. Et si iOS a fermé l'appli entre-temps, l'onglet Texte est vide.
- Scénario : dicter, changer « 15 h » en « 16 h », Copier, puis Historique ; ou Rouvrir ; ou relancer.
- Preuve : reproduit. Presse-papiers « …16 h à la mairie », Historique « …15 h devant la gare… ». « Rouvrir » pendant qu'une retouche est à l'écran l'écrase aussi, avec Version précédente désactivé (`versions = []`). Capture retouche-historique.png. Pourtant « Remettre » (passages douteux) met bien l'historique à jour.
- Correctif proposé : relier le texte affiché à son entrée (`id`) et mettre à jour `h.t` et `h.m` à la fin de la retouche ; au lancement, remettre le dernier texte de l'Historique s'il est récent. ; Effort : petit ; Risque : garder `lastAI` pour l'apprentissage du style ; pas d'effet sur la synchro (`m` plus récent gagne déjà).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## ERG-07 Des erreurs s'affichent sur un onglet qu'on ne regarde pas
- Type : ergonomie
- Gravité : moyenne
- Où : js/app.js:734 (`setStatus` puis `go("compte")`), 113 ; `#status` n'existe que dans `#v-dicter`
- Ce que Fabien voit : (a) clé Claude manquante : l'appli saute dans « Clés API et modèles » sans dire pourquoi. (b) il consulte l'Historique pendant « Je lisse… », l'envoi rate : rien ne se passe, il attend un texte qui ne viendra pas.
- Scénario : (a) vider la clé Claude, dicter ; (b) dicter, passer dans Historique, réseau coupé.
- Preuve : reproduit dans les deux cas (message posé mais hauteur 0, aucun toast). Capture sans-claude.png.
- Correctif proposé : si l'onglet Texte n'est pas affiché, reprendre le même message en toast (3 s) ; dans (a), écrire « Clé manquante : la dictée est conservée » dans `#keyState`. ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : oui (léger)
- Confiance : 95 %

## ERG-08 Micro muet ou message trompeur quand la clé ou l'autorisation manque
- Type : ergonomie
- Gravité : moyenne (surtout pour les proches)
- Où : js/app.js:1395 (`if (!modeDictee()) { go("dicter"); return; }`), 1270 (« réglages de Safari »), 1738-1748 (`keyStt`, `keyTest`), `codeInvit`
- Ce que Fabien voit : sans clé Mistral ni code, le micro violet respire mais un appui ne fait rien ; la page dit « Dictée possible avec le micro du clavier. », sans parler de clé. Micro refusé dans l'appli iPhone ou Android : « À autoriser dans les réglages de Safari », le mauvais endroit. Clé Mistral ou code d'invitation : aucun retour (accepté ? faux ?), et « Tester » ne teste que la clé Claude, jamais le code (« Clé API Claude manquante. »).
- Scénario : installer l'APK sans code et toucher le micro ; taper un mauvais code et regarder s'il est signalé.
- Preuve : reproduit (Android, sans reconnaissance vocale du navigateur) : statut vide après l'appui. Captures sans-cle-repos.png, sans-cle-appui.png. Pour « Tester » : l'appel passe `cle: cles.claude`, sans `cleDe`/`adresseDe`.
- Correctif proposé : appui sans clé dans une appli native → page des clés avec « Clé Mistral ou code manquant » ; message micro selon l'appareil (« Réglages › PerfecType › Micro ») ; Tester via `cleDe`/`adresseDe`, et « Code accepté / refusé » après la saisie. ; Effort : petit ; Risque : faible (un petit appel facturé par test, comme aujourd'hui)
- Visible à l'écran (aperçu à montrer) : oui (textes)
- Confiance : 92 %

## ERG-09 Retrouver une dictée : les accents bloquent la recherche, la liste clignote
- Type : ergonomie
- Gravité : moyenne
- Où : js/app.js:845 (recherche), 850-856 (`histItem`, classe `fade` à chaque rendu), `draw("Épinglés", …)`
- Ce que Fabien voit : « reunion » ne trouve pas « réunion », et l'apostrophe courbe du clavier iPhone rate « l'été ». À chaque lettre, toutes les cartes disparaissent et reviennent en fondu ; idem quand on épingle ou supprime. Un texte épinglé n'affiche que l'heure (« 02:26 »), jamais le jour.
- Scénario : Historique, chercher sans accent ; épingler un vieux texte.
- Preuve : « reunion » 0 résultat, « réunion » 1 ; « foret » 0 ; « l’ete » 0, « l'été » 1. 30 ms après une frappe, opacité des cartes 0,15. Capture se-4-histo.png.
- Correctif proposé : comparer sans accents ni différence d'apostrophe ; fondu seulement à l'ouverture de l'onglet ; date devant l'heure pour les épinglés. ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non (sauf la date)
- Confiance : 97 %

## ERG-10 Trois suppressions immédiates, sans retour possible
- Type : ergonomie
- Gravité : moyenne
- Où : js/app.js:725 (`styleReset`), 494 (`retirer` d'une forme), 716 (mot du dictionnaire)
- Ce que Fabien voit : un appui sur « Réinitialiser le style » efface d'un coup tout le style appris ; « Retirer », collé à l'interrupteur d'une forme perso, efface sa consigne ; la croix d'un mot fait 22 px. Avec la synchronisation, style et mots disparaissent aussi des autres appareils.
- Scénario : Réglages, un appui par erreur en faisant défiler.
- Preuve : reproduit, un seul appui suffit (`pt-style`, `pt-apps`, `pt-dico` vidés). L'effacement d'une dictée, lui, demande « Sûr ? ».
- Correctif proposé : même double appui que l'Historique pour le style et les formes ; pour un mot, toast « « Martin » retiré · Remettre ». ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : oui (léger)
- Confiance : 97 %

## ERG-11 « Rouvrir » efface le message collé dans « En réponse à »
- Type : bug
- Gravité : basse
- Où : js/app.js:860 (`ctx.value = h.ctx || ""`, sans `S.set("ctx")` ni Remettre)
- Ce que Fabien voit : il colle un message reçu, va rechercher une ancienne dictée pour s'en inspirer, et le message collé a disparu sans bouton Remettre.
- Scénario : coller, Historique, toucher un texte.
- Preuve : reproduit : champ vide, bouton « Coller ». À l'inverse, un message collé reste envoyé avec toutes les dictées suivantes, même après relance (vérifié sur 2 dictées), mais ce champ est visible en haut : à laisser tel quel.
- Correctif proposé : ne remplacer le champ que si l'ancienne dictée avait un contexte, et proposer Remettre dans ce cas. ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## ERG-12 Boutons trop petits ou coupés
- Type : ergonomie
- Gravité : moyenne
- Où : css/style.css:176 (`.hact button`), 202 (`.word button`), 121 (`.seg button`), 188 (`.switch`), 382 (`.fbtn`), 404 (`.fan .fic`), 419 (`#haptique`)
- Ce que Fabien voit : dans l'Historique, modifier, copier, épingler et supprimer sont serrés : on touche le voisin. Sur un iPhone de 375 px, « Retour haptique » est rogné par les choix (« Retour haptiqu »).
- Scénario : Historique, copier au pouce ; Réglages sur iPhone SE.
- Preuve : mesuré : actions d'historique 30 × 28 px espacées de 2 px, croix d'un mot 22 × 22, « Coller/Effacer » 49 × 25, icônes de forme 30 à 32, choix 29 de haut, interrupteurs 48 × 28. Repère Apple : 44 × 44. Captures se-4-histo.png, se-4-reglages.png.
- Correctif proposé : garder le dessin et agrandir la zone sensible (`::after` transparent, ou marge interne) ; 40 × 44 px par action d'historique ; toute la ligne d'un réglage bascule son interrupteur ; sous 380 px, choix haptiques plus serrés. ; Effort : petit ; Risque : faible (deux zones ne doivent pas se recouvrir)
- Visible à l'écran (aperçu à montrer) : oui (Historique et rangée haptique)
- Confiance : 93 %

## ERG-13 Petits textes gris trop pâles
- Type : ergonomie
- Gravité : basse
- Où : css/style.css:10, 20, 26 (`--faint`), utilisé par `.tab` (253), `.hmeta small` (174), légendes d'Activité, texte d'exemple des champs
- Ce que Fabien voit : en plein soleil, les noms des onglets et la ligne « heure · forme · mots » se lisent mal.
- Scénario : téléphone dehors, clair ou sombre.
- Preuve : contraste calculé : clair 3,05 sur blanc et 2,60 sur lilas ; sombre 3,70 et 3,42, pour des textes de 11 à 12 px. Repère : 4,5. `--muted` est bon (6,5).
- Correctif proposé : garder la même teinte, un cran plus foncée en clair et plus claire en sombre pour ces textes seulement. Aperçu clair + sombre à montrer avant (règle de Fabien sur les couleurs). ; Effort : petit ; Risque : goût
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 95 % (mesure)

## ERG-14 Présentation périmée et deux réglages sans effet
- Type : ergonomie
- Gravité : basse
- Où : js/app.js:1750-1756 (`ONB`), 1366 et 781 (`settings.auto || isDirect()`, `settings.copy || direct`) ; index.html `#swAuto`, `#swCopy`
- Ce que Fabien voit : la présentation annonce « Traduis, modifie, demande » (onglets retirés en v26) et ne dit jamais que maintenir le micro ouvre la Demande : dans l'appli, rien ne le signale à un proche. Dans Réglages, « Lancer à la fin de la dictée » et « Copie automatique » (éteint) ne changent rien avec l'écriture directe ; « éteint » laisse croire que rien n'est copié.
- Scénario : première ouverture ; Réglages › Général.
- Preuve : aucun texte de l'appli ne mentionne l'appui long (recherche dans index.html et js/app.js). En écriture directe, `auto` n'est jamais décisif et `copy` ne joue que pour « Remettre » un passage douteux.
- Correctif proposé : remplacer la page 3 par « Appuie pour dicter, maintiens pour demander » et ramener la présentation à 3 pages ; cacher les deux interrupteurs quand l'écriture directe est allumée. ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 93 %

## ERG-15 VoiceOver : boutons fantômes et erreurs muettes
- Type : ergonomie
- Gravité : basse (Fabien n'a pas dit utiliser VoiceOver)
- Où : css/style.css:390 (`.fan` fermé en `opacity:0` seulement), js/app.js:470, index.html (`#fbtn`, `#status`)
- Ce que Fabien voit : rien au doigt. Avec VoiceOver (ou Tab sur PC), les 9 formes de l'éventail fermé restent atteignables ; la forme active n'est jamais dite ; les erreurs ne sont pas lues.
- Scénario : éventail fermé, balayer avec VoiceOver, ou Tab dans la fenêtre PC.
- Preuve : mesuré : `visibility: visible`, `opacity: 0`, tous les boutons présents ; `#fbtn` s'annonce « Forme du texte » sans la forme ni `aria-expanded` ; pas de `aria-pressed` ; `#status` sans `role`.
- Correctif proposé : `visibility:hidden` une fois refermé, `aria-label="Forme : Auto"`, `aria-expanded`, `aria-pressed`, `role="alert"` sur `#status`. ; Effort : petit ; Risque : ne pas couper l'animation de fermeture
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 92 %

## Vérifié, rien à signaler
Pas de zoom involontaire (tous les champs à 16 px ou plus) ; Copier reste au-dessus de la barre avec un long texte sur iPhone SE ; aucun texte coupé en clair, sombre, Android ou PC hormis « Retour haptique » ; refus de Mistral : Renvoyer / Oublier → Confirmer fonctionne.

## Pas couvert
Clavier de l'iPhone par-dessus les champs (Chromium ne le reproduit pas ; sur Android, simulé par une page de 560 px, le champ reste visible) ; lecture réelle de VoiceOver ; copie et micro sur un vrai iPhone ; synchronisation réelle avec le relais (lue dans le code seulement) ; clavier natif iPhone/Android et pastille PC, hors périmètre.
