// Vérifie que IA.termes et IA.dernierePhrase (appli-ios/ios/App/App/IA.swift) donnent la même chose que termes() et
// dernierePhrase() de js/app.js (contexte donné à Voxtral, v53). Mêmes cas qu'avec la version JS et Java.
// swiftc -parse-as-library appli-ios/ios/App/App/IA.swift outils/verif-termes.swift -o verif && ./verif
import Foundation

@main
struct VerifTermes {
    static func main() {
        let ex = [
            "Salut Paul, je t'envoie le dossier Martin demain. On se voit chez Jean Dupont avec la SNCF et l'iPhone 17. Mon mail : fabien.x@gmail.com.",
            "Bonjour Madame Leroy,\n\nSuite à notre échange avec Orange Business, je vous confirme le RDV.",
            "Nom : Fabien Truc\nAdresse : 12 rue des Lilas, Lyon\nCompagne : Adeline",
        ]
        let attendus: [([String], String)] = [
            (["fabien.x@gmail.com", "iPhone", "SNCF", "Jean Dupont", "Martin", "Paul"], "Mon mail : fabien.x@gmail.com."),
            (["RDV", "Orange Business", "Madame Leroy"], "Suite à notre échange avec Orange Business, je vous confirme le RDV."),
            (["Lyon", "Lilas", "Truc"], "Compagne : Adeline"),
        ]
        var rates = 0
        for (i, e) in ex.enumerated() {
            let t = IA.termes(e), p = IA.dernierePhrase(e)
            if t != attendus[i].0 { rates += 1; print("RATÉ termes \(i) : \(t), attendu \(attendus[i].0)") }
            if p != attendus[i].1 { rates += 1; print("RATÉ phrase \(i) : \(p), attendu \(attendus[i].1)") }
        }
        let tous = IA.termes(ex[2], tous: true)
        if tous != ["Adeline", "Lyon", "Lilas", "Fabien Truc"] { rates += 1; print("RATÉ tous : \(tous)") }
        print(rates == 0 ? "Termes : tout est juste." : "\(rates) cas ratés.")
        exit(rates == 0 ? 0 : 1)
    }
}
