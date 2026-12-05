import Foundation
import AVFoundation

/// Réglages envoyés par l'appli web (js/app.js, configurerClavier) : clés, modèle, prompts déjà construits.
/// Gardés dans les réglages de l'appli seule (pas dans l'App Group : le clavier n'a pas besoin des clés).
struct ConfigClavier: Codable {
    var cleClaude = ""
    var cleGroq = ""
    var cleOpenai = ""
    var cleMistral: String? = nil   // v44 : Voxtral (optionnel : une config de la 1.43 n'en a pas)
    var adresses: [String: String]? = nil // v45 : relais des proches, par service (« claude », « groq », « mistral »), vide = le service lui-même
    var secours: Bool? = nil        // v44 : l'autre service prend le relais si le premier rate (nil : oui). Éteint par Fabien : un seul service
    var stt = "groq"                // "mistral" (Voxtral, Groq en secours), "groq" (Voxtral en secours) ou "openai"
    var modele = "claude-sonnet-5-5"
    var langue = ""
    var vocabulaire: [String] = []
    var systeme = ""             // prompt système de la dictée
    var systemeConsigne = ""     // le même, avec {{CONSIGNE}} à remplacer
    var demandeSysteme = ""      // mode Demande (appui maintenu)
    var demandeMessage = ""      // avec {{DEMANDE}} à remplacer
    var demandeEffort = "low"
    var demandeMax = 8000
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

/// Services mis de côté quelques minutes (plus de crédit, quota atteint, clé refusée), pour ne pas leur redemander à chaque morceau.
final class Pauses {
    private static let verrou = NSLock()
    private static var jusqua: [String: Date] = [:]
    static func poser(_ m: String, minutes: Double = 5) { verrou.lock(); jusqua[m] = Date().addingTimeInterval(minutes * 60); verrou.unlock() }
    static func actif(_ m: String) -> Bool { verrou.lock(); defer { verrou.unlock() }; return (jusqua[m] ?? .distantPast) > Date() }
}

struct ErreurIA: LocalizedError {
    let message: String
    var definitif = false   // inutile de réessayer (clé refusée, morceau trop gros…)
    var illisible = false   // l'audio lui-même est refusé (vide, abîmé) : il ne passera jamais
    var format = false      // Mistral refuse ce format de fichier : on renvoie le même son en WAV
    var pause = false       // plus de crédit, quota atteint ou clé refusée : ce service est mis de côté quelques minutes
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
        s.replacingOccurrences(of: "</?(transcription|contexte|deja_ecrit|appli|consigne|texte|texte_actuel|remplace|maintenant|presse_papiers|demande|question|exemple|brut|final|doute)\\b[^>]*>",
                               with: "", options: [.regularExpression, .caseInsensitive])
    }

    // MARK: Transcription (Voxtral chez Mistral, Whisper chez Groq, ou OpenAI)

    /// v44 (choix de Fabien le 03/12, après le banc d'essai) : Voxtral d'abord, Groq en secours, et l'inverse si Groq est choisi.
    /// Un service qui n'a plus de crédit, plus de quota ou une clé refusée passe en dernier pendant 5 minutes.
    /// Secours éteint dans les réglages : le service choisi seul.
    static func moteurs(_ c: ConfigClavier) -> [String] {
        let mistral = !(c.cleMistral ?? "").isEmpty, groq = !c.cleGroq.isEmpty
        var l: [String]
        switch c.stt {
        case "mistral": l = (mistral ? ["mistral"] : []) + (groq ? ["groq"] : [])
        case "openai": l = ["openai"]
        default: l = ["groq"] + (mistral ? ["mistral"] : [])
        }
        if c.secours == false { l = [c.stt == "openai" ? "openai" : c.stt == "mistral" ? "mistral" : "groq"] } // choix de Fabien : un seul service, même s'il rate
        if l.isEmpty { l = [c.stt == "mistral" ? "mistral" : c.stt] } // aucune clé : l'erreur « clé manquante » le dira
        return l.filter { !Pauses.actif($0) } + l.filter { Pauses.actif($0) }
    }

