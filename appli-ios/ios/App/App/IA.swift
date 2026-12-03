import Foundation

/// Réglages envoyés par l'appli web (js/app.js, configurerClavier) : clés, modèle, prompts déjà construits.
/// Gardés dans les réglages de l'appli seule (pas dans l'App Group : le clavier n'a pas besoin des clés).
struct ConfigClavier: Codable {
    var cleClaude = ""
    var cleGroq = ""
    var cleOpenai = ""
    var stt = "groq"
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

struct ErreurIA: LocalizedError {
    let message: String
    var definitif = false   // inutile de réessayer (clé refusée, morceau trop gros…)
    var illisible = false   // l'audio lui-même est refusé (vide, abîmé) : il ne passera jamais
    var errorDescription: String? { message }
}

enum IA {
    /// Même nettoyage que esc4xml() de l'appli web : on retire les balises que le prompt utilise.
    static func echapper(_ s: String) -> String {
        s.replacingOccurrences(of: "</?(transcription|contexte|deja_ecrit|appli|consigne|texte|texte_actuel|remplace|maintenant|presse_papiers|demande|question|exemple|brut|final|doute)\\b[^>]*>",
                               with: "", options: [.regularExpression, .caseInsensitive])
    }

    // MARK: Transcription (Whisper chez Groq, ou OpenAI)

    static func transcrire(_ fichier: URL, config c: ConfigClavier) async throws -> String {
        let (url, modele, cle, nom): (String, String, String, String) = c.stt == "openai"
            ? ("https://api.openai.com/v1/audio/transcriptions", "gpt-4o-transcribe", c.cleOpenai, "OpenAI")
            : ("https://api.groq.com/openai/v1/audio/transcriptions", "whisper-large-v3-turbo", c.cleGroq, "Groq")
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
        if code == 401 || code == 403 { throw ErreurIA(message: "Clé API \(nom) refusée.", definitif: true) }
        if code == 413 { throw ErreurIA(message: "Morceau trop gros pour \(nom).", definitif: true) }
        // 400 : fichier vide, coupé ou abîmé (appli arrêtée en pleine écriture) ; réessayer n'y changera rien
        if code == 400 { throw ErreurIA(message: "Audio illisible pour \(nom).", definitif: true, illisible: true) }
        if code == 429 { throw ErreurIA(message: "\(nom) : quota atteint pour l'instant.") }
        guard code == 200, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ErreurIA(message: "\(nom) a renvoyé une erreur \(code).")
        }
        return ((j["text"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Voxtral Transcribe 3 chez Mistral (banc d'essai v43). Champs multipart d'après docs.mistral.ai :
    /// model, file, language, context_bias (une entrée par mot ou phrase). Le texte est dans « text ».
    /// Plusieurs identifiants de modèle essayés dans l'ordre (Small d'abord), au cas où l'un serait refusé.
    static func transcrireMistral(audio: Data, nomFichier: String, cle: String, modeles: [String], langue: String,
                                  contexte: [String]) async throws -> (texte: String, modele: String) {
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
            var req = URLRequest(url: URL(string: "https://api.mistral.ai/v1/audio/transcriptions")!, timeoutInterval: 90)
            req.httpMethod = "POST"
            req.setValue("Bearer \(cle)", forHTTPHeaderField: "Authorization")
            req.setValue("multipart/form-data; boundary=\(limite)", forHTTPHeaderField: "Content-Type")
            let (data, rep): (Data, URLResponse)
            do { (data, rep) = try await URLSession.shared.upload(for: req, from: corps) }
            catch { throw ErreurIA(message: "Pas de connexion à Mistral.") }
            let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if code == 200, let j { return (((j["text"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines), modele) }
            if code == 401 || code == 403 { throw ErreurIA(message: "Clé Mistral refusée.", definitif: true) }
            // Le message d'erreur de Mistral tel quel : il dira si c'est le modèle, le format ou autre chose
            let detail = (j?["message"] as? String) ?? ((j?["error"] as? [String: Any])?["message"] as? String)
                ?? (j?["detail"].map { "\($0)" }) ?? String(data: data.prefix(300), encoding: .utf8) ?? ""
            derniere = "Mistral (\(modele)) : erreur \(code) \(detail.prefix(200))"
            if code != 400 && code != 404 && code != 422 { break } // autre chose qu'un modèle refusé : inutile d'essayer le suivant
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
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 90)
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
