import AVFoundation
import UIKit

/// Session d'écoute pour le clavier, façon Typeless.
/// Ouverte quand le clavier lance l'appli : le micro reste allumé en arrière-plan (point orange de l'iPhone)
/// pendant DUREE_SESSION après la dernière dictée. Pendant ce temps, le clavier démarre et arrête l'écoute
/// lui-même (ordres par l'App Group), sans repasser par l'appli. On n'enregistre que entre « dicter » et « arrêter ».
/// Les longues dictées sont coupées en morceaux de 40 à 80 s dans un silence, transcrits pendant qu'on parle.
final class SessionDictee {
    static let shared = SessionDictee()

    private let DUREE_SESSION: TimeInterval = 10 * 60
    private let MORCEAU_MIN: TimeInterval = 40
    private let MORCEAU_MAX: TimeInterval = 80

    private let moteur = AVAudioEngine()
    private let audio = DispatchQueue(label: "fr.shopatat.perfectype.audio")
    private let format16k = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private var convertisseur: AVAudioConverter?

    private(set) var ouverte = false
    private var battement: Timer?
    private var derniereActivite = Date()
    /// Dernière ouverture par le clavier : l'appli qui passe au premier plan juste après ne doit pas fermer la session.
    private var ouvertureClavier = Date.distantPast

    // État de l'enregistrement (file `audio` seulement)
    private var dictee: Dictee?
    private var fichier: AVAudioFile?
    private var urlMorceau: URL?
    private var debutMorceau = Date()
    private var dernierNiveau = Date.distantPast
    private var silencieux = false

    /// Une dictée = des morceaux transcrits au fil de l'eau, puis un passage chez Claude.
    final class Dictee {
        let mode: String
        let debut = Date()
        var taches: [Task<String?, Never>] = []
        var erreur: String?
        init(mode: String) { self.mode = mode }
    }

    private var r: UserDefaults? { Partage.reglages }

