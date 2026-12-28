# Avancement

## 28/12/2026 — v57 / PC 0.3.6 : relecture de cohérence
- Un message dicté est sorti « même si j'ai pas trop broyé » au lieu de « même si j'y crois pas trop ». Claude relit maintenant chaque phrase et répare aussi un bout de phrase entier mal entendu, en dictée comme en Demande.
- Mesuré sur 41 phrases d'essai, 3 fois chacune : passages réparés 71 sur 84 avant, 83 sur 84 après ; environ 1 s de plus sur un message court.
- Claude ne pense plus tout haut dans le texte livré (« Hmm… », « Correction : … »), ce qui arrivait parfois sur un passage mal entendu.

## 24/12/2026 — Android : clavier réparé (lot 1 de la grande passe)
- Le clavier ne plante plus quand le champ contient déjà du texte, ni à la deuxième dictée d'affilée.
- L'écran reste allumé pendant une longue dictée.
- Demande sur une sélection : elle n'est plus effacée quand la réponse s'ajoute, ni écrasée si on en a changé entre-temps.
- Pas de dictée dans un mot de passe ; le contenu des champs privés n'est plus lu.
- « Plus tard » sur une mise à jour laisse tranquille 24 h, et c'est toujours la dernière version qui est proposée.

## 16/12/2026 — v53 / PC 0.3.4 : mieux interpréter selon le contexte
- Voxtral reçoit, en plus du dictionnaire, les noms, sigles et adresses du texte autour (déjà écrit, « En réponse à », dictée précédente, Mes infos) et la dernière phrase avant le curseur : les noms sont mieux entendus dès la transcription.
- Claude voit la dictée faite juste avant au même endroit (moins de 15 min) : mêmes noms, même ton d'un message à l'autre.
- Adresses mail, sites, épellations (« L-H-E-R-M-I-T-T-E », « Laure avec un e ») et émojis dictés sont écrits comme il faut.
- Dans Claude, ChatGPT…, une réponse dans la discussion reste naturelle ; le prompt structuré est gardé pour une nouvelle demande.
- Banc d'essai du lissage (outils/banc) : chaque changement de prompt est mesuré contre le précédent avant envoi.

## 15/12/2026 — v52 / PC 0.3.3 : Voxtral seul
- La transcription passe uniquement par Voxtral (Mistral), sur iPhone (appli et clavier), Android et PC. Plus du tout de Groq, plus de secours.
- Réglages › Clés API et modèles : une seule clé de transcription (Mistral) ; le choix du service, l'interrupteur « en secours » et le banc d'essai disparaissent.
- Le relais des proches ne transmet plus qu'à Claude et Mistral.

## 12/12/2026 — v50 : PerfecType sur Android (Fairphone 5)
- Appli Android (même appli que sur iPhone, coque Capacitor) avec son clavier PerfecType : appui simple pour dicter, maintenu pour demander, formes, voile violet ou nuit-turquoise, sons, retour haptique, dictée gardée si le réseau coupe.
- Sur Android, le clavier écoute lui-même : pas d'aller-retour par l'appli comme sur iPhone. Il sait dans quelle appli on écrit (forme Auto).
- Installation sans Play Store : un fichier à télécharger depuis GitHub (lien fixe). Ensuite les mises à jour se proposent toutes seules dans l'appli.
- Réglages › Clavier (sur Android seulement) pour activer puis choisir le clavier. Code d'invitation dans Clés API et modèles, comme sur PC.

## 01/12/2026 — v29 : clavier façon Typeless
- Le clavier passe par l'appli une seconde seulement, puis revient tout seul dans l'appli d'où tu dictes. Ensuite, pendant une heure, tout se fait dans le clavier.
- Le micro (point orange) ne s'allume que pendant l'enregistrement.
- Nouveau look : grand micro rond, PerfecType en haut, bouton de forme (Auto, Email, Message, Notes…) qui reprend les formes de l'appli, touches rondes (globe, effacer, Demande en un appui, espace, retour).
- Le texte est aussi copié au presse-papiers, au cas où.

