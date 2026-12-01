import UIKit

/// Clavier PerfecType, dans l'esprit de l'appli : fond lilas, un micro violet qui respire.
/// Appui simple : dicter. Appui maintenu (anneau turquoise) : demander quelque chose.
/// Quand on écoute, la vague violette (ou nuit-turquoise en Demande) envahit le clavier : cercles, barres, chrono, « J'écoute… ».
///
/// Un clavier n'a pas le droit d'utiliser le micro. Façon Typeless : si la session de l'appli est ouverte
/// (battement dans l'App Group), on lui envoie l'ordre et tout se passe ici ; sinon on ouvre l'appli une fois,
/// elle ouvre la session et écoute, on revient, et la suite se fait depuis le clavier. Voir App/Session.swift.
class KeyboardViewController: UIInputViewController {

    private let DUREE_APPUI_LONG: TimeInterval = 0.65
    private let HAUTEUR: CGFloat = 262
    private let MOTS_TRAVAIL = ["Je peaufine…", "Je cisèle…", "Je polis…", "Je fignole…", "Je lisse…", "J'affine…", "Je clarifie…",
                                "J'éclaircis…", "Je démêle…", "Je ponctue…", "J'ajuste…", "Je fais briller…", "Je trouve les mots…"]
    private let INVITE = "Touche pour dicter · maintiens pour demander"

    // Repos
    private let indication = UILabel()
    private let micro = UIButton(type: .custom)
    private let disqueMicro = CAGradientLayer()
    private let halo = UIView()
    private let anneau = CAShapeLayer()
    private var touches: [UIButton] = []
    private var globe: UIButton?

    // Écoute (le voile)
    private let voile = UIView()
    private let vague = UIView()
    private let vagueFond = CAGradientLayer()
    private let plein = CAGradientLayer()
    private let ecoute = UIView()
    private let orbe = UIView()
    private let iconeOrbe = UIImageView()
    private var barres: [UIView] = []
    private let chrono = UILabel()
    private let jecoute = UILabel()
    private let consigneArret = UILabel()

    private var appuiLong: Timer?
    private var appuiLongFait = false
    private var effacement: Timer?
    private var horloge: Timer?
    private var motTimer: Timer?
    private var voileOuvert = false
    private var travail = false
    private var messageJusque = Date.distantPast
    private var sombre = false
    private var apparu = false

    private var r: UserDefaults? { Partage.reglages }
    /// Moment où ce clavier a demandé une dictée (gardé hors App Group : le clavier peut être recréé au retour).
    private var attendDepuis: Double {
        get { UserDefaults.standard.double(forKey: "attendDepuis") }
        set { UserDefaults.standard.set(newValue, forKey: "attendDepuis") }
    }

    // MARK: - Mise en place

