import UIKit
import Capacitor

/// Ouverture de l'appli par le clavier : perfectype://dicter (appui simple) ou perfectype://demande (appui maintenu).
enum ClavierPont {
    static func ouvrir(_ urls: [URL]) {
        if urls.contains(where: { $0.scheme == "perfectype" && $0.host == "renvoyer" }) {
            SessionDictee.shared.renvoyerDepuisClavier(); return
        }
        guard let mode = urls.compactMap({ mode($0) }).first else { return }
        SessionDictee.shared.ouvrirDepuisClavier(mode: mode)
    }

    static func mode(_ url: URL) -> String? {
        guard url.scheme == "perfectype", let h = url.host, ["dicter", "demande"].contains(h) else { return nil }
        return h
    }
}

/// Pont avec l'appli web (js/app.js) :
/// - configurer : clés, modèle, dictionnaire et prompts déjà construits, pour que l'appli travaille seule en arrière-plan ;
/// - historique : dictées faites depuis le clavier, à ranger dans l'historique ;
/// - occupe : une dictée du clavier est en cours (l'appli web ne doit pas prendre le micro).
@objc(ClavierPlugin)
public class ClavierPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ClavierPlugin"
    public let jsName = "Clavier"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "configurer", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "historique", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "oublier", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "mesures", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "motsAppris", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "occupe", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "vibrer", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "copier", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "transcrireMistral", returnType: CAPPluginReturnPromise)
    ]

    @objc func configurer(_ call: CAPPluginCall) {
        var c = ConfigClavier()
        let cles = call.getObject("cles") ?? [:]
        c.cleClaude = cles["claude"] as? String ?? ""
        c.cleMistral = cles["mistral"] as? String ?? ""
        // v45 : relais des proches, pour les services sans clé (la « clé » est alors le code d'invitation)
        let adresses = call.getObject("adresses") ?? [:]
        c.adresses = adresses.compactMapValues { ($0 as? String).flatMap { $0.isEmpty ? nil : $0 } }
        c.modele = call.getString("modele") ?? "claude-sonnet-5-5"
        c.langue = call.getString("langue") ?? ""
        c.vocabulaire = (call.getArray("vocabulaire") ?? []).compactMap { $0 as? String }
        c.systeme = call.getString("systeme") ?? ""
        c.systemeConsigne = call.getString("systemeConsigne") ?? ""
        c.demandeSysteme = call.getString("demandeSysteme") ?? ""
        c.demandeMessage = call.getString("demandeMessage") ?? ""
        c.demandeEffort = call.getString("demandeEffort") ?? "medium"
        c.effort = call.getString("effort")
        c.demandeMax = call.getInt("demandeMax") ?? 16000
        c.demandeTexteSysteme = call.getString("demandeTexteSysteme")
        c.demandeTexteMessage = call.getString("demandeTexteMessage")
        c.garder()
        // Retour haptique du clavier et sons de la session (v41), réglés dans l'appli
        Partage.reglages?.set(call.getDouble("haptique") ?? 0.75, forKey: Partage.cleHaptique) // 0 : aucun, sinon l'intensité
        Partage.reglages?.set(call.getBool("sons") ?? true, forKey: Partage.cleSons)
        // Une version du prompt par forme (Auto, Email, Message…), pour le bouton de forme du clavier
        let formes = (call.getArray("formes") ?? []).compactMap { $0 as? [String: Any] }.compactMap { f -> [String: String]? in
            guard let id = f["id"] as? String, let label = f["label"] as? String, let systeme = f["systeme"] as? String else { return nil }
            return ["id": id, "label": label, "systeme": systeme, "systemeConsigne": f["systemeConsigne"] as? String ?? ""]
        }
        if !formes.isEmpty {
            UserDefaults.standard.set(formes, forKey: "formesClavier")
            Partage.reglages?.set(formes.map { [$0["id"]!, $0["label"]!] }, forKey: Partage.cleFormes)
        }
        call.resolve()
    }

    /// Retour haptique de l'appli (v41) : la page web n'a pas accès au moteur de vibration d'iOS.
    @objc func vibrer(_ call: CAPPluginCall) {
        let style = call.getString("style") ?? "leger"
        let force = CGFloat(call.getDouble("force") ?? 0.75) // intensité choisie dans Réglages (Léger, Moyen, Fort)
        DispatchQueue.main.async {
            switch style {
            case "moyen": UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: force)
            case "doux": UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: force)
            default: UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: min(1, force * 1.2))
            }
        }
        call.resolve()
    }

    /// La page n'a plus le droit de copier quand le texte arrive longtemps après l'appui (règle de WebKit) : l'appli le fait.
    /// auto : copie de filet, que la Demande du clavier ne doit pas prendre pour un texte copié exprès.
    @objc func copier(_ call: CAPPluginCall) {
        let texte = call.getString("texte") ?? "", auto = call.getBool("auto") ?? false
        DispatchQueue.main.async {
            UIPasteboard.general.string = texte
            if auto { Partage.reglages?.set(UIPasteboard.general.changeCount, forKey: Partage.clePresseNotre) }
            call.resolve()
        }
    }

    /// Durées des 50 dernières dictées du clavier (aucun texte), pour l'export de sauvegarde.
    @objc func mesures(_ call: CAPPluginCall) {
        call.resolve(["mesures": Mesures.lire(), "journal": Partage.reglages?.stringArray(forKey: Partage.cleJournal) ?? []])
    }

    @objc func historique(_ call: CAPPluginCall) {
        call.resolve(["dictees": Historique.lire()])
    }

    @objc func oublier(_ call: CAPPluginCall) {
        Historique.oublier(jusqua: call.getDouble("jusqua") ?? 0)
        call.resolve()
    }

    /// Mots corrigés repérés par le clavier (08/12) : rendus une fois à la page, qui les range dans le dictionnaire.
    @objc func motsAppris(_ call: CAPPluginCall) {
        let r = Partage.reglages
        let mots = r?.stringArray(forKey: Corrections.cleMots) ?? []
        r?.removeObject(forKey: Corrections.cleMots)
        call.resolve(["mots": mots])
    }

    @objc func occupe(_ call: CAPPluginCall) {
        call.resolve(["occupe": SessionDictee.shared.occupee])
    }

    /// Dictée de l'appli (Voxtral seul depuis la v52) : l'API de Mistral ne répond pas aux appels d'une page web (CORS), l'appli native l'appelle à sa place.
    @objc func transcrireMistral(_ call: CAPPluginCall) {
        guard let cle = call.getString("cle"), !cle.isEmpty,
              let b64 = call.getString("audio"), let audio = Data(base64Encoded: b64) else {
            call.reject("Clé Mistral ou audio manquant."); return
        }
        let contexte = (call.getArray("contexte") as? [String]) ?? []
        let langue = call.getString("langue") ?? ""
        let modeles = (call.getArray("modeles") as? [String]) ?? ["voxtral-small-transcribe-3", "voxtral-mini-transcribe-3"]
        Task {
            do {
                let r = try await IA.transcrireMistral(audio: audio, nomFichier: call.getString("nom") ?? "dictee.wav",
                                                      cle: cle, modeles: modeles, langue: langue, contexte: contexte,
                                                      adresse: call.getString("adresse") ?? "")
                call.resolve(["text": r.texte, "modele": r.modele])
            } catch let e as ErreurIA {
                // Code lu par la page (v44) : « format » → elle renvoie le son en WAV ; « pause » → elle réessaie
                call.reject(e.message, e.format ? "format" : e.pause ? "pause" : e.illisible || e.refuse ? "illisible" : e.definitif ? "definitif" : "erreur")
            } catch {
                call.reject(error.localizedDescription, "erreur")
            }
        }
    }
}

/// Le contrôleur Capacitor, avec le plugin du clavier enregistré.
class PerfecTypeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(ClavierPlugin())
        // Fond sous la page, visible avant son premier dessin : sans ça, un éclair clair au lancement en mode sombre
        let fond = UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x0D0915) : UIColor(rgb: 0xF7F4FA) }
        webView?.backgroundColor = fond
        webView?.scrollView.backgroundColor = fond
    }
}
