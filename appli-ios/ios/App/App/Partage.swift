import Foundation

/// Ce que l'appli et le clavier se partagent, dans l'App Group (compilé dans les deux cibles).
///
/// Un clavier n'a pas le droit d'utiliser le micro. Façon Typeless : le clavier ouvre l'appli une fois
/// (perfectype://dicter), l'appli ouvre une « session » qui garde le micro en arrière-plan pendant
/// quelques minutes. Ensuite le clavier pilote l'écoute à distance (ordres ci-dessous), l'appli écoute,
/// transcrit, peaufine, et dépose le texte ici. Le clavier l'insère.
enum Partage {
    static let groupe = "group.fr.shopatat.perfectype"
    static let urlDicter = URL(string: "perfectype://dicter")!
    static let urlDemande = URL(string: "perfectype://demande")!
    static let urlRenvoyer = URL(string: "perfectype://renvoyer")!

    /// Dégradé de l'écoute (du centre au bord), le même dans le clavier, dans l'écran d'ouverture et dans css/style.css (--v1 à --v4).
    static func couleursVoile(demande: Bool, sombre: Bool) -> [UInt32] {
        switch (demande, sombre) {
        case (false, false): return [0xC043E6, 0x9A30D6, 0x7422B8, 0x4C1487]
        case (false, true): return [0x7E2BA6, 0x5F1F8C, 0x43166C, 0x240B40]
        case (true, false): return [0x2BC8D9, 0x2A8FC9, 0x3A4FB0, 0x2A1C6E]
        case (true, true): return [0x1C8597, 0x1D5C8E, 0x262F7A, 0x140F3D]
        }
    }

    // Notifications Darwin (traversent la frontière appli / clavier, sans contenu : on lit les clés ensuite)
    static let notifOrdre = "fr.shopatat.perfectype.ordre"   // clavier → appli
    static let notifEtat = "fr.shopatat.perfectype.etat"     // appli → clavier

    // Clavier → appli
    static let cleOrdre = "ordre"            // "dicter", "demande", "arreter", "annuler", "renvoyer", "abandonner", "supprimer"
    static let cleDateOrdre = "dateOrdre"
    static let cleContexte = "contexte"      // dicter : texte juste avant le curseur (continuité) ; demande : le texte visé (sélection…)
    static let clePresse = "presseDemande"   // Demande : texte du presse-papiers (copié par la personne, pas par nous), vide sinon
    static let cleAppli = "appliDictee"      // appli où l'on dicte (identifiant, vide si iOS ne la donne pas) : indice de forme en Auto

    // Appli → clavier
    static let cleVue = "sessionVue"         // battement de la session (s depuis 1970), toutes les secondes
    static let cleEtat = "etat"              // "repos", "ecoute", "travail", "erreur"
    static let cleDateEtat = "dateEtat"
    static let cleMode = "mode"              // "dicter" ou "demande"
    static let cleDebut = "debut"            // début de l'écoute en cours
    static let cleNiveau = "niveau"          // niveau du micro, 0…1
    static let cleMessage = "message"        // erreur, ou « Consigne gardée : … »
    static let cleTexte = "texte"            // dernier texte peaufiné
    static let cleDateTexte = "dateTexte"
    static let cleDoutes = "doutes"          // passages douteux du dernier texte (v42), montrés en jaune par le clavier
    static let clePresseNotre = "presseNotre" // changeCount du presse-papiers après notre propre copie (pour ne pas la renvoyer)
    static let cleVoileVu = "voileVu"        // le clavier montre l'écoute en ce moment (date, rafraîchie toutes les 2 s)
    static let cleRemplace = "remplace"      // le dernier texte remplace le texte visé par la Demande (sinon il s'ajoute)
    static let cleCible = "cibleDemande"     // côté clavier : le texte visé par la Demande (genre, texte, avant, effacer, date)
    static let cleInsere = "insere"          // date du texte déjà inséré (côté clavier)
    static let cleFormes = "formes"          // [[id, libellé]] des formes de l'appli (Auto, Email…), pour le clavier
    static let cleForme = "forme"            // forme choisie dans le clavier
    static let cleHoteDiag = "hoteDiag"      // diagnostic : comment le clavier a cherché l'appli hôte
    static let cleRetourDiag = "retourDiag"  // diagnostic : ce que le retour automatique a tenté
    static let cleHote = "hote"              // appli où le clavier est ouvert (identifiant), pour y revenir
    static let cleAttente = "dicteeEnAttente" // date d'une dictée ratée gardée pour « Réessayer » (0 : aucune)
    static let cleAttenteNb = "dicteesEnAttente" // combien
    static let cleJournal = "journalClavier"      // vie du clavier, sans aucun texte (voir Journal dans KeyboardViewController)
    static let cleSupprimer = "supprimerAttente" // « ✕ » touché : nombre de dictées gardées à supprimer (l'appli le fait, tout de suite ou à sa prochaine ouverture)
    static let cleFin = "finSession"         // pourquoi la dernière session s'est fermée (diagnostic)
    static let cleDateFin = "dateFinSession"
    static let cleHaptique = "haptique"      // intensité du retour haptique du clavier (v41, réglée dans l'appli ; 0 : aucun)
    static let cleSons = "sons"              // sons de début et de fin d'écoute (v41, réglé dans l'appli, oui par défaut)