## 30/11/2026 — v28 : clavier PerfecType
- Clavier iPhone PerfecType, dans l'esprit de l'appli : fond lilas (violet nuit en sombre), un micro violet qui respire, espace, effacer, retour, globe. Appui simple : dicter. Appui maintenu (anneau turquoise) : demander.
- Façon Typeless : la première fois, le clavier ouvre l'appli, qui se met à écouter (écran violet « Reviens à ton appli, je continue d'écouter »). Ensuite, pendant 10 minutes après la dernière dictée, tout se fait depuis le clavier : la vague violette l'envahit, avec le chrono et « J'écoute… », puis le texte peaufiné s'écrit tout seul.
- Il faut autoriser l'accès complet au clavier (Réglages › PerfecType › Claviers). Le point orange du micro reste allumé pendant la session.

## 30/11/2026 — Appli iPhone
- PerfecType emballée dans une vraie appli iPhone (Capacitor), compilée automatiquement sur un Mac de GitHub. Pour l'instant non signée : le fichier .ipa se télécharge dans Actions.

## 21/11/2026 — v27
- Bouton micro plus grand (66 px, barre de 78 px) avec un halo violet qui respire doucement au repos, pour mieux le viser et attirer l'œil.

## 21/11/2026 — v26
- Écran Texte épuré : plus d'onglets Traduire / Modifier / Demander ni de bulles (Plus court, Plus pro…), l'appui long sur le micro (mode Demande) fait tout ça. Langues de traduction retirées des Réglages. Compteurs sous le résultat (mots, tics, secondes) retirés : il reste Copier et Retour.

## 21/11/2026 — v25
- Mode « Demande ce que tu veux » : appui long (0,65 s, anneau turquoise qui se remplit) sur le micro, voile nuit bleutée → turquoise, étincelle au centre. Claude décide : transformer le texte affiché, créer quelque chose de toutes pièces, ou garder une consigne pour la prochaine dictée (pastille au-dessus de la barre, un appui l'annule). L'appui court ne change pas.

## 21/11/2026 — v24
- Tour d'horizon : onglets et micro centrés au pixel dans la barre (la ligne de la grille grandissait à la taille du micro et poussait tout de 3 px vers le bas ; barre à 70 px), fondu sous la barre plus net, repère du jour de l'activité en violet au lieu de noir, « English » → « Anglais ».

## 21/11/2026 — v23
- Bandeau du haut fixe, couleur du fond (plus de bande violette pleine) : le contenu défile dessous avec un léger fondu, façon Typeless.
- Barre d'onglets plus large et translucide façon verre, contenu flouté et estompé dessous. Bouton micro centré dans la barre, surélevé par son ombre.

## 21/11/2026 — v22
- Barre d'onglets coupée en bas (v21) : l'`overflow:hidden` de `html, body` rognait l'affichage à la hauteur trop courte qu'iOS donne au lancement. Retiré ; `html, body` prennent la hauteur de l'écran (`--he`).

## 20/11/2026 — v21
- La v20 laissait la barre d'onglets beaucoup trop haut sur iPhone : iOS donne au lancement une hauteur de page trop courte, et sans défilement de page plus rien ne la corrigeait. La page, la barre, le voile et la présentation prennent maintenant la hauteur de l'écran lui-même (`--he`, posée dans `index.html` en plein écran iOS).

## 20/11/2026 — v20
- Barre d'onglets à sa place dès le lancement : la page ne défile plus, c'est le contenu (`.app`, posé sur tout l'écran) qui défile. iOS en plein écran décalait parfois le défilement de la page au démarrage (barre trop haut jusqu'au premier geste).

## 20/11/2026 — v19
- Forme « Auto » par défaut, façon Typeless : Claude devine la mise en forme d'après la dictée (mail, liste, notes, prompt IA, message), applique une consigne glissée n'importe où (« au fait, c'est un mail ») en la retirant, et reste en Naturel (ex-« Partout ») si c'est court ou flou. Les anciens réglages sur « Partout » passent en Auto une fois.
- Interface plus pro : ton neutre sans tutoiement ni explications partout, encadré « Ce que la page ne peut pas faire » retiré. Clés API et modèle dans une sous-page « Clés API et modèles », sauvegarde et données dans une autre.

## 20/11/2026 — v18
- Retour sans flash : l'animation de fermeture laissait le disque à zéro pendant son petit délai de départ, la page apparaissait un instant (`fill: "both"`). Le disque a aussi exactement le même dégradé que le fond plein écran (`circle closest-side`), donc plus de saut de couleur.
- Ouverture stable : la page reste cachée (fond seul) tant que le script ne l'a pas mise en place, plus de fondu d'entrée au lancement, `body` démarre en `direct repos`. Le SDK Claude se charge après le lancement (import dynamique), plus pendant.

## 20/11/2026 — v17
- Animation du micro en un seul geste, façon iOS : le micro s'allume dès que le doigt touche le bouton (encore immobile), la vague part pendant que le bouton monte, courbes à ressort (`linear()` calculé d'un vrai ressort amorti, repli cubic-bezier). Au retour, le bouton redescend pendant que le violet se rétracte, avec rebond. Plus de pause au centre.

## 20/11/2026 — v16
- Animation du micro fluide sur iPhone : le micro s'allume une fois le bouton posé au centre (anneau qui respire pendant l'attente), le violet se referme dès le toucher d'arrêt, le bouton respire le temps que l'enregistrement se termine puis redescend ; le micro n'est vraiment coupé qu'après (1,3 s). Les barres de la vague ne bougent qu'une fois l'écran couvert.
- Cercle parfait : le bouton qui vole est un disque neuf découpé en cercle (la copie du bouton gardait un coin carré une fois agrandie).
- Mesuré avec un processeur ralenti 6× : plus d'image lente au départ (2 à-coups de 75 à 120 ms avant).