    override func viewDidLoad() {
        super.viewDidLoad()
        let h = view.heightAnchor.constraint(equalToConstant: HAUTEUR)
        h.priority = .init(999)
        h.isActive = true
        view.clipsToBounds = true

        indication.font = .systemFont(ofSize: 12.5, weight: .medium)
        indication.textAlignment = .center
        indication.adjustsFontSizeToFitWidth = true
        indication.minimumScaleFactor = 0.75
        indication.text = INVITE

        // Micro : disque au dégradé de l'appli, halo qui respire, anneau de l'appui maintenu
        halo.isUserInteractionEnabled = false
        halo.layer.cornerRadius = 38
        disqueMicro.colors = [UIColor(rgb: 0x4C1487).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0xC043E6).cgColor]
        disqueMicro.locations = [0, 0.48, 1]
        disqueMicro.startPoint = CGPoint(x: 0, y: 0)
        disqueMicro.endPoint = CGPoint(x: 1, y: 1)
        micro.layer.insertSublayer(disqueMicro, at: 0)
        micro.layer.shadowColor = UIColor(rgb: 0x7422B8).cgColor
        micro.layer.shadowOpacity = 0.55
        micro.layer.shadowRadius = 12
        micro.layer.shadowOffset = CGSize(width: 0, height: 8)
        micro.setImage(UIImage(systemName: "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 23, weight: .semibold)), for: .normal)
        micro.tintColor = .white
        micro.adjustsImageWhenHighlighted = false
        micro.accessibilityLabel = "Dicter"
        micro.accessibilityHint = "Maintenir pour demander quelque chose"
        micro.addTarget(self, action: #selector(microBas), for: .touchDown)
        micro.addTarget(self, action: #selector(microHaut), for: .touchUpInside)
        micro.addTarget(self, action: #selector(microAnnule), for: [.touchUpOutside, .touchCancel, .touchDragExit])
        anneau.fillColor = UIColor.clear.cgColor
        anneau.strokeColor = UIColor(rgb: 0x2BC8D9).cgColor
        anneau.lineWidth = 3.5
        anneau.lineCap = .round
        anneau.strokeEnd = 0
        micro.layer.addSublayer(anneau)

        // Rangée du bas
        let g = touche(symbole: "globe", label: "Clavier suivant")
        g.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        globe = g
        let espace = touche(texte: "espace", label: "Espace")
        espace.addTarget(self, action: #selector(tapEspace), for: .touchUpInside)
        let efface = touche(symbole: "delete.left", label: "Effacer")
        efface.addTarget(self, action: #selector(effaceBas), for: .touchDown)
        efface.addTarget(self, action: #selector(effaceHaut), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        let retour = touche(symbole: "return", label: "Retour à la ligne")
        retour.addTarget(self, action: #selector(tapRetour), for: .touchUpInside)
        let rangee = UIStackView(arrangedSubviews: [g, espace, efface, retour])
        rangee.spacing = 7
        [g, efface, retour].forEach { $0.widthAnchor.constraint(equalToConstant: 50).isActive = true }

        [indication, halo, micro, rangee].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            indication.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            indication.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            indication.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            micro.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            micro.topAnchor.constraint(equalTo: view.topAnchor, constant: 58),
            micro.widthAnchor.constraint(equalToConstant: 62),
            micro.heightAnchor.constraint(equalToConstant: 62),
            halo.centerXAnchor.constraint(equalTo: micro.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            halo.widthAnchor.constraint(equalToConstant: 76),
            halo.heightAnchor.constraint(equalToConstant: 76),
            rangee.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            rangee.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            rangee.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            rangee.heightAnchor.constraint(equalToConstant: 42)
        ])
        respirer()
        construireVoile()
        ecouterEtat()
    }

    private func construireVoile() {
        voile.isHidden = true
        voile.clipsToBounds = true
        voile.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toucherVoile)))
        vague.isUserInteractionEnabled = false
        vagueFond.type = .radial
        vagueFond.startPoint = CGPoint(x: 0.5, y: 0.5)
        vagueFond.endPoint = CGPoint(x: 1, y: 1)
        vague.layer.addSublayer(vagueFond)
        vague.layer.cornerRadius = 120
        vague.clipsToBounds = true
        plein.type = .radial
        plein.startPoint = CGPoint(x: 0.5, y: 0.34)
        plein.endPoint = CGPoint(x: 1.15, y: 1.2)
        plein.opacity = 0

        orbe.backgroundColor = UIColor(white: 1, alpha: 0.14)
        orbe.layer.cornerRadius = 31
        orbe.layer.borderWidth = 1.5
        orbe.layer.borderColor = UIColor(white: 1, alpha: 0.35).cgColor
        iconeOrbe.tintColor = .white
        iconeOrbe.contentMode = .center
        for i in 0..<3 { ajouterAnneau(retard: Double(i) * 0.73) }

        let barresVue = UIStackView()
        barresVue.axis = .horizontal
        barresVue.spacing = 4
        barresVue.alignment = .center
        for _ in 0..<9 {
            let b = UIView()
            b.backgroundColor = UIColor(white: 1, alpha: 0.9)
            b.layer.cornerRadius = 2
            b.translatesAutoresizingMaskIntoConstraints = false
            b.widthAnchor.constraint(equalToConstant: 4).isActive = true
            b.heightAnchor.constraint(equalToConstant: 30).isActive = true
            b.transform = CGAffineTransform(scaleX: 1, y: 5 / 30)
            barres.append(b)
            barresVue.addArrangedSubview(b)
        }
        chrono.font = Self.arrondie(26, .heavy)
        chrono.textColor = .white
        chrono.text = "0:00"
        let ligne = UIStackView(arrangedSubviews: [barresVue, chrono])
        ligne.spacing = 14
        ligne.alignment = .center
        jecoute.font = Self.arrondie(15, .bold)
        jecoute.textColor = .white
        jecoute.text = "J'écoute…"
        consigneArret.font = .systemFont(ofSize: 12, weight: .medium)
        consigneArret.textColor = UIColor(white: 1, alpha: 0.75)
        consigneArret.text = "Touche n'importe où pour arrêter"

        [orbe, iconeOrbe, ligne, jecoute, consigneArret].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; ecoute.addSubview($0) }
        [vague, ecoute].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; voile.addSubview($0) }
        voile.layer.insertSublayer(plein, at: 0)
        voile.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(voile)
        ecoute.alpha = 0
        ecoute.isUserInteractionEnabled = false
        NSLayoutConstraint.activate([
            voile.topAnchor.constraint(equalTo: view.topAnchor), voile.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            voile.leadingAnchor.constraint(equalTo: view.leadingAnchor), voile.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            vague.centerXAnchor.constraint(equalTo: micro.centerXAnchor), vague.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            vague.widthAnchor.constraint(equalToConstant: 240), vague.heightAnchor.constraint(equalToConstant: 240),
            ecoute.topAnchor.constraint(equalTo: voile.topAnchor), ecoute.bottomAnchor.constraint(equalTo: voile.bottomAnchor),
            ecoute.leadingAnchor.constraint(equalTo: voile.leadingAnchor), ecoute.trailingAnchor.constraint(equalTo: voile.trailingAnchor),
            orbe.topAnchor.constraint(equalTo: ecoute.topAnchor, constant: 26), orbe.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor),
            orbe.widthAnchor.constraint(equalToConstant: 62), orbe.heightAnchor.constraint(equalToConstant: 62),
            iconeOrbe.centerXAnchor.constraint(equalTo: orbe.centerXAnchor), iconeOrbe.centerYAnchor.constraint(equalTo: orbe.centerYAnchor),
            ligne.topAnchor.constraint(equalTo: orbe.bottomAnchor, constant: 18), ligne.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor),
            chrono.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
            jecoute.topAnchor.constraint(equalTo: ligne.bottomAnchor, constant: 4), jecoute.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor),
            consigneArret.bottomAnchor.constraint(equalTo: ecoute.bottomAnchor, constant: -14), consigneArret.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let r = micro.bounds
        // UIButton glisse son icône tout en dessous : on la remet au-dessus du dégradé (v28 : micro sans icône)
        if let icone = micro.imageView { micro.bringSubviewToFront(icone) }
        disqueMicro.frame = r
        disqueMicro.cornerRadius = r.width / 2
        anneau.frame = r
        anneau.path = UIBezierPath(arcCenter: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2 + 6,
                                   startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
        vagueFond.frame = vague.bounds
        CATransaction.begin(); CATransaction.setDisableActions(true)
        plein.frame = voile.bounds
        CATransaction.commit()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        globe?.isHidden = !needsInputModeSwitchKey
        appliquerTheme()
        verifier()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Le champ de l'appli n'est relié au clavier qu'une fois celui-ci affiché : on n'insère qu'à partir d'ici
        // (avant, le texte était marqué inséré sans l'être, bug du build 108).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.apparu = true
            self?.verifier()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        apparu = false
        arreterHorloge()
    }

    override func textDidChange(_ textInput: UITextInput?) { appliquerTheme() }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        appliquerTheme()
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    // MARK: - Micro : appui simple ou maintenu

    @objc private func microBas() {
        appuiLongFait = false
        UIView.animate(withDuration: 0.12) { self.micro.transform = CGAffineTransform(scaleX: 0.92, y: 0.92) }
        let a = CABasicAnimation(keyPath: "strokeEnd")
        a.fromValue = 0; a.toValue = 1; a.duration = DUREE_APPUI_LONG
        a.fillMode = .forwards; a.isRemovedOnCompletion = false
        anneau.add(a, forKey: "charge")
        halo.isHidden = true
        appuiLong?.invalidate()
        appuiLong = Timer.scheduledTimer(withTimeInterval: DUREE_APPUI_LONG, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.appuiLongFait = true
            self.relacher()
            self.lancer("demande")
        }
    }

    @objc private func microHaut() {
        let long = appuiLongFait
        relacher()
        if !long { lancer("dicter") }
    }

    @objc private func microAnnule() { relacher() }

    private func relacher() {
        appuiLong?.invalidate(); appuiLong = nil
        anneau.removeAnimation(forKey: "charge")
        halo.isHidden = false
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: []) {
            self.micro.transform = .identity
        }
    }

    private func lancer(_ mode: String) {
        guard !voileOuvert, !travail else { return }
        guard hasFullAccess, let r else {
            dire("Active « Autoriser l'accès complet » : Réglages › PerfecType › Claviers", pendant: 6)
            return
        }
        guard Partage.groupeActif else {
            dire(Partage.messageSansGroupe, pendant: 6)
            return
        }
        attendDepuis = Date().timeIntervalSince1970
        if Partage.sessionOuverte(r) {
            // La session tourne : tout se passe ici
            r.set(mode, forKey: Partage.cleOrdre)
            r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateOrdre)
            Partage.poster(Partage.notifOrdre)
            ouvrirVoile(mode: mode, debut: Date().timeIntervalSince1970)
        } else {
            r.set(hote() ?? "", forKey: Partage.cleHote)
            if !ouvrirAppli(mode == "demande" ? Partage.urlDemande : Partage.urlDicter) {
                dire("Impossible d'ouvrir PerfecType", pendant: 4)
            }
        }
    }

