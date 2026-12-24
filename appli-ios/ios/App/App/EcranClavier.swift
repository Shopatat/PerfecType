import UIKit

/// Le petit écran qu'on voit quand le clavier ouvre l'appli (la première fois, ou quand la session a expiré) :
/// le violet de l'écoute, « J'écoute… », le chrono, et l'invitation à revenir à son appli (la dictée continue).
final class EcranClavier: UIView {
    private static weak var actuel: EcranClavier?

    private let fond = CAGradientLayer()
    private let orbe = UIView()
    private let chrono = UILabel()
    private let titre = UILabel()
    private let retour = UILabel()
    private let fleche = UIImageView(image: UIImage(systemName: "arrow.up.left"))
    private var minuteur: Timer?
    private let debut = Date()
    private var arrete = false

    static func montrer(demande: Bool = false) {
        // Sur la vue de l'appli elle-même (la fenêtre de la scène), puis remis devant un peu plus tard :
        // la page web, qui se charge en même temps, passait par-dessus (1.29 : on ne voyait jamais l'écran violet)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let fenetre = scenes.compactMap { ($0.delegate as? SceneDelegate)?.window }.first
            ?? scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        guard actuel == nil, let fenetre, let hote = fenetre.rootViewController?.view ?? Optional(fenetre) else { return }
        let e = EcranClavier(frame: hote.bounds)
        let sombre = hote.traitCollection.userInterfaceStyle == .dark // comme le clavier : pas de violet vif la nuit
        e.fond.colors = Partage.couleursVoile(demande: demande, sombre: sombre).map { UIColor(rgb: $0).cgColor }
        e.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hote.addSubview(e)
        actuel = e
        e.alpha = 0
        UIView.animate(withDuration: 0.25) { e.alpha = 1 }
        for d in [0.3, 1.0, 2.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak e] in
                guard let e else { return }
                e.superview?.bringSubviewToFront(e)
            }
        }
    }

    /// Le texte est parti vers le clavier (ou une erreur) : on le dit, puis on s'efface.
    static func texteParti() {
        guard let e = actuel else { return }
        let r = Partage.reglages
        let erreur = r?.string(forKey: Partage.cleEtat) == "erreur" ? (r?.string(forKey: Partage.cleMessage) ?? "") : ""
        e.minuteur?.invalidate()
        e.chrono.text = erreur.isEmpty ? "Prêt" : ""
        e.titre.text = erreur.isEmpty ? "Reviens à ton appli, le texte t'attend." : erreur
        DispatchQueue.main.asyncAfter(deadline: .now() + (erreur.isEmpty ? 4 : 6)) { e.fermer() }
    }

    static func cacherSiInactif() {
        // Juste après l'ouverture par le clavier, l'état « ecoute » n'est pas encore écrit (il l'est sur la file audio) :
        // sans ce délai, l'écran se refermait aussitôt affiché (bug du build 112, on voyait l'appli normale).
        guard let e = actuel, Date().timeIntervalSince(e.debut) > 3,
              e.arrete || Partage.reglages?.string(forKey: Partage.cleEtat) != "ecoute" else { return }
        e.fermer()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        fond.type = .radial
        fond.startPoint = CGPoint(x: 0.5, y: 0.42)
        fond.endPoint = CGPoint(x: 1.25, y: 1.1)
        layer.addSublayer(fond)

        orbe.backgroundColor = UIColor(white: 1, alpha: 0.14)
        orbe.layer.cornerRadius = 66
        orbe.layer.borderWidth = 1.5
        orbe.layer.borderColor = UIColor(white: 1, alpha: 0.35).cgColor
        let micro = UIImageView(image: UIImage(systemName: "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .medium)))
        micro.tintColor = .white
        micro.translatesAutoresizingMaskIntoConstraints = false
        orbe.addSubview(micro)
        for i in 0..<3 { ajouterAnneau(retard: Double(i) * 0.73) }

        chrono.font = UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .heavy)
        chrono.text = "0:00"
        titre.font = .systemFont(ofSize: 18, weight: .bold)
        titre.text = "J'écoute…"
        titre.numberOfLines = 0
        retour.font = .systemFont(ofSize: 15, weight: .medium)
        retour.text = "Reviens à ton appli avec ‹ en haut à gauche, je continue d'écouter.\nEnsuite, tout se fait depuis le clavier."
        // Diagnostic (builds de test) : pourquoi la session d'avant s'est fermée, si c'était il y a peu
        if let r = Partage.reglages, let fin = r.string(forKey: Partage.cleFin),
           Date().timeIntervalSince1970 - r.double(forKey: Partage.cleDateFin) < 30 * 60 {
            retour.text! += "\n\nSession d'avant : \(fin)"
        }
        // Diagnostic du retour automatique (builds de test) : mis à jour pendant que l'écran est affiché
        let diag = UILabel()
        diag.font = .systemFont(ofSize: 11, weight: .regular)
        diag.textColor = UIColor(white: 1, alpha: 0.6)
        diag.numberOfLines = 0
        diag.textAlignment = .center
        diag.translatesAutoresizingMaskIntoConstraints = false
        addSubview(diag)
        NSLayoutConstraint.activate([
            diag.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            diag.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            diag.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -120)
        ])
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak diag] t in
            guard let diag else { t.invalidate(); return }
            diag.text = "Retour auto : " + (Partage.reglages?.string(forKey: Partage.cleRetourDiag) ?? "pas encore tenté")
        }

        retour.numberOfLines = 0
        retour.alpha = 0.85
        fleche.tintColor = .white
        fleche.preferredSymbolConfiguration = .init(pointSize: 22, weight: .semibold)
        [chrono, titre, retour].forEach { $0.textColor = .white; $0.textAlignment = .center }

        [orbe, chrono, titre, retour, fleche].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; addSubview($0) }
        NSLayoutConstraint.activate([
            orbe.centerXAnchor.constraint(equalTo: centerXAnchor),
            orbe.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -70),
            orbe.widthAnchor.constraint(equalToConstant: 132), orbe.heightAnchor.constraint(equalToConstant: 132),
            micro.centerXAnchor.constraint(equalTo: orbe.centerXAnchor), micro.centerYAnchor.constraint(equalTo: orbe.centerYAnchor),
            chrono.topAnchor.constraint(equalTo: orbe.bottomAnchor, constant: 28),
            chrono.centerXAnchor.constraint(equalTo: centerXAnchor),
            titre.topAnchor.constraint(equalTo: chrono.bottomAnchor, constant: 8),
            titre.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            titre.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            retour.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            retour.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            retour.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -28),
            // La flèche montre le « ‹ Appli » que l'iPhone affiche en haut à gauche
            fleche.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            fleche.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 6)
        ])
        let pulse = CABasicAnimation(keyPath: "transform.translation")
        pulse.fromValue = CGSize.zero
        pulse.toValue = CGSize(width: -4, height: -4)
        pulse.duration = 0.7; pulse.autoreverses = true; pulse.repeatCount = .infinity
        fleche.layer.add(pulse, forKey: "pulse")

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toucher)))
        minuteur = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            let s = Int(Date().timeIntervalSince(self.debut))
            self.chrono.text = "\(s / 60):" + String(format: "%02d", s % 60)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        fond.frame = bounds
    }

    private func ajouterAnneau(retard: Double) {
        let a = CAShapeLayer()
        a.path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 132, height: 132)).cgPath
        a.fillColor = UIColor.clear.cgColor
        a.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        a.lineWidth = 2
        a.frame = CGRect(x: 0, y: 0, width: 132, height: 132)
        a.opacity = 0
        orbe.layer.addSublayer(a)
        let g = CAAnimationGroup()
        let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 1; s.toValue = 1.9
        let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.6; o.toValue = 0
        g.animations = [s, o]; g.duration = 2.2; g.repeatCount = .infinity
        g.beginTime = CACurrentMediaTime() + retard
        g.timingFunction = CAMediaTimingFunction(name: .easeOut)
        a.add(g, forKey: "anneau")
    }

    @objc private func toucher() {
        if arrete { fermer(); return }
        arrete = true
        minuteur?.invalidate()
        SessionDictee.shared.arreter()
        titre.text = "Je peaufine…"
        retour.text = "Le texte ira dans ton appli."
    }

    private func fermer() {
        minuteur?.invalidate()
        UIView.animate(withDuration: 0.25, animations: { self.alpha = 0 }) { _ in self.removeFromSuperview() }
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// Retour automatique vers l'appli d'où vient le clavier (demande de Fabien le 01/12 : passer par l'appli « très vite »
/// et revenir tout seul). iOS n'a pas d'API publique pour ça : on appuie nous-mêmes sur le « ◀ Messages » que le système
/// affiche en haut à gauche (action de navigation système, API privée, testée avec précaution : si elle n'existe pas,
/// on ne fait rien et l'écran d'écoute invite à revenir à la main).
enum RetourAuto {
    /// Depuis iOS 26.4, le clavier ne connaît plus son hôte. Mais l'appli peut lire l'état des claviers du système,
    /// qui garde l'identifiant de l'appli où le clavier était affiché (méthode d'OpenWhispr, API privée, lue avec précaution).
    static func hoteDuSysteme() -> String? {
        if let id = ObservateurHote.shared.dernier, Date().timeIntervalSince(ObservateurHote.shared.quand) < 15 { return id }
        return ObservateurHote.lireEtat(ObservateurHote.shared.claviers?.value(forKey: "currentState") as? NSObject)
    }

    /// L'observateur (lancé au démarrage de l'appli) note l'hôte tout seul ; on garde juste ce qu'il a vu.
    static func noterHote() {
        for d in [0.0, 0.3, 0.8, 1.5, 2.5, 4.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) {
                if (Partage.reglages?.string(forKey: Partage.cleHote) ?? "").isEmpty, let id = hoteDuSysteme() {
                    Partage.reglages?.set(id, forKey: Partage.cleHote)
                }
            }
        }
    }

    /// Adresse qui ramène dans l'appli là où on en était (catalogue de dictus-ios, vérifié sur iPhone pour beaucoup).
    /// Attention : pour Messages, `sms:` ouvre un nouveau message, c'est `ichat://` qui revient à la conversation ;
    /// pour WhatsApp, c'est `whatsapp-consumer://` (`whatsapp://` est WhatsApp Business).
    private static let adresses: [String: String] = [
        "com.apple.MobileSMS": "ichat://", "com.apple.mobilenotes": "mobilenotes://", "com.apple.mobilenotes.EditorExtension": "mobilenotes://",
        "com.apple.mobilemail": "message://", "com.apple.reminders": "x-apple-reminderkit://", "com.apple.Pages": "pages://",
        "com.apple.Numbers": "numbers://", "com.apple.Keynote": "keynote://", "com.apple.shortcuts": "shortcuts://",
        "com.apple.Maps": "maps://", "com.apple.mobilecal": "calshow://",
        "net.whatsapp.WhatsApp": "whatsapp-consumer://", "net.whatsapp.WhatsAppSMB": "whatsapp://",
        "com.telegram.telegram-ios": "tg://", "ph.telegra.Telegraph": "tg://", "com.tinyspeck.chatlyio": "slack://open",
        "org.whispersystems.signal": "sgnl://", "com.facebook.Messenger": "fb-messenger://", "com.facebook.Facebook": "fb://",
        "com.burbn.instagram": "instagram://", "com.burbn.barcelona": "barcelona://", "com.atebits.Tweetie2": "twitter://",
        "com.toyopagroup.picaboo": "snapchat://", "com.linkedin.LinkedIn": "linkedin://", "com.hammerandchisel.discord": "discord://",
        "com.microsoft.skype.teams": "msteams://", "com.microsoft.Office.Outlook": "ms-outlook://", "com.microsoft.Office.Word": "ms-word://",
        "com.google.Gmail": "googlegmail://", "com.google.chrome.ios": "googlechrome://", "com.google.Docs": "googledocs://",
        "com.google.gemini": "gemini-app://", "com.openai.chat": "com.openai.chat://", "com.anthropic.claude": "claude://",
        "ai.perplexity.app": "perplexity-app://", "ai.x.GrokApp": "grok://", "notion.id": "notion://", "md.obsidian": "obsidian://",
        "com.readdle.smartemail": "readdle-spark://", "com.viber": "viber://", "jp.naver.line": "line://",
        "com.agiletortoise.Drafts5": "drafts://", "com.culturedcode.ThingsiPhone": "things://", "com.reddit.Reddit": "reddit://",
        "com.google.ios.youtube": "youtube://", "com.brave.ios.browser": "brave://", "org.mozilla.ios.Firefox": "firefox://",
        "com.tencent.xin": "weixin://", "pinterest": "pinterest://", "com.linear.ios": "linear://"
    ]

    /// Plusieurs essais (le « ◀ » du système n'est pas forcément prêt tout de suite), tant que l'appli est au premier plan.
    private static var envoi = Date.distantPast

    private static var enAttente = Date.distantPast

    /// Demandé à l'ouverture par le clavier. iOS ne laisse rouvrir une autre appli que pendant environ 0,3 s
    /// après le passage au premier plan (mesure de dictus-ios) : les essais partent au moment exact où l'appli
    /// devient active (sceneDidBecomeActive), ou tout de suite si elle l'est déjà.
    static func essayer() {
        enAttente = Date()
        if UIApplication.shared.applicationState == .active { lancerEssais() }
    }

    static func auPremierPlan() {
        guard Date().timeIntervalSince(enAttente) < 5 else { return }
        lancerEssais()
    }

    private static func lancerEssais() {
        enAttente = .distantPast
        for (i, d) in [0.03, 0.12, 0.22, 0.6, 1.2, 2.4].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) {
                guard UIApplication.shared.applicationState == .active, Date().timeIntervalSince(envoi) > 1.5 else { return }
                if revenir(essai: i + 1) { envoi = Date() }
            }
        }
    }

    @discardableResult
    static func revenir(essai: Int = 1) -> Bool {
        var traces: [String] = ["essai \(essai)", ObservateurHote.shared.resume]
        defer { Partage.reglages?.set(traces.joined(separator: " · "), forKey: Partage.cleRetourDiag) }
        let app = UIApplication.shared
        var cibles: [(String, NSObject)] = [("appli", app)]
        cibles.append(contentsOf: app.connectedScenes.map { ("scène", $0 as NSObject) })
        let cle = "_systemNavigationAction"
        let envoyer = NSSelectorFromString("sendResponseForDestination:")
        // Si on connaît l'appli d'origine, on la rouvre directement (comme Typeless) ; sinon on tente le « ◀ » du système
        let hoteConnu = hoteDuSysteme() != nil || !(Partage.reglages?.string(forKey: Partage.cleHote) ?? "").isEmpty
        // Le « ◀ » du système seulement en dernier recours (après 2,4 s sans hôte connu)
        for (nom, c) in cibles where essai >= 4 && !hoteConnu {
            guard c.responds(to: NSSelectorFromString(cle)) else { traces.append("\(nom) : pas d'action"); continue }
            guard let action = c.value(forKey: cle) as? NSObject else { traces.append("\(nom) : action vide"); continue }
            guard action.responds(to: envoyer), action.responds(to: NSSelectorFromString("destinations")),
                  let destination = (action.value(forKey: "destinations") as? [NSNumber])?.first,
                  let imp = action.method(for: envoyer) else { traces.append("\(nom) : pas de destination"); continue }
            typealias Envoyer = @convention(c) (AnyObject, Selector, UInt) -> Void
            unsafeBitCast(imp, to: Envoyer.self)(action, envoyer, destination.uintValue)
            traces.append("\(nom) : ◀ envoyé")
            return true
        }
        // Sinon, on rouvre l'appli d'origine par son identifiant (vu par le système, ou donné par le clavier), comme Typeless
        // L'hôte donné par le clavier (arbitre) passe avant ce que l'appli a pu observer
        if (Partage.reglages?.string(forKey: Partage.cleHote) ?? "").isEmpty, let id = hoteDuSysteme() {
            Partage.reglages?.set(id, forKey: Partage.cleHote)
        }
        guard let hote = Partage.reglages?.string(forKey: Partage.cleHote), !hote.isEmpty else {
            traces.append("hôte inconnu (\(Partage.reglages?.string(forKey: Partage.cleHoteDiag) ?? "?"))"); return false
        }
        // D'abord par son adresse (API publique, revient là où on en était), sinon par son identifiant
        if adresses[hote] != nil { return ouvrirParAdresse(hote, traces: &traces) }
        guard let classe = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              classe.responds(to: NSSelectorFromString("defaultWorkspace")),
              let espace = classe.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject,
              espace.responds(to: NSSelectorFromString("openApplicationWithBundleID:")) else {
            traces.append("ouverture par identifiant indisponible")
            return ouvrirParAdresse(hote, traces: &traces)
        }
        // La méthode renvoie un BOOL (pas un objet) : on l'appelle par son pointeur pour lire la réponse sans planter
        typealias Ouvrir = @convention(c) (AnyObject, Selector, NSString) -> Bool
        let sel = NSSelectorFromString("openApplicationWithBundleID:")
        let ok = unsafeBitCast(espace.method(for: sel), to: Ouvrir.self)(espace, sel, hote as NSString)
        traces.append("ouverture de \(hote) : \(ok ? "oui" : "non")")
        return ok
    }

    private static func ouvrirParAdresse(_ hote: String, traces: inout [String]) -> Bool {
        guard let a = adresses[hote], let url = URL(string: a) else { traces.append("pas d'adresse pour \(hote)"); return false }
        traces.append("adresse \(a)")
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok {
                let avant = Partage.reglages?.string(forKey: Partage.cleRetourDiag) ?? ""
                Partage.reglages?.set(avant + " · refusée par iOS", forKey: Partage.cleRetourDiag)
            }
        }
        return true
    }
}

