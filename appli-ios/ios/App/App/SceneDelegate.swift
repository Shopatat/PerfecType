import UIKit
import Capacitor

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = PerfecTypeViewController()
        window?.makeKeyAndVisible()

        SceneDelegateProxy.shared.scene(scene, willConnectTo: session, options: connectionOptions)
        // Ouverte par le clavier (perfectype://dicter ou demande) alors qu'elle était fermée
        ClavierPont.ouvrir(connectionOptions.urlContexts.map(\.url))
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        ClavierPont.ouvrir(URLContexts.map(\.url))
        SceneDelegateProxy.shared.scene(scene, openURLContexts: URLContexts)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Ouverte à la main : on rend le micro à l'appli web (la session du clavier se rouvrira au besoin)
        SessionDictee.shared.appliAuPremierPlan()
        EcranClavier.cacherSiInactif()
        RetourAuto.auPremierPlan() // ouverte par le clavier : retour vers l'appli d'origine, dans la fenêtre de 0,3 s
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        SessionDictee.shared.appliEnArrierePlan()
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        SceneDelegateProxy.shared.scene(scene, continue: userActivity)
    }
}
