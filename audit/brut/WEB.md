# WEB : bugs de logique de l'appli (js/app.js, js/ia.js, index.html, sw.js)
Reproductions : Chromium + Playwright, micro factice, plugin natif et Claude simulés (scripts `/tmp/web/h.js`, `t1.js` à `t4.js`, `sync.mjs`). Chromium n'est pas WebKit : ce qui dépend d'iOS est signalé.

## WEB-01 Si Claude échoue (ou si on annule) après la transcription, la dictée devient introuvable
- Type : bug
- Gravité : haute (perte de texte)
- Où : js/app.js:1362 (coffre vidé avant Claude), 744-748, 765, 232, 350 ; css/style.css:252
- Ce que Fabien voit : bandeau rose « Pas de connexion à Claude. », l'ancien texte toujours affiché, aucun bouton pour réessayer. S'il a touché le micro pendant « Je peaufine… », rien du tout.
- Scénario : écriture directe ; dicter ; la transcription passe ; Claude échoue (réseau coupé, 429, crédit épuisé, clé manquante).
- Preuve : `finir()` fait `coffre.oublier(sess.id)` puis `goAction()`, et `if (brutClaude == null) { dureePrise = 0; return; }`. Reproduit (t1.js) : coffre vide, pas d'entrée d'historique, transcription seulement dans `#raw`, masqué par `body.direct.repos #rawCard{display:none}` et écrasé à la prise suivante. Seule sortie : couper « Écriture directe ». Annulation reproduite aussi (t2.js annule). Pour une Demande, la transcription n'est gardée nulle part. Le clavier a déjà cette protection depuis la v35 (« Pas lissée »), pas l'appli.
- Correctif proposé : garder la dictée transcrite au coffre jusqu'à la réponse de Claude ; en cas d'échec, bandeau avec « Renvoyer » (relance Claude seul) et « Copier tel quel ». Même chose après annulation et pour la Demande ; Effort : moyen ; Risque : faible (ne pas compter deux fois dans Activité).
- Visible à l'écran (aperçu à montrer) : oui (bouton dans le bandeau existant)
- Confiance : 98 %

## WEB-02 Micro coupé pendant l'écoute : l'appli reste bloquée sur « Je déchiffre… »
- Type : bug
- Gravité : haute (blocage)
- Où : js/ia.js:93-99, 131-142 ; js/app.js:1252-1254 ; aucun écouteur `ended`/`mute` sur la piste
- Ce que Fabien voit : le chrono continue alors que plus rien n'est enregistré. À l'arrêt, « Je déchiffre… » sans fin ; un nouvel appui fait partir le bouton au centre, où il reste. Il faut relancer l'appli.
- Scénario : dicter, la piste audio se termine (casque USB débranché sur PC, micro retiré par le système), puis arrêter.
- Preuve : une piste terminée arrête le MediaRecorder ; `couper()` pose ensuite `r.onstop` et appelle `r.stop()` sur un enregistreur déjà inactif : l'événement ne vient jamais, `await fin` ne finit pas, `session` reste occupée. Reproduit (t2.js piste) en arrêtant la piste : chrono de 0:05 à 0:08, puis toujours bloqué 8 s après l'arrêt et après un nouvel appui (`vol: true`). L'audio des premières secondes reste au coffre et n'est proposé qu'à la relance.
- Correctif proposé : dans `couper()`, si `r.state === "inactive"`, rendre tout de suite ce qui est enregistré (et délai de secours de 2 s) ; écouter `ended` pour arrêter proprement et transcrire ce qui existe ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 97 % sur le blocage si la piste se termine ; sur iPhone (appel, AirPods), à mesurer sur appareil : iOS peut seulement rendre la piste muette (bugs WebKit 213853, micro non rendu après un appel), alors le chrono tourne sur du silence sans blocage.

## WEB-03 « Remettre » un mot douteux écrase la dictée précédente dans l'Historique
- Type : bug
- Gravité : haute (perte de texte)
- Où : js/app.js:768 et 779 (ordre), 892, 902, 917
- Ce que Fabien voit : dans l'Historique, la dictée d'avant est remplacée par le texte de la nouvelle ; la nouvelle garde l'ancien mot et sa vague jaune.
- Scénario : dicter A, puis B avec un passage douteux ; toucher la vague, « Remettre ».
- Preuve : `goAction` appelle `poserDoutes(doutes)`, qui prend `histDoutes = hist[0]`, AVANT `addHistory(...)` : c'est donc l'entrée A. Puis `histDoutes.t = out.value`. Reproduit (t1.js) : « Premier message. » est devenu « Je veux un clavier à pli. ». « Garder » ou une retouche du passage touche aussi la mauvaise entrée (ses doutes). Avec la synchro, l'erreur part sur les autres appareils (`h.m` mis à jour).
- Correctif proposé : appeler `addHistory` avant `poserDoutes`, ou lui passer l'entrée créée ; Effort : petit ; Risque : très faible. Les textes déjà écrasés ne reviennent pas (le brut `raw` de l'entrée est resté bon).
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 99 %

