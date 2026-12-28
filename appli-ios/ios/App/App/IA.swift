import Foundation
import AVFoundation

/// Réglages envoyés par l'appli web (js/app.js, configurerClavier) : clés, modèle, prompts déjà construits.
/// Gardés dans les réglages de l'appli seule (pas dans l'App Group : le clavier n'a pas besoin des clés).
struct ConfigClavier: Codable {
    var cleClaude = ""
    var cleMistral: String? = nil   // Voxtral, seul service de transcription depuis la v52 (optionnel : une config de la 1.43 n'en a pas)
    var adresses: [String: String]? = nil // v45 : relais des proches, par service (« claude », « mistral »), vide = le service lui-même
    var modele = "claude-sonnet-5-5"
    var langue = ""
    var vocabulaire: [String] = []
    var biais: [String]? = nil     // v53 : contexte de la dictée en cours pour Voxtral (noms autour, phrase d'avant), posé par la session
    var systeme = ""             // prompt système de la dictée
    var systemeConsigne = ""     // le même, avec {{CONSIGNE}} à remplacer
    var demandeSysteme = ""      // mode Demande (appui maintenu)
    var demandeMessage = ""      // avec {{DEMANDE}} à remplacer
    var demandeEffort = "medium"
    var effort: String? = nil    // v57 : relecture de la dictée, « medium » ou « high » (Réglages › Relecture) ; une config de la 1.56 n'en a pas
    var demandeMax = 16000
    // Demande sur le texte du champ (v37) : avec {{DEMANDE}} et {{TEXTE}} à remplacer. Optionnels : une config de la 1.36 n'en a pas
    var demandeTexteSysteme: String?
    var demandeTexteMessage: String?

    private static let cle = "configClavier"
    static func lire() -> ConfigClavier? {
        guard let d = UserDefaults.standard.data(forKey: cle) else { return nil }
        return try? JSONDecoder().decode(ConfigClavier.self, from: d)
    }
    func garder() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: ConfigClavier.cle) }
    }
}

struct ErreurIA: LocalizedError {
    let message: String
    var definitif = false   // inutile de réessayer (clé refusée, morceau trop gros…)
    var illisible = false   // l'audio lui-même ne s'ouvre pas (vide, abîmé) : il ne passera jamais
    var refuse = false      // Mistral refuse la demande, mais l'audio est bon : on le garde (24/12, avant il était jeté)
    var format = false      // Mistral refuse ce format de fichier : on renvoie le même son en WAV
    var tropLong = false    // v53 : contexte (context_bias) trop long pour Voxtral : on renvoie avec le dictionnaire seul
    var pause = false       // plus de crédit, quota atteint, clé refusée ou trop lent (code « pause » lu par la page)
    var errorDescription: String? { message }
}