/// Méthode OpenWhispr / macparakeet (iOS 26.4+) : le clavier ne connaît plus son hôte, mais l'appli, elle, reçoit du
/// système l'état du clavier (`_UIRemoteKeyboards.sharedRemoteKeyboards.currentState.sourceBundleIdentifier`).
/// Cet état est passager (environ 0,7 s après l'ouverture) : on l'observe en continu dès le lancement de l'appli.
final class ObservateurHote: NSObject {
    static let shared = ObservateurHote()
    private(set) var claviers: NSObject?
    private(set) var dernier: String?
    private(set) var quand = Date.distantPast
    private var changements = 0
    private var etape = "pas lancé"
    private var vus: [String] = []
    private var contenu = ""

    func lancer() {
        guard claviers == nil else { return }
        guard let classe = NSClassFromString("_UIRemoteKeyboards") as? NSObject.Type else { etape = "pas de classe"; return }
        guard classe.responds(to: NSSelectorFromString("sharedRemoteKeyboards")),
              let c = classe.perform(NSSelectorFromString("sharedRemoteKeyboards"))?.takeUnretainedValue() as? NSObject else { etape = "pas d'instance"; return }
        guard c.responds(to: NSSelectorFromString("currentState")) else { etape = "pas de currentState"; return }
        claviers = c
        c.addObserver(self, forKeyPath: "currentState", options: [.new, .initial], context: nil)
        etape = "observe"
    }

