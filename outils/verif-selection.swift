// Vérifie SelectionLue (appli-ios/ios/App/App/Partage.swift) sur le cas réel du 18/12 : sélection de 4 paragraphes
// dans Messages, iOS n'en donnait au clavier que la première et la dernière phrase.
// swiftc -parse-as-library appli-ios/ios/App/App/Partage.swift outils/verif-selection.swift -o verif && ./verif
import Foundation

@main
struct VerifSelection {
    static func main() {
        let complet = """
        Au fait, j'ai un service à te demander, désolé d'avance mais j'étais censé envoyer deux colis, que j'ai laissé à la maison à côté du sapin. Mais bien sûr j'ai pas pu le faire parce que je suis pas là une semaine, donc si à tout hasard en venant voir les chats tu pouvais au passage embarquer les colis et déposer à la poste au plus tard mercredi tout ça ce serait cool ^^

        Tu verras, il y a un colis avec une étiquette déjà dessus, lui il peut être déjà être déposé.


        L'autre n'a pas encore d'étiquette, et c'est essentiellement lui qui m'embête: j'ai vendu aux enchères une console sur eBay mais je ne sais pas encore à qui forcément car elles se terminent dimanche vers 14h.

        À partir de ce moment là je pourrai envoyer à papa l'étiquette à coller dessus.
        """
        // Ce qu'iOS a donné au clavier (test « recopie ce texte exactement » de Fabien)
        let rogne = "Au fait, j'ai un service à te demander, désolé d'avance mais j'étais censé envoyer deux colis, que j'ai laissé à la maison à côté du sapin.  À partir de ce moment là je pourrai envoyer à papa l'étiquette à coller dessus."
        let cas: [(String, Bool)] = [
            ("copie complète confirme la sélection rognée", SelectionLue.copieConfirme(rogne, copie: complet) == true),
            ("copie identique confirme", SelectionLue.copieConfirme(complet, copie: complet) == true),
            ("copie sans rapport refusée", SelectionLue.copieConfirme(rogne, copie: "Rien à voir, un autre texte copié hier.") == false),
            ("copie plus courte refusée", SelectionLue.copieConfirme(complet, copie: rogne) == false),
            ("copie vide refusée", SelectionLue.copieConfirme(rogne, copie: "") == false),
            ("sélection rognée = plusieurs phrases", SelectionLue.plusieursPhrases(rogne) == true),
            ("texte à paragraphes = plusieurs phrases", SelectionLue.plusieursPhrases(complet) == true),
            ("une phrase seule passe", SelectionLue.plusieursPhrases("Au fait, j'ai un service à te demander.") == false),
            ("un mot passe", SelectionLue.plusieursPhrases("mercredi") == false),
            ("« M. Dupont » n'est pas une fin de phrase en fin de texte", SelectionLue.plusieursPhrases("Bonjour M.") == false),
            ("deux phrases détectées", SelectionLue.plusieursPhrases("C'est bon ! On y va demain.") == true),
        ]
        var rates = 0
        for (nom, ok) in cas {
            print((ok ? "OK    " : "RATÉ  ") + nom)
            if !ok { rates += 1 }
        }
        if rates > 0 { print("\(rates) cas ratés"); exit(1) }
        print("Tout est bon")
    }
}
