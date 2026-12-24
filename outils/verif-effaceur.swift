// Vérifie Effaceur et Rafale (appli-ios/ios/App/App/Partage.swift) avec un faux champ qui se comporte comme iOS :
// un paragraphe ou une fenêtre à la fois, retour à la ligne caché ou non, mise à jour en retard.
// swiftc -parse-as-library appli-ios/ios/App/App/Partage.swift outils/verif-effaceur.swift -o verif && ./verif
import Foundation

/// Temps simulé : pas d'attente réelle.
final class Horloge {
    var t = 0.0
    private var file: [(Double, Int, () -> Void)] = [], n = 0
    func apres(_ d: Double, _ b: @escaping () -> Void) { n += 1; file.append((t + d, n, b)) }
    func tourner() {
        while let i = file.indices.min(by: { (file[$0].0, file[$0].1) < (file[$1].0, file[$1].1) }) {
            let x = file.remove(at: i); t = x.0; x.2()
            if t > 600 { print("RATÉ : ne s'arrête jamais"); exit(1) }
        }
    }
}

final class FauxChamp: ChampTexte {
    var gauche: String, droite: String
    let h: Horloge, retard: Double, cache: Bool, fenetre: Int
    private var local: String, localApres: String, version = 0
    init(_ g: String, _ d: String = "", _ h: Horloge, retard: Double, cache: Bool, fenetre: Int) {
        gauche = g; droite = d; self.h = h; self.retard = retard; self.cache = cache; self.fenetre = fenetre
        local = ""; localApres = ""; local = vrai(); localApres = vraiApres()
    }
    /// Paragraphe du curseur ; en début de paragraphe : rien (cache) ou le retour à la ligne.
    private func vrai() -> String {
        let l = gauche.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        if l.isEmpty, !gauche.isEmpty, !cache { return "\n" }
        return String(l.suffix(fenetre))
    }
    private func vraiApres() -> String {
        let l = droite.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        if l.isEmpty, !droite.isEmpty { return "\n" }
        return String(l.prefix(fenetre))
    }
    private func rafraichir() {
        version += 1; let v = version
        h.apres(retard) { if v == self.version { self.local = self.vrai(); self.localApres = self.vraiApres() } }
    }
    var avant: String { local }
    var apres: String { localApres }
    func reculer() { if !gauche.isEmpty { gauche.removeLast() }; if !local.isEmpty { local.removeLast() }; rafraichir() }
    func remettre(_ t: String) { gauche += t; local += t; rafraichir() }
    func avancer(_ n: Int) { gauche += droite.prefix(n); droite = String(droite.dropFirst(n)); rafraichir() }
}

@main
struct VerifEffaceur {
    static func main() {
        var rates = 0
        func v(_ nom: String, _ eu: String, _ voulu: String) {
            if eu != voulu { rates += 1; print("RATÉ  \(nom)\n  eu    « \(eu) »\n  voulu « \(voulu) »") }
        }
        let long = String(repeating: "Une phrase assez longue pour dépasser la fenêtre. ", count: 30)
        for retard in [0.01, 0.2, 0.45] { for cache in [true, false] { for fenetre in [60, 490, 5000] {
            let ici = "retard \(retard) cache \(cache) fenêtre \(fenetre)"
            func champ(_ g: String, _ d: String = "") -> (FauxChamp, Effaceur, Horloge) {
                let h = Horloge(), c = FauxChamp(g, d, h, retard: retard, cache: cache, fenetre: fenetre)
                return (c, Effaceur(c) { h.apres($0, $1) }, h)
            }
            // Demande ou ↶ : le texte attendu est bien là
            for texte in ["Un mot", "Bonjour Marie,\n\nOn se voit jeudi ?\nFabien", long, "Coucou 👨‍👩‍👧\nà demain", "Fin de ligne\n"] {
                let (c, e, h) = champ("Avant la dictée. " + texte)
                var ok: Bool?
                e.verifie(texte) { ok = $0 }
                h.tourner()
                // Retour à la ligne final qu'iOS ne montre pas : on ne devine pas, rien ne bouge
                if cache, texte.hasSuffix("\n") { v("retour caché", "\(ok == true) " + c.gauche, "false Avant la dictée. " + texte); continue }
                v("remplacer \(ici)", "\(ok.map { "\($0)" } ?? "jamais") " + c.gauche, "true Avant la dictée. ")
            }
            // Le début a été retouché hors de vue : tout est remis, rien d'autre ne bouge
            for (reel, attendu) in [("Avant. Bonjour Marie,\nOn se voit jeudi.\nFabien", "Bonjour Mariette,\nOn se voit jeudi.\nFabien"),
                                    ("On se voit jeudi.\nFabien", "Bonjour,\nOn se voit jeudi.\nFabien"),
                                    ("Fabien", "Bonjour\n\nFabien"),
                                    ("Rien à voir", "Fabien")] {
                let (c, e, h) = champ(reel)
                var ok: Bool?
                e.verifie(attendu) { ok = $0 }
                h.tourner()
                v("écart \(ici)", "\(ok.map { "\($0)" } ?? "jamais") " + c.gauche, "false " + reel)
            }
            // Tout effacer, curseur à la fin ou au milieu, après une rafale de ⌫
            for (g, d) in [("Bonjour Marie,\nOn se voit jeudi matin.\nFabien", ""), ("Un seul paragraphe, un peu plus long", ""), (long + "\nFabien", ""),
                           ("Bonjour Marie,\nOn se voit", " jeudi matin.\nÀ bientôt\nFabien"), ("Ligne\n", ""), ("Deux\n\nlignes vides", "")] {
                let (c, e, h) = champ(g, d)
                var r = Rafale(), ancien: String?
                for i in 0..<14 { h.apres(Double(i) * 0.08) { if r.cran(avant: c.avant, selection: "") { c.reculer() } } }
                h.apres(1.2) { e.tout(deja: r.texte) { ancien = $0 } }
                h.tourner()
                v("tout effacer, champ vide \(ici)", c.gauche + "|" + c.droite, "|")
                if !r.incomplete { v("tout effacer, ↶ rend tout \(ici)", ancien ?? "jamais", g + d) }
            }
            // Une touche arrête « tout effacer » : ce qui est parti + ce qui reste = le texte
            let (c, e, h) = champ("Bonjour Marie,\nOn se voit jeudi matin.\nFabien")
            var parti: String?
            e.tout(deja: "") { parti = $0 }
            h.apres(0.05) { e.arreter() }
            h.tourner()
            v("arrêt \(ici)", c.gauche + (parti ?? "jamais"), "Bonjour Marie,\nOn se voit jeudi matin.\nFabien")
        } } }
        // Sélection, et appli qui ne montre jamais rien
        var r = Rafale(); _ = r.cran(avant: "Coucou ", selection: "Marie"); v("sélection courte", r.texte, "Marie")
        r = Rafale(); _ = r.cran(avant: "", selection: "Une phrase. Une autre."); v("sélection longue", "\(r.incomplete)", "true")
        r = Rafale(); let crans = (0..<5).map { _ in r.cran(avant: "", selection: "") }; v("champ muet", "\(crans.allSatisfy { $0 }) \(r.vueUneFois)", "true false")
        if rates > 0 { print("\(rates) cas ratés"); exit(1) }
        print("Effaceur : tout est bon")
    }
}