enum IA {
    /// Adresse d'un service : le relais des proches s'il y en a un pour ce service (v45), sinon le service lui-même.
    static func adresse(_ service: String, _ defaut: String, _ c: ConfigClavier) -> String {
        guard let r = c.adresses?[service], r.hasPrefix("https://"), let u = URL(string: defaut) else { return defaut }
        return r + u.path
    }
    /// Même nettoyage que esc4xml() de l'appli web : on retire les balises que le prompt utilise.
    static func echapper(_ s: String) -> String {
        s.replacingOccurrences(of: "</?(transcription|contexte|deja_ecrit|appli|consigne|texte|texte_actuel|remplace|maintenant|presse_papiers|demande|question|exemple|brut|final|doute|precedente)\\b[^>]*>",
                               with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Ce que Claude livre : la dernière balise fermée (texte, remplace ou consigne), nil s'il n'y en a pas. Ce qu'il écrit avant de
    /// changer d'avis (« Hmm… ») reste dehors. Même règle que lireReponse() de js/app.js, vérifiée par outils/verif-reponse.swift.
    static func lireReponse(_ s: String) -> (balise: String, titre: String?, texte: String)? {
        guard let re = try? NSRegularExpression(pattern: "<(texte|remplace|consigne)(?:\\s+titre=\"([^\"]*)\")?\\s*>") else { return nil }
        var fermee: (balise: String, titre: String?, texte: String)?
        var ouverte: (balise: String, titre: String?, texte: String)?
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let r = Range(m.range, in: s), let rb = Range(m.range(at: 1), in: s) else { continue }
            let balise = String(s[rb]), titre = Range(m.range(at: 2), in: s).map { String(s[$0]) }
            let fin = s.range(of: "</\(balise)>", range: r.upperBound..<s.endIndex)
            let texte = s[r.upperBound..<(fin?.lowerBound ?? s.endIndex)].trimmingCharacters(in: .whitespacesAndNewlines)
            if fin == nil { ouverte = (balise, titre, texte) } else { fermee = (balise, titre, texte) }
        }
        return fermee ?? ouverte
    }

    /// Dictée : Claude écrit parfois un brouillon, « Hmm… », puis recommence tout. On ne garde que la reprise, si une remarque que la
    /// personne n'a pas dictée est suivie d'une phrase qui recommence comme le texte. Même règle que sansBrouillon() de js/app.js.
    static func sansBrouillon(_ s: String, dicte: String) -> String {
        func plat(_ x: String) -> String {
            x.replacingOccurrences(of: "\u{00a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ").replacingOccurrences(of: "’", with: "'")
        }
        let net = s.trimmingCharacters(in: .whitespacesAndNewlines) as NSString
        let t = plat(net as String) as NSString, d = plat(dicte).lowercased()
        guard let reprise = try? NSRegularExpression(pattern: "(?:^|[\\s\"«(.…])(hmm+|wait|let me|corrections? :|je corrige|je me corrige|je rectifie|je reprends|je me reprends|réflexion :|texte final|version finale|la transcription|mal entendue?|à l'oreille|attend[sz]?,|attendez|je ne suis pas sûre?|registre de la dictée)", options: [.caseInsensitive]),
              let debut = try? NSRegularExpression(pattern: "[.!?…:;»\")\\n]\\s+") else { return s }
        let vues = reprise.matches(in: t as String, range: NSRange(location: 0, length: t.length))
            .filter { !d.contains(t.substring(with: $0.range(at: 1)).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " ,:"))) }
        guard let premiere = vues.first, let derniere = vues.last, premiere.range.location >= 8 else { return s }
        let fin = derniere.range.location + derniere.range.length
        for m in debut.matches(in: t as String, range: NSRange(location: fin, length: t.length - fin)) {
            let i = m.range.location + m.range.length
            var n = 0
            while n < 8, i + n < t.length, t.character(at: n) == t.character(at: i + n) { n += 1 }
            if n == 8 { return net.substring(from: i) }
        }
        return s
    }

    // MARK: Contexte pour Voxtral (v53) : même règle que termes() et dernierePhrase() de js/app.js

    private static func cherche(_ motif: String, _ s: String) -> Bool { s.range(of: motif, options: .regularExpression) != nil }

    /// Noms propres, sigles, mots techniques et adresses mail d'un texte, du plus proche du curseur (la fin) au plus loin.
    /// `tous` : une majuscule en début de phrase compte aussi (Mes infos).
    static func termes(_ texte: String, tous: Bool = false, max: Int = 30) -> [String] {
        struct Mot { let brut: String; let ligne: Bool; let debut: Bool }
        var mots: [Mot] = []
        var espace = ""
        var courant = ""
        func finirMot() {
            guard !courant.isEmpty else { return }
            let ligne = !mots.isEmpty && espace.contains("\n")
            let debut = mots.isEmpty || ligne || cherche("[.!?:;…]$", mots.last!.brut) || cherche("^[-•*0-9]+[.)]?$", mots.last!.brut)
            mots.append(Mot(brut: courant, ligne: ligne, debut: debut))
            courant = ""; espace = ""
        }
        for ch in texte {
            if ch.isWhitespace { finirMot(); espace.append(ch) } else { courant.append(ch) }
        }
        finirMot()
        var garde: [String] = [], vus = Set<String>(), groupe: [String] = []
        func pousser() {
            if !groupe.isEmpty {
                let g = groupe.joined(separator: " ")
                if vus.insert(g.lowercased()).inserted { garde.append(g) }
            }
            groupe = []
        }
        var i = mots.count - 1
        while i >= 0 && garde.count < max {
            let brut = mots[i].brut
            var m = brut.replacingOccurrences(of: "^[^\\p{L}\\p{N}@]+|[^\\p{L}\\p{N}]+$", with: "", options: .regularExpression)
            m = m.replacingOccurrences(of: "^(?i:[ldjmnstc]|qu|jusqu|lorsqu|puisqu)['’](?=\\p{L})", with: "", options: .regularExpression)
            let suivant = i + 1 < mots.count ? mots[i + 1] : nil
            let etiquette = brut.hasSuffix(":") || suivant?.brut == ":"
            let reste = String(m.dropFirst())
            let bon = !etiquette && m.count >= 2 && m.count <= 40 && (
                cherche("^\\S+@\\S+\\.\\S+$", m) ||
                (cherche("\\p{Lu}", reste) && cherche("\\p{L}", m)) ||
                (cherche("\\p{L}", m) && cherche("\\p{N}", m)) ||
                (cherche("^\\p{Lu}", m) && (tous || !mots[i].debut)))
            if cherche("[,;:.!?)…]$", brut) || suivant?.ligne == true { pousser() }
            if bon && groupe.count < 4 { groupe.insert(m, at: 0) }
            else { pousser(); if bon { groupe.insert(m, at: 0) } }
            if cherche("^[(«\"“]", brut) { pousser() }
            i -= 1
        }
        pousser()
        return Array(garde.prefix(max))
    }

    /// La dernière phrase avant le curseur (200 caractères au plus), en texte libre pour Voxtral.
    static func dernierePhrase(_ texte: String) -> String {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        let morceaux = t.replacingOccurrences(of: "([.!?…])\\s+", with: "$1\n", options: .regularExpression)
            .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let p = (morceaux.last ?? "").trimmingCharacters(in: .whitespaces)
        if p.count <= 200 { return p }
        let fin = String(p.suffix(200))
        return fin.replacingOccurrences(of: "^\\S*\\s", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    // MARK: Transcription : Voxtral chez Mistral, seul (choix de Fabien le 15/12, v52 : plus du tout de Groq, plus de secours)

    static func transcrire(_ fichier: URL, config c: ConfigClavier) async throws -> String {
        try await transcrireMistral(fichier, config: c)
    }

    /// Voxtral sur un morceau enregistré par la session (.m4a, ou .wav si l'encodeur AAC a refusé).
    /// Délai total borné (l'attente en fin de dictée compte) : au-delà, on réessaie. Sans secours depuis la v52, on attend
    /// plus longtemps une réponse tardive (Voxtral met ~4 s par morceau).
    static func transcrireMistral(_ fichier: URL, config c: ConfigClavier) async throws -> String {
        let cle = c.cleMistral ?? ""
        guard !cle.isEmpty else { throw ErreurIA(message: "Clé API Mistral manquante.", definitif: true) }
        let duree = (try? AVAudioFile(forReading: fichier)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 45
        let delai = max(25, 10 + 0.5 * duree)
        var f = fichier, temporaire: URL? = nil
        defer { if let t = temporaire { try? FileManager.default.removeItem(at: t) } }
        if f.pathExtension != "wav" && UserDefaults.standard.bool(forKey: "mistralWav"), let w = versWav(f) { f = w; temporaire = w }
        let vocabulaire = Array(c.vocabulaire.prefix(100))
        var vus = Set(vocabulaire.map { $0.lowercased() })
        let extra = (c.biais ?? []).filter { vus.insert($0.lowercased()).inserted }.prefix(41)
        var contexte = vocabulaire + extra
        func appel(_ u: URL) async throws -> String {
            let audio = try Data(contentsOf: u)
            func une() async throws -> String {
                let ctx = contexte
                return try await avecDelai(delai, nom: "Mistral") {
                    try await IA.transcrireMistral(audio: audio, nomFichier: "dictee." + u.pathExtension, cle: cle,
                                                modeles: ["voxtral-small-transcribe-3", "voxtral-mini-transcribe-3"],
                                                langue: c.langue, contexte: ctx, adresse: c.adresses?["mistral"] ?? "").texte
                }
            }
            do { return try await une() }
            catch let e as ErreurIA where e.tropLong && contexte.count > vocabulaire.count {
                contexte = vocabulaire // contexte trop long pour Voxtral : le dictionnaire seul
                return try await une()
            }
        }
        do { return try await appel(f) }
        catch let e as ErreurIA where e.format {
            // Format refusé : le même son en WAV (sûr, c'est celui du banc d'essai), et on s'en souvient pour la suite
            guard let w = versWav(f) else { throw ErreurIA(message: e.message, definitif: true, illisible: (try? AVAudioFile(forReading: f)) == nil) }
            temporaire = w
            let t = try await appel(w)
            UserDefaults.standard.set(true, forKey: "mistralWav")
            return t
        }
    }

    /// Le même son en WAV 16 kHz mono 16 bits, dans un fichier temporaire.
    static func versWav(_ source: URL) -> URL? {
        guard let entree = try? AVAudioFile(forReading: source) else { return nil }
        let sortie = FileManager.default.temporaryDirectory.appendingPathComponent("wav-\(UUID().uuidString).wav")
        let reglages: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                       AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        let format = entree.processingFormat
        guard format.sampleRate == 16000, format.channelCount == 1,
              let ecrit = try? AVAudioFile(forWriting: sortie, settings: reglages, commonFormat: format.commonFormat, interleaved: format.isInterleaved),
              let tampon = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16000) else { return nil }
        do {
            while entree.framePosition < entree.length {
                try entree.read(into: tampon)
                if tampon.frameLength == 0 { break }
                try ecrit.write(from: tampon)
            }
        } catch { try? FileManager.default.removeItem(at: sortie); return nil }
        return sortie
    }

    /// Lance `corps` et abandonne au bout de `secondes` (l'URLSession ne borne que les silences, pas la durée totale).
    static func avecDelai<T: Sendable>(_ secondes: Double, nom: String, _ corps: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { g in
            g.addTask { try await corps() }
            g.addTask {
                try await Task.sleep(nanoseconds: UInt64(secondes * 1_000_000_000))
                throw ErreurIA(message: "\(nom) n'a pas répondu à temps.", pause: true)
            }
            defer { g.cancelAll() }
            guard let r = try await g.next() else { throw ErreurIA(message: "\(nom) n'a pas répondu.") }
            return r
        }
    }

    /// Voxtral Transcribe 3 chez Mistral. Champs multipart d'après docs.mistral.ai :
    /// model, file, language, context_bias (une entrée par mot ou phrase). Le texte est dans « text ».
    /// Plusieurs identifiants de modèle essayés dans l'ordre (Small d'abord), au cas où l'un serait refusé.
    static func transcrireMistral(audio: Data, nomFichier: String, cle: String, modeles: [String], langue: String,
                                  contexte: [String], adresse relais: String = "") async throws -> (texte: String, modele: String) {
        var cfg = ConfigClavier(); if !relais.isEmpty { cfg.adresses = ["mistral": relais] }
        let url = adresse("mistral", "https://api.mistral.ai/v1/audio/transcriptions", cfg)
        var derniere = "Mistral n'a pas répondu."
        for modele in modeles {
            let limite = "----perfectype\(UUID().uuidString)"
            var corps = Data()
            func champ(_ n: String, _ v: String) {
                corps.append("--\(limite)\r\nContent-Disposition: form-data; name=\"\(n)\"\r\n\r\n\(v)\r\n".data(using: .utf8)!)
            }
            let type = nomFichier.hasSuffix(".m4a") ? "audio/mp4" : "audio/wav"
            corps.append("--\(limite)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(nomFichier)\"\r\nContent-Type: \(type)\r\n\r\n".data(using: .utf8)!)
            corps.append(audio)
            corps.append("\r\n".data(using: .utf8)!)
            champ("model", modele)
            if !langue.isEmpty { champ("language", langue) }
            for c in contexte.prefix(141) where !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { champ("context_bias", c) }
            corps.append("--\(limite)--\r\n".data(using: .utf8)!)
            var req = URLRequest(url: URL(string: url)!, timeoutInterval: 90)
            req.httpMethod = "POST"
            req.setValue("Bearer \(cle)", forHTTPHeaderField: "Authorization")
            req.setValue("multipart/form-data; boundary=\(limite)", forHTTPHeaderField: "Content-Type")
            let (data, rep): (Data, URLResponse)
            do { (data, rep) = try await URLSession.shared.upload(for: req, from: corps) }
            catch { throw ErreurIA(message: "Pas de connexion à Mistral.") }
            let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if code == 200, let j { return (((j["text"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines), modele) }
            if code == 401 || code == 403 { throw ErreurIA(message: "Clé Mistral refusée.", definitif: true, pause: true) }
            // 402 : pas de crédit ou pay-as-you-go pas activé (offre gratuite sans API depuis le 25/11/2026)
            if code == 402 { throw ErreurIA(message: "Mistral : plus de crédit.", definitif: true, pause: true) }
            if code == 429 { throw ErreurIA(message: "Mistral : quota atteint pour l'instant.", pause: true) }
            // Le message d'erreur de Mistral tel quel : il dira si c'est le modèle, le format ou autre chose
            let detail = (j?["message"] as? String) ?? ((j?["error"] as? [String: Any])?["message"] as? String)
                ?? (j?["detail"].map { "\($0)" }) ?? String(data: data.prefix(300), encoding: .utf8) ?? ""
            derniere = "Mistral (\(modele)) : erreur \(code) \(detail.prefix(200))"
            if code == 404 { continue } // modèle inconnu : le suivant
            // Fichier refusé : un autre format que le WAV peut ne pas passer (le WAV est sûr, il a servi au banc d'essai)
            if code == 400, detail.range(of: "too.?long", options: [.regularExpression, .caseInsensitive]) != nil {
                throw ErreurIA(message: derniere, tropLong: true)
            }
            if code == 400 || code == 422 {
                let wav = nomFichier.hasSuffix(".wav")
                throw ErreurIA(message: derniere, definitif: wav, refuse: wav, format: !wav)
            }
            break
        }
        throw ErreurIA(message: derniere)
    }

    /// 3 essais, comme l'appli web. Pas d'attente après le dernier : il n'y a plus rien à attendre.
    static func transcrireAvecEssais(_ fichier: URL, config: ConfigClavier, essais: Int = 3) async throws -> String {
        var derniere: Error = ErreurIA(message: "Transcription impossible.")
        for essai in 0..<essais {
            do { return try await transcrire(fichier, config: config) }
            catch let e as ErreurIA where e.definitif { throw e }
            catch { derniere = error }
            if essai == essais - 1 || Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: UInt64(1_500_000_000 * Double(essai + 1)))
        }
        throw derniere
    }

    // MARK: Claude (API Messages, même requête que js/ia.js)

    static let jetons = 16000 // la réflexion compte dedans

    /// `delai` : attente d'une réponse, à chaque essai (2 au plus).
    static func claude(systeme: String, message: String, maxTokens: Int, effort: String, delai: TimeInterval = 90, config c: ConfigClavier) async throws -> String {
        guard !c.cleClaude.isEmpty else { throw ErreurIA(message: "Clé API Claude manquante.", definitif: true) }
        var corps: [String: Any] = [
            "model": c.modele,
            "max_tokens": maxTokens,
            // Prompt système en cache chez Anthropic (5 min, renouvelé à chaque dictée) : moins cher et un peu plus rapide
            "system": [["type": "text", "text": systeme, "cache_control": ["type": "ephemeral"]]],
            "output_config": ["effort": effort],
            "messages": [["role": "user", "content": message]]
        ]
        var req = URLRequest(url: URL(string: adresse("claude", "https://api.anthropic.com/v1/messages", c))!, timeoutInterval: delai)
        req.httpMethod = "POST"
        req.setValue(c.cleClaude, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        // Haiku n'a pas de modèle de secours côté serveur ; Opus et Sonnet si.
        if c.modele != "claude-haiku-5-5" {
            corps["fallbacks"] = "default"
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: corps)

        var derniere: Error = ErreurIA(message: "Claude n'a pas répondu.")
        for essai in 0..<2 {
            do {
                let (data, rep) = try await URLSession.shared.data(for: req)
                let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
                if code == 401 || code == 403 { throw ErreurIA(message: "Clé API Claude refusée.", definitif: true) }
                if code == 404 { throw ErreurIA(message: "Modèle introuvable.", definitif: true) }
                guard code == 200, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw ErreurIA(message: code == 429 ? "Trop de demandes à Claude." : "Claude a renvoyé une erreur (\(code)).")
                }
                if (j["stop_reason"] as? String) == "refusal" { throw ErreurIA(message: "Claude a refusé ce texte.", definitif: true) }
                let blocs = (j["content"] as? [[String: Any]]) ?? []
                return blocs.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }
                    .joined().trimmingCharacters(in: .whitespacesAndNewlines)
            } catch let e as ErreurIA where e.definitif { throw e }
            catch let e as ErreurIA { derniere = e }
            catch { derniere = ErreurIA(message: "Pas de connexion à Claude.") }
            if essai == 1 || Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: UInt64(2_000_000_000 * Double(essai + 1)))
        }
        throw derniere
    }
}