    static func transcrire(_ fichier: URL, config c: ConfigClavier) async throws -> String {
        var derniere: Error = ErreurIA(message: "Transcription impossible.")
        for m in moteurs(c) {
            do {
                if m == "mistral" { return try await transcrireMistral(fichier, config: c) }
                return try await transcrireWhisper(fichier, fournisseur: m, config: c)
            } catch let e as ErreurIA {
                if e.pause { Pauses.poser(m) }
                derniere = e
            } catch { derniere = error }
        }
        throw derniere
    }

    /// Voxtral sur un morceau enregistré par la session (.m4a, ou .wav si l'encodeur AAC a refusé).
    /// Délai total borné (l'attente en fin de dictée compte) : au-delà, Groq prend le relais.
    static func transcrireMistral(_ fichier: URL, config c: ConfigClavier) async throws -> String {
        let cle = c.cleMistral ?? ""
        guard !cle.isEmpty else { throw ErreurIA(message: "Clé API Mistral manquante.", definitif: true) }
        let duree = (try? AVAudioFile(forReading: fichier)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 45
        let delai = max(12, 8 + 0.35 * duree)
        var f = fichier, temporaire: URL? = nil
        defer { if let t = temporaire { try? FileManager.default.removeItem(at: t) } }
        if f.pathExtension != "wav" && UserDefaults.standard.bool(forKey: "mistralWav"), let w = versWav(f) { f = w; temporaire = w }
        let contexte = Array(c.vocabulaire.prefix(100))
        func appel(_ u: URL) async throws -> String {
            let audio = try Data(contentsOf: u)
            return try await avecDelai(delai, nom: "Mistral") {
                try await IA.transcrireMistral(audio: audio, nomFichier: "dictee." + u.pathExtension, cle: cle,
                                            modeles: ["voxtral-small-transcribe-3", "voxtral-mini-transcribe-3"],
                                            langue: c.langue, contexte: contexte, adresse: c.adresses?["mistral"] ?? "").texte
            }
        }
        do { return try await appel(f) }
        catch let e as ErreurIA where e.format {
            // Format refusé : le même son en WAV (sûr, c'est celui du banc d'essai), et on s'en souvient pour la suite
            guard let w = versWav(f) else { throw ErreurIA(message: e.message, illisible: true) }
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

    static func transcrireWhisper(_ fichier: URL, fournisseur: String, config c: ConfigClavier) async throws -> String {
        let (url, modele, cle, nom): (String, String, String, String) = fournisseur == "openai"
            ? ("https://api.openai.com/v1/audio/transcriptions", "gpt-4o-transcribe", c.cleOpenai, "OpenAI")
            : (adresse("groq", "https://api.groq.com/openai/v1/audio/transcriptions", c), "whisper-large-v3-turbo", c.cleGroq, "Groq")
        guard !cle.isEmpty else { throw ErreurIA(message: "Clé API \(nom) manquante.", definitif: true) }
        let audio = try Data(contentsOf: fichier)
        let limite = "----perfectype\(UUID().uuidString)"
        var corps = Data()
        func champ(_ n: String, _ v: String) {
            corps.append("--\(limite)\r\nContent-Disposition: form-data; name=\"\(n)\"\r\n\r\n\(v)\r\n".data(using: .utf8)!)
        }
        // AAC (.m4a, 8 fois plus léger) depuis la v35 ; WAV si l'encodeur AAC n'a pas pu s'ouvrir
        let (nomFichier, typeAudio) = fichier.pathExtension == "m4a" ? ("dictee.m4a", "audio/mp4") : ("dictee.wav", "audio/wav")
        corps.append("--\(limite)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(nomFichier)\"\r\nContent-Type: \(typeAudio)\r\n\r\n".data(using: .utf8)!)
        corps.append(audio)
        corps.append("\r\n".data(using: .utf8)!)
        champ("model", modele)
        champ("response_format", "json")
        champ("temperature", "0")
        if !c.langue.isEmpty { champ("language", c.langue) }
        if !c.vocabulaire.isEmpty { champ("prompt", c.vocabulaire.prefix(60).joined(separator: ", ")) }
        corps.append("--\(limite)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: URL(string: url)!, timeoutInterval: 90)
        req.httpMethod = "POST"
        req.setValue("Bearer \(cle)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(limite)", forHTTPHeaderField: "Content-Type")
        let (data, rep): (Data, URLResponse)
        do { (data, rep) = try await URLSession.shared.upload(for: req, from: corps) }
        catch { throw ErreurIA(message: "Pas de connexion à \(nom).") }
        let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw ErreurIA(message: "Clé API \(nom) refusée.", definitif: true, pause: true) }
        if code == 413 { throw ErreurIA(message: "Morceau trop gros pour \(nom).", definitif: true) }
        // 400 : fichier vide, coupé ou abîmé (appli arrêtée en pleine écriture) ; réessayer n'y changera rien
        if code == 400 { throw ErreurIA(message: "Audio illisible pour \(nom).", definitif: true, illisible: true) }
        if code == 429 { throw ErreurIA(message: "\(nom) : quota atteint pour l'instant.", pause: true) }
        guard code == 200, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ErreurIA(message: "\(nom) a renvoyé une erreur \(code).")
        }
        return ((j["text"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Voxtral Transcribe 3 chez Mistral (banc d'essai v43). Champs multipart d'après docs.mistral.ai :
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
            for c in contexte.prefix(100) where !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { champ("context_bias", c) }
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
            if code == 402 { throw ErreurIA(message: "Mistral : plus de crédit.", pause: true) }
            if code == 429 { throw ErreurIA(message: "Mistral : quota atteint pour l'instant.", pause: true) }
            // Le message d'erreur de Mistral tel quel : il dira si c'est le modèle, le format ou autre chose
            let detail = (j?["message"] as? String) ?? ((j?["error"] as? [String: Any])?["message"] as? String)
                ?? (j?["detail"].map { "\($0)" }) ?? String(data: data.prefix(300), encoding: .utf8) ?? ""
            derniere = "Mistral (\(modele)) : erreur \(code) \(detail.prefix(200))"
            if code == 404 { continue } // modèle inconnu : le suivant
            // Fichier refusé : un autre format que le WAV peut ne pas passer (le WAV est sûr, il a servi au banc d'essai)
            if code == 400 || code == 422 {
                let wav = nomFichier.hasSuffix(".wav")
                throw ErreurIA(message: derniere, definitif: wav, illisible: wav, format: !wav)
            }
            break
        }
        throw ErreurIA(message: derniere)
    }

    /// 3 essais, comme l'appli web.
    static func transcrireAvecEssais(_ fichier: URL, config: ConfigClavier) async throws -> String {
        var derniere: Error = ErreurIA(message: "Transcription impossible.")
        for essai in 0..<3 {
            do { return try await transcrire(fichier, config: config) }
            catch let e as ErreurIA where e.definitif { throw e }
            catch { derniere = error }
            try? await Task.sleep(nanoseconds: UInt64(1_500_000_000 * Double(essai + 1)))
        }
        throw derniere
    }

    // MARK: Claude (API Messages, même requête que js/ia.js)

    static func claude(systeme: String, message: String, maxTokens: Int, effort: String, config c: ConfigClavier) async throws -> String {
        guard !c.cleClaude.isEmpty else { throw ErreurIA(message: "Clé API Claude manquante.", definitif: true) }
        var corps: [String: Any] = [
            "model": c.modele,
            "max_tokens": maxTokens,
            // Prompt système en cache chez Anthropic (5 min, renouvelé à chaque dictée) : moins cher et un peu plus rapide
            "system": [["type": "text", "text": systeme, "cache_control": ["type": "ephemeral"]]],
            "output_config": ["effort": effort],
            "messages": [["role": "user", "content": message]]
        ]
        var req = URLRequest(url: URL(string: adresse("claude", "https://api.anthropic.com/v1/messages", c))!, timeoutInterval: 90)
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
            try? await Task.sleep(nanoseconds: UInt64(2_000_000_000 * Double(essai + 1)))
        }
        throw derniere
    }
}
