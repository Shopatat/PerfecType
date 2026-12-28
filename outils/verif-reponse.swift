// Vérifie IA.lireReponse et IA.sansBrouillon (appli-ios/ios/App/App/IA.swift) : mêmes résultats que dans js/app.js et qu'en Java.
// Claude écrit parfois un brouillon, « Hmm… », puis la bonne version : seule la bonne version est livrée (28/12).
// Les premiers brouillons sont de vraies réponses, relevées par outils/banc/coherence.mjs ; les suivants ne doivent pas bouger.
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
        let brouillons: [(String, String, String)] = [
            ("La réunion du comité est reportée à jeudi. Hmm, \"cinédié\" : à l'oreille, « sine die » (reportée sine die) est une expression courante qui sonne exactement pareil. La réunion du comité est reportée sine die.", "la réunion du comité est reportée cinédié", "La réunion du comité est reportée sine die."),
            ("Il m'a dit qu'il viendrait dimanche, mais bon, ce n'est pas gagné. Moi, je l'ai pas trop sentu. Correction : je ne veux pas inventer. Voici le texte final : Il m'a dit qu'il viendrait dimanche, mais bon, c'est pas gagné. Moi, je ne le sens pas trop.", "il m'a dit qu'il viendrait dimanche moi je l'ai pas trop le sang", "Il m'a dit qu'il viendrait dimanche, mais bon, c'est pas gagné. Moi, je ne le sens pas trop."),
            ("Cet été, on a loué une jeep en Bretagne. Hmm, \"jeep\" avec trois chambres n'a pas de sens : c'est une maison. Cet été, on a loué une maison en Bretagne. Je corrige : le doute ne doit entourer que le mot concerné. Cet été, on a loué une <doute entendu=\"jeep\">maison</doute> en Bretagne.", "cet été on a loué un jeep en bretagne", "Cet été, on a loué une <doute entendu=\"jeep\">maison</doute> en Bretagne."),
            ("Désolée, je n'ai pas répondu hier. Je garde le registre de la dictée : « j'ai pas répondu ». Correction : voici le texte final, sans commentaire. Désolée, j'ai pas répondu hier.", "désolée j'ai pas répondu hier", "Désolée, j'ai pas répondu hier."),
            ("J'espère que tu vas bien, même si j'ai bro Wait, let me correct that: the output must be only the text. J'espère que tu vas bien, même si j'y crois pas trop.", "j'espère que tu vas bien même si j'ai pas trop broyé", "J'espère que tu vas bien, même si j'y crois pas trop."),
            ("J’espère que ta grippe est finie. Hmm, « broyé » n'a pas de sens ici, mais je garde la meilleure hypothèse : J’espère que ta grippe est finie 😀.\nIl faut dormir. Il faut boire.", "j'espère que ta grippe est finie", "J’espère que ta grippe est finie 😀.\nIl faut dormir. Il faut boire."),
            ("Il faut que tu viennes. Attends, je corrige l'heure. Il faut que tu viennes à 15 h.", "il faut que tu viennes attends je corrige l'heure il faut que tu viennes à 15 h", "Il faut que tu viennes. Attends, je corrige l'heure. Il faut que tu viennes à 15 h."),
            ("On se voit demain. Hmm, je ne sais pas trop. On se voit demain soir ?", "on se voit demain hmm je sais pas trop on se voit demain soir", "On se voit demain. Hmm, je ne sais pas trop. On se voit demain soir ?"),
            ("Il faut dormir. Il faut boire. Il faut manger.", "il faut dormir il faut boire il faut manger", "Il faut dormir. Il faut boire. Il faut manger."),
            ("Tu m'as mal entendue. Je répète.", "tu m'as mal entendu je répète", "Tu m'as mal entendue. Je répète."),
            ("Bonjour Paul, la transcription est prête. À demain.", "bonjour paul le compte rendu est prêt à demain", "Bonjour Paul, la transcription est prête. À demain."),
            ("Hmm.", "euh", "Hmm."),
            ("", "euh", ""),
        ]
        for (s, dicte, attendu) in brouillons {
            let r = IA.sansBrouillon(s, dicte: dicte)
            if r != attendu { rates += 1; print("RATÉ : \(s) → \(r)") }
        }
        print(rates == 0 ? "Réponses : tout est juste." : "\(rates) cas ratés.")
        exit(rates == 0 ? 0 : 1)
    }
}