    /// Lit l'identifiant de l'appli d'origine dans l'état du clavier : par la propriété si elle existe, sinon
    /// directement dans la variable interne (`_sourceBundleIdentifier`), comme le fait macparakeet.
    static func brut(_ etat: NSObject?) -> String? {
        guard let etat, !(etat is NSNull) else { return nil }
        for cle in ["sourceBundleIdentifier", "_sourceBundleIdentifier"] where etat.responds(to: NSSelectorFromString(cle)) {
            if let id = etat.value(forKey: cle) as? String, !id.isEmpty { return id }
        }
        // Sinon : on parcourt toutes les variables internes (objets seulement) à la recherche d'un identifiant d'appli
        return champs(etat).first { $0.1.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
            && !$0.1.hasPrefix("fr.shopatat.perfectype") && !$0.1.hasPrefix("com.apple.inputmethod") && !$0.1.hasPrefix("com.apple.keyboard") }?.1
    }

    /// Les variables internes de type objet d'un état, en texte (pour la recherche et le diagnostic).
    static func champs(_ o: NSObject) -> [(String, String)] {
        var res: [(String, String)] = []
        var classe: AnyClass? = type(of: o)
        while let c = classe, c != NSObject.self {
            var n: UInt32 = 0
            if let liste = class_copyIvarList(c, &n) {
                for i in 0..<Int(n) {
                    let iv = liste[i]
                    guard let typ = ivar_getTypeEncoding(iv), typ.pointee == 64 /* @ */, let nomC = ivar_getName(iv) else { continue }
                    let nom = String(cString: nomC)
                    guard let v = object_getIvar(o, iv) else { res.append((nom, "nil")); continue }
                    let texte: String
                    if let s = v as? String { texte = s }
                    else if let n = v as? NSNumber { texte = n.stringValue }
                    else { texte = "<" + NSStringFromClass(type(of: v as AnyObject)) + ">" }
                    res.append((nom, String(texte.prefix(60))))
                }
                free(liste)
            }
            // Propriétés déclarées en texte (l'état peut ne rien garder dans ses variables)
            var np: UInt32 = 0
            if let props = class_copyPropertyList(c, &np) {
                for i in 0..<Int(np) {
                    let pr = props[i]
                    let nom = String(cString: property_getName(pr))
                    guard let attr = property_getAttributes(pr).map({ String(cString: $0) }), attr.hasPrefix("T@\"NSString\""),
                          o.responds(to: NSSelectorFromString(nom)) else { continue }
                    res.append((nom, String(((o.value(forKey: nom) as? String) ?? "nil").prefix(60))))
                }
                free(props)
            }
            classe = class_getSuperclass(c)
        }
        if res.isEmpty { res.append(("description", String(o.description.prefix(160)))) }
        return res
    }

