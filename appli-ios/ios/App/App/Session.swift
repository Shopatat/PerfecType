import AVFoundation
import UIKit

/// Session d'écoute pour le clavier, façon Typeless.
/// Ouverte quand le clavier lance l'appli : le micro reste allumé en arrière-plan (point orange de l'iPhone)
/// pendant DUREE_SESSION après la dernière dictée. Pendant ce temps, le clavier démarre et arrête l'écoute
/// lui-même (ordres par l'App Group), sans repasser par l'appli. On n'enregistre que entre « dicter » et « arrêter ».
/// Les longues dictées sont coupées en morceaux de 20 à 45 s (Voxtral) dans un silence, transcrits pendant qu'on parle.
final class SessionDictee {
    static let shared = SessionDictee()

    private let DUREE_SESSION: TimeInterval = 60 * 60 // sans micro allumé entre deux dictées, on peut garder longtemps (comme Typeless)
    // Voxtral (~4 s par morceau) : morceaux de 20 à 45 s, le dernier, attendu à l'arrêt, reste petit
    private let MORCEAU_MIN: TimeInterval = 20
    private let MORCEAU_MAX: TimeInterval = 45
    // Dictée oubliée (24/12) : on l'arrête, texte gardé, après 3 min de silence, ou 30 min si le clavier n'est plus affiché
    // (dans un lieu bruyant, le silence ne vient jamais). Aucune limite tant qu'on parle, clavier affiché.
    private let SILENCE_MAX: TimeInterval = 3 * 60
    private let OUBLI_MAX: TimeInterval = 30 * 60

    private var moteur = AVAudioEngine()          // le micro ; recréé à chaque démarrage (plantage du 02/12)
    private var essaisMicro = 0                   // relances refusées d'affilée (Bluetooth qui change de route)
    private let veille = AVAudioEngine()          // du silence joué entre deux dictées : garde l'appli éveillée sans micro
    private let lecteur = AVAudioPlayerNode()
    private static let formatVeille = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    // Sons de début et de fin d'écoute (v41, choisis par Fabien), embarqués avec l'appli web (public/sons).
    // v43 : joués par le moteur de veille, qui tourne déjà (avec 1.41, un AVAudioPlayer à part ouvrait un nouveau
    // circuit audio juste quand le micro passe en sourdine : session fermée pendant « Je polis… », AirPods branchés).
    private let lecteurSons = AVAudioPlayerNode()
    private lazy var sonDebut = Self.chargerSon("debut")
    private lazy var sonFin = Self.chargerSon("fin")
    private var ignorerJusqua = Date.distantPast    // le son de début ne doit pas finir dans la dictée
    private var microVoulu = false
    private var travaux = 0                         // dictées en cours de mise au propre (fil principal)
    private var interrompu: Date?                   // appel ou Siri en cours : on ne relance pas l'audio (fil principal)
    private var tacheFond = UIBackgroundTaskIdentifier.invalid
    private var fermerApres: String?                // micro perdu pendant une mise au propre : on ferme après, pas pendant
    private var travauxEnCours: [UUID: Task<Void, Never>] = [:] // pour « ✕ » dans le clavier (fil principal)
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
    private var dernierSon = Date()                // dernière fois qu'on a entendu quelque chose pendant l'écoute

    /// Une dictée = des morceaux transcrits au fil de l'eau, puis un passage chez Claude.
    final class Dictee {
        let id = UUID().uuidString                 // son dossier dans EnAttente
        let mode: String
        let contexte: String                       // texte déjà écrit dans le champ (dicter seulement)
        let appli: String                          // appli où l'on dicte (identifiant), indice de forme en Auto
        var presse = ""                            // Demande : texte copié par la personne (v38)
        var precedente = ""                        // v53 : dictée d'avant dans la même appli (moins de 15 min), pour Claude
        var biais: [String] = []                   // v53 : noms et phrase d'avant, pour Voxtral (context_bias)
        let debut = Date()
        var fin: Date?                             // fin de l'écoute : la durée part dans Activité (v41)
        var taches: [Task<String?, Never>] = []
        var fichiers: [URL] = []                   // un par tâche : l'audio, gardé si sa transcription rate
        var debuts: [Date] = []                    // un par tâche : début du morceau
        var erreur: String?
        var arret = Date()                         // l'écoute s'est arrêtée (différent de `fin` pour une dictée oubliée)
        var mesure: [String: Any] = [:]
        init(mode: String, contexte: String, appli: String) { self.mode = mode; self.contexte = contexte; self.appli = appli }
    }

    private var r: UserDefaults? { Partage.reglages }

    /// Dernière dictée mise au propre (v53) : la suivante dans la même appli, moins de 15 min après, la voit en <precedente>.
    private var derniere: (texte: String, appli: String, date: Date)?

    private init() {
        // Le WAV forcé a pu l'être par un fichier envoyé avant d'être refermé (24/12) : l'AAC, 8 fois plus léger, a droit à un nouvel essai
        if !UserDefaults.standard.bool(forKey: "mistralWavRevu") {
            UserDefaults.standard.removeObject(forKey: "mistralWav")
            UserDefaults.standard.set(true, forKey: "mistralWavRevu")
        }
        // Dictées qu'un arrêt de l'appli a laissées en route : elles attendent dans le clavier (24/12)
        EnAttente.auLancement(ancienne: UserDefaults.standard.data(forKey: "dicteeEnAttente"))
        UserDefaults.standard.removeObject(forKey: "dicteeEnAttente")
        supprimerDemandees()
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
        RetourAuto.noterHote()
        let s = AVAudioSession.sharedInstance()
        if s.recordPermission == .denied {
            ecrireEtat("erreur", message: "Micro refusé : Réglages › PerfecType › Micro.")
            EcranClavier.montrer(); EcranClavier.texteParti()
            return
        }
        if s.recordPermission == .undetermined {
            s.requestRecordPermission { ok in
                if ok { DispatchQueue.main.async { self.ouvrirDepuisClavier(mode: mode) } }
            }
            return
        }
        guard ouvrir() else { return }
        if !Partage.groupeActif { ecrireEtat("erreur", message: Partage.messageSansGroupe); EcranClavier.montrer(); EcranClavier.texteParti(); return }
        demarrer(mode: mode)
        EcranClavier.montrer(demande: mode == "demande")
        // Le micro tourne : on rend la main tout de suite à l'appli d'origine (le clavier y affiche l'écoute)
        Partage.reglages?.set("", forKey: Partage.cleRetourDiag)
        RetourAuto.essayer()
    }

