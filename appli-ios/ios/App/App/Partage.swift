import Foundation

/// Ce que l'appli et le clavier se partagent, dans l'App Group (compilé dans les deux cibles).
/// Le clavier n'a pas le droit d'utiliser le micro : il ouvre l'appli (perfectype://dicter),
/// l'appli écoute et peaufine, dépose le texte ici, et le clavier l'insère quand on revient.
enum Partage {
    static let groupe = "group.fr.shopatat.perfectype"
    static let urlDicter = URL(string: "perfectype://dicter")!
    static let urlDemande = URL(string: "perfectype://demande")!
    /// Notification Darwin : « un texte vient d'être déposé » (traverse la frontière appli / clavier).
    static let notifTexte = "fr.shopatat.perfectype.texte"

    static let cleDemande = "demande"   // date (s) du dernier appui sur le micro du clavier
    static let cleTexte = "texte"       // dernier texte peaufiné pour le clavier
    static let cleDateTexte = "dateTexte"
    static let cleInsere = "insere"     // date du texte déjà inséré (pour ne pas l'insérer deux fois)
    static let cleConsigne = "consigne" // titre de la consigne gardée pour la prochaine dictée (appui maintenu)
    static let cleDateConsigne = "dateConsigne"

    static var reglages: UserDefaults? { UserDefaults(suiteName: groupe) }

    static func prevenir() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(notifTexte as CFString), nil, nil, true)
    }
}
