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

    static func montrer() {
        guard actuel == nil,
              let fenetre = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
        let e = EcranClavier(frame: fenetre.bounds)
        e.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        fenetre.addSubview(e)
        actuel = e
        e.alpha = 0
        UIView.animate(withDuration: 0.25) { e.alpha = 1 }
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
        fond.colors = [UIColor(rgb: 0xC043E6).cgColor, UIColor(rgb: 0x9A30D6).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0x4C1487).cgColor]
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
    @discardableResult
    static func revenir() -> Bool {
        let app = UIApplication.shared
        var cibles: [NSObject] = [app]
        cibles.append(contentsOf: app.connectedScenes.map { $0 as NSObject })
        let cle = "_systemNavigationAction"
        let envoyer = NSSelectorFromString("sendResponseForDestination:")
        for c in cibles {
            guard c.responds(to: NSSelectorFromString(cle)), let action = c.value(forKey: cle) as? NSObject,
                  action.responds(to: envoyer), action.responds(to: NSSelectorFromString("destinations")),
                  let destination = (action.value(forKey: "destinations") as? [NSNumber])?.first,
                  let imp = action.method(for: envoyer) else { continue }
            typealias Envoyer = @convention(c) (AnyObject, Selector, UInt) -> Void
            unsafeBitCast(imp, to: Envoyer.self)(action, envoyer, destination.uintValue)
            return true
        }
        // Sinon, on rouvre l'appli d'origine par son identifiant (donné par le clavier), comme le fait Typeless
        guard let hote = Partage.reglages?.string(forKey: Partage.cleHote), !hote.isEmpty,
              let classe = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              classe.responds(to: NSSelectorFromString("defaultWorkspace")),
              let espace = classe.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject,
              espace.responds(to: NSSelectorFromString("openApplicationWithBundleID:")) else { return false }
        espace.perform(NSSelectorFromString("openApplicationWithBundleID:"), with: hote)
        return true
    }
}