    static func lireEtat(_ etat: NSObject?) -> String? {
        guard let id = brut(etat), id.contains("."), id != Bundle.main.bundleIdentifier,
              !id.hasPrefix("fr.shopatat.perfectype") else { return nil }
        return id
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        let etat = change?[.newKey] as? NSObject
        let lire = {
            self.changements += 1
            let e = (etat is NSNull ? nil : etat) ?? (self.claviers?.value(forKey: "currentState") as? NSObject)
            // Diagnostic : ce que contient chaque changement (classe, identifiant brut, même le nôtre)
            let nom = e.map { NSStringFromClass(type(of: $0)) } ?? "nil"
            self.vus.append("\(nom.replacingOccurrences(of: "_UIKeyboard", with: "")):\(ObservateurHote.brut(e) ?? "—")")
            if self.vus.count > 4 { self.vus.removeFirst() }
            if let e, ObservateurHote.brut(e) == nil, NSStringFromClass(type(of: e)).contains("Changed") {
                self.contenu = ObservateurHote.champs(e).map { "\($0.0)=\($0.1)" }.joined(separator: " ")
            }
            if let id = ObservateurHote.lireEtat(e) {
                self.dernier = id; self.quand = Date()
                Partage.reglages?.set(id, forKey: Partage.cleHote)
            }
        }
        if Thread.isMainThread { lire() } else { DispatchQueue.main.async(execute: lire) }
    }

    /// Pour la ligne de diagnostic
    var resume: String {
        let age = dernier == nil ? "" : String(format: " il y a %.1f s", Date().timeIntervalSince(quand))
        return "observateur : \(etape), \(changements) changements [\(vus.joined(separator: ", "))], vu \(dernier ?? "rien")\(age)\(contenu.isEmpty ? "" : " · contenu : " + contenu)"
    }
}
