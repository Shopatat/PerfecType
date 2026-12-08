// Vérifie la détection des mots corrigés du clavier (Corrections, dans appli-ios/ios/App/App/Partage.swift) :
// mêmes cas que la version JS (correctionsEcoute dans js/app.js). Lancé par appli-ios.yml sur un Mac.
// swiftc -parse-as-library appli-ios/ios/App/App/Partage.swift outils/verif-corrections.swift -o verif && ./verif
import Foundation

@main
struct VerifCorrections {
    static func main() {
        let cas: [(String, String, [String])] = [
            ("Je teste le clavier à pli sur mon téléphone.", "Je teste le clavier appli sur mon téléphone.", ["appli"]),
            ("J'ai parlé avec clode ce matin.", "J'ai parlé avec Claude ce matin.", ["Claude"]),
            ("On se voit mardi pour le projet.", "On se voit mercredi pour le projet.", []),
            ("Je mange le pommes.", "Je mange les pommes.", []),
            ("Mon site shopa tat est en ligne.", "Mon site Shopatat est en ligne.", ["Shopatat"]),
            ("Bonjour à tous, voici le compte rendu.", "Bonjour à tous, voici le compte-rendu complet.", []),
            ("j'utilise chat GPT tous les jours", "j'utilise ChatGPT tous les jours", ["ChatGPT"]),
            ("Rendez-vous avec kevin demain.", "Rendez-vous avec Kévin demain.", ["Kévin"]),
            ("Il fait beau.", "Il fait très beau aujourd'hui.", []),
            ("Merci pour ton aide précieuse hier soir.", "Un tout autre texte sans rapport.", []),
            ("bonjour Marc, ça va ?", "Bonjour Marc, ça va ?", []),
            ("Le code est le 12 34.", "Le code est le 1234.", ["1234"]),
        ]
        var rates = 0
        for (a, b, attendu) in cas {
            let r = Corrections.ecoute(avant: a, apres: b)
            if r != attendu { rates += 1; print("RATÉ : \(a) → \(b) : \(r), attendu \(attendu)") }
        }
        // Dans le champ : du texte avant notre dictée, puis la dictée corrigée
        let champ = Corrections.dansLeChamp(ecrit: " Je teste le clavier à pli sur mon téléphone.",
                                            champ: "Coucou Paul. Je teste le clavier appli sur mon téléphone.")
        if champ != ["appli"] { rates += 1; print("RATÉ dans le champ : \(champ)") }
        let rien = Corrections.dansLeChamp(ecrit: "Je teste le clavier sur mon téléphone.", champ: "Salut. Je teste le clavier sur mon téléphone.")
        if !rien.isEmpty { rates += 1; print("RATÉ champ inchangé : \(rien)") }
        print(rates == 0 ? "Corrections : \(cas.count + 2) cas OK" : "Corrections : \(rates) cas ratés")
        exit(rates == 0 ? 0 : 1)
    }
}