    /// « Réessayer » touché dans le clavier alors qu'aucune session ne tourne : l'appli s'ouvre, relance la dictée gardée
    /// (sans micro) et rend la main tout de suite à l'appli d'origine.
    func renvoyerDepuisClavier() {
        ouvertureClavier = Date()
        RetourAuto.noterHote()
        guard ouvrir() else { return }
        EcranClavier.montrer()
        renvoyer()
        Partage.reglages?.set("", forKey: Partage.cleRetourDiag)
        RetourAuto.essayer()
    }

    @discardableResult
    func ouvrir() -> Bool {
        if ouverte { derniereActivite = Date(); reprendre(); return true }
        do {
            try allumerVeille()
        } catch {
            ecrireEtat("erreur", message: "Le micro n'a pas pu démarrer.")
            return false
        }
        ouverte = true
        derniereActivite = Date()
        supprimerDemandees()
        battement?.invalidate()
        battement = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.battre() }
        battement?.tolerance = 0.3
        battre()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reconfiguration), name: .AVAudioEngineConfigurationChange, object: nil)
        return true
    }

    /// Catégorie audio « lecture et enregistrement », active. La page web (WKWebView) peut la changer quand elle passe
    /// en arrière-plan : on la remet à chaque fois (bug du build 108).
    private func activerSession() throws {
        let s = AVAudioSession.sharedInstance()
        if s.category != .playAndRecord || !s.categoryOptions.contains(.mixWithOthers) {
            try s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth, .defaultToSpeaker])
            try? s.setAllowHapticsAndSystemSoundsDuringRecording(true) // sinon iOS peut couper les vibrations pendant l'écoute
        }
        try s.setActive(true)
    }

    /// Façon Typeless (remarque de Fabien le 01/12) : entre deux dictées, pas de micro (pas de point orange), juste
    /// du silence joué en boucle pour qu'iOS laisse l'appli éveillée. Le micro s'allume au moment de dicter.
    private func allumerVeille() throws {
        try activerSession()
        if veille.isRunning { return }
        let fmt = Self.formatVeille
        if lecteur.engine == nil { veille.attach(lecteur) }
        if lecteurSons.engine == nil { veille.attach(lecteurSons) }
        veille.connect(lecteur, to: veille.mainMixerNode, fromBus: 0, toBus: 0, format: fmt)
        veille.connect(lecteurSons, to: veille.mainMixerNode, fromBus: 0, toBus: 1, format: fmt)
        lecteurSons.volume = 0.7
        lecteurSons.stop() // vide un son resté en file pendant que le moteur était coupé
        guard let silence = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 44100) else { return }
        silence.frameLength = 44100 // des zéros
        veille.prepare()
        try veille.start()
        lecteur.scheduleBuffer(silence, at: nil, options: .loops)
        lecteur.play()
        lecteurSons.play() // tourne à vide ; jouer() ne fait que déposer un son dans sa file
    }

    /// Le micro reste branché toute la session : iOS interdit de le DÉMARRER quand l'appli est en arrière-plan
    /// (« micro refusé en arrière-plan », build 124), mais laisse continuer un micro déjà allumé. Entre deux dictées
    /// il est en sourdine (iOS 17+), ce qui doit éteindre le point orange, et on ignore ce qu'il entend.
    private func allumerMicro() throws {
        try activerSession()
        if moteur.isRunning { sourdine(false); return }
        // Plantage du 02/12 (1.34, AirPods qui se connectent) : après un changement de route audio, l'ancien moteur
        // garde un format périmé et installTap lève une exception Objective-C (impossible à rattraper en Swift).
        // On repart donc d'un moteur neuf, on vérifie le format réel du micro, et le tap prend le format du bus (nil).
        moteur.inputNode.removeTap(onBus: 0)
        moteur.stop()
        moteur = AVAudioEngine()
        let entree = moteur.inputNode
        let materiel = entree.inputFormat(forBus: 0)
        guard AVAudioSession.sharedInstance().isInputAvailable, materiel.sampleRate > 0, materiel.channelCount > 0,
              entree.outputFormat(forBus: 0).sampleRate > 0 else { throw ErreurIA(message: "Micro indisponible.") }
        audio.async { self.convertisseur = nil } // refait au premier son reçu, au bon format
        entree.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in
            self?.audio.async { self?.recevoir(buffer) }
        }
        moteur.prepare()
        try moteur.start()
        microVoulu = true
        sourdine(false)
    }

    private func sourdine(_ oui: Bool) {
        if #available(iOS 17.0, *) { try? AVAudioApplication.shared.setInputMuted(oui) }
    }

    /// Fin de dictée : micro en sourdine, mais toujours branché (pour la prochaine dictée depuis le clavier).
    private func microEnPause() {
        if moteur.isRunning { sourdine(true) } else { eteindreMicro() }
    }

    private func eteindreMicro() {
        microVoulu = false
        moteur.inputNode.removeTap(onBus: 0)
        moteur.stop()
        sourdine(false)
    }

    /// Remet en route ce que quelque chose a coupé (page web, changement d'écouteurs, fin d'appel…).
    func reprendre() {
        guard ouverte else { return }
        // Pendant un appel, relancer l'audio échoue et fermait la session, texte compris : on attend la fin. Elle n'est pas
        // toujours annoncée par iOS, d'où la limite de 2 min.
        if let i = interrompu {
            if Date().timeIntervalSince(i) < 120 { return }
            interrompu = nil
        }
        let bonneCategorie = AVAudioSession.sharedInstance().category == .playAndRecord
        if !veille.isRunning || !bonneCategorie {
            veille.stop()
            do { try allumerVeille() } catch {
                // Un texte est en route : on ferme après, pas pendant
                if travaux > 0 || nouvelleEnCours { fermerApres = "audio coupé, impossible de le relancer"; return }
                fermer(raison: "audio coupé, impossible de le relancer"); return
            }
        }
        if microVoulu, !moteur.isRunning || !bonneCategorie {
            // Si iOS refuse de le relancer (appli en arrière-plan), la session ne sert plus à rien : on la ferme,
            // pour que le prochain appui sur le clavier passe directement par l'appli (bug du 01/12).
            // Pendant un changement d'écouteurs, le micro est indisponible une seconde ou deux : on laisse
            // le battement (chaque seconde) réessayer avant de fermer.
            do { try allumerMicro(); essaisMicro = 0 } catch {
                essaisMicro += 1
                guard essaisMicro >= 5 else { return }
                essaisMicro = 0
                // Une dictée est encore chez Mistral ou Claude : la veille garde l'appli éveillée, on la laisse finir
                // et on ne ferme qu'après (avant, la session se fermait pendant « Je polis… » et le texte était perdu).
                if travaux > 0 { microVoulu = false; fermerApres = "micro coupé par iOS"; return }
                fermer(raison: "micro coupé par iOS")
                return
            }
            audio.async { if self.fichier == nil { DispatchQueue.main.async { self.sourdine(true) } } }
        }
    }

    /// L'appli passe en arrière-plan avec la session ouverte : on vérifie que l'audio tourne encore, juste après
    /// et un peu plus tard (la page web touche à l'audio en se cachant).
    func appliEnArrierePlan() {
        guard ouverte else { return }
        for d in [0.2, 1.0, 3.0] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { self.reprendre() } }
    }

    @objc private func reconfiguration() {
        // La route audio (AirPods…) se stabilise en un instant : on attend un peu avant de rebrancher.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.reprendre() }
    }

    func fermer(raison: String = "fermée") {
        guard ouverte else { return }
        audio.async { if self.fichier != nil { self.terminerDictee() } }
        battement?.invalidate(); battement = nil
        eteindreMicro()
        lecteur.stop()
        lecteurSons.stop()
        veille.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        ouverte = false
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        r?.set("\(raison) (\(f.string(from: Date())))", forKey: Partage.cleFin)
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleDateFin)
        r?.set(0, forKey: Partage.cleVue)
        Partage.poster(Partage.notifEtat)
        NotificationCenter.default.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: .AVAudioEngineConfigurationChange, object: nil)
    }

    /// L'appli passe au premier plan : on rend le micro à l'appli web (sauf si c'est le clavier qui vient de l'ouvrir,
    /// ou si une dictée est en cours).
    func appliAuPremierPlan() {
        interrompu = nil
        guard ouverte, Date().timeIntervalSince(ouvertureClavier) > 3 else { return }
        audio.async {
            guard self.fichier == nil else { return }
            DispatchQueue.main.async { self.fermer(raison: "appli ouverte à la main") }
        }
    }

    /// Tant que la session du clavier est ouverte, la page web ne doit pas prendre le micro (elle couperait celui de la session).
    var occupee: Bool { ouverte }

    private func battre() {
        // Sans regarder l'état affiché : après un message (« rien entendu », « Consigne gardée »…) il reste sur « erreur »,
        // et le micro restait branché toute la nuit (24/12)
        if Date().timeIntervalSince(derniereActivite) > DUREE_SESSION, travaux == 0, !nouvelleEnCours {
            fermer(raison: "1 h sans dictée"); return
        }
        reprendre()
        guard ouverte else { return }
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleVue)
    }

    @objc private func interruption(_ n: Notification) {
        // Appel téléphonique, Siri… : on garde ce qui a été dit, et on reprend le micro à la fin si on peut.
        guard let t = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        if t == AVAudioSession.InterruptionType.began.rawValue {
            DispatchQueue.main.async {
                self.interrompu = Date()
                self.tenir() // iOS peut endormir l'appli pendant l'appel : on lui demande le temps de finir le texte
                self.arreter()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self.travaux == 0 { self.lacher() } }
            }
        } else {
            DispatchQueue.main.async { self.interrompu = nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.reprendre()
                if self.ouverte, !self.veille.isRunning { self.fermer(raison: "interrompue (appel, Siri…)") }
            }
        }
    }

    // MARK: - Ordres du clavier

    private func lireOrdre() {
        guard let r, Date().timeIntervalSince1970 - r.double(forKey: Partage.cleDateOrdre) < 5 else { return }
        let ordre = r.string(forKey: Partage.cleOrdre) ?? ""
        r.set(0, forKey: Partage.cleDateOrdre) // consommé
        switch ordre {
        case "dicter", "demande":
            r.set("", forKey: Partage.cleRetourDiag) // dictée lancée depuis le clavier : pas de retour à faire
            // Session fermée : depuis l'arrière-plan, iOS refuserait le micro. On le dit tout de suite au clavier,
            // qui passe alors par l'appli (au lieu de faire semblant d'écouter).
            guard ouverte else { ecrireEtat("erreur", message: "Session fermée."); return }
            demarrer(mode: ordre)
        case "renvoyer":
            guard ouverte else { ecrireEtat("erreur", message: "Session fermée."); return }
            renvoyer()
        case "arreter":
            arreter()
            // Rien à arrêter (ordre « dicter » jamais reçu, session endormie…) : on le dit, sinon le clavier tourne dans le vide
            audio.async {
                guard self.dictee == nil else { return }
                DispatchQueue.main.async {
                    guard !self.nouvelleEnCours else { return }
                    // Déjà arrêtée juste avant l'ordre (appel, silence) : on redit qu'elle est au propre, le clavier ne lit que ce qui suit son ordre
                    if self.travaux > 0 { if self.etat == "travail" { self.ecrireEtat("travail") } }
                    else if self.etat == "ecoute" || self.etat == "repos" { self.ecrireEtat("repos") }
                }
            }
        case "annuler": annuler()
        case "abandonner": abandonner()
        case "supprimer": supprimerDemandees()
        default: break
        }
    }

    /// Le son entier, décodé une fois, au format du moteur de veille (44,1 kHz mono).
    private static func chargerSon(_ nom: String) -> AVAudioPCMBuffer? {
        guard let u = Bundle.main.url(forResource: nom, withExtension: "m4a", subdirectory: "public/sons"),
              let f = try? AVAudioFile(forReading: u), f.length > 0,
              let brut = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: brut)) != nil else { return nil }
        let cible = formatVeille
        if brut.format == cible { return brut }
        let taille = AVAudioFrameCount(Double(brut.frameLength) * cible.sampleRate / brut.format.sampleRate) + 4096
        guard let conv = AVAudioConverter(from: brut.format, to: cible),
              let sortie = AVAudioPCMBuffer(pcmFormat: cible, frameCapacity: taille) else { return nil }
        var donne = false
        var erreur: NSError?
        conv.convert(to: sortie, error: &erreur) { _, statut in
            if donne { statut.pointee = .endOfStream; return nil }
            donne = true
            statut.pointee = .haveData
            return brut
        }
        return erreur == nil && sortie.frameLength > 0 ? sortie : nil
    }

    private var sonsActifs: Bool { r?.object(forKey: Partage.cleSons) as? Bool ?? true }

    /// Joue un son par-dessus ce qui passe (session mixWithOthers), réglable dans PerfecType › Réglages.
    private func jouer(_ son: AVAudioPCMBuffer?) {
        guard sonsActifs, let son, veille.isRunning else { return }
        lecteurSons.scheduleBuffer(son, at: nil, options: .interrupts)
    }

    func demarrer(mode: String) {
        derniereActivite = Date()
        // Une dictée tourne déjà (clavier quitté en parlant) : on la montre telle quelle, sans relancer ni le micro ni le son
        let reprise = audio.sync { () -> Bool in
            guard let d = dictee else { return false }
            dernierSon = Date()
            r?.set(d.mode, forKey: Partage.cleMode)
            r?.set(d.debut.timeIntervalSince1970, forKey: Partage.cleDebut)
            ecrireEtat("ecoute")
            return true
        }
        if reprise { return }
        interrompu = nil
        // Le texte déjà écrit dans le champ (déposé par le clavier juste avant l'ordre) : Claude continue la phrase au lieu de repartir de zéro
        // En Demande : le texte visé par le clavier (sélection, dernière dictée ou texte avant le curseur), en entier
        let depose = r?.string(forKey: Partage.cleContexte) ?? ""
        let contexte = mode == "dicter" ? String(depose.suffix(1000)) : mode == "demande" ? depose : ""
        let appli = mode == "dicter" ? (r?.string(forKey: Partage.cleAppli) ?? "") : ""
        let presse = mode == "demande" ? String((r?.string(forKey: Partage.clePresse) ?? "").prefix(8000)) : ""
        // Contexte (v53) : la dictée d'avant au même endroit, et pour Voxtral les noms qui entourent la dictée
        var precedente = ""
        if mode == "dicter", let d = derniere, !appli.isEmpty, d.appli == appli, Date().timeIntervalSince(d.date) < 15 * 60,
           !contexte.contains(String(d.texte.prefix(80))) {
            precedente = String(d.texte.suffix(1500))
        }
        var biais = Array((IA.termes(String(contexte.suffix(4000))) + IA.termes(precedente)).prefix(40))
        let phrase = mode == "dicter" ? IA.dernierePhrase(contexte) : ""
        if !phrase.isEmpty { biais.append(phrase) }
        do {
            try allumerMicro()
            // Une sonnerie ne coupe plus l'enregistrement (l'appel décroché, si)
            try? AVAudioSession.sharedInstance().setPrefersNoInterruptionsFromSystemAlerts(true)
        } catch {
            ecrireEtat("erreur", message: "Le micro n'a pas démarré. Retouche le micro.")
            fermer(raison: "micro refusé en arrière-plan")
            return
        }
        jouer(sonDebut)
        let blanc = sonsActifs && sonDebut != nil ? 0.32 : 0 // le son de début dure 0,3 s : on ne l'enregistre pas
        audio.async {
            guard self.dictee == nil else { return }
            self.ignorerJusqua = Date().addingTimeInterval(blanc)
            self.dictee = Dictee(mode: mode, contexte: contexte, appli: appli)
            self.dictee?.presse = presse
            self.dictee?.precedente = precedente
            self.dictee?.biais = biais
            self.dernierSon = Date()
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
            if let id = self.dictee?.id { EnAttente.oublier(id) }
            self.dictee = nil
            self.ecrireEtat("repos")
            DispatchQueue.main.async { self.microEnPause() }
        }
    }

    // MARK: - Enregistrement (file `audio`)

    /// Morceau en AAC 16 kHz mono à 32 kbit/s (v35) : 8 fois plus léger que le WAV, donc envoyé bien plus vite en 4G.
    /// C'est le format que la page web envoie déjà à Voxtral depuis l'iPhone. Si l'encodeur refuse, on reste en WAV.
    static let reglagesAAC: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                             AVEncoderBitRateKey: 32000]
    static let reglagesWAV: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                             AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]

    private func nouveauMorceau() {
        guard let d = dictee else { return }
        let base = EnAttente.dossier(d.id).appendingPathComponent("morceau-\(d.taches.count)")
        let aac = base.appendingPathExtension("m4a"), wav = base.appendingPathExtension("wav")
        if let f = try? AVAudioFile(forWriting: aac, settings: Self.reglagesAAC, commonFormat: .pcmFormatFloat32, interleaved: false) {
            fichier = f; urlMorceau = aac
        } else {
            fichier = try? AVAudioFile(forWriting: wav, settings: Self.reglagesWAV, commonFormat: .pcmFormatFloat32, interleaved: false)
            urlMorceau = wav
        }
        debutMorceau = Date()
    }

    private func recevoir(_ buffer: AVAudioPCMBuffer) {
        guard fichier != nil else { return }
        let niveau = Self.niveau(buffer)
        if Date().timeIntervalSince(dernierNiveau) > 0.06 {
            dernierNiveau = Date()
            r?.set(niveau, forKey: Partage.cleNiveau)
        }
        guard Date() >= ignorerJusqua else { return }
        if convertisseur?.inputFormat != buffer.format { convertisseur = AVAudioConverter(from: buffer.format, to: format16k) }
        guard let conv = convertisseur else { return }
        let ratio = format16k.sampleRate / buffer.format.sampleRate
        guard let sortie = AVAudioPCMBuffer(pcmFormat: format16k, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32) else { return }
        var fourni = false
        var err: NSError?
        conv.convert(to: sortie, error: &err) { _, statut in
            if fourni { statut.pointee = .noDataNow; return nil }
            fourni = true; statut.pointee = .haveData; return buffer
        }
        ecrire(sortie)

        // Coupe dans un silence entre 20 et 45 s, pour transcrire pendant qu'on parle
        silencieux = niveau < 0.04
        if !silencieux { dernierSon = Date() }
        if oubliee() { return }
        let duree = Date().timeIntervalSince(debutMorceau)
        if duree > MORCEAU_MAX || (duree > MORCEAU_MIN && silencieux) {
            envoyerMorceau()
            nouveauMorceau()
        }
    }

    /// À part, pour que rien ne retienne le fichier quand `envoyerMorceau` le referme juste après.
    private func ecrire(_ sortie: AVAudioPCMBuffer) {
        if sortie.frameLength > 0 { try? fichier?.write(from: sortie) }
    }

    /// Dictée oubliée : elle s'arrête toute seule et son texte arrive comme d'habitude. Vrai si elle vient d'être arrêtée.
    private func oubliee() -> Bool {
        guard let d = dictee else { return false }
        let silence = Date().timeIntervalSince(dernierSon) > SILENCE_MAX
        let seule = Date().timeIntervalSince(d.debut) > OUBLI_MAX
            && Date().timeIntervalSince1970 - (r?.double(forKey: Partage.cleVoileVu) ?? 0) > 10
        guard silence || seule else { return false }
        terminerDictee(silenceDepuis: silence ? dernierSon.addingTimeInterval(1) : nil)
        DispatchQueue.main.async { self.derniereActivite = Date() }
        return true
    }

    private static func niveau(_ b: AVAudioPCMBuffer) -> Double {
        guard let c = b.floatChannelData?[0], b.frameLength > 0 else { return 0 }
        var m: Float = 0
        for i in stride(from: 0, to: Int(b.frameLength), by: 4) { m = max(m, abs(c[i])) }
        return Double(min(1, m * 2))
    }

    private func envoyerMorceau() {
        guard let d = dictee, let url = urlMorceau else { return }
        if #available(iOS 18.0, *) { fichier?.close() } // l'en-tête du fichier doit être complet avant l'envoi
        fichier = nil // ferme le fichier (l'AAC finit de s'écrire ici)
        urlMorceau = nil
        var config = ConfigClavier.lire() ?? ConfigClavier()
        config.biais = d.biais
        d.fichiers.append(url)
        d.debuts.append(debutMorceau)
        var fiche = EnAttente.Contenu(id: d.id, date: d.debut)
        fiche.mode = d.mode; fiche.contexte = d.contexte; fiche.appli = d.appli; fiche.presse = d.presse; fiche.precedente = d.precedente
        fiche.forme = r?.string(forKey: Partage.cleForme) ?? "auto"
        EnAttente.ajouterMorceau(fiche, fichier: url.lastPathComponent)
        let id = d.id, i = d.taches.count
        d.taches.append(Task {
            do {
                let t = try await IA.transcrireAvecEssais(url, config: config)
                EnAttente.noterTexte(id, i, t)
                return t
            } catch {
                d.erreur = (error as? ErreurIA)?.message ?? "La transcription a échoué."
                return nil
            }
        })
    }

    /// `silenceDepuis` : dictée oubliée, tout ce qui a commencé après n'est que du silence (Voxtral pourrait y inventer des mots).
    private func terminerDictee(silenceDepuis: Date? = nil) {
        guard let d = dictee else { return }
        ecrireEtat("travail") // tout de suite : fermer le fichier son prend un instant, et le clavier rouvrait son voile
        d.fin = silenceDepuis ?? Date()
        envoyerMorceau()
        if let s = silenceDepuis {
            for i in d.taches.indices where d.debuts[i] > s {
                d.taches[i].cancel()
                d.taches[i] = Task { "" }
                EnAttente.noterTexte(d.id, i, "")
            }
        }
        d.arret = Date()
        d.mesure["silenceMs"] = Int(d.arret.timeIntervalSince(dernierSon) * 1000) // du dernier son à l'appui
        dictee = nil
        r?.set(0, forKey: Partage.cleNiveau)
        DispatchQueue.main.async { // le point orange s'éteint dès la fin de la dictée
            self.microEnPause()
            self.jouer(self.sonFin)
            self.lancerTravail { await self.finir(d) }
        }
    }

    // MARK: - Transcription puis Claude

    /// Une autre dictée a commencé pendant que celle-ci se finissait (on peut relancer le micro dès « Je lisse… »).
    /// Mise au propre suivie (fil principal) : la session ne se ferme pas pendant, et « ✕ » du clavier peut l'arrêter.
    private func lancerTravail(_ corps: @escaping () async -> Void) {
        let id = UUID()
        travaux += 1
        tenir()
        travauxEnCours[id] = Task {
            await corps()
            await MainActor.run { self.travauxEnCours[id] = nil; self.travailFini() }
        }
    }

    /// « ✕ » pendant « Je polis… » : le travail en cours s'arrête. Une nouvelle dictée est annulée, une dictée renvoyée se remet
    /// en attente. Celles qui attendaient déjà ne bougent pas (24/12, avant tout était effacé).
    func abandonner() {
        travauxEnCours.values.forEach { $0.cancel() }
        if !nouvelleEnCours { ecrireEtat("repos") }
    }

    /// « ✕ » à côté de « Une dictée attend » : le clavier compte, l'appli efface.
    private func supprimerDemandees() {
        let n = r?.integer(forKey: Partage.cleSupprimer) ?? 0
        guard n > 0 else { return }
        r?.set(0, forKey: Partage.cleSupprimer)
        EnAttente.supprimer(n)
    }

    /// Quelques dizaines de secondes demandées à iOS pour finir un texte même si l'audio s'arrête (appel).
    private func tenir() {
        guard tacheFond == .invalid else { return }
        tacheFond = UIApplication.shared.beginBackgroundTask(withName: "dictee") { [weak self] in self?.lacher() }
    }
    private func lacher() {
        guard tacheFond != .invalid else { return }
        UIApplication.shared.endBackgroundTask(tacheFond)
        tacheFond = .invalid
    }

    private func travailFini() {
        travaux = max(0, travaux - 1)
        if travaux == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if self.travaux == 0 { self.lacher() } } }
        guard travaux == 0, let raison = fermerApres else { return }
        fermerApres = nil
        if ouverte, !nouvelleEnCours { fermer(raison: raison) }
    }

    private var nouvelleEnCours: Bool { audio.sync { dictee != nil } }

    private func finir(_ d: Dictee) async {
        // Erreur d'une dictée précédente pendant qu'une nouvelle écoute : on ne la montre pas (le voile se fermerait)
        func echec(_ m: String) { if !nouvelleEnCours { ecrireEtat("erreur", message: m) } }
        var textes: [String?] = []
        // « ✕ » coupe aussi les transcriptions en route
        textes = await withTaskCancellationHandler {
            var l: [String?] = []
            for t in d.taches { l.append(await t.value) }
            return l
        } onCancel: { d.taches.forEach { $0.cancel() } }
        // Morceau raté pendant la dictée (tunnel, réseau coupé…) : un dernier essai, le réseau est peut-être revenu.
        // Tous à la fois et une seule tentative chacun : hors réseau, on le sait en quelques secondes (24/12, avant : jusqu'à une minute)
        var config = ConfigClavier.lire() ?? ConfigClavier()
        config.biais = d.biais
        let rates = textes.indices.filter { textes[$0] == nil && $0 < d.fichiers.count }
        if !rates.isEmpty, !Task.isCancelled {
            let c = config, fichiers = d.fichiers
            await withTaskGroup(of: (Int, String?).self) { g in
                for i in rates { g.addTask { (i, try? await Self.retranscrire(fichiers[i], config: c, essais: 1)) } }
                for await (i, t) in g { textes[i] = t; if let t { EnAttente.noterTexte(d.id, i, t) } }
            }
        }
        d.mesure["morceaux"] = d.taches.count
        d.mesure["rates"] = rates.count
        d.mesure["transcritMs"] = Int(Date().timeIntervalSince(d.arret) * 1000) // de l'arrêt au texte brut complet
        if Task.isCancelled { EnAttente.oublier(d.id); return } // « ✕ » dans le clavier
        let idForme = r?.string(forKey: Partage.cleForme) ?? "auto"
        let secondes = d.fin.map { $0.timeIntervalSince(d.debut) } ?? 0
        EnAttente.completer(d.id, forme: idForme, secondes: secondes)
        if textes.contains(where: { $0 == nil }) {
            // Rien n'est perdu : l'audio des morceaux ratés est gardé, « Réessayer » dans le clavier le relance
            EnAttente.garder(d.id)
            Mesures.ajouter(d.mesure, d.debut, d.fin, erreur: "transcription")
            echec((d.erreur ?? "La transcription a échoué.") + " Touche ici pour réessayer.")
            return
        }
        if etat == "travail", !nouvelleEnCours { ecrireEtat("travail") } // le clavier voit que ça avance
        let avantClaude = Date()
        let arrivee = await lisser(id: d.id, mode: d.mode, brut: Self.assembler(textes), contexte: d.contexte, appli: d.appli, presse: d.presse, idForme: idForme,
                                   premiere: true, secondes: secondes, precedente: d.precedente, echec: echec)
        if arrivee || Task.isCancelled { EnAttente.oublier(d.id) }
        if Task.isCancelled { return }
        d.mesure["claudeMs"] = Int(Date().timeIntervalSince(avantClaude) * 1000)
        d.mesure["totalMs"] = Int(Date().timeIntervalSince(d.arret) * 1000)
        Mesures.ajouter(d.mesure, d.debut, d.fin, erreur: etat == "erreur" ? "message" : "")
    }

    /// Un morceau déjà raté, retenté. Audio inutilisable (vide, moins de 0,3 s, impossible à ouvrir) : il ne passera jamais,
    /// on le compte comme vide au lieu de garder la dictée en attente pour toujours (boucle du 03/12). Un refus de Mistral
    /// sur un son valable ne jette plus rien (24/12) : la dictée reste gardée, « ✕ » la supprime.
    private static func retranscrire(_ f: URL, config: ConfigClavier, erreur: Bool = false, essais: Int = 3) async throws -> String? {
        let taille = ((try? FileManager.default.attributesOfItem(atPath: f.path))?[.size] as? NSNumber)?.intValue ?? 0
        let duree = (try? AVAudioFile(forReading: f)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
        guard taille > 1024, duree >= 0.3 else { try? FileManager.default.removeItem(at: f); return "" }
        do {
            let t = try await IA.transcrireAvecEssais(f, config: config, essais: essais)
            try? FileManager.default.removeItem(at: f)
            return t
        } catch let e as ErreurIA where e.illisible {
            try? FileManager.default.removeItem(at: f)
            return ""
        } catch {
            if erreur { throw error }
            return nil
        }
    }

    private static func assembler(_ textes: [String?]) -> String {
        textes.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// « Réessayer » : la dictée gardée repart (morceaux pas encore transcrits, puis Claude).
    func renvoyer() {
        // Dictée gardée illisible ou disparue : on oublie aussi l'avis du clavier, sinon il la repropose en boucle (03/12)
        guard let a = EnAttente.reprendre() else { ecrireEtat("erreur", message: "Plus de dictée à réessayer."); return }
        derniereActivite = Date()
        ecrireEtat("travail")
        lancerTravail {
            func echec(_ m: String) { if !self.nouvelleEnCours { self.ecrireEtat("erreur", message: m) } }
            let config = ConfigClavier.lire() ?? ConfigClavier()
            var textes = a.textes
            var raison: String?
            for i in textes.indices where textes[i] == nil {
                if Task.isCancelled { break }
                guard let f = EnAttente.audio(a, i) else { textes[i] = ""; continue }
                do { textes[i] = try await Self.retranscrire(f, config: config, erreur: true); EnAttente.noterTexte(a.id, i, textes[i] ?? "") }
                catch { raison = (error as? ErreurIA)?.message; break } // le réseau manque encore : inutile d'essayer les suivants
            }
            if Task.isCancelled { EnAttente.garder(a.id); return } // « ✕ » dans le clavier : elle se remet en attente
            if textes.contains(where: { $0 == nil }) {
                EnAttente.garder(a.id)
                echec((raison ?? "Toujours pas de réseau.") + " Touche ici pour réessayer.")
                return
            }
            let arrivee = await self.lisser(id: a.id, mode: a.mode, brut: Self.assembler(textes), contexte: a.contexte, appli: a.appli, presse: a.presse, idForme: a.forme,
                                            premiere: false, secondes: a.secondes, precedente: a.precedente, echec: echec)
            if arrivee { EnAttente.oublier(a.id) } else if Task.isCancelled { EnAttente.garder(a.id) }
        }
    }

    /// Transcription complète → Claude → texte déposé. Si Claude ne répond pas, la transcription est gardée pour « Réessayer »
    /// (et, la première fois, rangée dans l'Historique telle quelle, pour ne jamais la perdre).
    /// Rend vrai quand la dictée est arrivée à bon port (ou vide) : sa fiche peut disparaître.
    private func lisser(id: String, mode: String, brut: String, contexte: String, appli: String, presse: String = "", idForme: String, premiere: Bool,
                        secondes: Double = 0, precedente: String = "", echec: (String) -> Void) async -> Bool {
        guard !brut.isEmpty else { echec("Je n'ai rien entendu."); return true }
        guard let c = ConfigClavier.lire(), !c.systeme.isEmpty else {
            EnAttente.garder(id)
            echec("Ouvre PerfecType une fois pour régler le clavier."); return false
        }
        var consigne: (titre: String, texte: String)?
        do {
            if mode == "demande" {
                // Avec un texte visé (v37) : Claude le remplace (<remplace>) ou ajoute à la suite (<texte>)
                let surTexte = !contexte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && !(c.demandeTexteSysteme ?? "").isEmpty && !(c.demandeTexteMessage ?? "").isEmpty
                // La date et l'heure de la personne, et ce qu'elle a copié (v38) : questions, calculs, réponses à un message copié
                let maintenant = Self.formatMaintenant.string(from: Date())
                let entete = "<maintenant>\(maintenant)</maintenant>\n\n"
                    + (presse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "<presse_papiers>\n\(IA.echapper(presse))\n</presse_papiers>\n\n")
                let message = entete + (surTexte
                    ? (c.demandeTexteMessage ?? "").replacingOccurrences(of: "{{TEXTE}}", with: IA.echapper(contexte))
                        .replacingOccurrences(of: "{{DEMANDE}}", with: IA.echapper(brut))
                    : c.demandeMessage.replacingOccurrences(of: "{{DEMANDE}}", with: IA.echapper(brut)))
                let rep = try await IA.claude(systeme: surTexte ? (c.demandeTexteSysteme ?? "") : c.demandeSysteme,
                                              message: message,
                                              maxTokens: c.demandeMax, effort: IA.effort(brut, contexte, presse), config: c)
                if Task.isCancelled { return false }
                if let consigne = Self.extraire(rep, balise: "consigne"), !consigne.texte.isEmpty {
                    Consigne.garder(titre: consigne.titre ?? "Consigne", texte: consigne.texte)
                    echec("Consigne gardée : \(consigne.titre ?? "pour la prochaine dictée").")
                    return true
                }
                if surTexte, let nouveau = Self.extraire(rep, balise: "remplace")?.texte, !nouveau.isEmpty {
                    deposer(nouveau, brut: brut, mode: "demande", remplace: true)
                    return true
                }
                let texte = Self.extraire(rep, balise: "texte")?.texte ?? rep
                deposer(texte.trimmingCharacters(in: .whitespacesAndNewlines), brut: brut, mode: "demande")
            } else {
                // La forme choisie dans le clavier (Auto par défaut), sinon le prompt de l'appli tel quel
                // Forme éteinte dans l'appli depuis : la première allumée, comme l'affiche le clavier
                let formes = UserDefaults.standard.array(forKey: "formesClavier") as? [[String: String]] ?? []
                let forme = formes.first { $0["id"] == idForme } ?? formes.first
                var systeme = forme?["systeme"] ?? c.systeme
                let systemeConsigne = forme?["systemeConsigne"] ?? c.systemeConsigne
                consigne = Consigne.prendre()
                if let consigne, !systemeConsigne.isEmpty {
                    systeme = systemeConsigne.replacingOccurrences(of: "{{CONSIGNE}}", with: consigne.texte)
                }
                let deja = contexte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ""
                    : "<deja_ecrit>\n\(IA.echapper(contexte))\n</deja_ecrit>\n\n"
                // En Auto seulement : l'appli où l'on écrit guide la forme (Mail → Email, WhatsApp → Message…), règle dans blocAuto()
                let nomAppli = forme?["id"] == "auto" ? AppliHote.nom(appli) : nil
                let indice = nomAppli.map { "<appli>\(IA.echapper($0))</appli>\n\n" } ?? ""
                let avant = precedente.isEmpty ? "" : "<precedente>\n\(IA.echapper(precedente))\n</precedente>\n\n"
                let texte = try await IA.claude(systeme: systeme,
                                                message: indice + avant + deja + "<transcription>\n\(IA.echapper(brut))\n</transcription>",
                                                maxTokens: IA.jetons, effort: IA.effort(brut),
                                                delai: brut.count < 1000 ? 45 : 90, config: c)
                if Task.isCancelled { return false }
                let label = forme?["label"] ?? ""
                // Passages douteux (v42) : balises retirées du texte inséré, gardés pour l'Historique et le clavier
                let (propre, doutes) = Self.extraireDoutes(texte)
                if propre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, Self.motsUtiles(brut) >= 4 {
                    // Claude n'a rien gardé alors qu'il y avait de vrais mots : ils vont dans l'Historique (même règle que l'appli)
                    if premiere { Historique.ajouter(texte: brut, brut: brut, mode: mode, forme: "Pas lissée") }
                    echec("Rien à écrire. La dictée est dans l'Historique.")
                    return true
                }
                if !propre.isEmpty, !appli.isEmpty { DispatchQueue.main.async { self.derniere = (propre, appli, Date()) } }
                deposer(propre, brut: brut, mode: "dicter", forme: nomAppli.map { "\(label) (\($0))" } ?? label, secondes: secondes, doutes: doutes)
            }
            return true
        } catch {
            if let consigne { Consigne.garder(titre: consigne.titre, texte: consigne.texte) } // elle vaudra pour l'essai suivant
            if Task.isCancelled { return false } // « ✕ » dans le clavier
            EnAttente.garder(id)
            if premiere, mode != "demande" { Historique.ajouter(texte: brut, brut: brut, mode: mode, forme: "Pas lissée") }
            echec(((error as? ErreurIA)?.message ?? "Une erreur est survenue.") + " Touche ici pour réessayer.")
            return false
        }
    }

    private static func motsUtiles(_ s: String) -> Int {
        let vides: Set<String> = ["euh", "heu", "hum", "hm", "hmm", "mh", "bah", "ben", "bon", "voilà", "genre", "du", "coup", "en", "fait"]
        return s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty && !vides.contains($0) }.count
    }

    /// <doute entendu="à pli">appli</doute> → « appli » dans le texte, et ["t": "appli", "e": "à pli"] dans la liste (5 au plus).
    static func extraireDoutes(_ s: String) -> (String, [[String: String]]) {
        guard let re = try? NSRegularExpression(pattern: "<doute(?:\\s+entendu\\s*=\\s*\"([^\"]*)\")?\\s*>([\\s\\S]*?)</doute\\s*>",
                                                options: [.caseInsensitive]) else { return (s, []) }
        var doutes: [[String: String]] = []
        var res = ""
        var dernier = s.startIndex
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let r = Range(m.range, in: s), let rt = Range(m.range(at: 2), in: s) else { continue }
            let t = String(s[rt])
            res += s[dernier..<r.lowerBound]
            res += t
            dernier = r.upperBound
            let net = t.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !net.isEmpty, doutes.count < 5 else { continue }
            var d = ["t": t]
            if let re2 = Range(m.range(at: 1), in: s) {
                let e = s[re2].trimmingCharacters(in: .whitespacesAndNewlines)
                if !e.isEmpty, e != net { d["e"] = e }
            }
            doutes.append(d)
        }
        res += s[dernier...]
        res = res.replacingOccurrences(of: "</?doute\\b[^>]*>?", with: "", options: [.regularExpression, .caseInsensitive])
        return (res, doutes)
    }

    private static func extraire(_ s: String, balise: String) -> (titre: String?, texte: String)? {
        guard let re = try? NSRegularExpression(pattern: "<\(balise)(?:\\s+titre=\"([^\"]*)\")?\\s*>([\\s\\S]*?)(?:</\(balise)>|$)") ,
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let rt = Range(m.range(at: 2), in: s) else { return nil }
        let titre = Range(m.range(at: 1), in: s).map { String(s[$0]) }
        return (titre, String(s[rt]).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Copie de filet dans le presse-papiers ; on note son numéro pour que le clavier ne la renvoie pas comme « texte copié ».
    private func copier(_ texte: String) {
        DispatchQueue.main.async {
            UIPasteboard.general.string = texte
            Partage.reglages?.set(UIPasteboard.general.changeCount, forKey: Partage.clePresseNotre)
        }
    }

    static let formatMaintenant: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM yyyy, HH'h'mm"
        return f
    }()

    private func deposer(_ texte: String, brut: String, mode: String, forme: String = "", remplace: Bool = false, secondes: Double = 0,
                         doutes: [[String: String]] = []) {
        guard !texte.isEmpty else { ecrireEtat("erreur", message: "Je n'ai rien entendu."); return }
        if nouvelleEnCours {
            // Le clavier écoute déjà la suivante : ce texte va dans l'historique et le presse-papiers, sans toucher à l'écoute
            Historique.ajouter(texte: texte, brut: brut, mode: mode, forme: forme, secondes: secondes, doutes: doutes)
            copier(texte)
            return
        }
        r?.set(doutes.compactMap { $0["t"] }, forKey: Partage.cleDoutes) // le clavier les montre en jaune après l'insertion
        r?.set(texte, forKey: Partage.cleTexte)
        r?.set(remplace, forKey: Partage.cleRemplace)
        r?.set(Date().timeIntervalSince1970, forKey: Partage.cleDateTexte)
        Historique.ajouter(texte: texte, brut: brut, mode: mode, forme: forme, secondes: secondes, doutes: doutes)
        // Filet : le texte est aussi dans le presse-papiers, au cas où le clavier ne le reçoit pas
        copier(texte)
        derniereActivite = Date()
        ecrireEtat("repos")
        DispatchQueue.main.async { EcranClavier.texteParti() }
    }

    private var etat: String { r?.string(forKey: Partage.cleEtat) ?? "repos" }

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
    private static let file = DispatchQueue(label: "fr.shopatat.perfectype.historique") // deux dictées peuvent finir en même temps
    static func ajouter(texte: String, brut: String, mode: String, forme: String = "", secondes: Double = 0, doutes: [[String: String]] = []) {
        var e: [String: Any] = ["t": texte, "raw": brut, "mode": mode, "forme": forme, "d": Date().timeIntervalSince1970 * 1000]
        if secondes > 0 { e["s"] = (secondes * 10).rounded() / 10 } // durée de l'écoute, pour Activité (v41)
        if !doutes.isEmpty { e["doutes"] = doutes } // passages douteux, soulignés dans l'Historique (v42)
        file.sync {
            var l = UserDefaults.standard.array(forKey: cle) as? [[String: Any]] ?? []
            l.append(e)
            UserDefaults.standard.set(Array(l.suffix(300)), forKey: cle) // l'appli n'en affiche que 80, mais Activité les compte toutes
        }
    }
    /// Remise en deux temps (01/12) : la page lit, range dans son historique, puis confirme avec `oublier`.
    /// Avant, la liste était effacée dès la lecture : si l'appli repartait aussitôt (retour auto vers l'appli d'origine),
    /// la page était suspendue avant d'avoir rangé les dictées, et elles étaient perdues.
    static func lire() -> [[String: Any]] {
        UserDefaults.standard.array(forKey: cle) as? [[String: Any]] ?? []
    }
    static func oublier(jusqua: Double) {
        file.sync {
            let l = lire().filter { (($0["d"] as? Double) ?? 0) > jusqua }
            UserDefaults.standard.set(l, forKey: cle)
        }
    }
}

