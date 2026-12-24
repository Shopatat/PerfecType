# Audit PerfecType : consignes communes (24/12/2026)
Dépôt : /home/user/perfectype (main = 2c8d286, version 1.55 (191)). LECTURE SEULE : ne modifie, ne commite, ne pousse rien dans le dépôt. Pour essayer, copie dans /tmp/<ton-nom>/. Aucun message à l'extérieur, aucun appel aux API payantes, aucune écriture sur GitHub, aucun sous-agent.
Lis d'abord CLAUDE.md en entier : il contient les choix tranchés par Fabien (ne propose pas de revenir dessus) et les bugs déjà corrigés.
But : trouver ce qui améliore vraiment l'appli pour Fabien : bugs réels, lenteurs/saccades/latence/batterie, ergonomie. Pas de style de code, pas de refonte, pas de théorie sans conséquence visible.
Pour chaque trouvaille, lis tout le chemin de code concerné et cherche activement ce qui la réfuterait. Si une affirmation dépend du comportement d'iOS/Android/Windows, vérifie dans une doc ou un code réel (WebSearch) ou marque-la « à mesurer sur appareil ».
Chromium + Playwright sont installés (require('playwright')) : quand c'est utile, reproduis et mesure au lieu de supposer. Pas de Mac ni de swiftc ici.
Écris au fur et à mesure (après chaque trouvaille, pas à la fin) dans ton fichier, format par trouvaille :
## <PREFIXE>-NN Titre court en français simple
- Type : bug | fluidité | latence | batterie | ergonomie
- Gravité : haute (perte de texte, blocage, plantage) | moyenne | basse
- Où : fichier:ligne
- Ce que Fabien voit : …
- Scénario : étapes précises
- Preuve : code cité, mesure ou source
- Correctif proposé : … ; Effort : petit/moyen/gros ; Risque : …
- Visible à l'écran (aperçu à montrer) : oui/non
- Confiance : %
Vise la justesse plutôt que le nombre : 15 trouvailles au maximum, les plus utiles. Réponse finale : 10 lignes maximum (titres + gravité, et ce que tu n'as pas pu couvrir).
