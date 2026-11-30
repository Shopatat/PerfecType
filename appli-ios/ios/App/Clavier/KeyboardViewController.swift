import UIKit

/// Clavier PerfecType : un gros micro, comme dans l'appli.
/// Appui simple : dicter. Appui maintenu (anneau turquoise qui se remplit) : demander quelque chose.
/// Un clavier n'a pas le droit d'utiliser le micro : on ouvre l'appli, elle écoute et peaufine,
/// puis dépose le texte dans l'App Group. Au retour, le clavier l'insère tout seul.
class KeyboardViewController: UIInputViewController {

    private let DUREE_APPUI_LONG: TimeInterval = 0.65
    private let ATTENTE_MAX: TimeInterval = 10 * 60   // au-delà, on n'insère plus un texte arrivé tard

    private let micro = UIButton(type: .custom)
    private let disque = CAGradientLayer()
    private let anneau = CAShapeLayer()
    private let etat = UILabel()
    private var touches: [UIButton] = []
    private var globe: UIButton?
    private var appuiLong: Timer?
    private var appuiLongFait = false
    private var effacement: Timer?
    private var veille: Timer?

    // MARK: - Mise en place

    override func viewDidLoad() {
        super.viewDidLoad()
        let h = view.heightAnchor.constraint(equalToConstant: 236)
        h.priority = .init(999)
        h.isActive = true

        // Micro : disque au dégradé violet de l'appli, icône blanche
        disque.colors = [UIColor(rgb: 0xC043E6).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0x4C1487).cgColor]
        disque.startPoint = CGPoint(x: 0.2, y: 0.1)
        disque.endPoint = CGPoint(x: 0.85, y: 1)
        micro.layer.insertSublayer(disque, at: 0)
        micro.layer.shadowColor = UIColor(rgb: 0x7422B8).cgColor
        micro.layer.shadowOpacity = 0.35
        micro.layer.shadowRadius = 10
        micro.layer.shadowOffset = CGSize(width: 0, height: 5)
        let conf = UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)
        micro.setImage(UIImage(systemName: "mic.fill", withConfiguration: conf), for: .normal)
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

        etat.font = .systemFont(ofSize: 13, weight: .medium)
        etat.textColor = .secondaryLabel
        etat.textAlignment = .center
        etat.numberOfLines = 2
        etat.adjustsFontSizeToFitWidth = true
        etat.minimumScaleFactor = 0.8

        // Rangée du bas : changer de clavier, espace, effacer, retour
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

        let bas = UIStackView(arrangedSubviews: [g, espace, efface, retour])
        bas.spacing = 6
        bas.distribution = .fill
        [g, efface, retour].forEach { $0.widthAnchor.constraint(equalToConstant: 52).isActive = true }

        [etat, micro, bas].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            etat.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            etat.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            etat.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            micro.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            micro.topAnchor.constraint(equalTo: etat.bottomAnchor, constant: 12),
            micro.widthAnchor.constraint(equalToConstant: 84),
            micro.heightAnchor.constraint(equalToConstant: 84),
            bas.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            bas.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            bas.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            bas.heightAnchor.constraint(equalToConstant: 44),
            micro.bottomAnchor.constraint(lessThanOrEqualTo: bas.topAnchor, constant: -14)
        ])

        ecouterDepots()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let r = micro.bounds
        disque.frame = r
        disque.cornerRadius = r.width / 2
        anneau.frame = r
        anneau.path = UIBezierPath(arcCenter: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2 + 6,
                                   startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        globe?.isHidden = !needsInputModeSwitchKey
        majTouches()
        verifier()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        veille?.invalidate(); veille = nil
    }

    override func textDidChange(_ textInput: UITextInput?) {
        majTouches()
        verifier()
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    // MARK: - Micro : appui simple ou maintenu

    @objc private func microBas() {
        appuiLongFait = false
        UIView.animate(withDuration: 0.12) { self.micro.transform = CGAffineTransform(scaleX: 0.94, y: 0.94) }
        let a = CABasicAnimation(keyPath: "strokeEnd")
        a.fromValue = 0; a.toValue = 1; a.duration = DUREE_APPUI_LONG
        a.fillMode = .forwards; a.isRemovedOnCompletion = false
        anneau.add(a, forKey: "charge")
        appuiLong?.invalidate()
        appuiLong = Timer.scheduledTimer(withTimeInterval: DUREE_APPUI_LONG, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.appuiLongFait = true
            self.relacher()
            self.lancer(Partage.urlDemande)
        }
    }

    @objc private func microHaut() {
        let long = appuiLongFait
        relacher()
        if !long { lancer(Partage.urlDicter) }
    }

    @objc private func microAnnule() { relacher() }

    private func relacher() {
        appuiLong?.invalidate(); appuiLong = nil
        anneau.removeAnimation(forKey: "charge")
        UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: []) {
            self.micro.transform = .identity
        }
    }

    private func lancer(_ url: URL) {
        guard hasFullAccess, let r = Partage.reglages else {
            dire("Active « Autoriser l'accès complet » : Réglages › PerfecType › Claviers.")
            return
        }
        r.set(Date().timeIntervalSince1970, forKey: Partage.cleDemande)
        if ouvrirAppli(url) {
            dire(url == Partage.urlDemande ? "Demande en cours…" : "Dictée en cours…")
            surveiller()
        } else {
            dire("Impossible d'ouvrir PerfecType.")
        }
    }

    /// Un clavier ne peut pas ouvrir d'appli officiellement : on remonte jusqu'à l'application hôte
    /// et on lui demande d'ouvrir l'adresse (méthode utilisée par les claviers de dictée).
    private func ouvrirAppli(_ url: URL) -> Bool {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let x = r {
            if x.responds(to: sel), let imp = x.method(for: sel), !(x is UIInputViewController) {
                typealias Ouvrir = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                unsafeBitCast(imp, to: Ouvrir.self)(x, sel, url as NSURL, NSDictionary(), nil)
                return true
            }
            r = x.next
        }
        return false
    }

    // MARK: - Retour du texte

    private func ecouterDepots() {
        let moi = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), moi, { _, observateur, _, _, _ in
            guard let observateur else { return }
            let c = Unmanaged<KeyboardViewController>.fromOpaque(observateur).takeUnretainedValue()
            DispatchQueue.main.async { c.verifier() }
        }, Partage.notifTexte as CFString, nil, .deliverImmediately)
    }

    /// Pendant qu'on attend le texte, on regarde aussi toutes les secondes (au cas où la notification se perd).
    private func surveiller() {
        veille?.invalidate()
        veille = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.verifier() }
    }

    /// Insère le texte déposé par l'appli s'il répond à la dernière demande et n'a pas encore été inséré.
    private func verifier() {
        guard hasFullAccess, let r = Partage.reglages else {
            dire(hasFullAccess ? "" : "Active « Autoriser l'accès complet » : Réglages › PerfecType › Claviers.")
            return
        }
        let demande = r.double(forKey: Partage.cleDemande)
        let dateTexte = r.double(forKey: Partage.cleDateTexte)
        let insere = r.double(forKey: Partage.cleInsere)
        let maintenant = Date().timeIntervalSince1970
        let attend = demande > 0 && maintenant - demande < ATTENTE_MAX

        if attend, dateTexte > demande, dateTexte > insere, let texte = r.string(forKey: Partage.cleTexte), !texte.isEmpty {
            r.set(dateTexte, forKey: Partage.cleInsere)
            r.set(0, forKey: Partage.cleDemande)
            textDocumentProxy.insertText(texte)
            veille?.invalidate(); veille = nil
            dire("")
            return
        }
        if attend, r.double(forKey: Partage.cleDateConsigne) > demande {
            r.set(0, forKey: Partage.cleDemande)
            veille?.invalidate(); veille = nil
            dire("Consigne gardée : " + (r.string(forKey: Partage.cleConsigne) ?? "") + ".")
            return
        }
        if attend, dateTexte <= demande {
            dire("Je peaufine…")
            if veille == nil { surveiller() }
        } else {
            veille?.invalidate(); veille = nil
            dire("")
        }
    }

    private func dire(_ s: String) {
        etat.text = s.isEmpty ? "Touche pour dicter, maintiens pour demander" : s
    }

    // MARK: - Touches

    private func touche(texte: String? = nil, symbole: String? = nil, label: String) -> UIButton {
        let b = UIButton(type: .system)
        if let texte {
            b.setTitle(texte, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16)
        }
        if let symbole {
            b.setImage(UIImage(systemName: symbole, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
        }
        b.accessibilityLabel = label
        b.layer.cornerRadius = 8
        b.layer.shadowColor = UIColor.black.cgColor
        b.layer.shadowOpacity = 0.25
        b.layer.shadowRadius = 0
        b.layer.shadowOffset = CGSize(width: 0, height: 1)
        touches.append(b)
        return b
    }

    private func majTouches() {
        let sombre = textDocumentProxy.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark
        for b in touches {
            b.backgroundColor = sombre ? UIColor(white: 1, alpha: 0.30) : .white
            b.tintColor = sombre ? .white : .black
            b.setTitleColor(sombre ? .white : .black, for: .normal)
        }
        etat.textColor = sombre ? UIColor(white: 1, alpha: 0.7) : UIColor(white: 0, alpha: 0.5)
        if etat.text == nil { dire("") }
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