/// Durées des 50 dernières dictées du clavier, sur l'iPhone seulement (24/12) : savoir où passe le temps avant d'optimiser.
/// Ni texte, ni nom d'appli. Joint à l'export de sauvegarde.
enum Mesures {
    private static let cle = "mesuresClavier"
    private static let file = DispatchQueue(label: "fr.shopatat.perfectype.mesures")
    static func ajouter(_ m: [String: Any], _ debut: Date, _ fin: Date?, erreur: String) {
        var e = m
        e["d"] = Int(Date().timeIntervalSince1970)
        e["ecouteMs"] = Int((fin ?? Date()).timeIntervalSince(debut) * 1000)
        e["wav"] = UserDefaults.standard.bool(forKey: "mistralWav")
        if !erreur.isEmpty { e["erreur"] = erreur }
        file.sync { UserDefaults.standard.set(Array((lire() + [e]).suffix(50)), forKey: cle) }
    }
    static func lire() -> [[String: Any]] { UserDefaults.standard.array(forKey: cle) as? [[String: Any]] ?? [] }
}

/// L'appli où l'on dicte, donnée à Claude en Auto pour choisir la forme. Les plus courantes ont leur nom ;
/// une autre passe par son identifiant (Claude reconnaît la plupart : com.burbn.instagram…).
enum AppliHote {
    private static let noms: [String: String] = [
        "com.apple.mobilemail": "Mail", "com.google.Gmail": "Gmail", "com.microsoft.Office.Outlook": "Outlook",
        "com.readdle.smartemail": "Spark", "ch.protonmail.protonmail": "Proton Mail", "com.yahoo.Aerogram": "Yahoo Mail",
        "com.apple.MobileSMS": "Messages", "net.whatsapp.WhatsApp": "WhatsApp", "net.whatsapp.WhatsAppSMB": "WhatsApp Business",
        "ph.telegra.Telegraph": "Telegram", "org.whispersystems.signal": "Signal", "com.facebook.Messenger": "Messenger",
        "com.burbn.instagram": "Instagram", "com.hammerandchisel.discord": "Discord", "com.atebits.Tweetie2": "X",
        "com.tinyspeck.chatlyio": "Slack", "com.microsoft.skype.teams": "Teams", "com.linkedin.LinkedIn": "LinkedIn",
        "com.apple.mobilenotes": "Notes", "com.apple.reminders": "Rappels", "notion.id": "Notion", "md.obsidian": "Obsidian",
        "com.apple.Pages": "Pages", "com.microsoft.Office.Word": "Word", "com.google.Docs": "Google Docs",
        "com.anthropic.claude": "Claude", "com.openai.chat": "ChatGPT", "com.google.gemini": "Gemini",
        "com.microsoft.copilot": "Copilot", "ai.x.GrokApp": "Grok", "com.facebook.stellaapp": "Meta AI", // v42, demande de Fabien
        "com.apple.mobilesafari": "Safari", "com.google.chrome.ios": "Chrome",
    ]
    static func nom(_ id: String) -> String? {
        let id = id.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !id.hasPrefix("fr.shopatat.perfectype") else { return nil }
        return noms[id] ?? id
    }
}