    private init() {
        let moi = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), moi, { _, obs, _, _, _ in
            guard let obs else { return }
            let s = Unmanaged<SessionDictee>.fromOpaque(obs).takeUnretainedValue()
            DispatchQueue.main.async { s.lireOrdre() }
        }, Partage.notifOrdre as CFString, nil, .deliverImmediately)
    }

    // MARK: - Ouverture / fermeture

    /// Appelé quand le clavier ouvre l'appli (perfectype://dicter ou demande) : on ouvre la session et on écoute tout de suite.
    func ouvrirDepuisClavier(mode: String) {
        ouvertureClavier = Date()
        let s = AVAudioSession.sharedInstance()
        if s.recordPermission == .undetermined {
            s.requestRecordPermission { ok in
                if ok { DispatchQueue.main.async { self.ouvrirDepuisClavier(mode: mode) } }
            }
            return
        }
        guard ouvrir() else { return }
        if !Partage.groupeActif { ecrireEtat("erreur", message: Partage.messageSansGroupe); EcranClavier.montrer(); EcranClavier.texteParti(); return }
        demarrer(mode: mode)
        EcranClavier.montrer()
    }

    @discardableResult
    func ouvrir() -> Bool {
        if ouverte { derniereActivite = Date(); return true }
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
            try s.setActive(true)
            let entree = moteur.inputNode
            let fmt = entree.outputFormat(forBus: 0)
            convertisseur = AVAudioConverter(from: fmt, to: format16k)
            entree.removeTap(onBus: 0)
            entree.installTap(onBus: 0, bufferSize: 2048, format: fmt) { [weak self] buffer, _ in
                self?.audio.async { self?.recevoir(buffer) }
            }
            moteur.prepare()
            try moteur.start()
        } catch {
            ecrireEtat("erreur", message: "Le micro n'a pas pu démarrer.")
            return false
        }
        ouverte = true
        derniereActivite = Date()
        battement?.invalidate()
        battement = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.battre() }
        battre()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        return true
    }

    func fermer() {
        guard ouverte else { return }
        audio.async { if self.fichier != nil { self.terminerDictee() } }
        battement?.invalidate(); battement = nil
        moteur.inputNode.removeTap(onBus: 0)
        moteur.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        ouverte = false
        r?.set(0, forKey: Partage.cleVue)
        Partage.poster(Partage.notifEtat)
        NotificationCenter.default.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)
    }

    /// L'appli passe au premier plan : on rend le micro à l'appli web (sauf si c'est le clavier qui vient de l'ouvrir,
    /// ou si une dictée est en cours).
    func appliAuPremierPlan() {
        guard ouverte, Date().timeIntervalSince(ouvertureClavier) > 3 else { return }
        audio.async {
            guard self.fichier == nil else { return }
            DispatchQueue.main.async { self.fermer() }
        }
    }

    var occupee: Bool { ouverte && Date().timeIntervalSince(ouvertureClavier) < 600 && (r?.string(forKey: Partage.cleEtat) ?? "repos") != "repos" }

    private func battre() {
        if Date().timeIntervalSince(derniereActivite) > DUREE_SESSION, (r?.string(forKey: Partage.cleEtat) ?? "repos") == "repos" {
            fermer(); return
        }
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleVue)
    }

    @objc private func interruption(_ n: Notification) {
        // Appel téléphonique, Siri… : on garde ce qui a été dit, et on referme proprement.
        guard let t = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, t == AVAudioSession.InterruptionType.began.rawValue else { return }
        DispatchQueue.main.async { self.arreter(); self.fermer() }
    }

    // MARK: - Ordres du clavier

    private func lireOrdre() {
        guard let r, Date().timeIntervalSince1970 - r.double(forKey: Partage.cleDateOrdre) < 5 else { return }
        let ordre = r.string(forKey: Partage.cleOrdre) ?? ""
        r.set(0, forKey: Partage.cleDateOrdre) // consommé
        switch ordre {
        case "dicter", "demande":
            if ouvrir() { demarrer(mode: ordre) }
        case "arreter": arreter()
        case "annuler": annuler()
        default: break
        }
    }

    func demarrer(mode: String) {
        derniereActivite = Date()
        audio.async {
            guard self.dictee == nil else { return }
            self.dictee = Dictee(mode: mode)
            self.nouveauMorceau()
            self.r?.set(mode, forKey: Partage.cleMode)
            self.r?.set(Date().timeIntervalSince1970, forKey: Partage.cleDebut)
            self.ecrireEtat("ecoute")
        }
    }

    func arreter() {
        derniereActivite = Date()
        audio.async { self.terminerDictee() }
    }

    func annuler() {
        audio.async {
            self.fichier = nil
            self.dictee?.taches.forEach { $0.cancel() }
            self.dictee = nil
            self.ecrireEtat("repos")
        }
    }

    // MARK: - Enregistrement (file `audio`)

    private func nouveauMorceau() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("morceau-\(UUID().uuidString).wav")
        let reglages: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                       AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        fichier = try? AVAudioFile(forWriting: url, settings: reglages, commonFormat: .pcmFormatFloat32, interleaved: false)
        urlMorceau = url
        debutMorceau = Date()
    }

    private func recevoir(_ buffer: AVAudioPCMBuffer) {
        let niveau = Self.niveau(buffer)
        if Date().timeIntervalSince(dernierNiveau) > 0.06, fichier != nil {
            dernierNiveau = Date()
            r?.set(niveau, forKey: Partage.cleNiveau)
        }
        guard let f = fichier, let conv = convertisseur else { return }
        let ratio = format16k.sampleRate / buffer.format.sampleRate
        guard let sortie = AVAudioPCMBuffer(pcmFormat: format16k, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32) else { return }
        var fourni = false
        var err: NSError?
        conv.convert(to: sortie, error: &err) { _, statut in
            if fourni { statut.pointee = .noDataNow; return nil }
            fourni = true; statut.pointee = .haveData; return buffer
        }
        if sortie.frameLength > 0 { try? f.write(from: sortie) }

        // Coupe dans un silence entre 40 et 80 s, pour transcrire pendant qu'on parle
        silencieux = niveau < 0.04
        let duree = Date().timeIntervalSince(debutMorceau)
        if duree > MORCEAU_MAX || (duree > MORCEAU_MIN && silencieux) {
            envoyerMorceau()
            nouveauMorceau()
        }
    }

    private static func niveau(_ b: AVAudioPCMBuffer) -> Double {
        guard let c = b.floatChannelData?[0], b.frameLength > 0 else { return 0 }
        var m: Float = 0
        for i in stride(from: 0, to: Int(b.frameLength), by: 4) { m = max(m, abs(c[i])) }
        return Double(min(1, m * 2))
    }

    private func envoyerMorceau() {
        guard let d = dictee, let url = urlMorceau else { return }
        fichier = nil // ferme le fichier WAV
        urlMorceau = nil
        let config = ConfigClavier.lire() ?? ConfigClavier()
        d.taches.append(Task {
            do {
                let t = try await IA.transcrireAvecEssais(url, config: config)
                try? FileManager.default.removeItem(at: url)
                return t
            } catch {
                d.erreur = (error as? ErreurIA)?.message ?? "La transcription a échoué."
                return nil
            }
        })
    }

    private func terminerDictee() {
        guard let d = dictee else { return }
        envoyerMorceau()
        dictee = nil
        r?.set(0, forKey: Partage.cleNiveau)
        ecrireEtat("travail")
        Task { await self.finir(d) }
    }

    // MARK: - Transcription puis Claude

    private func finir(_ d: Dictee) async {
        var morceaux: [String] = []
        for t in d.taches { if let s = await t.value { morceaux.append(s) } }
        if let e = d.erreur { ecrireEtat("erreur", message: e + " Dictée perdue, désolé."); return }
        let brut = morceaux.filter { !$0.isEmpty }.joined(separator: " ")
        guard !brut.isEmpty else { ecrireEtat("erreur", message: "Je n'ai rien entendu."); return }
        guard let c = ConfigClavier.lire(), !c.systeme.isEmpty else {
            ecrireEtat("erreur", message: "Ouvre PerfecType une fois pour régler le clavier."); return
        }
        do {
            if d.mode == "demande" {
                let rep = try await IA.claude(systeme: c.demandeSysteme,
                                              message: c.demandeMessage.replacingOccurrences(of: "{{DEMANDE}}", with: IA.echapper(brut)),
                                              maxTokens: c.demandeMax, effort: c.demandeEffort, config: c)
                if let consigne = Self.extraire(rep, balise: "consigne"), !consigne.texte.isEmpty {
                    Consigne.garder(titre: consigne.titre ?? "Consigne", texte: consigne.texte)
                    ecrireEtat("erreur", message: "Consigne gardée : \(consigne.titre ?? "pour la prochaine dictée").")
                    return
                }
                let texte = Self.extraire(rep, balise: "texte")?.texte ?? rep
                deposer(texte.trimmingCharacters(in: .whitespacesAndNewlines), brut: brut, mode: "demande")
            } else {
                var systeme = c.systeme
                if let consigne = Consigne.prendre(), !c.systemeConsigne.isEmpty {
                    systeme = c.systemeConsigne.replacingOccurrences(of: "{{CONSIGNE}}", with: consigne.texte)
                }
                let texte = try await IA.claude(systeme: systeme,
                                                message: "<transcription>\n\(IA.echapper(brut))\n</transcription>",
                                                maxTokens: 4000, effort: "low", config: c)
                deposer(texte, brut: brut, mode: "dicter")
            }
        } catch {
            ecrireEtat("erreur", message: (error as? ErreurIA)?.message ?? "Une erreur est survenue.")
        }
    }

    private static func extraire(_ s: String, balise: String) -> (titre: String?, texte: String)? {
        guard let re = try? NSRegularExpression(pattern: "<\(balise)(?:\\s+titre=\"([^\"]*)\")?\\s*>([\\s\\S]*?)(?:</\(balise)>|$)") ,
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let rt = Range(m.range(at: 2), in: s) else { return nil }
        let titre = Range(m.range(at: 1), in: s).map { String(s[$0]) }
        return (titre, String(s[rt]).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func deposer(_ texte: String, brut: String, mode: String) {
        guard !texte.isEmpty else { ecrireEtat("erreur", message: "Je n'ai rien entendu."); return }
        r?.set(texte, forKey: Partage.cleTexte)
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleDateTexte)
        Historique.ajouter(texte: texte, brut: brut, mode: mode)
        // Filet : le texte est aussi dans le presse-papiers, au cas où le clavier ne le reçoit pas
        DispatchQueue.main.async { UIPasteboard.general.string = texte }
        derniereActivite = Date()
        ecrireEtat("repos")
        DispatchQueue.main.async { EcranClavier.texteParti() }
    }

    private func ecrireEtat(_ etat: String, message: String = "") {
        r?.set(etat, forKey: Partage.cleEtat)
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleDateEtat)
        r?.set(message, forKey: Partage.cleMessage)
        Partage.poster(Partage.notifEtat)
        if etat == "erreur" { DispatchQueue.main.async { EcranClavier.texteParti() } }
    }
}

