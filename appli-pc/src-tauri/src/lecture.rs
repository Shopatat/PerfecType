// Sélection en lecture seule ? (12/12, demande de Fabien : traduire un mail reçu en sélectionnant son texte)
// Si l'endroit sélectionné ne peut pas être modifié (mail qu'on lit, page web), coller la réponse par-dessus ne ferait rien :
// la page affiche alors la réponse dans la fenêtre PerfecType.
// On demande à Windows (UI Automation, ce que lisent les lecteurs d'écran) :
//  1. l'attribut « lecture seule » du texte sélectionné (motif Texte de l'élément qui a le focus) ;
//     Chromium (Chrome, Edge, Gmail, nouvel Outlook) le calcule ainsi : dans un champ, l'état du champ ; ailleurs, vrai
//     sauf si le texte est modifiable (contenteditable, comme la zone de rédaction de Gmail) ;
//  2. sinon, la propriété « lecture seule » du motif Valeur de cet élément (champs de saisie classiques) ;
//  3. sinon : on ne sait pas (None), et on colle comme avant.
// Délais courts : une appli figée ne doit pas bloquer la Demande.

#[cfg(windows)]
pub fn lecture_seule() -> Option<bool> {
    // Chrome, Edge et les applis faites avec (Chromium) n'allument leur accessibilité qu'au premier appel :
    // mesuré le 12/12 (sonde-lecture.yml), la vraie réponse arrive 45 à 80 ms après. On réessaie donc jusqu'à 600 ms, chez eux seulement.
    let chromium = classe_devant() == "Chrome_WidgetWin_1";
    let debut = std::time::Instant::now();
    loop {
        let r = sonder().0;
        if r.is_some() || !chromium || debut.elapsed().as_millis() >= 600 {
            return r;
        }
        std::thread::sleep(std::time::Duration::from_millis(50));
    }
}

#[cfg(windows)]
fn classe_devant() -> String {
    use windows::Win32::UI::WindowsAndMessaging::{GetClassNameW, GetForegroundWindow};
    unsafe {
        let mut b = [0u16; 64];
        let n = GetClassNameW(GetForegroundWindow(), &mut b);
        String::from_utf16_lossy(&b[..n.max(0) as usize])
    }
}

/// Après un collage : sûr qu'aucun champ de saisie n'avait le curseur ? (28/12, dictées d'Adeline jamais écrites dans la zone de texte
/// d'une IA en ligne : la page lui avait retiré le curseur, Ctrl+V partait dans le vide). Au moindre doute : non, on ne dit rien.
/// Deux lectures de suite : juste après le collage, la page ou l'accessibilité de Chromium peuvent être en train de changer.
#[cfg(windows)]
pub fn sans_champ() -> bool {
    std::thread::sleep(std::time::Duration::from_millis(150));
    hors_champ() && {
        std::thread::sleep(std::time::Duration::from_millis(250));
        hors_champ()
    }
}
#[cfg(windows)]
fn hors_champ() -> bool {
    // Firefox donne la page entière comme ayant le curseur, même quand on écrit dans une zone de texte (3 fausses alertes sur 5, 28/12)
    if classe_devant() == "MozillaWindowClass" {
        return false;
    }
    let vu = lecture_seule(); // d'abord : réveille l'accessibilité de Chromium
    let (genre, valeur) = focalise();
    verdict(classe_devant() == "Chrome_WidgetWin_1", vu, genre, valeur)
}
/// `vu` : lecture_seule() ; `genre` : type de l'élément qui a le curseur (UIA_…ControlTypeId) ; `valeur` : son motif Valeur est en lecture seule ?
fn verdict(chromium: bool, vu: Option<bool>, genre: i32, valeur: Option<bool>) -> bool {
    // Le curseur est sur la page entière. Mesuré le 28/12 : quand le site le retire d'une zone de texte (ou retire la zone),
    // Chrome répond encore « modifiable » pour l'endroit où il était ; seule la page elle-même dit la vérité.
    if chromium && genre == 50030 {
        return valeur == Some(true);
    }
    match vu {
        Some(b) => b,
        // Ni texte ni valeur : seuls les éléments où l'on n'écrit jamais comptent. Bouton (« Envoyer » qu'on vient de cliquer),
        // case, lien, image, élément de menu, bouton radio, onglet ; dans une page, aussi un simple bloc.
        None => [50000, 50002, 50005, 50006, 50011, 50013, 50019].contains(&genre) || chromium && genre == 50026,
    }
}
#[cfg(test)]
#[test]
fn verdicts() {
    assert!(verdict(true, Some(false), 50030, Some(true))); // zone de texte quittée ou retirée, dans Chrome
    assert!(!verdict(true, Some(false), 50004, Some(false)) && !verdict(true, Some(false), 50026, None)); // zone de texte, contenteditable
    assert!(verdict(true, None, 50000, None) && verdict(true, None, 50026, None)); // bouton, bloc
    assert!(!verdict(false, Some(false), 50030, Some(true)) && !verdict(false, None, 50026, None)); // Bloc-notes, appli inconnue
    assert!(!verdict(true, None, 0, None)); // rien lu : on ne dit rien
}
#[cfg(windows)]
fn focalise() -> (i32, Option<bool>) {
    use windows::Win32::System::Com::{CoCreateInstance, CLSCTX_INPROC_SERVER};
    use windows::Win32::UI::Accessibility::{CUIAutomation8, IUIAutomation, IUIAutomationValuePattern, UIA_ValuePatternId};
    unsafe {
        let Ok(e) = CoCreateInstance::<_, IUIAutomation>(&CUIAutomation8, None, CLSCTX_INPROC_SERVER).and_then(|u| u.GetFocusedElement()) else { return (0, None) };
        let valeur = e.GetCurrentPatternAs::<IUIAutomationValuePattern>(UIA_ValuePatternId).and_then(|v| v.CurrentIsReadOnly()).ok().map(|b| b.as_bool());
        (e.CurrentControlType().map_or(0, |t| t.0), valeur)
    }
}

