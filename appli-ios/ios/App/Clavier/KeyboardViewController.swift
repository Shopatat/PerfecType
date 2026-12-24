import UIKit

/// Clavier PerfecType, dans l'esprit de l'appli : fond lilas, un micro violet qui respire.
/// Appui simple : dicter. Appui maintenu (anneau turquoise) : demander quelque chose.
/// Quand on écoute, la vague violette (ou nuit-turquoise en Demande) envahit le clavier : cercles, barres, chrono, « J'écoute… ».
///
/// Un clavier n'a pas le droit d'utiliser le micro. Façon Typeless : si la session de l'appli est ouverte
/// (battement dans l'App Group), on lui envoie l'ordre et tout se passe ici ; sinon on ouvre l'appli une fois,
/// elle ouvre la session et écoute, on revient, et la suite se fait depuis le clavier. Voir App/Session.swift.
class KeyboardViewController: UIInputViewController, UIScrollViewDelegate {

    private let DUREE_APPUI_LONG: TimeInterval = 0.65
    private let HAUTEUR: CGFloat = 292
    private let MOTS_TRAVAIL = ["Je peaufine…", "Je cisèle…", "Je polis…", "Je fignole…", "Je lisse…", "J'affine…", "Je clarifie…",
                                "J'éclaircis…", "Je démêle…", "Je ponctue…", "J'ajuste…", "Je fais briller…", "Je trouve les mots…"]
    private let INVITE = "Appuie pour dicter, maintiens pour demander"
    private let TAILLE_MICRO: CGFloat = 88

    // Repos
    private let boite = UIView() // tout le contenu, accroché au bas du clavier
    private let indication = EtiquetteTouche()
    private var hautIndication: NSLayoutConstraint!
    private let croix = UIButton(type: .system) // annule la mise au propre ou supprime la dictée en attente (03/12)
    private let micro = UIButton(type: .custom)
    private let disqueMicro = CAGradientLayer()
    private let halo = UIView()
    private let anneau = CAShapeLayer()
    private let arc = CAShapeLayer()       // pendant « Je lisse… » : arc qui tourne autour du rond (choix A + B)
    private var touches: [UIButton] = []
    private var douces: [UIButton] = []   // touches rondes sur fond lilas (globe, effacer)
    private var globe: UIButton?
    private let marque = UILabel()
    private let logo = UIView()
    private let logoFond = CAGradientLayer()
    // Bouton de forme (v33, demande de Fabien le 01/12) : icône + nom de la forme active + chevron ;
    // un appui déplie à sa gauche les 4 premières formes de l'appli (icônes rondes), sans toucher à la marque.
    private let forme = UIButton(type: .custom)
    private let contenuForme = UIStackView()
    private let iconeForme = UIImageView()
    private let libelleForme = UILabel()
    private let chevronForme = UIImageView()
    // Éventail (v34, demande de Fabien) : toutes les formes cochées, 4 visibles à la fois, les autres en faisant défiler
    private let defileur = UIScrollView()
    private let rangee = UIStackView()
    private let fondu = CAGradientLayer()          // bords estompés quand il y a d'autres formes à faire défiler
    private var eventail: [UIButton] = []
    private var idsEventail: [String] = []
    private var formesOuvertes: Bool {
        get { r?.bool(forKey: "formesOuvertes") ?? false }
        set { r?.set(newValue, forKey: "formesOuvertes") }
    }
    private let etincelles = UIButton(type: .system)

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

    private var appuiLong: Timer?
    private var appuiLongFait = false
    private var effacement: Timer?
    private let annuler = UIButton(type: .system) // ↶ / ↷ à gauche du micro (20/12)
    private var annulerAGauche: NSLayoutConstraint!   // à la place du globe (caché sur les iPhone sans bouton d'accueil)
    private var annulerPresDuMicro: NSLayoutConstraint! // sinon entre le globe et le micro
    private var effaceDebut = Date.distantPast
    private var rafale = Rafale()  // ce que ⌫ maintenu a effacé
    private var toutEffaceFait = false
    private var horloge: Timer?
    private var motTimer: Timer?
    private var voileOuvert = false
    private var travail = false
    /// Ordre envoyé à une session qu'on croit ouverte : si l'appli ne confirme pas vite qu'elle écoute,
    /// on passe par l'appli (bug du 01/12 : premier appui qui « faisait semblant », puis s'arrêtait aussitôt).
    private var confirmation: (mode: String, depuis: Double)?
    private var messageJusque = Date.distantPast
    private var sombre = false
    private var voileDemande = false
    private var apparu = false

