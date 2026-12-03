import Foundation

/// Ce que l'appli et le clavier se partagent, dans l'App Group (compilé dans les deux cibles).
///
/// Un clavier n'a pas le droit d'utiliser le micro. Façon Typeless : le clavier ouvre l'appli une fois
/// (perfectype://dicter), l'appli ouvre une « session » qui garde le micro en arrière-plan pendant
/// quelques minutes. Ensuite le clavier pilote l'écoute à distance (ordres ci-dessous), l'appli écoute,
/// transcrit, peaufine, et dépose le texte ici. Le clavier l'insère.
enum Partage {
    static let groupe = "group.fr.shopatat.perfectype"
    static let urlDicter = URL(string: "perfectype://dicter")!
    static let urlDemande = URL(string: "perfectype://demande")!
    static let urlRenvoyer = URL(string: "perfectype://renvoyer")!

    // Notifications Darwin (traversent la frontière appli / clavier, sans contenu : on lit les clés ensuite)
    static let notifOrdre = "fr.shopatat.perfectype.ordre"   // clavier → appli
    static let notifEtat = "fr.shopatat.perfectype.etat"     // appli → clavier

    // Clavier → appli
    static let cleOrdre = "ordre"            // "dicter", "demande", "arreter", "annuler", "renvoyer"
    static let cleDateOrdre = "dateOrdre"
    static let cleContexte = "contexte"      // dicter : texte juste avant le curseur (continuité) ; demande : le texte visé (sélection…)
    static let clePresse = "presseDemande"   // Demande : texte du presse-papiers (copié par la personne, pas par nous), vide sinon
    static let cleAppli = "appliDictee"      // appli où l'on dicte (identifiant, vide si iOS ne la donne pas) : indice de forme en Auto

    // Appli → clavier
    static let cleVue = "sessionVue"         // battement de la session (s depuis 1970), toutes les secondes
    static let cleEtat = "etat"              // "repos", "ecoute", "travail", "erreur"
    static let cleDateEtat = "dateEtat"
    static let cleMode = "mode"              // "dicter" ou "demande"
    static let cleDebut = "debut"            // début de l'écoute en cours
    static let cleNiveau = "niveau"          // niveau du micro, 0…1
    static let cleMessage = "message"        // erreur, ou « Consigne gardée : … »
    static let cleTexte = "texte"            // dernier texte peaufiné
    static let cleDateTexte = "dateTexte"
    static let cleDoutes = "doutes"          // passages douteux du dernier texte (v42), montrés en jaune par le clavier
    static let clePresseNotre = "presseNotre" // changeCount du presse-papiers après notre propre copie (pour ne pas la renvoyer)
    static let cleRemplace = "remplace"      // le dernier texte remplace le texte visé par la Demande (sinon il s'ajoute)
    static let cleCible = "cibleDemande"     // côté clavier : le texte visé par la Demande (genre, texte, avant, effacer, date)
    static let cleInsere = "insere"          // date du texte déjà inséré (côté clavier)
    static let cleFormes = "formes"          // [[id, libellé]] des formes de l'appli (Auto, Email…), pour le clavier
    static let cleForme = "forme"            // forme choisie dans le clavier
    static let cleHoteDiag = "hoteDiag"      // diagnostic : comment le clavier a cherché l'appli hôte
    static let cleRetourDiag = "retourDiag"  // diagnostic : ce que le retour automatique a tenté
    static let cleHote = "hote"              // appli où le clavier est ouvert (identifiant), pour y revenir
    static let cleAttente = "dicteeEnAttente" // date d'une dictée ratée gardée pour « Réessayer » (0 : aucune)
    static let cleFin = "finSession"         // pourquoi la dernière session s'est fermée (diagnostic)
    static let cleDateFin = "dateFinSession"
    static let cleHaptique = "haptique"      // intensité du retour haptique du clavier (v41, réglée dans l'appli ; 0 : aucun)
    static let cleSons = "sons"              // sons de début et de fin d'écoute (v41, réglé dans l'appli, oui par défaut)

    static var reglages: UserDefaults? { UserDefaults(suiteName: groupe) }

    /// L'App Group est-il vraiment là ? Sans lui, UserDefaults(suiteName:) marche quand même mais reste local :
    /// le clavier et l'appli ne se voient pas (le clavier rouvre l'appli à chaque fois, le texte n'arrive jamais).
    static var groupeActif: Bool { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupe) != nil }
    static let messageSansGroupe = "Clavier et appli pas reliés (App Group absent de ce build)"

    static func poster(_ nom: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(nom as CFString), nil, nil, true)
    }

    /// La session de l'appli tourne-t-elle (battement récent) ?
    static func sessionOuverte(_ r: UserDefaults) -> Bool {
        Date().timeIntervalSince1970 - r.double(forKey: cleVue) < 3.5
    }
}