## WEB-04 Plusieurs dictées en attente : seule la dernière survit à une relance
- Type : bug
- Gravité : haute (perte de texte)
- Où : js/app.js:1382-1383, 1427, 1379 (appelé seulement au lancement)
- Ce que Fabien voit : trois dictées sans réseau, « Dictée conservée » trois fois ; à la relance une seule est proposée, les autres ont disparu. Et le simple contact avec le micro efface le bandeau « Renvoyer », qui ne revient qu'à la relance.
- Scénario : mode avion, dicter 3 fois, fermer, rouvrir.
- Preuve : `restes.slice(1).forEach(x => coffre.oublier(x.id))`. Reproduit (t2.js plusieurs) : coffre 3 → 1 après relance ; bandeau vide dès le `pointerdown` (`prechauffer` → `setStatus("")`). Avec « Écouter à l'ouverture », le bandeau est effacé au bout de 0,5 s, avant qu'on puisse le toucher (t3.js).
- Correctif proposé : ne rien effacer au lancement ; bandeau durable (« 3 dictées en attente ») qui renvoie de la plus ancienne à la plus récente et revient après chaque prise ; Effort : moyen ; Risque : faible
- Visible à l'écran (aperçu à montrer) : oui
- Confiance : 98 %

## WEB-05 Première dictée ratée puis renvoyée après relance : effacée
- Type : bug
- Gravité : haute mais rare (nouvel utilisateur, ou appli où aucune dictée n'est encore passée)
- Où : js/app.js:757 et 1775, avec 1362-1366
- Ce que Fabien voit : « Renvoyer », puis plus rien : ni texte, ni erreur, ni dictée gardée.
- Scénario : appli neuve ; première dictée en échec ; relancer ; « Renvoyer ».
- Preuve : sans brouillon, l'appli démarre avec `isExample = true` ; `goAction` commence par `if (isExample) { leaveExample(); … return; }`, qui vide la transcription, alors que le coffre vient d'être vidé. Reproduit (t2.js premier) : coffre 0, historique 0, Claude jamais appelé.
- Correctif proposé : `leaveExample()` au clic sur « Renvoyer » (ou dans `finir` avant `ajouterDictee`) ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 99 %

## WEB-06 Restaurer une sauvegarde avec la synchro active efface des textes partout, ou ne restaure rien
- Type : bug
- Gravité : haute (perte de données)
- Où : js/app.js:1691-1696 (synchroBase et synchroTraces pas remises à zéro), 1599 ; js/synchro.js:52-61, 82
- Ce que Fabien voit : (a) il restaure une sauvegarde d'il y a 10 jours : tout ce qui a été dicté depuis disparaît aussi de l'autre appareil ; (b) il efface l'historique par erreur puis restaure : les textes reviennent, puis disparaissent à la synchro suivante (2,5 s après le redémarrage).
- Scénario : synchro activée ; Sauvegarde et données › Restaurer.
- Preuve : ce qui manque dans la sauvegarde mais figure dans `synchroBase` est pris pour une suppression volontaire ; ce qui a une trace de suppression plus récente que sa date est retiré. Vérifié avec les vraies fonctions (sync.mjs) : cas (a) il ne reste que `a` sur `a, b, c` ; cas (b) liste vide. Même mécanique pour le dictionnaire et le style.
- Correctif proposé : à la restauration, remettre `synchroBase` à `null` (l'union garde alors tout), et dater les entrées restaurées (`m` ou `t` = maintenant) pour qu'elles passent devant les traces ; Effort : petit ; Risque : moyen (décider si « remplacer » vaut pour cet appareil ou pour tous ; je conseille l'union)
- Visible à l'écran (aperçu à montrer) : non (au plus une phrase à ajuster)
- Confiance : 93 % (logique vérifiée, pas le parcours complet avec le relais)

## WEB-07 Après « Remettre » ou « Revenir à la dictée », le presse-papiers garde l'ancienne version
- Type : bug
- Gravité : moyenne
- Où : js/app.js:918, 791, 814
- Ce que Fabien voit : le mot est corrigé à l'écran, mais c'est l'ancien qui se colle dans WhatsApp.
- Scénario : écriture directe (texte copié tout seul) ; toucher la vague ; « Remettre » ; coller.
- Preuve : `if (settings.copy) copyText(...)` alors que `copy` vaut `false` par défaut et que l'écriture directe copie sans ce réglage. Reproduit (t1.js) : écran « à pli », presse-papiers « appli ». « Revenir à la dictée » et ↶ ne recopient jamais (lu dans le code).
- Correctif proposé : `if (settings.copy || isDirect()) copyText(…)` aux trois endroits ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 98 %

## WEB-08 Copie automatique refusée : aucun signe
- Type : bug
- Gravité : moyenne (haute si c'est fréquent sur l'iPhone)
- Où : js/app.js:824 (`if (silent) return;`)
- Ce que Fabien voit : le texte arrive, il va coller ailleurs, et c'est une vieille copie qui sort. Pas de « Copié », mais rien ne le dit.
- Scénario : arrêter la dictée, attendre plusieurs secondes le texte, ou quitter l'appli avant la fin.
- Preuve : la copie a lieu après la transcription et Claude, donc loin du dernier toucher. WebKit exige un geste récent (bugs 222262 et 244812 : NotAllowedError après un appel asynchrone). Copie refusée simulée (t2.js horsEcran) : aucun message.
- Correctif proposé : dans l'appli iPhone et Android, copier par le plugin natif, sans contrainte de geste ; ailleurs, afficher « Touche Copier » en cas de refus ; Effort : petit/moyen ; Risque : faible (sur iPhone, noter la copie comme « la nôtre », comme `copier()` dans Session.swift)
- Visible à l'écran (aperçu à montrer) : non en natif
- Confiance : 100 % sur le silence, 50 % sur la fréquence du refus : à mesurer sur appareil

## WEB-09 Dictée jugée vide par Claude : « Copié », mais le presse-papiers est vidé
- Type : bug
- Gravité : moyenne
- Où : js/app.js:766-781, 831
- Ce que Fabien voit : après un « hum » ou un bruit, « Copié » s'affiche, le presse-papiers est vide, l'ancien texte a disparu de l'écran et une carte vide apparaît dans l'Historique.
- Scénario : dictée sans contenu ; Claude renvoie une chaîne vide, comme le demande le prompt (ligne 385).
- Preuve : `goAction` ne teste pas `res` vide. Reproduit (t1.js) : toast « Copié », presse-papiers `""`, entrée `{t:""}`.
- Correctif proposé : si `!res.trim()`, garder l'ancien texte, afficher « Aucune parole détectée. », ne rien copier ni ranger ni compter ; Effort : petit ; Risque : faible (au-delà de quelques mots bruts, proposer plutôt la reprise de WEB-01)
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 98 %

## WEB-10 Retoucher le résultat d'une Demande apprend un mauvais exemple de style
- Type : bug
- Gravité : moyenne
- Où : js/app.js:673-679, 356
- Ce que Fabien voit : peu à peu, des dictées traitées comme des ordres ou traduites sans raison.
- Scénario : Demande « traduis en anglais… », puis corriger un mot du résultat.
- Preuve : `lastRaw = demande` et `learnFromEdit` ne teste pas `viaDemande`. Reproduit (t1.js) : `pt-style` contient `{raw:"traduis en anglais bonjour", out:"Hello my friend."}`. Cet exemple part ensuite dans chaque dictée comme « ce qu'elle a dicté → la version gardée », à l'opposé de la règle n° 1. L'effet réel sur les sorties de Claude n'a pas été mesuré.
- Correctif proposé : si `viaDemande`, apprendre les mots du dictionnaire mais pas le style (idem pour un texte de mode « demande » rouvert depuis l'Historique) ; Effort : petit ; Risque : nul. Un exemple déjà pollué se retire avec « Réinitialiser le style ».
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 97 % sur l'enregistrement, 50 % sur un effet visible

## WEB-11 Rouvrir un vieux texte remet son ancien « En réponse à » pour les dictées suivantes
- Type : bug
- Gravité : moyenne
- Où : js/app.js:860
- Ce que Fabien voit : après avoir rouvert un texte d'hier, sa nouvelle dictée reprend des noms ou le ton du mail d'hier ; le message collé juste avant a disparu du champ.
- Scénario : coller le mail de Marie, ouvrir un texte de l'Historique qui répondait à Paul, dicter.
- Preuve : `ctx.value = h.ctx || ""` écrase le champ. Reproduit (t2.js histoCtx) : Claude reçoit `<contexte>Vieux mail de Paul</contexte>`.
- Correctif proposé : ne pas toucher au champ à la réouverture, ou proposer « Remettre » ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 %

## WEB-12 Micro resté allumé après la dictée si l'autorisation tarde
- Type : bug
- Gravité : moyenne (point orange, batterie)
- Où : js/app.js:1432 (`demarrageClique` partagé entre deux démarrages) ; js/ia.js:107-128
- Ce que Fabien voit : première autorisation du micro : son premier appui ne fait rien, il appuie de nouveau, et l'indicateur du micro reste allumé après la dictée jusqu'à la fermeture de l'appli.
- Scénario : l'ouverture du micro prend plus de 1,5 s (question d'autorisation, Bluetooth), l'appui est perdu, second appui.
- Preuve : le minuteur du premier démarrage lit `demarrageClique`, remis à vrai par le second appui, donc `annuler()` n'est pas appelé ; `flux` et `garde` sont écrasés. Reproduit (t2.js delai, ouverture retardée de 2,5 s) : après l'arrêt, pistes `["live","ended"]`.
- Correctif proposé : un jeton par démarrage ; dans `demarrer()`, fermer le flux obtenu si un autre démarrage l'a remplacé ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 95 % (fréquence réelle à mesurer sur appareil)

## WEB-13 Micro refusé depuis un autre onglet : le message reste caché
- Type : bug
- Gravité : basse
- Où : js/app.js:1271, 1399-1403, 1161
- Ce que Fabien voit : depuis Historique ou Réglages, le bouton part et revient, sans explication. Dans l'appli iPhone, le texte parle en plus des « réglages de Safari ».
- Scénario : micro non autorisé, onglet Historique, toucher le micro.
- Preuve : le passage à l'onglet Texte n'a lieu qu'à la fin de l'ouverture du voile, qui ne s'ouvre pas. Reproduit avec un échec du micro (t2.js refus) : message rempli, `visible: false`, toujours sur Historique.
- Correctif proposé : `go("dicter")` en cas d'échec si `ongletApres` ; texte « Réglages › PerfecType › Micro » en natif ; Effort : petit ; Risque : nul
- Visible à l'écran (aperçu à montrer) : oui (texte seulement)
- Confiance : 95 %

## WEB-14 Une Demande perd sa nature dans deux cas
- Type : bug
- Gravité : basse
- Où : js/app.js:1282 et 1384 (`demande` pas rangé au coffre) ; 1233-1247 et 1416 (dictée du navigateur)
- Ce que Fabien voit : « écris un mail à Paul » ressort comme une phrase dictée au lieu du mail.
- Scénario : (a) Demande ratée, relance, « Renvoyer » ; (b) appui long dans la version Safari.
- Preuve : reproduit dans les deux cas (t2.js demandeRelance, t4.js) : Claude reçoit le prompt « moteur de mise au propre » au lieu de celui de la Demande.
- Correctif proposé : ranger `demande` au coffre et le relire ; dans `onFin` du navigateur, appeler `demandeAction` si l'appui était long ; Effort : petit ; Risque : faible
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 97 %

## WEB-15 Un texte retouché à la main n'est pas gardé dans l'Historique
- Type : ergonomie
- Gravité : moyenne
- Où : js/app.js:581-582, 673 (aucune mise à jour de `hist`)
- Ce que Fabien voit : il corrige son texte, dicte autre chose ou ferme l'appli ; l'Historique ne contient que la version d'avant correction.
- Scénario : dicter, corriger dans « Texte peaufiné », ouvrir l'Historique.
- Preuve : reproduit (t4.js) : texte à l'écran « Texte retouché à la main. », Historique toujours « Texte propre. ». La retouche survit comme exemple de style (12 au plus) et par ↶ jusqu'à la fermeture.
- Correctif proposé : à la sortie du champ, mettre à jour l'entrée affichée (`t`, `m`), la même référence que WEB-03 ; Effort : petit ; Risque : faible (à faire après WEB-03)
- Visible à l'écran (aperçu à montrer) : non
- Confiance : 96 %

## Non couvert
- Rien n'a été essayé sur iPhone, Android ou Windows : appel, Siri, AirPods, passage en arrière-plan pendant l'écoute ou pendant Claude, refus réel de la copie.
- sw.js relu, sans essai de mise à jour ni hors ligne ; il ne sert que dans Safari. Quota du localStorage : estimé loin de la limite, non testé (`S.set` avale l'erreur sans rien dire).
- Synchro : seulement la fusion en lien avec la restauration, pas les échanges avec le relais.