    static var reglages: UserDefaults? { UserDefaults(suiteName: groupe) }

    /// L'App Group est-il vraiment là ? Sans lui, UserDefaults(suiteName:) marche quand même mais reste local :
    /// le clavier et l'appli ne se voient pas (le clavier rouvre l'appli à chaque fois, le texte n'arrive jamais).
    static var groupeActif: Bool { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupe) != nil }
    static let messageSansGroupe = "Clavier et appli pas reliés (App Group absent de ce build)"

    static func poster(_ nom: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(nom as CFString), nil, nil, true)
    }

    /// La session de l'appli tourne-t-elle (battement récent) ?
    static func sessionOuverte(_ r: UserDefaults) -> Bool {
        Date().timeIntervalSince1970 - r.double(forKey: cleVue) < 3.5
    }
}

/// Dictionnaire qui apprend tout seul (08/12, façon Typeless) : même règle que `correctionsEcoute()` dans js/app.js.
/// Un mot corrigé juste après une dictée, qui ressemble au mot mal entendu (« à pli » → « appli », « clode » → « Claude »).
/// Seulement les vraies corrections d'écoute : mots fusionnés ou coupés, nom propre, chiffres ; une reformulation ne compte pas.
/// Le clavier compare ce qu'il a écrit avec le texte du champ quand il réapparaît ; l'appli ajoute les mots au dictionnaire.
enum Corrections {
    static let cleMots = "motsAppris"   // App Group : mots appris par le clavier, en attente d'être rangés par l'appli

