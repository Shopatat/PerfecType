import Foundation

/// Vérifie la file des dictées du clavier gardées jusqu'à l'arrivée de leur texte (EnAttente, dans Partage.swift).
/// swiftc -parse-as-library appli-ios/ios/App/App/Partage.swift outils/verif-attente.swift -o v && ./v
@main struct VerifAttente {
    static func main() {
        let fm = FileManager.default
        let racine = fm.temporaryDirectory.appendingPathComponent("attente-\(UUID().uuidString)")
        try? fm.createDirectory(at: racine, withIntermediateDirectories: true)
        var date = -1.0, nombre = -1, rates = 0
        EnAttente.racine = racine
        EnAttente.avis = { date = $0; nombre = $1 }
        func ok(_ n: String, _ c: Bool) { print((c ? "OK " : "KO ") + n); if !c { rates += 1 } }
        func son(_ id: String, _ n: String) { try? Data("son".utf8).write(to: EnAttente.dossier(id).appendingPathComponent(n)) }
        func dicter(_ mode: String, _ secondes: Double, morceaux: Int) -> String {
            var c = EnAttente.Contenu(id: UUID().uuidString, date: Date(timeIntervalSince1970: secondes)); c.mode = mode
            for i in 0..<morceaux { son(c.id, "m\(i)"); EnAttente.ajouterMorceau(c, fichier: "m\(i)") }
            return c.id
        }

        // Ancienne fiche unique (1.35 à 1.55), sans « appli » ni « presse »
        try? Data("son".utf8).write(to: racine.appendingPathComponent("vieux.m4a"))
        try? Data("reste".utf8).write(to: racine.appendingPathComponent("orphelin.m4a"))
        EnAttente.auLancement(ancienne: Data(#"{"mode":"dicter","contexte":"c","forme":"mail","textes":["début",null],"fichiers":[null,"vieux.m4a"]}"#.utf8))
        ok("ancienne dictée reprise", nombre == 1 && date > 0)
        let v = EnAttente.reprendre()
        ok("son audio a suivi", v?.forme == "mail" && v?.textes.first == "début" && v.flatMap { EnAttente.audio($0, 1) }.map { fm.fileExists(atPath: $0.path) } == true)
        ok("reste sans fiche effacé", !fm.fileExists(atPath: racine.appendingPathComponent("orphelin.m4a").path))
        if let v { EnAttente.oublier(v.id) }
        ok("plus rien", nombre == 0 && date == 0)

        // Deux dictées ratées : la seconde n'efface plus la première
        let a = dicter("dicter", 100, morceaux: 2); let b = dicter("demande", 200, morceaux: 1)
        ok("en cours : pas d'avis", EnAttente.nombre() == 0)
        EnAttente.noterTexte(a, 0, "bonjour")
        EnAttente.garder(b); EnAttente.garder(a)
        ok("les deux attendent", nombre == 2)
        let c = dicter("dicter", 300, morceaux: 1); EnAttente.oublier(c)
        ok("une dictée réussie ne touche pas aux autres", nombre == 2)
        let r = EnAttente.reprendre()
        ok("la plus ancienne d'abord, avec son texte", r?.id == a && r?.textes == ["bonjour", nil] && nombre == 1)
        ok("audio transcrit effacé, l'autre gardé", r.map { EnAttente.audio($0, 0) == nil && fm.fileExists(atPath: EnAttente.audio($0, 1)!.path) } == true)
        EnAttente.garder(a)
        ok("remise en attente", nombre == 2)
        EnAttente.supprimer(1)
        ok("✕ supprime celle que Réessayer prendrait", nombre == 1 && EnAttente.reprendre()?.id == b)
        EnAttente.oublier(b)
        EnAttente.noterTexte(b, 0, "trop tard")
        ok("un texte tardif ne ramène pas une dictée supprimée", EnAttente.nombre() == 0 && !fm.fileExists(atPath: racine.appendingPathComponent(b).path))

        // iOS arrête l'appli en pleine dictée : fiche écrite par un autre processus, jamais refermée
        let id = "tuee"
        son(id, "m0")
        var t = EnAttente.Contenu(id: id, date: Date()); t.textes = ["le début"]; t.fichiers = [nil]
        try? JSONEncoder().encode(t).write(to: racine.appendingPathComponent("tuee/fiche.json"))
        son("vide", "m0")
        EnAttente.auLancement(ancienne: nil)
        ok("retrouvée au lancement suivant", nombre == 1 && EnAttente.reprendre()?.textes == ["le début"])
        ok("dossier sans fiche effacé", !fm.fileExists(atPath: racine.appendingPathComponent("vide").path))
        EnAttente.oublier(id)

        for i in 0..<25 { EnAttente.garder(dicter("dicter", Double(i), morceaux: 1)) }
        ok("20 au plus, les plus récentes", nombre == 20 && EnAttente.reprendre()?.date == Date(timeIntervalSince1970: 5))
        try? fm.removeItem(at: racine)
        print(rates == 0 ? "Tout est bon" : "\(rates) raté(s)")
        exit(rates == 0 ? 0 : 1)
    }
}
