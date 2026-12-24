import UIKit

// Banc d'essai du clavier iPhone au simulateur (24/12) : le vrai KeyboardViewController, posé dans une fenêtre ordinaire.
// Vérifie ce qu'un essai à la main ne montre pas toujours : place du contenu quand iOS donne une autre hauteur, couleurs après un
// changement de thème, animations après un passage en arrière-plan. Images dans Documents, lues par `lancer.sh`.
// Ne remplace pas un essai sur iPhone : pas de vrai champ de texte ni de micro ici.

final class ClavierEssai: KeyboardViewController {
    override var hasFullAccess: Bool { true }
    override var needsInputModeSwitchKey: Bool { false }
}

final class Hote: UIViewController {
    let clavier = ClavierEssai()
    var hauteur: NSLayoutConstraint!
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.17, alpha: 1) : UIColor(red: 0.82, green: 0.83, blue: 0.85, alpha: 1) }
        poser()
    }
    func poser() {
        addChild(clavier)
        clavier.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(clavier.view)
        hauteur = clavier.view.heightAnchor.constraint(equalToConstant: 292)
        NSLayoutConstraint.activate([clavier.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), clavier.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                                     clavier.view.bottomAnchor.constraint(equalTo: view.bottomAnchor), hauteur])
        clavier.didMove(toParent: self)
    }
    func retirer() { clavier.willMove(toParent: nil); clavier.view.removeFromSuperview(); clavier.removeFromParent() }
}

@main
final class Banc: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private let hote = Hote()
    private var rates = 0
    private var r: UserDefaults { Partage.reglages! }

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        r.set([["auto", "Auto"], ["partout", "Naturel"], ["email", "Email"], ["message", "Message"], ["notes", "Notes"], ["prompt", "Prompt IA"]], forKey: Partage.cleFormes)
        for c in [Partage.cleEtat, Partage.cleAttente, "formesOuvertes"] { r.removeObject(forKey: c) }
        UserDefaults.standard.removeObject(forKey: "attendDepuis")
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.overrideUserInterfaceStyle = .light
        window?.rootViewController = hote
        window?.makeKeyAndVisible()
        Task { @MainActor in await essais() }
        return true
    }

    private func v(_ nom: String, _ ok: Bool, _ detail: String = "") { print((ok ? "OK    " : "RATÉ  ") + nom + (ok ? "" : " : " + detail)); if !ok { rates += 1 } }
    private func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    private func vue(_ label: String) -> UIView? {
        func chercher(_ v: UIView) -> UIView? { v.accessibilityLabel == label ? v : v.subviews.lazy.compactMap(chercher).first }
        return chercher(hote.clavier.view)
    }
    /// Distance du centre de chaque touche au bas du clavier.
    private func places() -> [Int] {
        ["Dicter", "Effacer", "Espace", "Forme du texte"].map { l in
            guard let x = vue(l) else { return -1 }
            return Int(hote.view.bounds.height - x.convert(CGPoint(x: x.bounds.midX, y: x.bounds.midY), to: hote.view).y)
        }
    }
    private func couleurs() -> [String] {
        ["Effacer", "Espace", "Forme du texte", "Annuler", "Supprimer la dictée"].map { l in
            let x = vue(l)
            return "\(l) \(x?.backgroundColor?.description ?? "-") \(x?.tintColor?.description ?? "-")"
        }
    }
    private func boucles() -> Int {
        func n(_ l: CALayer) -> Int {
            (l.animationKeys() ?? []).filter { l.animation(forKey: $0)?.repeatCount == .infinity }.count + (l.sublayers ?? []).map(n).reduce(0, +) + (l.mask.map(n) ?? 0)
        }
        return n(hote.clavier.view.layer)
    }
    private func image(_ nom: String) {
        let w = hote.view.bounds, zone = CGRect(x: 0, y: w.height - 310, width: w.width, height: 310)
        let png = UIGraphicsImageRenderer(bounds: zone).pngData { _ in hote.view.drawHierarchy(in: w, afterScreenUpdates: false) }
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? png.write(to: d.appendingPathComponent(nom + ".png"))
    }

    @MainActor private func essais() async {
        await pause(1.5)
        image("1-repos-clair")
        let depart = places(), clair = couleurs()
        for h: CGFloat in [504, 956, 292] {
            hote.hauteur.constant = h
            hote.view.layoutIfNeeded()
            v("contenu en place à \(Int(h)) de haut", places() == depart, "\(places()) au lieu de \(depart)")
        }
        window?.overrideUserInterfaceStyle = .dark
        await pause(0.5)
        image("2-repos-sombre")
        v("couleurs sombres", couleurs() != clair, "inchangées")
        window?.overrideUserInterfaceStyle = .light
        await pause(0.5)
        v("couleurs claires retrouvées", couleurs() == clair, "\(couleurs()) au lieu de \(clair)")

        let repos = boucles()
        v("halo animé", repos >= 2, "\(repos)")
        hote.retirer(); await pause(0.3); hote.poser(); await pause(0.8)
        v("animations présentes après retrait et retour", boucles() == repos, "\(boucles()) au lieu de \(repos)")

        // Accès complet, éventail, dictées en attente
        r.set(true, forKey: "formesOuvertes"); r.set(2, forKey: Partage.cleAttenteNb); r.set(Date().timeIntervalSince1970, forKey: Partage.cleAttente)
        hote.retirer(); hote.poser(); await pause(0.8)
        image("3-attente-formes")
        r.set(false, forKey: "formesOuvertes"); r.set(0, forKey: Partage.cleAttente)

        // Écoute : l'appli dit « ecoute », le voile s'ouvre
        func etat(_ e: String) {
            let t = Date().timeIntervalSince1970
            r.set(t, forKey: Partage.cleVue); r.set(e, forKey: Partage.cleEtat); r.set(t, forKey: Partage.cleDateEtat); r.set(t, forKey: Partage.cleDebut)
            r.set(0.7, forKey: Partage.cleNiveau); r.set("dicter", forKey: Partage.cleMode)
            Partage.poster(Partage.notifEtat)
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "attendDepuis"); UserDefaults.standard.set(0, forKey: "arretDepuis")
        etat("ecoute"); await pause(1.6)
        image("4-ecoute-clair")
        window?.overrideUserInterfaceStyle = .dark; await pause(0.5)
        image("5-ecoute-sombre")
        window?.overrideUserInterfaceStyle = .light
        etat("travail"); await pause(1.2)
        let travail = boucles()
        image("6-travail")
        v("arc et lignes animés", travail > repos, "\(travail)")
        hote.retirer(); await pause(0.3); hote.poser(); await pause(0.8)
        v("arc et lignes animés après retour", boucles() == travail, "\(boucles()) au lieu de \(travail)")

        // Un clavier caché ne doit ni consommer une erreur ni rien afficher
        hote.retirer(); await pause(0.2)
        etat("erreur"); await pause(0.5)
        v("clavier caché muet", UserDefaults.standard.double(forKey: "attendDepuis") > 0, "il a consommé l'erreur")
        hote.poser(); await pause(0.8)
        v("erreur affichée au retour", UserDefaults.standard.double(forKey: "attendDepuis") == 0)
        image("7-erreur")

        print(rates == 0 ? "BANC : tout est bon" : "BANC : \(rates) ratés")
        fflush(stdout)
        exit(rates == 0 ? 0 : 1)
    }
}
