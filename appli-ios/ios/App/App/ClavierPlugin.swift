import UIKit
import Capacitor

/// Pont entre le clavier et l'appli web.
/// Côté web : Capacitor.nativePromise("Clavier", "demande") et ("Clavier", "deposer", { texte }),
/// et l'évènement window « perfectypeDicter » quand le clavier ouvre l'appli alors qu'elle tournait déjà.
final class ClavierPont {
    static let shared = ClavierPont()
    /// "dicter" (appui simple sur le micro du clavier), "demande" (appui maintenu) ou nil.
    private(set) var enAttente: String?
    weak var bridge: CAPBridgeProtocol?

    /// Appelé quand l'appli est ouverte par perfectype://dicter ou perfectype://demande.
    func ouvrir(_ urls: [URL]) {
        guard let mode = urls.compactMap({ ClavierPont.mode($0) }).first else { return }
        enAttente = mode
        bridge?.triggerWindowJSEvent(eventName: "perfectypeDicter")
    }

    /// La demande du clavier en attente (consommée à la lecture).
    func prendre() -> String? {
        defer { enAttente = nil }
        return enAttente
    }

    static func mode(_ url: URL) -> String? {
        guard url.scheme == "perfectype", let h = url.host, ["dicter", "demande"].contains(h) else { return nil }
        return h
    }
}

@objc(ClavierPlugin)
public class ClavierPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ClavierPlugin"
    public let jsName = "Clavier"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "demande", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "deposer", returnType: CAPPluginReturnPromise)
    ]

    override public func load() {
        ClavierPont.shared.bridge = bridge
    }

    @objc func demande(_ call: CAPPluginCall) {
        if let mode = ClavierPont.shared.prendre() { call.resolve(["mode": mode]) } else { call.resolve([:]) }
    }

    @objc func deposer(_ call: CAPPluginCall) {
        guard let r = Partage.reglages else { call.reject("App Group indisponible"); return }
        let maintenant = Date().timeIntervalSince1970
        if let texte = call.getString("texte"), !texte.isEmpty {
            r.set(texte, forKey: Partage.cleTexte)
            r.set(maintenant, forKey: Partage.cleDateTexte)
        } else if let consigne = call.getString("consigne"), !consigne.isEmpty {
            // Appui maintenu qui a donné une consigne pour la prochaine dictée : rien à insérer
            r.set(consigne, forKey: Partage.cleConsigne)
            r.set(maintenant, forKey: Partage.cleDateConsigne)
        } else { call.reject("Rien à déposer"); return }
        Partage.prevenir()
        call.resolve()
    }
}

/// Le contrôleur Capacitor, avec le plugin du clavier enregistré.
class PerfecTypeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(ClavierPlugin())
    }
}