    private var r: UserDefaults? { Partage.reglages }
    /// Moment où ce clavier a demandé une dictée (gardé hors App Group : le clavier peut être recréé au retour).
    private var attendDepuis: Double {
        get { UserDefaults.standard.double(forKey: "attendDepuis") }
        set { UserDefaults.standard.set(newValue, forKey: "attendDepuis"); arretDepuis = 0 }
    }
    /// Fin de l'écoute de la dictée attendue (0 : elle tourne encore) : l'attente du texte se compte à partir d'ici, pas du
    /// début (24/12, une dictée de plus de 15 min n'était jamais insérée). Remis à zéro avec `attendDepuis`.
    private var arretDepuis: Double {
        get { UserDefaults.standard.double(forKey: "arretDepuis") }
        set { UserDefaults.standard.set(newValue, forKey: "arretDepuis") }
    }
    private var voileVu = 0.0
    private var sessionPerdue = 0.0          // session fermée pendant la mise au propre : le texte peut encore arriver un moment
    private var apparition = 0.0             // quand le clavier s'est affiché
    private var ailleurs: Bool?              // texte arrivé dans une autre appli que celle où il a été dicté (nil : pas encore su)
    private var textePret = false            // il attend un toucher
    private var hoteDemande: String {        // appli où la dictée attendue a commencé
        get { UserDefaults.standard.string(forKey: "hoteDemande") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "hoteDemande") }
    }

    // MARK: - Mise en place

    override func viewDidLoad() {
        super.viewDidLoad()
        let h = view.heightAnchor.constraint(equalToConstant: HAUTEUR)
        h.priority = .init(999)
        h.isActive = true
        // iOS affiche parfois d'abord le clavier avec une autre hauteur (forum Apple 813579) : le contenu, accroché en bas,
        // reste alors à sa place au lieu de sortir de l'écran (24/12)
        view.clipsToBounds = false
        boite.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(boite)
        NSLayoutConstraint.activate([
            boite.leadingAnchor.constraint(equalTo: view.leadingAnchor), boite.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            boite.bottomAnchor.constraint(equalTo: view.bottomAnchor), boite.heightAnchor.constraint(equalToConstant: HAUTEUR)
        ])
        Journal.noter("viewDidLoad", self)

        indication.font = .systemFont(ofSize: 14, weight: .medium)
        indication.textAlignment = .center
        indication.adjustsFontSizeToFitWidth = true
        indication.minimumScaleFactor = 0.75
        indication.text = INVITE
        // Une dictée ratée (réseau coupé…) est gardée par l'appli : toucher ce texte la relance
        indication.isUserInteractionEnabled = true
        indication.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapIndication)))
        croix.setImage(UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)), for: .normal)
        croix.accessibilityLabel = "Supprimer la dictée"
        croix.isHidden = true
        croix.addTarget(self, action: #selector(tapCroix), for: .touchUpInside)

        // Micro : disque au dégradé de l'appli, halo qui respire, anneau de l'appui maintenu
        halo.isUserInteractionEnabled = false
        halo.layer.cornerRadius = (TAILLE_MICRO + 16) / 2
        disqueMicro.colors = [UIColor(rgb: 0x4C1487).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0xC043E6).cgColor]
        disqueMicro.locations = [0, 0.48, 1]
        disqueMicro.startPoint = CGPoint(x: 0, y: 0)
        disqueMicro.endPoint = CGPoint(x: 1, y: 1)
        micro.layer.insertSublayer(disqueMicro, at: 0)
        micro.layer.shadowColor = UIColor(rgb: 0x7422B8).cgColor
        micro.layer.shadowOpacity = 0.55
        micro.layer.shadowRadius = 12
        micro.layer.shadowOffset = CGSize(width: 0, height: 8)
        micro.setImage(UIImage(systemName: "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 31, weight: .semibold)), for: .normal)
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
        arc.fillColor = UIColor.clear.cgColor
        arc.strokeColor = UIColor(rgb: 0xC043E6).cgColor
        arc.lineWidth = 3
        arc.lineCap = .round
        arc.strokeStart = 0
        arc.strokeEnd = 0.3
        arc.isHidden = true
        micro.layer.addSublayer(arc)

        // En haut : la marque à gauche, la forme à droite (Auto, Email, Message… comme dans l'appli)
        logoFond.colors = [UIColor(rgb: 0x4C1487).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0xC043E6).cgColor]
        logoFond.startPoint = CGPoint(x: 0, y: 0); logoFond.endPoint = CGPoint(x: 1, y: 1)
        logoFond.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
        logoFond.cornerRadius = 7
        logo.layer.addSublayer(logoFond)
        for (i, h) in [6, 11, 15, 11, 6].enumerated() {
            let b = UIView(frame: CGRect(x: 4.5 + CGFloat(i) * 3.3, y: (24 - CGFloat(h)) / 2, width: 2.4, height: CGFloat(h)))
            b.backgroundColor = .white; b.layer.cornerRadius = 1.2
            logo.addSubview(b)
        }
        marque.text = "PerfecType"
        // Toucher le logo ou le nom ouvre l'appli, comme Typeless (adresse sans ordre : ouverture normale)
        for v in [logo, marque] as [UIView] {
            v.isUserInteractionEnabled = true
            v.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(ouvrirPerfecType)))
        }
        marque.font = Self.arrondie(17, .heavy)
        forme.layer.cornerRadius = 17
        forme.accessibilityLabel = "Forme du texte"
        forme.addTarget(self, action: #selector(basculerFormes), for: .touchUpInside)
        forme.addTarget(self, action: #selector(formeBas), for: .touchDown)
        forme.addTarget(self, action: #selector(formeHaut), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        libelleForme.font = .systemFont(ofSize: 13.5, weight: .semibold)
        iconeForme.contentMode = .center
        chevronForme.image = UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold))
        chevronForme.contentMode = .center
        [iconeForme, libelleForme, chevronForme].forEach { contenuForme.addArrangedSubview($0) }
        contenuForme.axis = .horizontal
        contenuForme.alignment = .center
        contenuForme.spacing = 6
        contenuForme.isUserInteractionEnabled = false
        contenuForme.translatesAutoresizingMaskIntoConstraints = false
        forme.addSubview(contenuForme)
        defileur.showsHorizontalScrollIndicator = false
        defileur.clipsToBounds = true
        defileur.delegate = self
        defileur.alpha = 0
        defileur.isHidden = true
        rangee.axis = .horizontal
        rangee.spacing = 6
        rangee.alignment = .center
        rangee.translatesAutoresizingMaskIntoConstraints = false
        defileur.addSubview(rangee)
        fondu.startPoint = CGPoint(x: 0, y: 0.5); fondu.endPoint = CGPoint(x: 1, y: 0.5)

        // Autour du micro : globe et effacer ; en bas : Demande (étincelles), espace, retour
        let g = touche(symbole: "globe", label: "Clavier suivant", ronde: true)
        g.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        globe = g
        douces.append(g)
        let efface = touche(symbole: "delete.left", label: "Effacer", ronde: true)
        efface.addTarget(self, action: #selector(effaceBas), for: .touchDown)
        efface.addTarget(self, action: #selector(effaceHaut), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        douces.append(efface)
        etincelles.setImage(UIImage(systemName: "sparkles", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)), for: .normal)
        etincelles.accessibilityLabel = "Demander quelque chose"
        etincelles.layer.cornerRadius = 26
        etincelles.layer.shadowRadius = 0
        etincelles.layer.shadowOffset = CGSize(width: 0, height: 1)
        etincelles.addTarget(self, action: #selector(tapDemande), for: .touchUpInside)
        let espace = touche(texte: "espace", label: "Espace", ronde: true)
        espace.addTarget(self, action: #selector(tapEspace), for: .touchUpInside)
        let retour = touche(symbole: "return", label: "Retour à la ligne", ronde: true)
        retour.addTarget(self, action: #selector(tapRetour), for: .touchUpInside)

        annuler.accessibilityLabel = "Annuler"
        annuler.layer.cornerRadius = 22
        annuler.isHidden = true
        annuler.alpha = 0
        annuler.addTarget(self, action: #selector(tapAnnuler), for: .touchUpInside)
        let vues: [UIView] = [logo, marque, defileur, forme, indication, croix, halo, micro, g, efface, etincelles, espace, retour, annuler]
        vues.forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false; boite.addSubview($0)
        }
        let bord: CGFloat = 20
        hautIndication = indication.topAnchor.constraint(equalTo: forme.bottomAnchor, constant: 16)
        NSLayoutConstraint.activate([
            logo.leadingAnchor.constraint(equalTo: boite.leadingAnchor, constant: bord),
            logo.centerYAnchor.constraint(equalTo: forme.centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: 24), logo.heightAnchor.constraint(equalToConstant: 24),
            marque.leadingAnchor.constraint(equalTo: logo.trailingAnchor, constant: 8),
            marque.centerYAnchor.constraint(equalTo: forme.centerYAnchor),
            forme.topAnchor.constraint(equalTo: boite.topAnchor, constant: 12),
            forme.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -bord + 4),
            forme.heightAnchor.constraint(equalToConstant: 34),
            forme.widthAnchor.constraint(greaterThanOrEqualToConstant: 34),
            contenuForme.centerYAnchor.constraint(equalTo: forme.centerYAnchor),
            contenuForme.leadingAnchor.constraint(equalTo: forme.leadingAnchor, constant: 11.5),
            contenuForme.trailingAnchor.constraint(equalTo: forme.trailingAnchor, constant: -11.5),
            hautIndication,
            indication.leadingAnchor.constraint(equalTo: boite.leadingAnchor, constant: 40),
            indication.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -40),
            croix.centerYAnchor.constraint(equalTo: indication.centerYAnchor),
            croix.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -8),
            croix.widthAnchor.constraint(equalToConstant: 36), croix.heightAnchor.constraint(equalToConstant: 36),
            micro.centerXAnchor.constraint(equalTo: boite.centerXAnchor),
            micro.topAnchor.constraint(equalTo: boite.topAnchor, constant: 96),
            micro.widthAnchor.constraint(equalToConstant: TAILLE_MICRO),
            micro.heightAnchor.constraint(equalToConstant: TAILLE_MICRO),
            halo.centerXAnchor.constraint(equalTo: micro.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            halo.widthAnchor.constraint(equalToConstant: TAILLE_MICRO + 16),
            halo.heightAnchor.constraint(equalToConstant: TAILLE_MICRO + 16),
            g.leadingAnchor.constraint(equalTo: boite.leadingAnchor, constant: bord),
            g.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            efface.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -bord),
            efface.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            etincelles.leadingAnchor.constraint(equalTo: boite.leadingAnchor, constant: bord),
            etincelles.bottomAnchor.constraint(equalTo: boite.bottomAnchor, constant: -14),
            retour.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -bord),
            retour.centerYAnchor.constraint(equalTo: etincelles.centerYAnchor),
            espace.centerXAnchor.constraint(equalTo: boite.centerXAnchor),
            espace.centerYAnchor.constraint(equalTo: etincelles.centerYAnchor),
            espace.widthAnchor.constraint(equalTo: boite.widthAnchor, multiplier: 0.44),
            espace.heightAnchor.constraint(equalToConstant: 52)
        ])
        for b in [g, efface, etincelles, retour] {
            b.widthAnchor.constraint(equalToConstant: 52).isActive = true
            b.heightAnchor.constraint(equalToConstant: 52).isActive = true
        }
        // ↶ : centré à la place du globe, ou juste à gauche du micro quand le globe est là
        annulerAGauche = annuler.centerXAnchor.constraint(equalTo: g.centerXAnchor)
        annulerPresDuMicro = annuler.trailingAnchor.constraint(equalTo: micro.leadingAnchor, constant: -18)
        NSLayoutConstraint.activate([
            annulerAGauche,
            annuler.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            annuler.widthAnchor.constraint(equalToConstant: 44), annuler.heightAnchor.constraint(equalToConstant: 44)
        ])
        // Éventail : à gauche du bouton replié en rond (16 du bord + 34 + 8), place pour 4 icônes (4 × 34 + 3 × 6)
        NSLayoutConstraint.activate([
            defileur.trailingAnchor.constraint(equalTo: boite.trailingAnchor, constant: -(16 + 34 + 8)),
            defileur.centerYAnchor.constraint(equalTo: forme.centerYAnchor),
            defileur.widthAnchor.constraint(equalToConstant: 4 * 34 + 3 * 6),
            defileur.heightAnchor.constraint(equalToConstant: 44),
            rangee.leadingAnchor.constraint(equalTo: defileur.contentLayoutGuide.leadingAnchor),
            rangee.trailingAnchor.constraint(equalTo: defileur.contentLayoutGuide.trailingAnchor),
            rangee.topAnchor.constraint(equalTo: defileur.contentLayoutGuide.topAnchor),
            rangee.bottomAnchor.constraint(equalTo: defileur.contentLayoutGuide.bottomAnchor),
            rangee.heightAnchor.constraint(equalTo: defileur.frameLayoutGuide.heightAnchor)
        ])
        afficherForme()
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
        orbe.layer.cornerRadius = 44
        orbe.layer.borderWidth = 1.5
        orbe.layer.borderColor = UIColor(white: 1, alpha: 0.35).cgColor
        iconeOrbe.tintColor = .white
        iconeOrbe.contentMode = .center
        for i in 0..<3 { ajouterAnneau(retard: Double(i) * 0.73) }

        // Barres de chaque côté du rond, à la place du globe et de l'effacement (centré, demande de Fabien le 01/12)
        let barresG = UIStackView(), barresD = UIStackView()
        for v in [barresG, barresD] { v.axis = .horizontal; v.spacing = 4; v.alignment = .center }
        for i in 0..<10 {
            let barresVue = i < 5 ? barresG : barresD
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
        chrono.textAlignment = .center

        [orbe, iconeOrbe, barresG, barresD, chrono].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; ecoute.addSubview($0) }
        [vague, ecoute].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; voile.addSubview($0) }
        voile.layer.insertSublayer(plein, at: 0)
        voile.translatesAutoresizingMaskIntoConstraints = false
        boite.addSubview(voile)
        ecoute.alpha = 0
        ecoute.isUserInteractionEnabled = false
        NSLayoutConstraint.activate([
            voile.topAnchor.constraint(equalTo: boite.topAnchor), voile.bottomAnchor.constraint(equalTo: boite.bottomAnchor),
            voile.leadingAnchor.constraint(equalTo: boite.leadingAnchor), voile.trailingAnchor.constraint(equalTo: boite.trailingAnchor),
            vague.centerXAnchor.constraint(equalTo: micro.centerXAnchor), vague.centerYAnchor.constraint(equalTo: micro.centerYAnchor),
            vague.widthAnchor.constraint(equalToConstant: 240), vague.heightAnchor.constraint(equalToConstant: 240),
            ecoute.topAnchor.constraint(equalTo: voile.topAnchor), ecoute.bottomAnchor.constraint(equalTo: voile.bottomAnchor),
            ecoute.leadingAnchor.constraint(equalTo: voile.leadingAnchor), ecoute.trailingAnchor.constraint(equalTo: voile.trailingAnchor),
            // Le rond prend exactement la place du micro au repos
            orbe.centerYAnchor.constraint(equalTo: micro.centerYAnchor), orbe.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor),
            orbe.widthAnchor.constraint(equalToConstant: TAILLE_MICRO), orbe.heightAnchor.constraint(equalToConstant: TAILLE_MICRO),
            iconeOrbe.centerXAnchor.constraint(equalTo: orbe.centerXAnchor), iconeOrbe.centerYAnchor.constraint(equalTo: orbe.centerYAnchor),
            barresG.centerXAnchor.constraint(equalTo: douces[0].centerXAnchor), barresG.centerYAnchor.constraint(equalTo: orbe.centerYAnchor),
            barresD.centerXAnchor.constraint(equalTo: douces[1].centerXAnchor), barresD.centerYAnchor.constraint(equalTo: orbe.centerYAnchor),
            chrono.centerYAnchor.constraint(equalTo: forme.centerYAnchor), chrono.centerXAnchor.constraint(equalTo: ecoute.centerXAnchor),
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
        arc.frame = r
        arc.path = UIBezierPath(arcCenter: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2 + 8,
                                startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath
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
        annulerAGauche.isActive = !needsInputModeSwitchKey
        annulerPresDuMicro.isActive = needsInputModeSwitchKey
        HoteArbitre.apparition()
    }

    /// Le clavier est posé : son thème et sa taille sont justes à partir d'ici seulement (pas dans viewWillAppear).
    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        Journal.noter("viewIsAppearing", self)
        view.isUserInteractionEnabled = true
        appliquerTheme(force: true)
        majAnnuler(anime: false)
        if !travail, !voileOuvert, Date() >= messageJusque { dire("", pendant: 0) } // « Une dictée attend » à jour
        relancerAnimations()
        verifier()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        apparition = Date().timeIntervalSince1970
        ailleurs = nil
        preparerVibrations()
        // Le champ de l'appli n'est relié au clavier qu'une fois celui-ci affiché : on n'insère qu'à partir d'ici
        // (avant, le texte était marqué inséré sans l'être, bug du build 108).
        HoteArbitre.recolter()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.viewIfLoaded?.window != nil else { return } // déjà reparti
            self.apparu = true
            self.appliquerTheme()
            self.verifier()
        }
        // Mots corrigés : une fois le clavier à l'écran, pour ne pas retarder sa première image
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.viewIfLoaded?.window != nil else { return }
            self.verifierCorrections()
        }
        Journal.noter("viewDidAppear", self)
        // L'arbitre ne répond souvent qu'environ 200 ms après l'apparition : quelques lectures de plus
        for d in [0.4, 0.9, 1.8] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in HoteArbitre.recolter(); self?.appliquerTheme() } }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        apparu = false
        confirmation = nil // sinon, caché, il pourrait encore ouvrir l'appli
        effaceur?.arreter()
        arreterHorloge()
    }

    override func textDidChange(_ textInput: UITextInput?) { appliquerTheme(); HoteArbitre.recolter() }

    override func selectionDidChange(_ textInput: UITextInput?) { HoteArbitre.recolter() }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        Journal.noter("thème", self)
        appliquerTheme()
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    // MARK: - Micro : appui simple ou maintenu

    /// Retour haptique (v41, façon Typeless), intensité choisie dans PerfecType › Réglages (Non, Léger, Moyen, Fort).
    /// iOS ne le joue qu'avec l'accès complet.
    private var forceHaptique: CGFloat { CGFloat((r?.object(forKey: Partage.cleHaptique) as? NSNumber)?.doubleValue ?? 0.75) }
    /// v42 (1.41 : aucune vibration dans le clavier) : générateurs gardés et préparés, rattachés à la vue du clavier
    /// (iOS 17.5+). Un générateur sans vue cherche la fenêtre de l'appli active, qu'une extension de clavier n'a pas.
    private var generateurs: [Int: UIImpactFeedbackGenerator] = [:]
    private func generateur(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let g = generateurs[style.rawValue] { return g }
        let g: UIImpactFeedbackGenerator
        if #available(iOS 17.5, *) { g = UIImpactFeedbackGenerator(style: style, view: view) } else { g = UIImpactFeedbackGenerator(style: style) }
        generateurs[style.rawValue] = g
        return g
    }
    private lazy var selection: UISelectionFeedbackGenerator = {
        if #available(iOS 17.5, *) { return UISelectionFeedbackGenerator(view: view) }
        return UISelectionFeedbackGenerator()
    }()
    private func preparerVibrations() {
        guard hasFullAccess, forceHaptique > 0 else { return }
        [.light, .medium, .soft].forEach { generateur($0).prepare() }
        selection.prepare()
    }
    private func vibrer(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let f = forceHaptique
        guard hasFullAccess, f > 0 else { return }
        let g = generateur(style), i = style == .light ? min(1, f * 1.2) : f
        if #available(iOS 17.5, *) { g.impactOccurred(intensity: i, at: CGPoint(x: view.bounds.midX, y: view.bounds.midY)) } else { g.impactOccurred(intensity: i) }
        g.prepare() // prêt pour le geste suivant
    }
    private func vibrerSelection() {
        guard hasFullAccess, forceHaptique > 0 else { return }
        if #available(iOS 17.5, *) { selection.selectionChanged(at: CGPoint(x: view.bounds.midX, y: view.bounds.midY)) } else { selection.selectionChanged() }
        selection.prepare()
    }

    @objc private func microBas() {
        appuiLongFait = false
        vibrer()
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
            self.vibrer(.medium) // le mode Demande se déclenche : on le sent sous le doigt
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
        effaceur?.arreter()
        guard !voileOuvert, !travail else { return }
        guard hasFullAccess, let r else {
            dire(Self.ACCES_COMPLET, pendant: 6)
            return
        }
        guard Partage.groupeActif else {
            dire(Partage.messageSansGroupe, pendant: 6)
            return
        }
        verifierCorrections()
        attendDepuis = Date().timeIntervalSince1970
        // Le texte déjà écrit juste avant le curseur : Claude continue la phrase au lieu de repartir de zéro
        // En Demande (v37) : le texte visé (sélection, ce que le clavier vient d'écrire ou texte avant le curseur), que Claude pourra remplacer
        // Une sélection de plusieurs phrases n'est crue que si le texte copié la confirme (18/12) : iOS ne montre au clavier
        // que sa première et sa dernière phrase, et remplacer la vraie sélection par ça effaçait tout le milieu.
        let presse = mode == "demande" ? textePresse() : ""
        var presseUtilise = false
        if mode == "demande", let cible = viserTexte(presse: presse), cible["refus"] != nil {
            vibrer(.rigid)
            dire(cible["refus"] as? String ?? "", pendant: 6)
            return
        }
        annulable = nil
        if mode == "demande", var cible = viserTexte(presse: presse) {
            presseUtilise = cible["vu"] != nil // le texte copié est devenu le texte visé : pas besoin de l'envoyer deux fois
            cible["date"] = attendDepuis
            r.set(cible, forKey: Partage.cleCible)
            r.set(cible["texte"] as? String ?? "", forKey: Partage.cleContexte)
        } else {
            r.removeObject(forKey: Partage.cleCible)
            r.set(mode == "dicter" ? String((textDocumentProxy.documentContextBeforeInput ?? "").suffix(1000)) : "", forKey: Partage.cleContexte)
        }
        // En Demande (v38) : ce que la personne a copié (répondre à un message copié, le résumer, l'expliquer…)
        r.set(presseUtilise ? "" : presse, forKey: Partage.clePresse)
        // L'appli où l'on écrit (Mail, WhatsApp, Claude…) : en Auto, elle guide la forme (même méthode que le retour auto)
        let ici = hote() ?? ""
        hoteDemande = ici
        ailleurs = nil; textePret = false
        r.set(mode == "dicter" ? ici : "", forKey: Partage.cleAppli)
        if Partage.sessionOuverte(r) {
            // La session tourne : tout se passe ici
            r.set(mode, forKey: Partage.cleOrdre)
            r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateOrdre)
            Partage.poster(Partage.notifOrdre)
            confirmation = (mode, Date().timeIntervalSince1970)
            ouvrirVoile(mode: mode, debut: Date().timeIntervalSince1970)
        } else {
            passerParAppli(mode)
        }
    }

    /// Dictée gardée par l'appli après un échec (réseau coupé, Claude indisponible) : y en a-t-il une récente ?
    private var dicteeEnAttente: Bool {
        let d = r?.double(forKey: Partage.cleAttente) ?? 0
        return d > 0 && Date().timeIntervalSince1970 - d < 7 * 24 * 3600
    }
    private var invite: String {
        if textePret { return "Ta dictée est prête : touche ici" }
        let n = r?.integer(forKey: Partage.cleAttenteNb) ?? 1
        return !dicteeEnAttente ? INVITE : n > 1 ? "\(n) dictées attendent : touche ici pour réessayer" : "Une dictée attend : touche ici pour réessayer"
    }

    /// Annuler / remettre (18/12, bouton depuis le 20/12, demande de Fabien) : la dernière chose que PerfecType a faite dans le champ
    /// (dictée insérée, Demande qui a remplacé du texte, « tout effacer »). À la fin du champ, « nouveau » a pris la place d'« ancien » ;
    /// annuler fait l'échange inverse, et le bouton devient « remettre » (↷). Un clavier n'a pas accès à l'annulation d'iOS.
    private var annulable: (ancien: String, nouveau: String, jusqua: Date, refaire: Bool)?
    private var annulationPossible: Bool { (annulable?.jusqua ?? .distantPast) > Date() }
    private static let DUREE_ANNULER: TimeInterval = 10 * 60

    private func proposerAnnulation(ancien: String, nouveau: String) {
        guard ancien != nouveau else { return }
        annulable = (ancien, nouveau, Date().addingTimeInterval(Self.DUREE_ANNULER), false)
        majAnnuler(anime: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.DUREE_ANNULER + 0.1) { [weak self] in self?.majAnnuler(anime: true) }
    }

    /// Le bouton : ↶ pour annuler, ↷ pour remettre, caché quand il n'y a rien à faire (et pendant l'écoute).
    private func majAnnuler(anime: Bool) {
        let voir = annulationPossible && !voileOuvert && !travail
        if voir, let a = annulable {
            annuler.setImage(UIImage(systemName: a.refaire ? "arrow.uturn.forward" : "arrow.uturn.backward",
                                     withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)), for: .normal)
            annuler.accessibilityLabel = a.refaire ? "Remettre" : "Annuler"
        }
        guard voir == annuler.isHidden || annuler.alpha != (voir ? 1 : 0) else { return }
        if voir { annuler.isHidden = false }
        let fin = { self.annuler.alpha = voir ? 1 : 0; self.annuler.transform = voir ? .identity : CGAffineTransform(scaleX: 0.6, y: 0.6) }
        if anime {
            if voir { annuler.transform = CGAffineTransform(scaleX: 0.6, y: 0.6) }
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction], animations: fin) { _ in
                if !voir, !self.annulationPossible { self.annuler.isHidden = true }
            }
        } else {
            fin(); annuler.isHidden = !voir
        }
    }

    /// Échange « nouveau » contre « ancien » à la fin du champ, seulement si le curseur est toujours juste après « nouveau ».
    @objc private func tapAnnuler() {
        effaceur?.arreter()
        guard let a = annulable, annulationPossible else { majAnnuler(anime: true); return }
        let p = textDocumentProxy
        let suite = { (intact: Bool) in
            guard !intact else {
                if !a.ancien.isEmpty { p.insertText(a.ancien) }
                self.annulable = (a.nouveau, a.ancien, Date().addingTimeInterval(Self.DUREE_ANNULER), !a.refaire)
                self.majAnnuler(anime: true)
                return
            }
            self.annulable = nil
            self.majAnnuler(anime: true)
            if !a.ancien.isEmpty {
                UIPasteboard.general.string = a.ancien
                self.dire("Le texte a bougé : l'ancienne version est copiée", pendant: 5)
            } else {
                self.dire("Le texte a bougé : rien n'a été touché", pendant: 4)
            }
        }
        guard (p.selectedText ?? "").isEmpty else { return suite(false) }
        vibrer()
        effacer(a.nouveau, fin: suite)
    }

    // Effacements longs (Demande, ↶, tout effacer) : voir Effaceur dans Partage.swift
    private var effaceur: Effaceur?
    private func nouvelEffaceur() -> Effaceur {
        let e = Effaceur(self) { d, b in DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: b) }
        effaceur = e
        return e
    }

    /// Efface ce texte juste avant le curseur, seulement s'il y est bien. Les touches attendent (souvent rien : un seul paragraphe).
    private func effacer(_ texte: String, fin: @escaping (Bool) -> Void) {
        view.isUserInteractionEnabled = false
        nouvelEffaceur().verifie(texte) { [weak self] ok in
            self?.view.isUserInteractionEnabled = true
            self?.effaceur = nil
            fin(ok)
        }
    }

    @objc private func tapIndication() {
        if textePret, !voileOuvert, !travail { textePret = false; ailleurs = false; verifier(); return }
        guard dicteeEnAttente, !voileOuvert, !travail, hasFullAccess, let r, Partage.groupeActif else { return }
        attendDepuis = Date().timeIntervalSince1970
        hoteDemande = hote() ?? ""
        ailleurs = nil
        messageJusque = .distantPast
        if Partage.sessionOuverte(r) {
            r.set("renvoyer", forKey: Partage.cleOrdre)
            r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateOrdre)
            Partage.poster(Partage.notifOrdre)
            confirmation = ("renvoyer", Date().timeIntervalSince1970)
            commencerTravail()
        } else {
            passerParAppli("renvoyer")
        }
    }

    /// « ✕ » à côté du texte (demande de Fabien le 03/12 : une dictée en attente qui ne passait jamais revenait en boucle).
    /// Pendant « Je polis… » : la mise au propre s'arrête. Dictée en attente : celle que « Réessayer » prendrait est supprimée.
    @objc private func tapCroix() {
        guard let r else { return }
        vibrer()
        let enCours = travail
        attendDepuis = 0 // un texte qui arriverait quand même n'est pas inséré
        confirmation = nil
        if !enCours {
            // L'avis se met à jour tout de suite, même sans session : l'appli efface l'audio gardé à sa prochaine ouverture
            let reste = max(0, r.integer(forKey: Partage.cleAttenteNb) - 1)
            r.set(reste, forKey: Partage.cleAttenteNb)
            if reste == 0 { r.set(0, forKey: Partage.cleAttente) }
            r.set(r.integer(forKey: Partage.cleSupprimer) + 1, forKey: Partage.cleSupprimer)
        }
        if Partage.sessionOuverte(r) {
            r.set(enCours ? "abandonner" : "supprimer", forKey: Partage.cleOrdre)
            r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateOrdre)
            Partage.poster(Partage.notifOrdre)
        }
        if travail { finirTravail() }
        dire(enCours ? "Dictée annulée" : "Dictée supprimée", pendant: 2)
    }

    private func majCroix() {
        majAnnuler(anime: true)
        let voir = !voileOuvert && (travail || dicteeEnAttente && !textePret) && hasFullAccess
        if croix.isHidden == voir { croix.isHidden = !voir }
    }

    private func couleursBoutons() {
        annuler.backgroundColor = sombre ? UIColor(rgb: 0x2E2E30) : UIColor(rgb: 0xCFD0D6)
        annuler.tintColor = sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x4C1487)
        croix.tintColor = sombre ? UIColor(rgb: 0x636366) : UIColor(rgb: 0xAEAEB2)
    }

    /// Pas de session (ou une session muette) : on ouvre l'appli, qui écoute puis revient ici toute seule.
    private func passerParAppli(_ mode: String) {
        guard let r else { return }
        if travail { finirTravail() } // si l'appli ne s'ouvre pas, « Je polis… » ne doit pas tourner dans le vide
        attendDepuis = Date().timeIntervalSince1970
        r.set(hote() ?? "", forKey: Partage.cleHote)
        let url = mode == "renvoyer" ? Partage.urlRenvoyer : mode == "demande" ? Partage.urlDemande : Partage.urlDicter
        if !ouvrirAppli(url) {
            attendDepuis = 0
            dire("Impossible d'ouvrir PerfecType", pendant: 4)
        }
    }

    /// Identifiant de l'appli qui accueille le clavier (Messages, WhatsApp…), pour que PerfecType y revienne toute seule.
    /// Propriété privée d'iOS, lue avec précaution : nil si iOS ne la donne pas.
    private func hote() -> String? {
        // iOS 26.4+ / 27 : par l'arbitre des claviers (processus de l'hôte → appli), voir HoteArbitre
        let (id, diag) = HoteArbitre.hote(de: self)
        if let id { r?.set("arbitre : " + diag, forKey: Partage.cleHoteDiag); return id }
        // Avant iOS 26.4 : propriétés directes ; on note ce qu'on trouve (diagnostic du retour automatique)
        var traces: [String] = ["arbitre : " + diag]
        for (nom, o) in [("parent", parent as NSObject?), ("moi", self as NSObject?)] {
            guard let o else { continue }
            for cle in ["_hostBundleID", "hostBundleID", "_hostApplicationBundleIdentifier"] where o.responds(to: NSSelectorFromString(cle)) {
                let v = o.value(forKey: cle)
                traces.append("\(nom).\(cle)=\(v.map { "\($0)" } ?? "nil")")
                if let id = v as? String, id.contains("."), id != "<null>" {
                    r?.set(traces.joined(separator: " "), forKey: Partage.cleHoteDiag)
                    return id
                }
            }
        }
        r?.set(traces.isEmpty ? "aucune clé" : traces.joined(separator: " "), forKey: Partage.cleHoteDiag)
        return nil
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
        vibrer()
        confirmation = nil
        if attendDepuis == 0 { attendDepuis = UserDefaults.standard.double(forKey: "debutLocal") }
        arretDepuis = Date().timeIntervalSince1970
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
        majCroix()
        // Aucun texte pendant l'écoute (demande de Fabien le 03/12 : tout est déjà visuel)
        let demande = mode == "demande"
        voileDemande = demande
        appliquerTheme() // thème relu au moment d'ouvrir (03/12 : voile sombre en plein jour après l'aller-retour par l'appli)
        for d in [0.5, 1.5] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in self?.appliquerTheme() } }
        relancerAnimations()
        let c = couleursVoile(demande: demande)
        vagueFond.colors = c; vagueFond.locations = [0, 0.28, 0.62, 1]
        plein.colors = c; plein.locations = [0, 0.28, 0.62, 1]
        iconeOrbe.image = UIImage(systemName: demande ? "sparkles" : "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold))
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
        UserDefaults.standard.set(debut, forKey: "debutLocal")
        demarrerHorloge()
    }

    private func fermerVoile() {
        guard voileOuvert else { return }
        voileOuvert = false
        majCroix()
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
        a.path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: TAILLE_MICRO, height: TAILLE_MICRO)).cgPath
        a.fillColor = UIColor.clear.cgColor
        a.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        a.lineWidth = 2
        a.frame = CGRect(x: 0, y: 0, width: TAILLE_MICRO, height: TAILLE_MICRO)
        a.opacity = 0
        orbe.layer.addSublayer(a)
        cercles.append((a, retard))
        animerCercle(a, retard)
    }

    private var cercles: [(CAShapeLayer, Double)] = []

    private func animerCercle(_ a: CAShapeLayer, _ retard: Double) {
        let g = CAAnimationGroup()
        g.isRemovedOnCompletion = false
        let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 1; s.toValue = 1.6
        let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.6; o.toValue = 0
        g.animations = [s, o]; g.duration = 2.2; g.repeatCount = .infinity
        g.beginTime = CACurrentMediaTime() + retard
        g.timingFunction = CAMediaTimingFunction(name: .easeOut)
        a.add(g, forKey: "anneau")
    }

    /// iOS retire les animations quand le clavier passe derrière (24/12 : arc figé, on croyait à un blocage) : on remet celles qui manquent.
    private func relancerAnimations() {
        if halo.layer.animation(forKey: "respire") == nil { respirer() }
        for (a, retard) in cercles where a.animation(forKey: "anneau") == nil { animerCercle(a, retard) }
        if travail, arc.animation(forKey: "tour") == nil || micro.imageView?.layer.mask?.animation(forKey: "ecrire") == nil { animerTravail() }
    }

    private func respirer() {
        halo.layer.removeAllAnimations()
        let a = CABasicAnimation(keyPath: "transform.scale")
        a.fromValue = 1; a.toValue = 1.12; a.duration = 1.3; a.autoreverses = true; a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = 1; o.toValue = 0.5; o.duration = 1.3; o.autoreverses = true; o.repeatCount = .infinity
        a.isRemovedOnCompletion = false; o.isRemovedOnCompletion = false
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
            if abs(Date().timeIntervalSince1970 - voileVu) > 2 { // la session sait ainsi que la dictée n'est pas oubliée
                voileVu = Date().timeIntervalSince1970
                r.set(voileVu, forKey: Partage.cleVoileVu)
            }
            let n = CGFloat(r.double(forKey: Partage.cleNiveau))
            for (i, b) in barres.enumerated() {
                let poids: CGFloat = [0.45, 0.7, 1, 0.7, 0.45][i % 5]
                let h = 5 + CGFloat.random(in: 0.35...1) * n * 25 * poids
                b.transform = CGAffineTransform(scaleX: 1, y: min(1, h / 30))
            }
        }
        verifier()
    }

    /// Insère le texte s'il répond à la dernière demande, ferme le voile si l'appli a fini d'écouter, affiche les erreurs.
    private func verifier() {
        // Un clavier caché, qu'iOS garde en mémoire, ne doit ni avaler le message d'un autre ni ouvrir son voile (24/12)
        guard viewIfLoaded?.window != nil else { return }
        majCroix()
        guard hasFullAccess, let r else {
            if !hasFullAccess { dire(Self.ACCES_COMPLET, pendant: 1) }
            return
        }
        // Un état écrit avant notre demande (erreur d'une dictée d'avant…) ne compte pas
        let maintenant = Date().timeIntervalSince1970
        let dateEtat = r.double(forKey: Partage.cleDateEtat)
        let etat = dateEtat >= max(attendDepuis - 1, arretDepuis) ? (r.string(forKey: Partage.cleEtat) ?? "repos") : "repos"
        // L'écoute affichée s'est arrêtée sans nous (appel, silence de 3 min) : l'attente du texte part de là
        if voileOuvert, etat == "travail", attendDepuis > 0, arretDepuis == 0 { arretDepuis = dateEtat }
        let attend = attendDepuis > 0 && maintenant - max(attendDepuis, arretDepuis) < 15 * 60
        let dateTexte = r.double(forKey: Partage.cleDateTexte)
        let texteArrive = dateTexte > max(attendDepuis, arretDepuis) && dateTexte > r.double(forKey: Partage.cleInsere)

        // Session fermée pendant la mise au propre (appel…) : le texte peut encore arriver, on patiente une minute
        if etat == "travail", !Partage.sessionOuverte(r) { if sessionPerdue == 0 { sessionPerdue = maintenant } } else { sessionPerdue = 0 }
        let perdue = sessionPerdue > 0 && maintenant - sessionPerdue > 60
        if !texteArrive || !attend { if textePret { textePret = false; dire("", pendant: 0) } }
        if apparu, attend, texteArrive, !retenir(maintenant),
           let texte = r.string(forKey: Partage.cleTexte), !texte.isEmpty {
            r.set(dateTexte, forKey: Partage.cleInsere)
            attendDepuis = 0
            let cible = r.dictionary(forKey: Partage.cleCible)
            r.removeObject(forKey: Partage.cleCible)
            if r.bool(forKey: Partage.cleRemplace), let cible, (cible["date"] as? Double ?? 0) < dateTexte {
                remplacer(cible, par: texte) { [weak self] in
                    guard let self else { return }
                    // Le champ a bougé entre-temps : on ne touche à rien, la nouvelle version s'ajoute (et elle est dans le presse-papiers).
                    // Une autre sélection est active : l'ajouter l'effacerait, on laisse le choix.
                    guard (self.textDocumentProxy.selectedText ?? "").isEmpty else { self.dire("La sélection a changé : texte copié", pendant: 5); return }
                    self.inserer(texte)
                    self.dire("Le texte a changé entre-temps : nouvelle version ajoutée", pendant: 5)
                }
            } else if let cible, cible["genre"] as? String == "selection", let vise = cible["texte"] as? String,
                      textDocumentProxy.selectedText == (cible["vu"] as? String ?? vise) {
                // Claude ajoute à la suite : la sélection est gardée telle quelle (insertText seul l'aurait remplacée)
                let avant = textDocumentProxy.documentContextBeforeInput ?? ""
                let t = vise + Self.espacer(texte, apres: vise)
                textDocumentProxy.insertText(t)
                noterInsertion(t, avant: avant)
                proposerAnnulation(ancien: vise, nouveau: t)
            } else {
                inserer(texte)
            }
            vibrer(.soft) // le texte est arrivé
            finirTravail()
            // Passages dont Claude n'est pas sûr (v42) : pas de soulignement possible dans l'autre appli, on les nomme ici
            if let doutes = r.stringArray(forKey: Partage.cleDoutes), !doutes.isEmpty {
                r.removeObject(forKey: Partage.cleDoutes)
                dire("À vérifier : " + doutes.prefix(3).map { "« \($0) »" }.joined(separator: ", "), pendant: 7, jaune: true)
            }
            return
        }
        if let c = confirmation {
            if etat == (c.mode == "renvoyer" ? "travail" : "ecoute") {
                confirmation = nil
            } else if etat == "erreur" || Date().timeIntervalSince1970 - c.depuis > 0.9 {
                // La session ne répond pas (appli endormie, micro coupé par iOS…) : on passe par l'appli
                confirmation = nil
                r.set("session muette (\(etat)) : passage par l'appli", forKey: Partage.cleRetourDiag)
                r.set("repos", forKey: Partage.cleEtat) // l'erreur de la session muette ne doit pas s'afficher
                r.set(Date().timeIntervalSince1970, forKey: Partage.cleDateEtat)
                fermerVoile()
                passerParAppli(c.mode)
                return
            }
        }
        if attend, etat == "erreur" {
            attendDepuis = 0
            fermerVoile()
            finirTravail()
            dire(r.string(forKey: Partage.cleMessage) ?? "Une erreur est survenue", pendant: 6)
            return
        }
        if attend, etat == "ecoute", !voileOuvert, Partage.sessionOuverte(r) {
            // Retour dans l'appli d'origine pendant que l'appli écoute (première dictée de la session)
            ouvrirVoile(mode: r.string(forKey: Partage.cleMode) ?? "dicter", debut: r.double(forKey: Partage.cleDebut))
        } else if attend, etat == "travail", perdue || maintenant - dateEtat > 360 {
            // L'appli s'est arrêtée (ou bloque) pendant la mise au propre : on ne tourne pas indéfiniment
            attendDepuis = 0
            finirTravail()
            direArret(r)
            return
        } else if attend, etat == "travail" {
            if voileOuvert { fermerVoile() }
            commencerTravail()
        } else if attend, travail, etat == "repos", confirmation == nil, !texteArrive, arretDepuis > 0, maintenant - arretDepuis > 3 {
            // Arrêt demandé, mais l'appli n'a rien entendu
            if r.string(forKey: Partage.cleEtat) == "ecoute", Partage.sessionOuverte(r) {
                // Elle écoute toujours (ordre perdu) : le voile revient, on peut arrêter à nouveau
                arretDepuis = 0
                finirTravail()
                ouvrirVoile(mode: r.string(forKey: Partage.cleMode) ?? "dicter", debut: r.double(forKey: Partage.cleDebut))
                return
            }
            // Session endormie : on ne tourne pas dans le vide
            attendDepuis = 0
            finirTravail()
            dire("Rien n'a été enregistré. Retouche le micro.", pendant: 5)
            return
        } else if voileOuvert, maintenant - UserDefaults.standard.double(forKey: "debutLocal") > 2,
                  etat == "repos" || !Partage.sessionOuverte(r) {
            // L'appli a lâché (session expirée, arrêtée par iOS…) : on referme, et on le dit
            fermerVoile()
            if !texteArrive {
                attendDepuis = 0
                finirTravail()
                direArret(r)
                return
            }
        } else if !attend, travail {
            finirTravail()
        }
        if !voileOuvert, !travail { arreterHorloge() } else { demarrerHorloge() }
    }

    /// Un texte en retard ne s'écrit pas tout seul dans une autre appli (24/12) : « Ta dictée est prête : touche ici ».
    /// L'appli hôte n'est souvent connue qu'un court instant après l'affichage du clavier : on l'attend 0,6 s.
    /// Même appli, ou appli inconnue : il s'écrit comme avant.
    private func retenir(_ maintenant: Double) -> Bool {
        if apparition <= attendDepuis || hoteDemande.isEmpty { return false } // le clavier n'a pas bougé depuis la demande
        if ailleurs == nil {
            if let h = hote() { ailleurs = h != hoteDemande }
            else if maintenant - apparition < 0.6 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.verifier() }
                return true
            }
            else { ailleurs = false }
        }
        guard ailleurs == true else { return false }
        if !textePret {
            textePret = true
            finirTravail()
            messageJusque = .distantPast
            dire("", pendant: 0) // l'invite devient « Ta dictée est prête »
        }
        return true
    }

    /// La vraie raison, si l'appli a fermé sa session elle-même ; sinon iOS l'a arrêtée (ou elle a planté).
    private func direArret(_ r: UserDefaults) {
        let fin = r.string(forKey: Partage.cleFin) ?? ""
        let recente = Date().timeIntervalSince1970 - r.double(forKey: Partage.cleDateFin) < 180
        dire(Partage.sessionOuverte(r) ? "PerfecType ne répond plus. Retouche le micro."
             : recente && !fin.isEmpty ? "Arrêt : \(fin). Retouche le micro." : "PerfecType a été arrêtée par iOS. Retouche le micro.",
             pendant: 6)
    }

    private func commencerTravail() {
        guard !travail else { return }
        travail = true
        defer { majCroix() }
        demarrerHorloge()
        halo.isHidden = true
        micro.setImage(UIImage(systemName: "text.alignleft", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)), for: .normal)
        animerTravail()
        motSuivant()
        motTimer?.invalidate()
        motTimer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: true) { [weak self] _ in self?.motSuivant() }
    }

    private func animerTravail() {
        // Un arc tourne autour du rond, et le micro devient des lignes de texte qui s'écrivent (demande de Fabien le 01/12)
        arc.isHidden = false
        let tour = CABasicAnimation(keyPath: "transform.rotation.z")
        tour.fromValue = 0; tour.toValue = 2 * Double.pi; tour.duration = 1.1; tour.repeatCount = .infinity
        tour.isRemovedOnCompletion = false
        arc.add(tour, forKey: "tour")
        let longueur = CABasicAnimation(keyPath: "strokeEnd")
        longueur.fromValue = 0.18; longueur.toValue = 0.42; longueur.duration = 0.9; longueur.autoreverses = true; longueur.repeatCount = .infinity
        longueur.isRemovedOnCompletion = false
        arc.add(longueur, forKey: "longueur")
        micro.layoutIfNeeded()
        if let icone = micro.imageView, icone.bounds.width > 0 {
            // Les lignes « s'écrivent » de gauche à droite, en boucle
            let masque = CALayer()
            masque.backgroundColor = UIColor.black.cgColor
            masque.anchorPoint = CGPoint(x: 0, y: 0.5)
            masque.frame = icone.bounds
            icone.layer.mask = masque
            let ecrire = CABasicAnimation(keyPath: "bounds.size.width")
            ecrire.fromValue = 0; ecrire.toValue = icone.bounds.width; ecrire.duration = 1.2; ecrire.repeatCount = .infinity
            ecrire.isRemovedOnCompletion = false
            ecrire.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            masque.add(ecrire, forKey: "ecrire")
        }
    }

    private func motSuivant() {
        // Demande sur le texte du champ : on dit ce qui se passe plutôt qu'un mot au hasard
        let cible = r?.dictionary(forKey: Partage.cleCible)
        indication.text = cible != nil && Date().timeIntervalSince1970 - (cible?["date"] as? Double ?? 0) < 15 * 60
            ? "Je retravaille ton texte…" : MOTS_TRAVAIL.randomElement()
        indication.textColor = sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x7422B8)
        indication.font = Self.arrondie(13, .bold)
    }

    private func finirTravail() {
        travail = false
        defer { majCroix() }
        motTimer?.invalidate(); motTimer = nil
        arc.removeAllAnimations()
        arc.isHidden = true
        micro.imageView?.layer.mask = nil
        micro.setImage(UIImage(systemName: "mic", withConfiguration: UIImage.SymbolConfiguration(pointSize: 31, weight: .semibold)), for: .normal)
        halo.isHidden = false
        if Date() > messageJusque { dire("", pendant: 0) }
    }

    /// Texte inséré au curseur, noté pour qu'une Demande juste après puisse le retravailler (« traduis-le »).
    private func inserer(_ texte: String) {
        let avant = textDocumentProxy.documentContextBeforeInput ?? ""
        let sel = textDocumentProxy.selectedText ?? "" // la dictée va la remplacer, comme avec tout clavier
        let t = Self.espacer(texte, apres: avant)
        textDocumentProxy.insertText(t)
        noterInsertion(t, avant: avant)
        // ↶ rend la sélection remplacée ; plusieurs phrases, iOS ne les montre pas toutes : pas de ↶ plutôt qu'un ↶ incomplet
        if SelectionLue.plusieursPhrases(sel) { oublierAnnulation() } else { proposerAnnulation(ancien: sel, nouveau: t) }
    }

    private func noterInsertion(_ t: String, avant: String) {
        UserDefaults.standard.set(["texte": t, "avant": String(avant.suffix(2000)), "date": Date().timeIntervalSince1970], forKey: "dernierInsere")
    }

    /// Dictionnaire qui apprend tout seul (08/12) : si la personne a corrigé un mot de notre dernière dictée
    /// (avec le clavier d'Apple, puis revenue ici), le mot corrigé part dans l'App Group ; l'appli l'ajoute au dictionnaire.
    private func verifierCorrections() {
        guard let d = UserDefaults.standard.dictionary(forKey: "dernierInsere"), (d["vu"] as? Bool) != true,
              let ecrit = d["texte"] as? String,
              Date().timeIntervalSince1970 - (d["date"] as? Double ?? 0) < 30 * 60 else { return }
        let champ = textDocumentProxy.documentContextBeforeInput ?? ""
        guard !champ.isEmpty, !champ.hasSuffix(ecrit) else { return } // rien de changé (ou curseur ailleurs)
        let mots = Corrections.dansLeChamp(ecrit: ecrit, champ: champ)
        guard !mots.isEmpty, let r else { return }
        var vu = d; vu["vu"] = true
        UserDefaults.standard.set(vu, forKey: "dernierInsere")
        var liste = r.stringArray(forKey: Corrections.cleMots) ?? []
        for m in mots where !liste.contains(m) { liste.append(m) }
        r.set(Array(liste.suffix(50)), forKey: Corrections.cleMots)
    }

    private static let MAX_CIBLE = 6000

    /// Texte du presse-papiers pour la Demande : seulement s'il a été copié par la personne (pas notre copie de filet),
    /// et lu une seule fois par copie (iOS peut demander « Autoriser à coller » : on ne le redemande pas pour le même contenu).
    private func textePresse() -> String {
        let pb = UIPasteboard.general
        guard pb.hasStrings else { return "" }
        let n = pb.changeCount
        if n == r?.integer(forKey: Partage.clePresseNotre) { return "" }
        let d = UserDefaults.standard
        if d.object(forKey: "presseLu") != nil, d.integer(forKey: "presseLu") == n {
            // Même copie qu'à la dernière demande : gardée deux heures, ensuite elle n'a sans doute plus rien à voir
            return Date().timeIntervalSince1970 - d.double(forKey: "presseDate") < 2 * 3600 ? (d.string(forKey: "presseTexte") ?? "") : ""
        }
        let t = String((pb.string ?? "").prefix(8000))
        d.set(n, forKey: "presseLu")
        d.set(t, forKey: "presseTexte")
        d.set(Date().timeIntervalSince1970, forKey: "presseDate")
        return t
    }

    /// Demande sur le texte du champ (v37, idée de Fabien) : le texte visé, dans cet ordre :
    /// 1. la sélection (insertText la remplace) ;
    /// 2. le texte avant le curseur, tel qu'iOS le donne (souvent la phrase ou le paragraphe en cours, parfois plus) ;
    ///    si c'est seulement la fin du texte que le clavier vient d'écrire (iOS coupe), on vise tout ce texte-là.
    /// On n'efface ensuite que ce qu'on a lu (ou écrit nous-mêmes), et seulement si rien n'a bougé.
    private func viserTexte(presse: String) -> [String: Any]? {
        let p = textDocumentProxy
        if let sel = p.selectedText, !sel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Le texte copié confirme la sélection (même début, même fin, au moins aussi long) : c'est lui, en entier, qu'on vise.
            // Le remplacement se fait toujours par insertText sur la sélection : iOS remplace la vraie sélection, toute entière.
            if SelectionLue.copieConfirme(sel, copie: presse) {
                let complet = presse.trimmingCharacters(in: .whitespacesAndNewlines)
                guard complet.count <= Self.MAX_CIBLE else { return ["refus": "Texte trop long pour une demande"] }
                return ["genre": "selection", "texte": complet, "vu": sel]
            }
            // Plusieurs phrases sans copie qui confirme : peut-être rognée par iOS, on ne prend pas le risque
            if SelectionLue.plusieursPhrases(sel) { return ["refus": "Copie d'abord ta sélection, puis maintiens le micro"] }
            guard sel.count <= Self.MAX_CIBLE else { return nil }
            return ["genre": "selection", "texte": sel]
        }
        let avant = p.documentContextBeforeInput ?? ""
        guard !avant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if let d = UserDefaults.standard.dictionary(forKey: "dernierInsere"),
           let ecrit = d["texte"] as? String, let avantEcrit = d["avant"] as? String,
           Date().timeIntervalSince1970 - (d["date"] as? Double ?? 0) < 30 * 60 {
            let dicte = String(ecrit.drop(while: { $0 == " " }))
            // iOS ne montre que la fin de ce qu'on a écrit, et ce qu'il montre colle exactement à notre insertion
            if dicte.count > avant.count, dicte.count <= Self.MAX_CIBLE, dicte.hasSuffix(avant), (avantEcrit + ecrit).hasSuffix(avant) {
                return ["genre": "avant", "texte": dicte, "avant": avant]
            }
        }
        guard avant.count <= Self.MAX_CIBLE else { return nil }
        return ["genre": "avant", "texte": avant, "avant": avant]
    }

    /// Remplace le texte visé par la nouvelle version. Si le champ a changé depuis la demande : rien n'est touché, et `sinon`.
    private func remplacer(_ cible: [String: Any], par texte: String, sinon: @escaping () -> Void) {
        let p = textDocumentProxy
        switch cible["genre"] as? String {
        case "selection":
            guard let vise = cible["texte"] as? String, p.selectedText == (cible["vu"] as? String ?? vise) else { return sinon() }
            let avant = p.documentContextBeforeInput ?? ""
            p.insertText(texte)
            noterInsertion(texte, avant: avant)
            proposerAnnulation(ancien: vise, nouveau: texte)
        case "avant":
            guard let vu = cible["avant"] as? String, let ancien = cible["texte"] as? String, !ancien.isEmpty,
                  (p.selectedText ?? "").isEmpty, (p.documentContextBeforeInput ?? "") == vu else { return sinon() }
            effacer(ancien) { [weak self] ok in
                guard let self else { return }
                guard ok else { return sinon() }
                p.insertText(texte)
                self.noterInsertion(texte, avant: String(vu.dropLast(min(ancien.count, vu.count))))
                self.proposerAnnulation(ancien: ancien, nouveau: texte)
            }
        default:
            sinon()
        }
    }

    /// Espace manquant entre le texte déjà écrit et le texte dicté (« Coucou » + « On se voit… » donnait « CoucouOn se voit… »).
    static func espacer(_ texte: String, apres avant: String) -> String {
        guard let d = avant.last, let p = texte.first, !d.isWhitespace, !p.isWhitespace else { return texte }
        if "([{«'’\"/@#-".contains(d) || ",.;:!?)]}»…%".contains(p) { return texte }
        return " " + texte
    }

    private static let ACCES_COMPLET = "Active « Autoriser l'accès complet » :\nRéglages › PerfecType › Claviers"
    private var jaune: UIColor { sombre ? UIColor(rgb: 0xF5C542) : UIColor(rgb: 0xA77800) } // passages à vérifier (v42)
    private var messageJaune = false

    private func dire(_ s: String, pendant: TimeInterval, jaune estJaune: Bool = false) {
        defer { majCroix() }
        if !s.isEmpty { messageJusque = Date().addingTimeInterval(pendant) }
        messageJaune = estJaune && !s.isEmpty
        indication.text = s.isEmpty ? invite : s
        // Seul le message de l'accès complet a besoin de deux lignes (sinon le chemin à suivre était coupé)
        let deux = s == Self.ACCES_COMPLET
        indication.numberOfLines = deux ? 2 : 1
        hautIndication.constant = deux ? 6 : 16
        indication.font = .systemFont(ofSize: 14, weight: messageJaune ? .semibold : .medium)
        indication.textColor = messageJaune ? jaune : (sombre ? UIColor(rgb: 0x8E8E93) : UIColor(rgb: 0x8A8A93))
        if s.isEmpty, dicteeEnAttente || textePret { indication.textColor = sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x7422B8) }
        if !s.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + pendant) { [weak self] in
                guard let self, !self.travail, Date() >= self.messageJusque else { return }
                self.dire("", pendant: 0)
            }
        }
    }

    // MARK: - Thème et touches

    /// Le thème qu'iOS annonce à la fenêtre du clavier, seule source (24/12 : `keyboardAppearance`, parfois périmé, suffisait à laisser
    /// le clavier sombre en plein jour). Rien à refaire s'il n'a pas changé : appelé à chaque frappe, il ramenait l'éventail à sa place.
    private func appliquerTheme(force: Bool = false) {
        let avant = sombre
        let neuf = (viewIfLoaded?.window?.traitCollection ?? traitCollection).userInterfaceStyle == .dark
        guard force || neuf != avant else { return }
        sombre = neuf
        // Au retour de l'appli, iOS donne parfois d'abord un thème sombre puis le bon : le voile déjà ouvert suit
        if voileOuvert, avant != sombre {
            let c = couleursVoile(demande: voileDemande)
            vagueFond.colors = c; plein.colors = c
        }
        // Fond transparent (v34, demande de Fabien) : c'est le fond du clavier d'iOS qui apparaît, le même que la bande du globe en dessous.
        // Touches neutres comme celles d'Apple ; le violet reste au micro, au logo, à la forme et à l'écoute.
        view.backgroundColor = .clear
        halo.backgroundColor = UIColor(rgb: 0xC043E6).withAlphaComponent(sombre ? 0.16 : 0.22)
        for b in touches {
            b.backgroundColor = sombre ? UIColor(rgb: 0x3A3A3C) : .white
            b.tintColor = sombre ? UIColor(rgb: 0xF2F2F7) : UIColor(rgb: 0x3C3C43)
            b.setTitleColor(b.tintColor, for: .normal)
            b.layer.shadowColor = sombre ? UIColor.black.cgColor : UIColor(rgb: 0x4C1487).cgColor
            b.layer.shadowOpacity = sombre ? 0.5 : 0.14
        }
        for b in douces {
            b.backgroundColor = sombre ? UIColor(rgb: 0x2E2E30) : UIColor(rgb: 0xCFD0D6)
            b.tintColor = sombre ? UIColor(rgb: 0xC7C7CC) : UIColor(rgb: 0x4A4A55)
            b.layer.shadowOpacity = 0
        }
        etincelles.backgroundColor = sombre ? UIColor(rgb: 0x3A3A3C) : .white
        etincelles.tintColor = sombre ? UIColor(rgb: 0x4FD3E2) : UIColor(rgb: 0x2A8FC9)
        etincelles.layer.shadowColor = sombre ? UIColor.black.cgColor : UIColor(rgb: 0x4C1487).cgColor
        etincelles.layer.shadowOpacity = sombre ? 0.5 : 0.14
        marque.textColor = sombre ? UIColor(rgb: 0xF2F2F7) : UIColor(rgb: 0x1C1C1E)
        forme.backgroundColor = sombre ? UIColor(rgb: 0x3A3A3C) : .white
        forme.tintColor = sombre ? UIColor(rgb: 0xE6D3F7) : UIColor(rgb: 0x4C1487)
        afficherForme()
        if !travail {
            let attente = indication.text == invite && (dicteeEnAttente || textePret)
            indication.textColor = attente ? (sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x7422B8)) : (sombre ? UIColor(rgb: 0x8E8E93) : UIColor(rgb: 0x8A8A93))
            if messageJaune, Date() < messageJusque { indication.textColor = jaune }
        } else {
            indication.textColor = sombre ? UIColor(rgb: 0xCDA0F5) : UIColor(rgb: 0x7422B8)
        }
        couleursBoutons()
    }

    // MARK: - Forme du texte (même liste que dans l'appli, donnée par l'appli dans l'App Group)

    /// Formes allumées dans l'appli, dans l'ordre des Réglages (les 4 premières vont dans l'éventail).
    private var listeFormes: [(id: String, label: String)] {
        let l = (r?.array(forKey: Partage.cleFormes) as? [[String]] ?? []).compactMap { $0.count == 2 ? (id: $0[0], label: $0[1]) : nil }
        return l.isEmpty ? [("auto", "Auto")] : l
    }

    /// Forme choisie au clavier ; si elle a été éteinte dans l'appli, la première allumée.
    private var formeChoisie: String {
        let id = r?.string(forKey: Partage.cleForme) ?? "auto"
        let l = listeFormes
        return l.contains { $0.id == id } ? id : l[0].id
    }

    static func symbole(_ id: String, _ label: String) -> UIImage? {
        let noms = ["auto": "wand.and.stars", "partout": "text.alignleft", "email": "envelope", "message": "message",
                    "slack": "number", "notes": "list.bullet", "linkedin": "person.crop.square", "doc": "doc.text", "prompt": "terminal"]
        let lettre = label.lowercased().folding(options: .diacriticInsensitive, locale: nil).first { $0.isLetter }.map { "\($0).circle" }
        let nom = noms[id] ?? lettre ?? "textformat"
        return UIImage(systemName: nom, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
            ?? UIImage(systemName: "textformat", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
    }

    private func afficherForme() {
        let l = listeFormes, choisie = formeChoisie
        let f = l.first { $0.id == choisie } ?? l[0]
        let teinte = sombre ? UIColor(rgb: 0xE6D3F7) : UIColor(rgb: 0x4C1487)
        iconeForme.image = Self.symbole(f.id, f.label)
        iconeForme.tintColor = teinte
        libelleForme.text = f.label
        libelleForme.textColor = teinte
        chevronForme.tintColor = teinte
        forme.accessibilityValue = f.label
        if idsEventail != l.map({ $0.id }) {   // la liste a changé dans l'appli : on refait les boutons
            eventail.forEach { $0.removeFromSuperview() }
            eventail = l.map { f in
                let b = UIButton(type: .custom)
                b.layer.cornerRadius = 17
                let fond = CAGradientLayer()
                fond.colors = [UIColor(rgb: 0x4C1487).cgColor, UIColor(rgb: 0x7422B8).cgColor, UIColor(rgb: 0xC043E6).cgColor]
                fond.locations = [0, 0.55, 1]
                fond.startPoint = CGPoint(x: 0, y: 0); fond.endPoint = CGPoint(x: 1, y: 1)
                fond.frame = CGRect(x: 0, y: 0, width: 34, height: 34)
                fond.cornerRadius = 17
                fond.zPosition = -1   // sous l'icône (bug de la 1.33 : icône invisible sur le violet)
                fond.name = "actif"
                b.layer.insertSublayer(fond, at: 0)
                b.layer.shadowColor = UIColor(rgb: 0x7422B8).cgColor
                b.layer.shadowOffset = CGSize(width: 0, height: 3)
                b.layer.shadowRadius = 5
                b.accessibilityIdentifier = f.id
                b.accessibilityLabel = f.label
                b.setImage(Self.symbole(f.id, f.label), for: .normal)
                b.addTarget(self, action: #selector(choisirForme(_:)), for: .touchUpInside)
                b.translatesAutoresizingMaskIntoConstraints = false
                b.widthAnchor.constraint(equalToConstant: 34).isActive = true
                b.heightAnchor.constraint(equalToConstant: 34).isActive = true
                rangee.addArrangedSubview(b)
                return b
            }
            idsEventail = l.map { $0.id }
            defileur.layoutIfNeeded()
        }
        for b in eventail {
            let active = b.accessibilityIdentifier == choisie
            b.tintColor = active ? .white : teinte
            b.backgroundColor = active ? .clear : (sombre ? UIColor(rgb: 0x3A3A3C) : .white)
            b.layer.sublayers?.first { $0.name == "actif" }?.isHidden = !active
            if let iv = b.imageView { b.bringSubviewToFront(iv); iv.layer.zPosition = 1 }
            b.layer.shadowOpacity = active ? 0.45 : 0
        }
        // Moins de 4 formes : collées au bouton, à droite
        defileur.layoutIfNeeded()
        let manque = max(0, defileur.bounds.width - defileur.contentSize.width)
        if defileur.contentInset.left != manque { defileur.contentInset = UIEdgeInsets(top: 0, left: manque, bottom: 0, right: 0); defileur.contentOffset.x = -manque }
        // La forme active toujours visible (s'il y en a plus de 4)
        if manque == 0, let b = eventail.first(where: { $0.accessibilityIdentifier == choisie }) {
            defileur.layoutIfNeeded()
            defileur.scrollRectToVisible(b.frame.insetBy(dx: -20, dy: 0), animated: false)
        }
        estomperBords()
        poserEventail(formesOuvertes, anime: false)
    }

    /// Déplie (ou replie) l'éventail : le bouton se resserre en rond « › », les icônes sortent de dessous, l'une après l'autre.
    private func poserEventail(_ ouvert: Bool, anime: Bool) {
        let ressort = { (delai: Double, bloc: @escaping () -> Void, fin: ((Bool) -> Void)?) in
            if anime { UIView.animate(withDuration: 0.42, delay: delai, usingSpringWithDamping: 0.68, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: bloc, completion: fin) }
            else { bloc(); fin?(true) }
        }
        ressort(0, {
            self.iconeForme.isHidden = ouvert; self.libelleForme.isHidden = ouvert
            self.iconeForme.alpha = ouvert ? 0 : 1; self.libelleForme.alpha = ouvert ? 0 : 1
            self.contenuForme.spacing = ouvert ? 0 : 6
            self.chevronForme.transform = ouvert ? CGAffineTransform(rotationAngle: -.pi / 2) : .identity
            self.view.layoutIfNeeded()
        }, nil)
        if ouvert { defileur.isHidden = false }
        ressort(0, { self.defileur.alpha = ouvert ? 1 : 0 }, { _ in if !ouvert { self.defileur.isHidden = true } })
        // Les icônes sortent de dessous le bouton, de la plus proche à la plus lointaine
        let visibles = eventail.filter { b in
            let x = b.frame.midX - defileur.contentOffset.x
            return x > -20 && x < defileur.bounds.width + 20
        }
        for (rang, b) in visibles.reversed().enumerated() {
            let cache = CGAffineTransform(translationX: CGFloat(rang + 1) * 14, y: 0).scaledBy(x: 0.5, y: 0.5)
            if ouvert && anime { b.transform = cache }
            ressort(ouvert ? Double(rang) * 0.045 : Double(3 - min(rang, 3)) * 0.03, {
                b.transform = ouvert ? .identity : cache
            }, { _ in if !ouvert { b.transform = .identity } })
        }
    }

    /// Bords estompés là où d'autres formes attendent qu'on fasse défiler.
    private func estomperBords() {
        let w = defileur.bounds.width, plein = defileur.contentSize.width
        guard w > 0, plein > w + 1 else { defileur.layer.mask = nil; return }
        let gauche = defileur.contentOffset.x > 1, droite = defileur.contentOffset.x < plein - w - 1
        let f = 14 / w
        fondu.colors = [UIColor.black.withAlphaComponent(gauche ? 0 : 1).cgColor, UIColor.black.cgColor, UIColor.black.cgColor, UIColor.black.withAlphaComponent(droite ? 0 : 1).cgColor]
        fondu.locations = [0, NSNumber(value: Double(f)), NSNumber(value: Double(1 - f)), 1]
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fondu.frame = CGRect(x: defileur.contentOffset.x, y: 0, width: w, height: defileur.bounds.height)
        CATransaction.commit()
        defileur.layer.mask = fondu
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { if scrollView === defileur { estomperBords() } }

    @objc private func formeBas() { UIView.animate(withDuration: 0.1) { self.forme.transform = CGAffineTransform(scaleX: 0.94, y: 0.94) } }
    @objc private func formeHaut() { UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: [.allowUserInteraction], animations: { self.forme.transform = .identity }) }

    @objc private func basculerFormes() {
        formesOuvertes.toggle()
        vibrerSelection()
        poserEventail(formesOuvertes, anime: true)
    }

    @objc private func choisirForme(_ b: UIButton) {
        guard let id = b.accessibilityIdentifier else { return }
        r?.set(id, forKey: Partage.cleForme)
        vibrerSelection()
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self.afficherForme() }
    }

    @objc private func tapDemande() { lancer("demande") }

    @objc private func ouvrirPerfecType() {
        if let url = URL(string: "perfectype://ouvrir") { _ = ouvrirAppli(url) }
    }

    private func touche(texte: String? = nil, symbole: String? = nil, label: String, ronde: Bool = false) -> UIButton {
        let b = UIButton(type: .system)
        if let texte {
            b.setTitle(texte, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        }
        if let symbole {
            b.setImage(UIImage(systemName: symbole, withConfiguration: UIImage.SymbolConfiguration(pointSize: ronde ? 18 : 16, weight: .regular)), for: .normal)
        }
        b.accessibilityLabel = label
        b.layer.cornerRadius = ronde ? 26 : 10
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

    @objc private func tapEspace() { effaceur?.arreter(); oublierAnnulation(); vibrer(); textDocumentProxy.insertText(" ") }
    @objc private func tapRetour() { effaceur?.arreter(); oublierAnnulation(); vibrer(); textDocumentProxy.insertText("\n") }

    private func oublierAnnulation() {
        guard annulable != nil else { return }
        annulable = nil
        majAnnuler(anime: true)
    }

    /// Un caractère de moins, noté pour ↶ (Rafale, dans Partage.swift).
    private func cran() {
        let p = textDocumentProxy
        if rafale.cran(avant: p.documentContextBeforeInput ?? "", selection: p.selectedText ?? "") { p.deleteBackward() }
    }

    @objc private func effaceBas() {
        effaceur?.arreter()
        oublierAnnulation()
        vibrer()
        rafale = Rafale()
        toutEffaceFait = false
        effaceDebut = Date()
        cran()
        effacement?.invalidate()
        // Maintenu : ça efface en rafale après un petit temps, puis tout le champ au bout d'une seconde et demie (20/12, demande de Fabien)
        effacement = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.effacement = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                if Date().timeIntervalSince(self.effaceDebut) >= Self.DUREE_TOUT_EFFACER, self.rafale.vueUneFois { // appli qui ne montre rien au clavier : la rafale continue
                    self.effacement?.invalidate(); self.effacement = nil
                    self.toutEffacer()
                    return
                }
                self.cran()
            }
        }
    }

    @objc private func effaceHaut() { effacement?.invalidate(); effacement = nil }

    private static let DUREE_TOUT_EFFACER: TimeInterval = 1.5

    /// Efface tout le champ, ↶ le remet.
    private func toutEffacer() {
        guard !toutEffaceFait else { return }
        toutEffaceFait = true
        vibrer(.medium)
        let incomplet = rafale.incomplete
        let e = nouvelEffaceur()
        e.tout(deja: rafale.texte) { [weak self] parti in
            if !incomplet { self?.proposerAnnulation(ancien: parti, nouveau: "") }
        }
    }
}

extension KeyboardViewController: ChampTexte {
    var avant: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var apres: String { textDocumentProxy.documentContextAfterInput ?? "" }
    func reculer() { textDocumentProxy.deleteBackward() }
    func remettre(_ t: String) { textDocumentProxy.insertText(t) }
    func avancer(_ n: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: n) }
}