    /// Identifiant de l'appli qui accueille le clavier (Messages, WhatsApp…), pour que PerfecType y revienne toute seule.
    /// Propriété privée d'iOS, lue avec précaution : nil si iOS ne la donne pas.
    private func hote() -> String? {
        guard let p = parent, p.responds(to: NSSelectorFromString("_hostBundleID")),
              let id = p.value(forKey: "_hostBundleID") as? String, id.contains("."), id != "<null>" else { return nil }
        return id
    }

    /// Un clavier ne peut pas ouvrir d'appli officiellement : on remonte jusqu'à l'application hôte
    /// et on lui demande d'ouvrir l'adresse (méthode des claviers de dictée).
    /// Attention : la scène (UIWindowScene), avant l'application dans la chaîne, a une méthode du même nom
    /// qui ne fait rien depuis un clavier (bug de la v28 : le micro ne faisait rien). On vise UIApplication seulement.
    private func ouvrirAppli(_ url: URL) -> Bool {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let x = r {
            if let app = x as? UIApplication, app.responds(to: sel), let imp = app.method(for: sel) {
                typealias Ouvrir = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                unsafeBitCast(imp, to: Ouvrir.self)(app, sel, url as NSURL, NSDictionary(), nil)
                return true
            }
            r = x.next
        }
        return false
    }