## 20/11/2026 — v15
- Un seul micro, au centre de la barre du bas, sur tous les onglets (l'onglet Dicter devient « Texte »). Au toucher, il monte au centre en grossissant et la vague part de lui ; à l'arrêt, le violet se rétracte dans le bouton qui redescend avec un rebond. Roue autour du micro pendant le travail (toucher = annuler). Le gros micro de la page a disparu.
- Réglage « Écouter dès l'ouverture » (Comportement) : au lancement, et au retour après plus de 2 min ailleurs. L'adresse `?dicter` fait pareil une fois.
- Mesuré sur Chromium : 60 images/s, aucune image lente pendant l'envol et le retour.

## 20/11/2026 — v14
- Écran d'écoute allégé : plus de « Sauvegarde dans un instant » ni de compteur de morceaux. Restent le micro, les barres, le chrono, « J'écoute… » et « Touche n'importe où pour arrêter ». La sauvegarde et le découpage continuent en fond.

## 19/11/2026 — v13
- « Voir le brut » retiré en écriture directe : on ne voit que le texte final, c'est plus magique (demande de Fabien). Le brut reste en mode classique (Écriture directe désactivée).

## 19/11/2026 — v12
- Pendant le travail, le message change : un verbe tiré au hasard (Je cisèle…, Je polis…, J'éclaircis…, Je fais briller…) qui se renouvelle toutes les 2 s en fondu. Pareil pendant la transcription (Je déchiffre…, Je mets en mots…). Idée de Fabien.

## 19/11/2026 — v11
- « Propre » devient « peaufiné » dans l'interface (Texte peaufiné, bouton Peaufiner, « Je peaufine… »), à la demande de Fabien : le texte n'est pas forcément raccourci, il peut aussi être développé.

## 19/11/2026 — v10
- Interface épurée : plus de police à chasse fixe ni de petites majuscules espacées, tous les titres d'encadrés dans la police arrondie. Retirés : l'explication sous les modes, le titre au-dessus du micro, la pastille « Exemple », « ou barre d'espace ».

## 19/11/2026 — v9
- Tout le fuchsia et le bordeaux deviennent le violet de l'écran d'écoute, en clair et en sombre (boutons, onglets, carte Activité, graphiques, bande du haut). Fonds légèrement lilas au lieu de rosés. Validé par Fabien sur aperçu.
- Nouvelle icône « L'onde chromée » en violet : barres en métal poli, deux petits éclats. Pour la voir, il faut supprimer et réajouter l'icône : exporter une sauvegarde avant, la restaurer après.

## 19/11/2026 — v8
- Mode sombre pour l'écoute : même violet, plus profond et plus doux (lueur et bouton atténués). Suit le réglage Apparence (Auto / Clair / Sombre).

## 19/11/2026 — v7
- Sauvegarde dans Réglages : exporter un fichier (réglages, dictionnaire, style, historique, activité, clés en option) et le restaurer. Né de la réinstallation de la v6 qui a effacé les données de Fabien.
- Vague plus fluide : le disque fait 240 px et il est agrandi par transform (Web Animations), puis un fond plein écran au même dégradé prend le relais en fondu. Plus de changement de theme-color pendant l'animation, lueur seulement sur le fond.

## 19/11/2026 — v6
- Le violet monte maintenant jusqu'en haut, autour de la Dynamic Island (barre d'état « black-translucent »). Au repos, une bande bordeaux → fuchsia derrière l'heure et le réseau (blancs) ; en sombre, la couleur du fond. Il faut réinstaller l'appli sur l'écran d'accueil pour que l'iPhone prenne ce réglage.

## 19/11/2026 — v5
- Écoute plein écran (idée de Fabien) : au départ, une vague violette part du micro et couvre tout l'écran ; pendant l'enregistrement, gros chrono, barres de niveau, état de la sauvegarde ; un appui n'importe où arrête, et la vague se rétracte vers le micro. Animation en `transform` seulement (fluide), barre d'état de l'iPhone passée en violet, version simple si « réduire les animations » est activé.

## 19/11/2026 — v4
- Pendant l'écoute : barres qui suivent vraiment le micro, chrono, « J'écoute » ou « je n'entends rien », « Tout est sauvegardé sur ton téléphone » et le nombre de morceaux déjà transcrits.
- Sauvegarde continue : toutes les 4 s, ce qui a été dit part au coffre du téléphone, même au milieu d'un morceau. Si l'appli est fermée en pleine dictée, la dictée revient avec « Renvoyer ».
- Numéro de version en bas des Réglages (rubrique Données). Service worker en « réseau d'abord » : la dernière version est prise dès qu'il y a du réseau.

## 19/11/2026 — v3
- Fabien perdait ses longues dictées avec « Pas de connexion à Groq ». Maintenant : morceaux d'environ une minute envoyés pendant qu'il parle, 3 essais chacun, dictée gardée sur le téléphone tant qu'elle n'est pas transcrite, bouton « Renvoyer ma dictée » (aussi à la réouverture), écran gardé allumé.
- Messages d'erreur précis : réseau coupé pendant l'envoi (avec la taille), plus de réseau, délai dépassé, clé refusée, quota atteint (avec le détail de Groq), morceau trop gros.
- Testé sur Chromium avec une coupure réseau simulée, Groq en panne, rechargement de la page puis renvoi. Pas encore sur le vrai iPhone.

## 18/11/2026 — v2
- Écriture directe façon Typeless, par défaut : on parle, on rappuie, le texte final arrive d'un coup et part dans le presse-papiers. Pas de texte pendant l'enregistrement ni d'aperçu. « Voir le brut » pour la dictée mot pour mot. Interrupteur dans Réglages → Comportement.

## 18/11/2026 — v1
- Portage de l'artefact Parole Propre (V4) en appli web installable : mêmes onglets, modes, destinations, dictionnaire, style, historique, activité.
- Claude appelé avec la clé de Fabien via le SDK officiel (streaming), modèle réglable.
- Vrai micro dans l'appli : enregistrement puis Whisper (Groq ou OpenAI) ; dictée du navigateur sans clé.
- Nouveau prompt de réécriture, tiré de l'analyse de Typeless : ne jamais répondre à la dictée, reprises, listes, chiffres, destination, dictionnaire imposé, exemples brut → final.
- Champ « Tu réponds à… » en mode Dicter (contexte pour le ton et les noms).
- Garde-fou : si le texte fond ou gonfle, bouton pour reprendre la dictée brute.
- Testé sur Chromium (iPhone simulé) avec des API simulées : nettoyage, enregistrement + transcription, clé refusée. Pas encore essayé sur le vrai iPhone.