/// Zone à toucher plus haute que la ligne de texte (« touche ici »), sans déborder sur le micro.
private final class EtiquetteTouche: UILabel {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.insetBy(dx: 0, dy: -13).contains(point) }
}

/// 40 dernières étapes de vie du clavier (aucun texte), pour comprendre le clavier vide du 20/12 s'il revient : relancé par iOS,
/// hauteur fausse, mauvais thème ? Sort avec l'export de sauvegarde.
private enum Journal {
    private static var numeros = 0
    private static let depart = Int(Date().timeIntervalSince1970) % 100_000 // change si iOS a relancé le clavier
    private static var connus: [ObjectIdentifier: Int] = [:]
    static func noter(_ quoi: String, _ c: UIInputViewController) {
        guard let r = Partage.reglages else { return }
        if quoi == "viewDidLoad" { numeros += 1; connus[ObjectIdentifier(c)] = numeros }
        let f = c.viewIfLoaded?.window
        let theme = { (t: UITraitCollection?) in t.map { $0.userInterfaceStyle == .dark ? "sombre" : "clair" } ?? "?" }
        let ligne = "\(Int(Date().timeIntervalSince1970)) \(quoi) processus \(depart) clavier \(connus[ObjectIdentifier(c)] ?? 0) hauteur \(Int(c.view.bounds.height))"
            + " fenêtre \(f.map { "\(Int($0.bounds.height))" } ?? "non") vue \(theme(c.traitCollection)) fenêtre \(theme(f?.traitCollection)) champ \(c.textDocumentProxy.keyboardAppearance == .dark ? "sombre" : "autre")"
        r.set(Array(((r.stringArray(forKey: Partage.cleJournal) ?? []) + [ligne]).suffix(40)), forKey: Partage.cleJournal)
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}


/// Quelle appli accueille le clavier, sur iOS 26.4+ / 27 (méthode de dictus-ios, mesurée sur iPhone).
/// L'arbitre des claviers d'iOS (activé dès le chargement par ActivationArbitre.m) dit, de temps en temps,
/// « le processus n° X est telle appli ». On note ces couples pendant que le clavier est affiché, et au moment
/// du micro on cherche le n° du processus hôte (`_hostProcessIdentifier`, toujours lisible) dans cette table.
/// On ne fait confiance qu'aux couples vus depuis la dernière apparition du clavier (un n° peut être réutilisé).
enum HoteArbitre {
    private static var table: [Int: (id: String, generation: Int)] = [:]
    private static var generation = 0