/// Résultat et ce qu'on a vu (pour le diagnostic de la sonde de test).
#[cfg(windows)]
pub fn sonder() -> (Option<bool>, String) {
    use windows::core::Interface;
    use windows::Win32::System::Variant::VARIANT;
    use windows::Win32::System::Com::{CoCreateInstance, CoInitializeEx, CLSCTX_INPROC_SERVER, COINIT_MULTITHREADED};
    use windows::Win32::UI::Accessibility::*;
    unsafe {
        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        let uia: IUIAutomation = match CoCreateInstance(&CUIAutomation8, None, CLSCTX_INPROC_SERVER) {
            Ok(u) => u,
            Err(e) => return (None, format!("UIA indisponible : {e}")),
        };
        if let Ok(u2) = uia.cast::<IUIAutomation2>() {
            let _ = u2.SetConnectionTimeout(800);
            let _ = u2.SetTransactionTimeout(800);
        }
        let el = match uia.GetFocusedElement() {
            Ok(e) => e,
            Err(e) => return (None, format!("pas d'élément focalisé : {e}")),
        };
        let mut vu = format!(
            "type={} classe={:?} nom={:?}",
            el.CurrentControlType().map(|t| t.0).unwrap_or(0),
            el.CurrentClassName().map(|s| s.to_string()).unwrap_or_default(),
            el.CurrentName().map(|s| s.to_string().chars().take(40).collect::<String>()).unwrap_or_default()
        );
        // 1. Texte sélectionné
        if let Ok(tp) = el.GetCurrentPatternAs::<IUIAutomationTextPattern>(UIA_TextPatternId) {
            if let Ok(sel) = tp.GetSelection() {
                if sel.Length().unwrap_or(0) > 0 {
                    if let Ok(r) = sel.GetElement(0) {
                        let lu = r.GetText(60).map(|s| s.to_string()).unwrap_or_default();
                        vu += &format!(" sélection={lu:?}");
                        if let Ok(v) = r.GetAttributeValue(UIA_IsReadOnlyAttributeId) {
                            let v: VARIANT = v;
                            if let Ok(b) = bool::try_from(&v) {
                                vu += &format!(" texte.lectureSeule={b}");
                                // Sélection vide (curseur seul) : l'attribut vaut pour le curseur, ça reste juste
                                return (Some(b), vu);
                            }
                            vu += " texte.lectureSeule=?";
                        }
                    }
                } else {
                    vu += " sélection=aucune";
                }
            }
        } else {
            vu += " motifTexte=non";
        }
        // 2. Motif Valeur
        if let Ok(vp) = el.GetCurrentPatternAs::<IUIAutomationValuePattern>(UIA_ValuePatternId) {
            if let Ok(b) = vp.CurrentIsReadOnly() {
                let b = b.as_bool();
                vu += &format!(" valeur.lectureSeule={b}");
                return (Some(b), vu);
            }
        }
        (None, vu)
    }
}

#[cfg(not(windows))]
pub fn lecture_seule() -> Option<bool> {
    None
}
#[cfg(not(windows))]
pub fn sans_champ() -> bool {
    false
}
#[cfg(not(windows))]
pub fn sonder() -> (Option<bool>, String) {
    (None, "pas sous Windows".into())
}
