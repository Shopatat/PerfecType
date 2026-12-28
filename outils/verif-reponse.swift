// Vérifie IA.lireReponse (appli-ios/ios/App/App/IA.swift) : mêmes résultats que lireReponse() de js/app.js et qu'en Java.
// Claude écrit parfois un brouillon, « Hmm… », puis la bonne version : seule la dernière balise fermée est livrée (28/12).
// swiftc -parse-as-library appli-ios/ios/App/App/IA.swift outils/verif-reponse.swift -o verif && ./verif
import Foundation

@main
struct VerifReponse {
    static func main() {
        let cas: [(String, (String, String?, String)?)] = [
            ("La réunion est reportée à jeudi. Hmm, « cinédié » : sine die. La réunion est reportée sine die.", nil),
            ("<texte>Bonjour.</texte>", ("texte", nil, "Bonjour.")),
            ("<texte>On a loué une jeep.</texte>\nHmm, « jeep » n'a pas de sens.\n<texte>On a loué un gîte.</texte>", ("texte", nil, "On a loué un gîte.")),
            ("<texte>On a loué une jeep. Hmm, non. <texte>On a loué un gîte.</texte>", ("texte", nil, "On a loué un gîte.")),
            ("Je traduis en anglais. <remplace>See you tomorrow.</remplace> Voilà.", ("remplace", nil, "See you tomorrow.")),
            ("<texte>Le début\nd'un texte cou", ("texte", nil, "Le début\nd'un texte cou")),
            ("<texte>Fini.</texte> Correction : <texte>Fi", ("texte", nil, "Fini.")),
            ("<texte></texte>", ("texte", nil, "")),
            ("<consigne titre=\"Mail patron\">Écrire un mail poli.</consigne>", ("consigne", "Mail patron", "Écrire un mail poli.")),
            ("<remplace>A</remplace>\n<texte>B 😀 é</texte>", ("texte", nil, "B 😀 é")),
        ]
        var rates = 0
        for (s, attendu) in cas {
            let r = IA.lireReponse(s)
            if r?.balise != attendu?.0 || r?.titre != attendu?.1 || r?.texte != attendu?.2 { rates += 1; print("RATÉ : \(s) → \(String(describing: r))") }
        }
        print(rates == 0 ? "Réponses : tout est juste." : "\(rates) cas ratés.")
        exit(rates == 0 ? 0 : 1)
    }
}