    static func apparition() {
        generation &+= 1
        if let c = NSClassFromString("PTActivationArbitre") as? NSObject.Type {
            _ = c.perform(NSSelectorFromString("activer"))
        }
        // L'arbitre peut exister sans être relié au système : on le relie
        if let client = client(), lire("connection", client) == nil, client.responds(to: NSSelectorFromString("startConnection")) {
            _ = client.perform(NSSelectorFromString("startConnection"))
        }
        recolter()
    }

    static func recolter() {
        guard let etat = etat(),
              let id = lire("sourceBundleIdentifier", etat) as? String, !id.isEmpty,
              let pid = (lire("processIdentifier", etat) as? NSNumber)?.intValue, pid > 0 else { return }
        table[pid] = (id, generation)
        if table.count > 64, let vieux = table.min(by: { $0.value.generation < $1.value.generation })?.key { table[vieux] = nil }
    }

    /// L'identifiant de l'appli hôte, et une ligne de diagnostic.
    static func hote(de c: UIInputViewController) -> (String?, String) {
        recolter()
        let chargement = (NSClassFromString("PTActivationArbitre") as? NSObject.Type)
            .flatMap { $0.perform(NSSelectorFromString("resultatAuChargement"))?.takeUnretainedValue() as? String } ?? "absent"
        let e = etat()
        let dit = e.map { "\(lire("sourceBundleIdentifier", $0) as? String ?? "nil")@\((lire("processIdentifier", $0) as? NSNumber)?.intValue ?? 0)" } ?? "pas d'état"
        guard let pid = (lire("_hostProcessIdentifier", c) as? NSNumber)?.intValue, pid > 0 else {
            return (nil, "activation \(chargement), client \(client() != nil), dit \(dit), pas de n° d'hôte")
        }
        let vus = table.values.filter { $0.generation == generation }.count
        guard let entree = table[pid], entree.generation == generation,
              !entree.id.hasPrefix("fr.shopatat.perfectype") else {
            return (nil, "activation \(chargement), client \(client() != nil), dit \(dit), hôte n°\(pid) inconnu (\(vus) vus)")
        }
        return (entree.id, "\(entree.id) n°\(pid)")
    }

    private static func client() -> NSObject? {
        for nom in ["UIKeyboardArbiterClient", "_UIKeyboardArbiterClient"] {
            guard let classe = NSClassFromString(nom) as? NSObject.Type else { continue }
            let sel = NSSelectorFromString("automaticSharedArbiterClient")
            guard (classe as AnyObject).responds(to: sel) else { continue }
            return (classe as AnyObject).perform(sel)?.takeUnretainedValue() as? NSObject
        }
        return nil
    }

    private static func etat() -> NSObject? {
        client().flatMap { lire("currentClientState", $0) as? NSObject }
    }

    private static func lire(_ cle: String, _ o: NSObject) -> Any? {
        guard o.responds(to: NSSelectorFromString(cle)) else { return nil }
        return o.value(forKey: cle)
    }
}