/// Consigne donnée par un appui maintenu sur le clavier (« le prochain, c'est un mail pour mon patron »).
enum Consigne {
    static func garder(titre: String, texte: String) { UserDefaults.standard.set(["titre": titre, "texte": texte], forKey: "consigneClavier") }
    static func prendre() -> (titre: String, texte: String)? {
        guard let d = UserDefaults.standard.dictionary(forKey: "consigneClavier") as? [String: String], let t = d["texte"] else { return nil }
        UserDefaults.standard.removeObject(forKey: "consigneClavier")
        return (d["titre"] ?? "", t)
    }
}

/// Dictées faites depuis le clavier, que l'appli web range dans son historique à la prochaine ouverture.
enum Historique {
    private static let cle = "historiqueClavier"
    static func ajouter(texte: String, brut: String, mode: String) {
        var l = UserDefaults.standard.array(forKey: cle) as? [[String: Any]] ?? []
        l.append(["t": texte, "raw": brut, "mode": mode, "d": Date().timeIntervalSince1970 * 1000])
        UserDefaults.standard.set(Array(l.suffix(50)), forKey: cle)
    }
    static func prendre() -> [[String: Any]] {
        let l = UserDefaults.standard.array(forKey: cle) as? [[String: Any]] ?? []
        UserDefaults.standard.removeObject(forKey: cle)
        return l
    }
}