    private static func norm(_ w: String) -> String {
        String(w.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
    private static func sansAccent(_ w: String) -> String {
        norm(w.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")))
    }
    private static func bord(_ w: String) -> String {
        w.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }
    static func mots(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        var d = Array(0...b.count)
        if a.isEmpty { return b.count }
        for i in 1...a.count {
            var prec = d[0]; d[0] = i
            if b.isEmpty { continue }
            for j in 1...b.count {
                let t = d[j]
                d[j] = min(d[j] + 1, d[j - 1] + 1, prec + (a[i - 1] == b[j - 1] ? 0 : 1))
                prec = t
            }
        }
        return d[b.count]
    }
    /// Suite d'opérations « = », « - », « + » (plus longue sous-suite commune, comme lcsOps en JS).
    static func ops(_ A: [String], _ B: [String]) -> [(Character, String)] {
        let na = A.map(norm), nb = B.map(norm), n = A.count, m = B.count
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    dp[i][j] = !na[i].isEmpty && na[i] == nb[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        var r: [(Character, String)] = []
        var i = 0, j = 0
        while i < n && j < m {
            if !na[i].isEmpty && na[i] == nb[j] { r.append(("=", B[j])); i += 1; j += 1 }
            else if dp[i + 1][j] >= dp[i][j + 1] { r.append(("-", A[i])); i += 1 }
            else { r.append(("+", B[j])); j += 1 }
        }
        while i < n { r.append(("-", A[i])); i += 1 }
        while j < m { r.append(("+", B[j])); j += 1 }
        return r
    }
    static func ecoute(avant: String, apres: String) -> [String] {
        let A = Array(mots(avant).prefix(1200)), B = Array(mots(apres).prefix(1200))
        let o = ops(A, B)
        guard A.count >= 2, Double(o.filter { $0.0 == "=" }.count) >= Double(A.count) * 0.5 else { return [] }
        var resultat: [String] = [], moins: [String] = [], plus: [String] = [], precedent = ""
        func finir() {
            defer { moins = []; plus = [] }
            guard !moins.isEmpty, !plus.isEmpty, moins.count <= 3, plus.count <= 3 else { return }
            let a = sansAccent(moins.joined()), b = sansAccent(plus.joined())
            let mot = plus.map(bord).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            let debutPhrase = precedent.isEmpty || ".!?…:".contains(precedent.last!)
            let texte = plus.joined(separator: " ")
            let examine = debutPhrase ? String(texte.dropFirst()) : texte
            let nom = examine.unicodeScalars.contains { CharacterSet.uppercaseLetters.contains($0) }
            let chiffre = mot.unicodeScalars.contains { CharacterSet.decimalDigits.contains($0) }
            let parEcoute = moins.count != plus.count || nom || chiffre
            if mot.count >= 3, b.count >= 3, moins.joined(separator: " ") != texte, parEcoute,
               Double(distance(a, b)) <= Double(max(a.count, b.count)) * 0.45, !resultat.contains(mot) {
                resultat.append(mot)
            }
        }
        for (op, w) in o {
            if op == "=" { finir(); precedent = w }
            else if op == "-" { moins.append(w) } else { plus.append(w) }
        }
        finir()
        return resultat
    }
    /// Le clavier : ce qu'il a écrit (`ecrit`) et le texte du champ juste avant le curseur, maintenant.
    /// On compare `ecrit` aux derniers mots du champ (autant de mots, plus quelques-uns de marge, ignorés en tête).
    static func dansLeChamp(ecrit: String, champ: String) -> [String] {
        let e = mots(ecrit)
        guard e.count >= 2 else { return [] }
        let c = mots(champ).suffix(e.count + 4)
        var o = ops(e, Array(c))
        while let p = o.first, p.0 == "+" { o.removeFirst() } // mots du champ d'avant notre texte
        if o.contains(where: { $0.0 == "-" }) == false && o.contains(where: { $0.0 == "+" }) == false { return [] }
        return ecoute(avant: ecrit, apres: o.filter { $0.0 != "-" }.map { $0.1 }.joined(separator: " "))
    }
}

/// Demande sur une sélection (18/12, bug de Fabien) : pour une sélection de plusieurs phrases, iOS ne donne au clavier
/// (`selectedText`) que la première et la dernière phrase, collées. Le texte copié, lui, arrive en entier.
/// Vérifié par outils/verif-selection.swift (cas réel de Fabien).
enum SelectionLue {
    /// Espaces et retours à la ligne ramenés à une espace : iOS recolle les morceaux de la sélection avec ses propres blancs.
    static func aplatir(_ t: String) -> String {
        t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Le texte copié est-il la sélection en entier ? Même début, même fin, et au moins aussi long que ce qu'iOS montre.
    static func copieConfirme(_ selection: String, copie: String) -> Bool {
        let s = aplatir(selection), c = aplatir(copie)
        guard !s.isEmpty, !c.isEmpty, c.count >= s.count else { return false }
        if c == s { return true }
        let n = min(40, max(1, s.count / 2))
        return c.hasPrefix(String(s.prefix(n))) && c.hasSuffix(String(s.suffix(n)))
    }

    /// Plus d'une phrase (ou un retour à la ligne) : c'est là qu'iOS rogne la sélection (première et dernière phrase seulement).
    static func plusieursPhrases(_ t: String) -> Bool {
        let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.contains(where: { $0.isNewline }) { return true }
        return s.range(of: "[.!?…]+[»\"')\\]]*\\s+\\S", options: .regularExpression) != nil
    }
}

/// Dictées du clavier pas encore arrivées à bon port (24/12 : une par dossier, avant il n'y en avait qu'une, effacée par la suivante).
/// Chaque dictée a sa fiche dès son premier morceau (audio dans Application Support, textes au fur et à mesure) ; elle ne disparaît
/// qu'une fois son texte déposé. Ratée (réseau, Claude…), ou retrouvée parce qu'iOS avait arrêté l'appli en route : elle attend
/// « Réessayer ». Le clavier voit la date et le nombre dans l'App Group. Vérifié par outils/verif-attente.swift.
enum EnAttente {
    struct Contenu: Codable {
        var id = UUID().uuidString
        var date = Date()          // la plus ancienne repart d'abord
        var gardee = Date()        // dernier échec : date de l'avis dans le clavier
        var mode = "dicter"
        var contexte = ""
        var appli = ""
        var presse = ""
        var precedente = ""
        var forme = "auto"
        var secondes = 0.0
        var textes: [String?] = []
        var fichiers: [String?] = []   // nom du fichier audio dans le dossier, pour les morceaux pas encore transcrits
    }
    /// Fiche unique des versions 1.35 à 1.55, reprise une fois.
    private struct Ancienne: Codable {
        var mode: String, contexte: String, appli: String?, presse: String?, forme: String, textes: [String?], fichiers: [String?]
    }
    static var racine = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("attente")
    static var avis: (_ date: Double, _ nombre: Int) -> Void = {
        Partage.reglages?.set($0, forKey: Partage.cleAttente)
        Partage.reglages?.set($1, forKey: Partage.cleAttenteNb)
    }
    private static let MAX = 20
    private static let file = DispatchQueue(label: "fr.shopatat.perfectype.attente")
    private static var vivantes = Set<String>()    // en cours dans cette session : pas « en attente »
    private static var fm: FileManager { .default }

    static func dossier(_ id: String) -> URL {
        let d = racine.appendingPathComponent(id)
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func audio(_ c: Contenu, _ i: Int) -> URL? {
        guard i < c.fichiers.count, let n = c.fichiers[i] else { return nil }
        return racine.appendingPathComponent(c.id).appendingPathComponent(n)
    }

    // Tout ce qui suit sans `file.sync` est appelé depuis la file
    private static func fiche(_ id: String) -> URL { racine.appendingPathComponent(id).appendingPathComponent("fiche.json") }
    private static func lire(_ id: String) -> Contenu? {
        (try? Data(contentsOf: fiche(id))).flatMap { try? JSONDecoder().decode(Contenu.self, from: $0) }
    }
    private static func ecrire(_ c: Contenu) {
        try? fm.createDirectory(at: racine.appendingPathComponent(c.id), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(c) { try? d.write(to: fiche(c.id), options: .atomic) }
    }
    private static func toutes() -> [Contenu] {
        ((try? fm.contentsOfDirectory(atPath: racine.path)) ?? []).filter { !vivantes.contains($0) }.compactMap(lire).sorted { $0.date < $1.date }
    }
    private static func effacer(_ id: String) { vivantes.remove(id); try? fm.removeItem(at: racine.appendingPathComponent(id)) }
    private static func prevenir() {
        let l = toutes()
        avis(l.map(\.gardee).max()?.timeIntervalSince1970 ?? 0, l.count)
    }

    /// Un morceau de plus : la fiche est écrite avant l'envoi. `base` ne sert qu'au premier.
    static func ajouterMorceau(_ base: Contenu, fichier: String) {
        file.sync {
            vivantes.insert(base.id)
            var c = lire(base.id) ?? base
            c.textes.append(nil); c.fichiers.append(fichier)
            ecrire(c)
        }
    }
    /// Le texte d'un morceau est arrivé : son audio ne sert plus. Sans effet si la dictée a été supprimée entre-temps.
    static func noterTexte(_ id: String, _ i: Int, _ texte: String) {
        file.sync {
            guard var c = lire(id), i < c.textes.count else { return }
            if let u = audio(c, i) { try? fm.removeItem(at: u) }
            c.textes[i] = texte; c.fichiers[i] = nil
            ecrire(c)
        }
    }
    static func completer(_ id: String, forme: String, secondes: Double) {
        file.sync { if var c = lire(id) { c.forme = forme; c.secondes = secondes; ecrire(c) } }
    }
    /// Pas arrivée au bout : elle attend « Réessayer ».
    static func garder(_ id: String) {
        file.sync {
            vivantes.remove(id)
            if var c = lire(id) { c.gardee = Date(); ecrire(c) }
            for c in toutes().dropLast(MAX) { effacer(c.id) }
            prevenir()
        }
    }
    /// Son texte est arrivé (ou elle est annulée).
    static func oublier(_ id: String) { file.sync { effacer(id); prevenir() } }
    /// La plus ancienne repart : elle n'est plus « en attente » jusqu'à `garder` ou `oublier`.
    static func reprendre() -> Contenu? {
        file.sync {
            guard let c = toutes().first else { prevenir(); return nil }
            vivantes.insert(c.id); prevenir()
            return c
        }
    }
    static func nombre() -> Int { file.sync { toutes().count } }
    /// « ✕ » touché dans le clavier : celle que « Réessayer » aurait prise.
    static func supprimer(_ n: Int) {
        file.sync { for c in toutes().prefix(n) { effacer(c.id) }; prevenir() }
    }

    /// Au lancement de l'appli, avant toute dictée : ancienne fiche reprise, dossiers sans fiche effacés (rien n'y a été écrit en entier).
    static func auLancement(ancienne: Data?) {
        file.sync {
            if let ancienne, let a = try? JSONDecoder().decode(Ancienne.self, from: ancienne) {
                var c = Contenu()
                c.mode = a.mode; c.contexte = a.contexte; c.appli = a.appli ?? ""; c.presse = a.presse ?? ""; c.forme = a.forme
                c.textes = a.textes; c.fichiers = a.fichiers
                try? fm.createDirectory(at: racine.appendingPathComponent(c.id), withIntermediateDirectories: true)
                for n in a.fichiers.compactMap({ $0 }) {
                    try? fm.moveItem(at: racine.appendingPathComponent(n), to: racine.appendingPathComponent(c.id).appendingPathComponent(n))
                }
                ecrire(c)
            }
            for n in (try? fm.contentsOfDirectory(atPath: racine.path)) ?? [] where !vivantes.contains(n) && lire(n) == nil {
                try? fm.removeItem(at: racine.appendingPathComponent(n))
            }
            prevenir()
        }
    }
}

/// Le champ où l'on écrit, tel qu'iOS le montre au clavier : souvent le seul paragraphe du curseur, avec un temps de retard.
protocol ChampTexte: AnyObject {
    var avant: String { get }
    var apres: String { get }
    func reculer()
    func remettre(_ t: String)
    func avancer(_ n: Int)
}

/// Effacements de plus d'un caractère (Demande qui remplace, ↶, « tout effacer »), jamais à l'aveugle (24/12, avant : un nombre
/// de caractères compté d'avance mangeait du texte voisin si le champ avait changé hors de vue). On efface ce qu'iOS montre, on
/// attend qu'il montre la suite, et ainsi de suite. Vérifié par `outils/verif-effaceur.swift` avec un faux champ.
final class Effaceur {
    private weak var cible: ChampTexte? // le clavier, qui nous garde
    private let attendre: (Double, @escaping () -> Void) -> Void
    private let pas = 0.06, patience = 1.0
    private var stop: (() -> Void)?

    init(_ champ: ChampTexte, attendre: @escaping (Double, @escaping () -> Void) -> Void) {
        cible = champ; self.attendre = attendre
    }

    /// Une touche pendant « tout effacer » : on s'arrête là, avec ce qui est déjà parti.
    func arreter() { stop?() }

    /// Efface `attendu`, qui doit se trouver juste avant le curseur. Au premier écart, remet ce qui a été effacé et rend faux.
    func verifie(_ attendu: String, fin: @escaping (Bool) -> Void) {
        var reste = attendu, efface = "", vu: String?, attente = 0.0
        var invisibles = 0 // retours à la ligne effacés sans les voir
        func etape() {
            guard let champ = cible else { return }
            if reste.isEmpty { return fin(true) }
            let a = champ.avant
            if !a.isEmpty { invisibles = 0 }
            if !a.isEmpty, a.hasSuffix(reste) || reste.hasSuffix(a), a != vu || attente >= patience {
                let n = min(a.count, reste.count)
                for _ in 0..<n { champ.reculer() }
                efface = String(reste.suffix(n)) + efface
                reste.removeLast(n)
                vu = a; attente = 0
                return etape()
            }
            if vu == nil { return fin(false) } // rien d'effacé encore : ce n'est pas le texte attendu
            // Début de paragraphe : iOS ne montre pas toujours le retour à la ligne qui précède
            if a.isEmpty, reste.last?.isNewline == true, attente >= patience / 2 {
                champ.reculer()
                efface = String(reste.removeLast()) + efface
                invisibles += 1; attente = 0
                return attendre(pas, etape)
            }
            if attente >= patience {
                champ.remettre(String(efface.dropFirst(invisibles)))
                return fin(false)
            }
            attente += pas
            attendre(pas, etape)
        }
        etape()
    }

    /// Efface tout le champ. `deja` : ce qui vient d'être effacé au curseur. Rend tout le texte parti, dans l'ordre :
    /// d'abord dès que le champ paraît vide (↶ tout de suite), puis encore s'il restait un paragraphe qu'iOS n'avait pas montré.
    func tout(deja: String, fin: @escaping (String) -> Void) {
        var garde = "", deplace = 0, attente = 0.0, retours = 0, fini = false
        var vu: String?, vuApres: String?
        func finir() {
            guard !fini else { return }
            fini = true; stop = nil
            rendre()
        }
        func rendre() {
            let i = max(0, garde.count - deplace)
            fin(String(garde.prefix(i)) + deja + String(garde.dropFirst(i)))
        }
        func patienter() { attente += pas; attendre(pas, etape) }
        func etape() {
            if fini { return }
            guard let champ = cible else { return }
            let apres = champ.apres, a = champ.avant
            if !apres.isEmpty {
                // Du texte après le curseur : on va au bout d'abord, par morceaux, comme iOS les donne
                if apres == vuApres { return attente < patience ? patienter() : finir() }
                attente = 0; vuApres = apres; vu = a
                deplace += apres.count
                champ.avancer(apres.count)
                return attendre(pas, etape)
            }
            if a.isEmpty {
                if attente == 0, retours == 0, !(garde.isEmpty && deja.isEmpty) { rendre() }
                if attente < patience { return patienter() }
                if retours == 2 || garde.isEmpty && deja.isEmpty { return finir() }
                retours += 1; attente = 0 // début de paragraphe dont iOS cache le retour à la ligne, ou début du champ
                champ.reculer()
                return attendre(pas, etape)
            }
            // Pareil qu'avant, ou effacement encore en route côté appli
            if let v = vu, v.hasPrefix(a), attente < patience { return patienter() }
            if a == vu, !a.allSatisfy({ $0.isNewline }) { return finir() } // l'appli n'efface pas (plusieurs lignes vides, si)
            garde = String(repeating: "\n", count: retours) + garde; retours = 0
            for _ in 0..<a.count { champ.reculer() }
            garde = a + garde
            vu = a; attente = 0
            attendre(pas, etape)
        }
        stop = finir
        etape()
    }
}

/// ⌫ maintenu : note chaque caractère juste avant de l'effacer, pour que ↶ rende tout (24/12 : le paragraphe d'avant perdait sa fin).
struct Rafale {
    private(set) var texte = ""
    private(set) var incomplete = false // parti sans qu'on ait pu tout lire (longue sélection) : pas de ↶ trompeur
    private(set) var vueUneFois = false // sans jamais rien voir (certaines applis), « tout effacer » n'a pas de sens
    private var invisibles = 0

    /// Un cran. Faux : ne pas effacer maintenant, iOS n'a pas encore montré le paragraphe d'avant.
    mutating func cran(avant: String, selection: String) -> Bool {
        if !selection.isEmpty {
            if SelectionLue.plusieursPhrases(selection) { incomplete = true } else { texte = selection + texte }
            vueUneFois = vueUneFois || !avant.isEmpty
            return true
        }
        guard let c = avant.last else {
            if vueUneFois { return false }
            invisibles += 1
            if invisibles > 1 { incomplete = true }
            return true
        }
        if invisibles == 1 { texte = "\n" + texte; invisibles = 0 }
        vueUneFois = true
        texte = String(c) + texte
        return true
    }
}