    @objc private func toucherVoile() {
        guard voileOuvert, let r else { return }
        r.set("arreter", forKey: Partage.cleOrdre)
        r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateOrdre)
        Partage.poster(Partage.notifOrdre)
        fermerVoile()
        commencerTravail()
    }

    // MARK: - Le voile (même vague que dans l'appli)

    private func ouvrirVoile(mode: String, debut: Double) {
        guard !voileOuvert else { return }
        voileOuvert = true
        let demande = mode == "demande"
        let c = couleursVoile(demande: demande)
        vagueFond.colors = c; vagueFond.locations = [0, 0.28, 0.62, 1]
        plein.colors = c; plein.locations = [0, 0.28, 0.62, 1]
        iconeOrbe.image = UIImage(systemName: demande ? "sparkles" : "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
        voile.isHidden = false
        vague.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
        ecoute.alpha = 0
        ecoute.transform = CGAffineTransform(translationX: 0, y: 6)
        UIView.animate(withDuration: 0.62, delay: 0, options: [.curveEaseOut]) { self.vague.transform = CGAffineTransform(scaleX: 2.6, y: 2.6) }
        UIView.animate(withDuration: 0.3, delay: 0.38, options: []) { self.ecoute.alpha = 1; self.ecoute.transform = .identity }
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = 0; f.toValue = 1; f.duration = 0.22; f.beginTime = CACurrentMediaTime() + 0.48
        f.fillMode = .backwards
        plein.opacity = 1
        plein.add(f, forKey: "fondu")
        jecoute.text = "J'écoute…"
        UserDefaults.standard.set(debut, forKey: "debutLocal")
        demarrerHorloge()
    }

    private func fermerVoile() {
        guard voileOuvert else { return }
        voileOuvert = false
        UIView.animate(withDuration: 0.16) { self.ecoute.alpha = 0 }
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = 1; f.toValue = 0; f.duration = 0.2
        plein.opacity = 0
        plein.add(f, forKey: "fondu")
        UIView.animate(withDuration: 0.48, delay: 0, options: [.curveEaseIn], animations: {
            self.vague.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
        }) { _ in if !self.voileOuvert { self.voile.isHidden = true } }
        // Le micro revient avec un petit rebond
        micro.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        UIView.animate(withDuration: 0.5, delay: 0.25, usingSpringWithDamping: 0.45, initialSpringVelocity: 0, options: []) {
            self.micro.transform = .identity
        }
    }

    private func couleursVoile(demande: Bool) -> [CGColor] {
        let hex: [UInt32]
        switch (demande, sombre) {
        case (false, false): hex = [0xC043E6, 0x9A30D6, 0x7422B8, 0x4C1487]
        case (false, true): hex = [0x7E2BA6, 0x5F1F8C, 0x43166C, 0x240B40]
        case (true, false): hex = [0x2BC8D9, 0x2A8FC9, 0x3A4FB0, 0x2A1C6E]
        case (true, true): hex = [0x1C8597, 0x1D5C8E, 0x262F7A, 0x140F3D]
        }
        return hex.map { UIColor(rgb: $0).cgColor }
    }

    private func ajouterAnneau(retard: Double) {
        let a = CAShapeLayer()
        a.path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 62, height: 62)).cgPath
        a.fillColor = UIColor.clear.cgColor
        a.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        a.lineWidth = 2
        a.frame = CGRect(x: 0, y: 0, width: 62, height: 62)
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

    private func respirer() {
        halo.layer.removeAllAnimations()
        let a = CABasicAnimation(keyPath: "transform.scale")
        a.fromValue = 1; a.toValue = 1.12; a.duration = 1.3; a.autoreverses = true; a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = 1; o.toValue = 0.5; o.duration = 1.3; o.autoreverses = true; o.repeatCount = .infinity
        halo.layer.add(a, forKey: "respire")
        halo.layer.add(o, forKey: "respireO")
    }

    // MARK: - Suivre l'appli (état, niveau, texte)

    private func ecouterEtat() {
        let moi = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), moi, { _, obs, _, _, _ in
            guard let obs else { return }
            let c = Unmanaged<KeyboardViewController>.fromOpaque(obs).takeUnretainedValue()
            DispatchQueue.main.async { c.verifier() }
        }, Partage.notifEtat as CFString, nil, .deliverImmediately)
    }

    private func demarrerHorloge() {
        guard horloge == nil else { return }
        horloge = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in self?.tic() }
    }

    private func arreterHorloge() { horloge?.invalidate(); horloge = nil }

    /// 20 fois par seconde pendant l'écoute ou le travail : barres, chrono, et un œil sur l'état.
    private func tic() {
        guard let r else { return }
        if voileOuvert {
            let debut = max(r.double(forKey: Partage.cleDebut), UserDefaults.standard.double(forKey: "debutLocal"))
            let s = max(0, Int(Date().timeIntervalSince1970 - debut))
            chrono.text = "\(s / 60):" + String(format: "%02d", s % 60)
            let n = CGFloat(r.double(forKey: Partage.cleNiveau))
            for (i, b) in barres.enumerated() {
                let poids = 1 - abs(CGFloat(i) - 4) / 7
                let h = 5 + CGFloat.random(in: 0.35...1) * n * 25 * poids
                b.transform = CGAffineTransform(scaleX: 1, y: min(1, h / 30))
            }
            jecoute.text = n < 0.03 && s >= 3 ? "Je n'entends rien…" : "J'écoute…"
        }
        verifier()
    }

    /// Insère le texte s'il répond à la dernière demande, ferme le voile si l'appli a fini d'écouter, affiche les erreurs.
    private func verifier() {
        guard hasFullAccess, let r else {
            if !hasFullAccess { dire("Active « Autoriser l'accès complet » : Réglages › PerfecType › Claviers", pendant: 1) }
            return
        }
        // Un état écrit avant notre demande (erreur d'une dictée d'avant…) ne compte pas
        let etat = r.double(forKey: Partage.cleDateEtat) >= attendDepuis - 1 ? (r.string(forKey: Partage.cleEtat) ?? "repos") : "repos"
        let attend = attendDepuis > 0 && Date().timeIntervalSince1970 - attendDepuis < 15 * 60
        let dateTexte = r.double(forKey: Partage.cleDateTexte)

        if apparu, attend, dateTexte > attendDepuis, dateTexte > r.double(forKey: Partage.cleInsere),
           let texte = r.string(forKey: Partage.cleTexte), !texte.isEmpty {
            r.set(dateTexte, forKey: Partage.cleInsere)
            attendDepuis = 0
            textDocumentProxy.insertText(texte)
            finirTravail()
            return
        }
        if attend, etat == "erreur" {
            attendDepuis = 0
            fermerVoile()
            finirTravail()
            dire(r.string(forKey: Partage.cleMessage) ?? "Une erreur est survenue", pendant: 6)
            return
        }
        if attend, etat == "ecoute", !voileOuvert {
            // Retour dans l'appli d'origine pendant que l'appli écoute (première dictée de la session)
            ouvrirVoile(mode: r.string(forKey: Partage.cleMode) ?? "dicter", debut: r.double(forKey: Partage.cleDebut))
        } else if attend, etat == "travail" {
            if voileOuvert { fermerVoile() }
            commencerTravail()
        } else if voileOuvert, Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "debutLocal") > 2,
                  etat == "repos" || !Partage.sessionOuverte(r) {
            // L'appli a lâché (session expirée, appel…) : on referme
            fermerVoile()
        } else if !attend, travail {
            finirTravail()
        }
        if !voileOuvert, !travail { arreterHorloge() } else { demarrerHorloge() }
    }

    private func commencerTravail() {
        guard !travail else { return }
        travail = true
        demarrerHorloge()
        let p = CABasicAnimation(keyPath: "transform.scale")
        p.fromValue = 1; p.toValue = 0.92; p.duration = 0.55; p.autoreverses = true; p.repeatCount = .infinity
        micro.layer.add(p, forKey: "pulse")
        halo.isHidden = true
        motSuivant()
        motTimer?.invalidate()
        motTimer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: true) { [weak self] _ in self?.motSuivant() }
    }

    private func motSuivant() {
        indication.text = MOTS_TRAVAIL.randomElement()
        indication.textColor = sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x7422B8)
        indication.font = Self.arrondie(13, .bold)
    }

    private func finirTravail() {
        travail = false
        motTimer?.invalidate(); motTimer = nil
        micro.layer.removeAnimation(forKey: "pulse")
        halo.isHidden = false
        if Date() > messageJusque { dire("", pendant: 0) }
    }

    private func dire(_ s: String, pendant: TimeInterval) {
        if !s.isEmpty { messageJusque = Date().addingTimeInterval(pendant) }
        indication.text = s.isEmpty ? INVITE : s
        indication.font = .systemFont(ofSize: 12.5, weight: .medium)
        indication.textColor = sombre ? UIColor(rgb: 0x776A88) : UIColor(rgb: 0x9A8FAA)
        if !s.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + pendant) { [weak self] in
                guard let self, !self.travail, Date() >= self.messageJusque else { return }
                self.dire("", pendant: 0)
            }
        }
    }

    // MARK: - Thème et touches

    private func appliquerTheme() {
        sombre = textDocumentProxy.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark
        view.backgroundColor = sombre ? UIColor(rgb: 0x140E1D) : UIColor(rgb: 0xEFE9F6)
        halo.backgroundColor = UIColor(rgb: 0xC043E6).withAlphaComponent(sombre ? 0.16 : 0.22)
        for b in touches {
            b.backgroundColor = sombre ? UIColor(rgb: 0x211829) : .white
            b.tintColor = sombre ? UIColor(rgb: 0xD9CCE8) : UIColor(rgb: 0x4A3A5E)
            b.setTitleColor(b.tintColor, for: .normal)
            b.layer.shadowColor = sombre ? UIColor.black.cgColor : UIColor(rgb: 0x4C1487).cgColor
            b.layer.shadowOpacity = sombre ? 0.5 : 0.14
        }
        if !travail { indication.textColor = sombre ? UIColor(rgb: 0x776A88) : UIColor(rgb: 0x9A8FAA) }
    }

    private func touche(texte: String? = nil, symbole: String? = nil, label: String) -> UIButton {
        let b = UIButton(type: .system)
        if let texte {
            b.setTitle(texte, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        }
        if let symbole {
            b.setImage(UIImage(systemName: symbole, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)), for: .normal)
        }
        b.accessibilityLabel = label
        b.layer.cornerRadius = 10
        b.layer.shadowRadius = 0
        b.layer.shadowOffset = CGSize(width: 0, height: 1)
        touches.append(b)
        return b
    }

    private static func arrondie(_ taille: CGFloat, _ poids: UIFont.Weight) -> UIFont {
        let f = UIFont.systemFont(ofSize: taille, weight: poids)
        guard let d = f.fontDescriptor.withDesign(.rounded) else { return f }
        return UIFont(descriptor: d, size: taille)
    }

    @objc private func tapEspace() { textDocumentProxy.insertText(" ") }
    @objc private func tapRetour() { textDocumentProxy.insertText("\n") }

    @objc private func effaceBas() {
        textDocumentProxy.deleteBackward()
        effacement?.invalidate()
        // Maintenu : ça efface en rafale après un petit temps
        effacement = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.effacement = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
            }
        }
    }

    @objc private func effaceHaut() { effacement?.invalidate(); effacement = nil }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
