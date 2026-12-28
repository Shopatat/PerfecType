// PerfecType pour PC (Windows). La coque native ne fait que ce qu'une page web ne peut pas faire :
//  - écouter un raccourci global (Ctrl + Win par défaut), même quand une autre appli est au premier plan ;
//  - afficher la pastille d'écoute par-dessus tout, sans voler le curseur à l'appli où l'on écrit ;
//  - coller le texte final dans cette appli (presse-papiers + Ctrl+V) ;
//  - appeler Mistral (Voxtral), qui refuse les appels d'une page (CORS).
// Tout le reste (micro, transcription, Claude, formes, historique, réglages) est l'appli web, recopiée telle quelle.
// Modèle vérifié : Handy (github.com/cjpais/Handy), appli de dictée Tauri qui fait la même chose sous Windows.

mod lecture;
mod raccourci;

use base64::Engine;
use serde::Serialize;
use serde_json::{json, Value};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};
use tauri::menu::{Menu, MenuItem};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::webview::{PermissionKind, PermissionResponse};
use tauri::{AppHandle, Emitter, Manager, WebviewUrl, WebviewWindowBuilder, WindowEvent};

/// Taille de la pastille (pixels logiques) et marge au-dessus de la barre des tâches.
const PASTILLE_L: f64 = 236.0;
const PASTILLE_H: f64 = 64.0;
const PASTILLE_MARGE: f64 = 14.0;
/// Chromium met en veille les pages cachées (minuteurs ralentis) : la fenêtre principale, cachée la plupart du temps,
/// doit continuer à écouter et à découper la dictée. Arguments partagés par les deux vues (même environnement WebView2).
const ARGS_WEBVIEW: &str = "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,CalculateNativeWinOcclusion --disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows";

static RACCOURCI_PRET: AtomicBool = AtomicBool::new(false);
/// Message d'erreur du raccourci, s'il n'a pas pu être posé (affiché dans les Réglages de l'appli).
static RACCOURCI_ERREUR: Mutex<String> = Mutex::new(String::new());

// ---------- Raccourci global ----------

/// Fil dédié : handy-keys pose un crochet clavier bas niveau (WH_KEYBOARD_LL), qui voit les touches dans toutes les applis, sans
/// en cacher aucune (voir raccourci.rs). La page reçoit : « appui » (tout de suite : allumer le micro, ou arrêter s'il écoute),
/// « long » (tenu 0,65 s : Demande), « court » (relâché avant : dicter), « annule » (c'était Ctrl + Win + autre chose).
fn lancer_raccourci(app: AppHandle) {
    use raccourci::{Action, Geste, Tenues};
    std::thread::spawn(move || {
        let ecoute = match handy_keys::KeyboardListener::new() {
            Ok(e) => e,
            Err(e) => {
                *RACCOURCI_ERREUR.lock().unwrap() = format!("Raccourci indisponible : {e}");
                return;
            }
        };
        RACCOURCI_PRET.store(true, Ordering::SeqCst);
        let depart = Instant::now();
        let mut geste = Geste::default();
        loop {
            // On dort jusqu'à la prochaine touche : la touche neutre doit partir avant que Win soit lâchée
            let ev = match ecoute.recv_timeout(Duration::from_millis(if geste.en_cours() { 8 } else { 40 })) {
                Ok(ev) => Some(ev),
                Err(handy_keys::Error::Timeout) => None,
                Err(e) => {
                    RACCOURCI_PRET.store(false, Ordering::SeqCst);
                    *RACCOURCI_ERREUR.lock().unwrap() = format!("Raccourci arrêté : {e}");
                    return;
                }
            };
            let ms = depart.elapsed().as_millis() as u64;
            #[cfg(windows)]
            if DERNIER_COLLAGE.lock().unwrap().is_some() && clic() {
                PARTI_AILLEURS.store(true, Ordering::SeqCst);
            }
            let mut actions = Vec::new();
            if let Some(ev) = ev {
                use handy_keys::{Key, Modifiers};
                let simulee = frappe_simulee();
                if ev.changed_modifier.is_some() {
                    let t = Tenues {
                        ctrl: ev.modifiers.intersects(Modifiers::CTRL),
                        win: ev.modifiers.intersects(Modifiers::CMD),
                        autre: ev.modifiers.intersects(Modifiers::SHIFT | Modifiers::OPT),
                    };
                    actions = geste.modificateur(t, ev.is_key_down, simulee, ms);
                } else if ev.is_key_down {
                    match ev.key {
                        None | Some(Key::MouseLeft | Key::MouseRight | Key::MouseMiddle | Key::MouseX1 | Key::MouseX2) => {}
                        Some(k) => {
                            actions = geste.touche(simulee);
                            // Seulement « Entrée ou Tab », jamais ce qui est tapé
                            if !simulee && matches!(k, Key::Return | Key::KeypadEnter | Key::Tab) {
                                PARTI_AILLEURS.store(true, Ordering::SeqCst);
                            }
                        }
                    }
                }
            }
            actions.extend(geste.temps(ms));
            for a in actions {
                match a {
                    Action::Neutre => {
                        #[cfg(windows)]
                        touche_neutre();
                    }
                    Action::Appui => {
                        // Appli où l'on écrit, notée tout de suite (avant que quoi que ce soit ne change de fenêtre)
                        *APPLI_DEVANT.lock().unwrap() = appli_devant(&app);
                        let _ = app.emit_to("main", "raccourci", "appui");
                    }
                    Action::Court => {
                        let _ = app.emit_to("main", "raccourci", "court");
                    }
                    Action::Long => {
                        *SELECTION.lock().unwrap() = None;
                        let _ = app.emit_to("main", "raccourci", "long");
                    }
                    Action::Annule => {
                        let _ = app.emit_to("main", "raccourci", "annule");
                    }
                    Action::Relache => {
                        // Demande : une fois les touches lâchées, on copie ce qui est sélectionné dans l'appli au premier plan
                        let a = app.clone();
                        CAPTURE_EN_COURS.store(true, Ordering::SeqCst);
                        std::thread::spawn(move || {
                            let r = capturer_selection(&a);
                            *SELECTION.lock().unwrap() = r;
                            CAPTURE_EN_COURS.store(false, Ordering::SeqCst);
                        });
                    }
                }
            }
        }
    });
}

/// Fin (estimée) de nos propres frappes, Ctrl+C ou Ctrl+V : elles repassent par le crochet clavier et ne comptent pas.
static SIMULE_JUSQUA: Mutex<Option<Instant>> = Mutex::new(None);
fn frappe_simulee() -> bool {
    SIMULE_JUSQUA.lock().unwrap().is_some_and(|t| Instant::now() < t)
}
/// À appeler juste avant de taper : couvre l'envoi (~60 ms) et le temps que les touches nous reviennent.
fn je_tape() {
    *SIMULE_JUSQUA.lock().unwrap() = Some(Instant::now() + Duration::from_millis(200));
}

/// Touche sans effet (0xE8, non attribuée) : Windows voit autre chose que « Win seule », le menu Démarrer reste fermé.
#[cfg(windows)]
fn touche_neutre() {
    use windows::Win32::UI::Input::KeyboardAndMouse::{SendInput, INPUT, INPUT_0, INPUT_KEYBOARD, KEYBDINPUT, KEYEVENTF_KEYUP, KEYBD_EVENT_FLAGS, VIRTUAL_KEY};
    let t = |f: KEYBD_EVENT_FLAGS| INPUT { r#type: INPUT_KEYBOARD, Anonymous: INPUT_0 { ki: KEYBDINPUT { wVk: VIRTUAL_KEY(0xE8), wScan: 0, dwFlags: f, time: 0, dwExtraInfo: 0 } } };
    unsafe { SendInput(&[t(KEYBD_EVENT_FLAGS(0)), t(KEYEVENTF_KEYUP)], std::mem::size_of::<INPUT>() as i32) };
}

/// Clic gauche en cours, ou depuis la dernière lecture.
#[cfg(windows)]
fn clic() -> bool {
    unsafe { windows::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState(1) != 0 }
}

/// Attend que Ctrl, Win, Maj et Alt soient lâchés : tenus, ils changeraient notre Ctrl+C ou Ctrl+V. Faux : toujours tenus.
#[cfg(windows)]
fn touches_lachees(limite: Duration) -> bool {
    let debut = Instant::now();
    while [0x11u16, 0x5B, 0x5C, 0x10, 0x12].iter().any(|&k| touche_tenue(k)) {
        if debut.elapsed() > limite {
            return false;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    true
}

#[tauri::command]
fn etat_raccourci() -> Value {
    json!({ "pret": RACCOURCI_PRET.load(Ordering::SeqCst), "raccourci": "Ctrl + Win", "erreur": RACCOURCI_ERREUR.lock().unwrap().clone() })
}

// ---------- Pastille ----------

fn placer_pastille(app: &AppHandle) {
    let Some(p) = app.get_webview_window("pastille") else { return };
    // l'écran où se trouve la souris, sinon l'écran principal
    let ecran = app
        .cursor_position()
        .ok()
        .and_then(|c| app.monitor_from_point(c.x, c.y).ok().flatten())
        .or_else(|| app.primary_monitor().ok().flatten());
    let Some(ecran) = ecran else { return };
    let zone = ecran.work_area(); // sans la barre des tâches
    let echelle = ecran.scale_factor();
    let (l, h) = ((PASTILLE_L * echelle).round() as i32, (PASTILLE_H * echelle).round() as i32);
    let x = zone.position.x + (zone.size.width as i32 - l) / 2;
    let y = zone.position.y + zone.size.height as i32 - h - (PASTILLE_MARGE * echelle).round() as i32;
    // En passant sur un écran d'une autre échelle, Windows change la taille de la fenêtre : on place, on dimensionne, on replace
    let _ = p.set_position(tauri::PhysicalPosition::new(x, y));
    let _ = p.set_size(tauri::PhysicalSize::new(l as u32, h as u32));
    let _ = p.set_position(tauri::PhysicalPosition::new(x, y));
}

/// Au premier plan sans prendre le focus (SWP_NOACTIVATE) : le curseur reste dans l'appli où l'on écrit.
#[cfg(windows)]
fn devant_sans_focus(w: &tauri::WebviewWindow) {
    use windows::Win32::UI::WindowsAndMessaging::{SetWindowPos, HWND_TOPMOST, SWP_NOACTIVATE, SWP_NOMOVE, SWP_NOSIZE, SWP_SHOWWINDOW};
    let w2 = w.clone();
    let _ = w.run_on_main_thread(move || {
        if let Ok(hwnd) = w2.hwnd() {
            unsafe {
                let _ = SetWindowPos(hwnd, Some(HWND_TOPMOST), 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
            }
        }
    });
}

/// La page principale donne son état (listening, busy, thinking, idle, message) ; la pastille s'affiche et le dessine.
#[tauri::command]
fn pastille(app: AppHandle, etat: String, demande: bool, texte: Option<String>) {
    let Some(p) = app.get_webview_window("pastille") else { return };
    let visible = etat != "idle";
    if visible && !p.is_visible().unwrap_or(false) {
        placer_pastille(&app);
        let _ = p.show();
        #[cfg(windows)]
        devant_sans_focus(&p);
    }
    let _ = app.emit_to("pastille", "etat", json!({ "etat": etat, "demande": demande, "texte": texte }));
}

/// Appelée par la pastille quand son animation de sortie est finie.
#[tauri::command]
fn cacher_pastille(app: AppHandle) {
    if let Some(p) = app.get_webview_window("pastille") {
        let _ = p.hide();
    }
}

// ---------- Appli au premier plan (forme Auto) ----------

/// Nom de l'appli où l'on écrit, noté à chaque appui sur le raccourci. Comme sur iPhone (`<appli>`), la forme Auto
/// en tient compte : Outlook ou Gmail → mail, WhatsApp → message, ChatGPT → prompt IA… Seul ce nom part chez Claude,
/// jamais le titre de la fenêtre.
static APPLI_DEVANT: Mutex<Option<String>> = Mutex::new(None);

/// Sites reconnus dans le titre d'un navigateur (le titre finit souvent par « - Gmail », « | LinkedIn »…).
const SITES: &[(&str, &str)] = &[
    ("gmail", "Gmail"), ("outlook", "Outlook"), ("proton mail", "Proton Mail"), ("yahoo mail", "Yahoo Mail"),
    ("whatsapp", "WhatsApp"), ("messenger", "Messenger"), ("telegram", "Telegram"), ("discord", "Discord"),
    ("slack", "Slack"), ("microsoft teams", "Teams"), ("linkedin", "LinkedIn"),
    ("chatgpt", "ChatGPT"), ("claude", "Claude"), ("gemini", "Gemini"), ("copilot", "Copilot"), ("le chat", "Le Chat (Mistral)"),
    ("perplexity", "Perplexity"), ("grok", "Grok"),
    ("google docs", "Google Docs"), ("notion", "Notion"),
];
/// Programmes reconnus (nom de l'exécutable, en minuscules, sans « .exe »).
const PROGRAMMES: &[(&str, &str)] = &[
    ("outlook", "Outlook"), ("olk", "Outlook"), ("hxoutlook", "Courrier"), ("thunderbird", "Thunderbird"),
    ("whatsapp", "WhatsApp"), ("whatsapp.root", "WhatsApp"), ("telegram", "Telegram"), ("signal", "Signal"),
    ("discord", "Discord"), ("messenger", "Messenger"), ("slack", "Slack"), ("ms-teams", "Teams"), ("teams", "Teams"),
    ("claude", "Claude"), ("chatgpt", "ChatGPT"), ("copilot", "Copilot"),
    ("winword", "Word"), ("soffice.bin", "LibreOffice"), ("notepad", "Bloc-notes"), ("onenote", "OneNote"),
    ("notion", "Notion"), ("obsidian", "Obsidian"),
];
const NAVIGATEURS: &[&str] = &["chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "arc", "zen"];

/// Pur et testable : du nom d'exécutable et du titre de fenêtre au nom d'appli donné à Claude.
fn nommer_appli(exe: &str, titre: &str) -> Option<String> {
    let exe = exe.rsplit(['\\', '/']).next().unwrap_or(exe).to_lowercase();
    let exe = exe.strip_suffix(".exe").unwrap_or(&exe).to_string();
    if exe.is_empty() || exe == "perfectype" || exe == "perfectype-pc" {
        return None;
    }
    if NAVIGATEURS.contains(&exe.as_str()) {
        let t = titre.to_lowercase();
        return Some(SITES.iter().find(|(m, _)| t.contains(m)).map(|(_, n)| n.to_string()).unwrap_or_else(|| "Navigateur web".into()));
    }
    Some(PROGRAMMES.iter().find(|(e, _)| *e == exe).map(|(_, n)| n.to_string()).unwrap_or(exe))
}

#[cfg(windows)]
fn appli_devant(app: &AppHandle) -> Option<String> {
    use windows::Win32::Foundation::HWND;
    use windows::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowTextW};
    unsafe {
        let hwnd: HWND = GetForegroundWindow();
        if hwnd.0.is_null() {
            return None;
        }
        // PerfecType lui-même au premier plan : pas d'appli cible
        if app.webview_windows().values().any(|w| w.hwnd().map(|h| h.0 == hwnd.0).unwrap_or(false)) {
            return None;
        }
        let mut titre = [0u16; 512];
        let n = GetWindowTextW(hwnd, &mut titre);
        let titre = String::from_utf16_lossy(&titre[..n.max(0) as usize]);
        nommer_appli(&programme(hwnd)?, &titre)
    }
}
#[cfg(not(windows))]
fn appli_devant(_app: &AppHandle) -> Option<String> {
    None
}

/// Chemin du programme à qui appartient la fenêtre.
#[cfg(windows)]
fn programme(hwnd: windows::Win32::Foundation::HWND) -> Option<String> {
    use windows::Win32::Foundation::CloseHandle;
    use windows::Win32::System::Threading::{OpenProcess, QueryFullProcessImageNameW, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION};
    use windows::Win32::UI::WindowsAndMessaging::GetWindowThreadProcessId;
    unsafe {
        let mut pid = 0u32;
        GetWindowThreadProcessId(hwnd, Some(&mut pid));
        let proc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid).ok()?;
        let mut chemin = [0u16; 1024];
        let mut taille = chemin.len() as u32;
        let ok = QueryFullProcessImageNameW(proc, PROCESS_NAME_WIN32, windows::core::PWSTR(chemin.as_mut_ptr()), &mut taille).is_ok();
        let _ = CloseHandle(proc);
        ok.then(|| String::from_utf16_lossy(&chemin[..taille as usize]))
    }
}

/// La page le demande au moment de mettre au propre une dictée (forme Auto seulement).
#[tauri::command]
fn appli() -> Option<String> {
    APPLI_DEVANT.lock().unwrap().clone()
}

#[cfg(test)]
mod tests {
    use super::{est_terminal, ligne_sans_selection, nommer_appli};
    #[test]
    fn copies() {
        assert!(est_terminal("CASCADIA_HOSTING_WINDOW_CLASS") && !est_terminal("Notepad"));
        assert!(ligne_sans_selection(r"C:\x\Code.exe", "let a = 1;\r\n"));
        assert!(!ligne_sans_selection(r"C:\x\Code.exe", "let a = 1;")); // vraie sélection
        assert!(!ligne_sans_selection(r"C:\x\Code.exe", "une\r\ndeux\r\n"));
        assert!(!ligne_sans_selection(r"C:\x\WINWORD.EXE", "Un paragraphe.\r\n"));
    }
    #[test]
    fn noms() {
        assert_eq!(nommer_appli(r"C:\Program Files\Microsoft Office\OUTLOOK.EXE", "Boîte de réception").as_deref(), Some("Outlook"));
        assert_eq!(nommer_appli(r"C:\x\chrome.exe", "Boîte de réception (3) - fabien@gmail.com - Gmail - Google Chrome").as_deref(), Some("Gmail"));
        assert_eq!(nommer_appli(r"C:\x\msedge.exe", "ChatGPT - Microsoft Edge").as_deref(), Some("ChatGPT"));
        assert_eq!(nommer_appli(r"C:\x\firefox.exe", "Le Monde - Mozilla Firefox").as_deref(), Some("Navigateur web"));
        assert_eq!(nommer_appli(r"C:\x\WhatsApp.Root.exe", "WhatsApp").as_deref(), Some("WhatsApp"));
        assert_eq!(nommer_appli(r"C:\x\notepad.exe", "Sans titre - Bloc-notes").as_deref(), Some("Bloc-notes"));
        assert_eq!(nommer_appli(r"C:\x\Spotify.exe", "Spotify").as_deref(), Some("spotify"));
        assert_eq!(nommer_appli(r"C:\x\PerfecType.exe", "PerfecType"), None);
    }
}

// ---------- Sélection (Demande sur un texte déjà écrit) ----------

/// Texte sélectionné dans l'appli au premier plan au moment de la Demande, et la fenêtre où il était.
/// On ne peut pas lire le champ d'une autre appli : on fait comme Wispr Flow, un Ctrl+C, puis on remet le presse-papiers.
/// Le troisième champ dit si l'endroit sélectionné est en lecture seule (lecture.rs) : Some(true) → pas de collage, la page montre la réponse.
static SELECTION: Mutex<Option<(String, isize, Option<bool>)>> = Mutex::new(None);
static CAPTURE_EN_COURS: AtomicBool = AtomicBool::new(false);
/// Fenêtre de la dernière sélection rendue à la page : la nouvelle version n'y remplace la sélection que si elle est toujours devant.
static FENETRE_SELECTION: Mutex<Option<(isize, Instant)>> = Mutex::new(None);

#[cfg(windows)]
fn touche_tenue(vk: u16) -> bool {
    unsafe { (windows::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState(vk as i32) as u16) & 0x8000 != 0 }
}
#[cfg(windows)]
fn numero_presse_papiers() -> u32 {
    unsafe { windows::Win32::System::DataExchange::GetClipboardSequenceNumber() }
}

#[cfg(windows)]
fn classe(hwnd: windows::Win32::Foundation::HWND) -> String {
    let mut t = [0u16; 256];
    let n = unsafe { windows::Win32::UI::WindowsAndMessaging::GetClassNameW(hwnd, &mut t) };
    String::from_utf16_lossy(&t[..n.max(0) as usize])
}
fn est_terminal(classe: &str) -> bool {
    ["ConsoleWindowClass", "CASCADIA_HOSTING_WINDOW_CLASS", "mintty", "PuTTY", "VirtualConsoleClass", "org.wezfurlong.wezterm"].contains(&classe)
}
/// VS Code, Obsidian… copient toute la ligne quand rien n'est sélectionné : une seule ligne avec son retour = pas de sélection.
fn ligne_sans_selection(exe: &str, copie: &str) -> bool {
    let exe = exe.rsplit(['\\', '/']).next().unwrap_or(exe).to_lowercase();
    ["code.exe", "code - insiders.exe", "vscodium.exe", "cursor.exe", "windsurf.exe", "devenv.exe", "obsidian.exe"].contains(&exe.as_str())
        && copie.ends_with('\n')
        && copie.trim_end_matches(['\r', '\n']).lines().count() <= 1
}

/// La fenêtre appartient à une appli lancée en administrateur : Windows lui cache nos frappes, sans le dire.
#[cfg(windows)]
fn plus_haut_que_nous(fenetre: isize) -> bool {
    use windows::Win32::Foundation::{CloseHandle, E_ACCESSDENIED, HANDLE, HWND};
    use windows::Win32::Security::{GetSidSubAuthority, GetSidSubAuthorityCount, GetTokenInformation, TokenIntegrityLevel, TOKEN_MANDATORY_LABEL, TOKEN_QUERY};
    use windows::Win32::System::Threading::{GetCurrentProcess, OpenProcess, OpenProcessToken, PROCESS_QUERY_LIMITED_INFORMATION};
    use windows::Win32::UI::WindowsAndMessaging::GetWindowThreadProcessId;
    /// Niveau d'intégrité (0x2000 normal, 0x3000 administrateur). Err : Windows refuse de le dire.
    unsafe fn niveau(p: HANDLE) -> Result<u32, windows::core::Error> {
        let mut jeton = HANDLE::default();
        OpenProcessToken(p, TOKEN_QUERY, &mut jeton)?;
        let mut t = [0u64; 32];
        let mut n = 0u32;
        let r = GetTokenInformation(jeton, TokenIntegrityLevel, Some(t.as_mut_ptr().cast()), std::mem::size_of_val(&t) as u32, &mut n);
        let _ = CloseHandle(jeton);
        r?;
        let sid = (*t.as_ptr().cast::<TOKEN_MANDATORY_LABEL>()).Label.Sid;
        Ok(*GetSidSubAuthority(sid, *GetSidSubAuthorityCount(sid) as u32 - 1))
    }
    unsafe {
        let mut pid = 0u32;
        GetWindowThreadProcessId(HWND(fenetre as *mut _), Some(&mut pid));
        let Ok(p) = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid) else { return false };
        let (eux, nous) = (niveau(p), niveau(GetCurrentProcess()));
        let _ = CloseHandle(p);
        match (eux, nous) {
            (Ok(e), Ok(n)) => e > n,
            (Err(e), Ok(n)) => e.code() == E_ACCESSDENIED && n < 0x3000, // refus : le signe habituel d'un programme administrateur
            _ => false,
        }
    }
}

#[cfg(windows)]
fn capturer_selection(app: &AppHandle) -> Option<(String, isize, Option<bool>)> {
    use enigo::{Direction, Enigo, Key, Keyboard, Settings};
    // Ctrl et Win encore tenus donneraient Ctrl+Win+C : on attend qu'ils soient lâchés (2 s max)
    if !touches_lachees(Duration::from_secs(2)) {
        return None;
    }
    std::thread::sleep(Duration::from_millis(40));
    let fenetre = fenetre_devant();
    // PerfecType lui-même au premier plan : la Demande travaille sur son propre texte, comme avant
    let a_nous = app.webview_windows().values().any(|w| w.hwnd().map(|h| h.0 as isize == fenetre).unwrap_or(false));
    if fenetre == 0 || a_nous {
        return None;
    }
    // Dans un terminal, Ctrl+C arrête la commande en cours : on ne copie pas
    let hwnd = windows::Win32::Foundation::HWND(fenetre as *mut _);
    if est_terminal(&classe(hwnd)) {
        return None;
    }
    let mut presse = arboard::Clipboard::new().ok()?;
    let ancien = presse.get_text().ok();
    let avant = numero_presse_papiers();
    let mut clavier = Enigo::new(&Settings::default()).ok()?;
    je_tape();
    let _ = clavier.key(Key::Control, Direction::Press);
    std::thread::sleep(Duration::from_millis(20));
    let _ = clavier.key(Key::Other(0x43), Direction::Click); // VK_C, quelle que soit la disposition du clavier
    std::thread::sleep(Duration::from_millis(20));
    let _ = clavier.key(Key::Control, Direction::Release);
    // Rien de sélectionné : la plupart des applis ne copient rien, le presse-papiers ne bouge pas
    let debut = Instant::now();
    while numero_presse_papiers() == avant && debut.elapsed() < Duration::from_millis(450) {
        std::thread::sleep(Duration::from_millis(15));
    }
    if numero_presse_papiers() == avant {
        return None;
    }
    std::thread::sleep(Duration::from_millis(30));
    let copie = presse.get_text().ok();
    // On remet ce qu'il y avait (du texte seulement : une image copiée avant ne peut pas être remise)
    if let Some(a) = ancien {
        let _ = presse.set_text(a);
    }
    let copie = copie?;
    if copie.trim().is_empty() || ligne_sans_selection(&programme(hwnd).unwrap_or_default(), &copie) {
        return None;
    }
    // La sélection est toujours là : on demande à Windows si on peut écrire à cet endroit
    Some((copie, fenetre, lecture::lecture_seule()))
}
#[cfg(not(windows))]
fn capturer_selection(_app: &AppHandle) -> Option<(String, isize, Option<bool>)> {
    None
}

/// La page la demande à la fin d'une Demande : le texte sélectionné (une seule fois) et s'il est en lecture seule, ou null.
#[tauri::command]
async fn selection() -> Option<Value> {
    tauri::async_runtime::spawn_blocking(|| {
        let debut = Instant::now();
        while CAPTURE_EN_COURS.load(Ordering::SeqCst) && debut.elapsed() < Duration::from_secs(3) {
            std::thread::sleep(Duration::from_millis(20));
        }
        let (texte, fenetre, lecture_seule) = SELECTION.lock().unwrap().take()?;
        if lecture_seule != Some(true) {
            *FENETRE_SELECTION.lock().unwrap() = Some((fenetre, Instant::now()));
        }
        Some(json!({ "texte": texte, "lectureSeule": lecture_seule }))
    })
    .await
    .ok()
    .flatten()
}

// ---------- Collage ----------

/// Colle le texte là où est le curseur, dans l'appli au premier plan : presse-papiers puis Ctrl+V (comme Handy).
/// Le texte reste ensuite dans le presse-papiers, en filet (comme l'appli iPhone) : s'il n'y avait pas de champ, rien n'est perdu.
/// Dernier collage : fenêtre visée et moment. Deux dictées de suite dans la même fenêtre sont séparées par une espace
/// (sans ça : « parle ?Ouais »), comme le fait le clavier iPhone (`espacer`). On ne peut pas lire le champ d'une autre appli.
/// Entrée, Tab ou clic depuis ce collage : on a envoyé le message ou changé de champ, donc pas d'espace devant la dictée suivante.
static PARTI_AILLEURS: AtomicBool = AtomicBool::new(false);
static DERNIER_COLLAGE: Mutex<Option<(isize, Instant)>> = Mutex::new(None);

#[cfg(windows)]
fn fenetre_devant() -> isize {
    unsafe { windows::Win32::UI::WindowsAndMessaging::GetForegroundWindow().0 as isize }
}
#[cfg(not(windows))]
fn fenetre_devant() -> isize {
    0
}

/// Renvoie faux si aucun champ n'avait le curseur : le texte est copié, mais pas écrit, et la page le dit.
#[tauri::command]
async fn coller(texte: String, mode: Option<String>) -> Result<bool, String> {
    tauri::async_runtime::spawn_blocking(move || -> Result<bool, String> {
        let fenetre = fenetre_devant();
        // Demande sur une sélection : « remplace » colle par-dessus (la sélection est toujours là),
        // « apres » ajoute à la suite. Seulement si la fenêtre de la sélection est encore devant (sinon : collage simple).
        let sur_selection = matches!(*FENETRE_SELECTION.lock().unwrap(), Some((f, t)) if f == fenetre && t.elapsed() < Duration::from_secs(600));
        let mode = if sur_selection { mode.unwrap_or_default() } else { String::new() };
        let suite = mode == "apres" || !PARTI_AILLEURS.load(Ordering::SeqCst) && matches!(*DERNIER_COLLAGE.lock().unwrap(), Some((f, t)) if f == fenetre && t.elapsed() < Duration::from_secs(600));
        let commence_colle = texte.chars().next().map_or(true, |c| c.is_whitespace() || ".,;:!?)]}…".contains(c));
        let texte = if mode != "remplace" && suite && !commence_colle { format!(" {texte}") } else { texte };
        use enigo::{Direction, Enigo, Key, Keyboard, Settings};
        let mut presse = arboard::Clipboard::new().map_err(|e| format!("Presse-papiers indisponible : {e}"))?;
        presse.set_text(texte).map_err(|e| format!("Presse-papiers indisponible : {e}"))?;
        #[cfg(windows)]
        if plus_haut_que_nous(fenetre) || !touches_lachees(Duration::from_secs(1)) {
            return Err("Collage impossible ici.".into()); // la page affiche « Copié : Ctrl+V pour coller. »
        }
        std::thread::sleep(Duration::from_millis(60));
        let mut clavier = Enigo::new(&Settings::default()).map_err(|e| format!("Clavier virtuel indisponible : {e}"))?;
        je_tape();
        if mode == "apres" {
            // Flèche droite : la sélection se replie à sa fin, le nouveau texte vient après sans l'effacer
            clavier.key(Key::Other(0x27), Direction::Click).map_err(|e| e.to_string())?;
            std::thread::sleep(Duration::from_millis(20));
        }
        // VK_V (0x56) plutôt que le caractère « v » : indépendant de la disposition du clavier (AZERTY, QWERTY…)
        clavier.key(Key::Control, Direction::Press).map_err(|e| e.to_string())?;
        std::thread::sleep(Duration::from_millis(20));
        let r = clavier.key(Key::Other(0x56), Direction::Click);
        std::thread::sleep(Duration::from_millis(20));
        clavier.key(Key::Control, Direction::Release).map_err(|e| e.to_string())?;
        r.map_err(|e| e.to_string())?;
        *DERNIER_COLLAGE.lock().unwrap() = Some((fenetre, Instant::now()));
        #[cfg(windows)]
        clic(); // les clics d'avant ne comptent plus
        PARTI_AILLEURS.store(false, Ordering::SeqCst);
        if !mode.is_empty() {
            *FENETRE_SELECTION.lock().unwrap() = None;
        }
        // Vérifié après coup : le collage n'attend pas. Terminal : on y écrit, même si Windows le dit en lecture seule.
        #[cfg(windows)]
        if fenetre_devant() == fenetre && !est_terminal(&classe(windows::Win32::Foundation::HWND(fenetre as *mut _))) && lecture::sans_champ() {
            return Ok(fenetre_devant() != fenetre); // fenêtre changée entre-temps : on ne sait plus
        }
        Ok(true)
    })
    .await
    .map_err(|e| e.to_string())?
}

// ---------- Mistral (Voxtral) ----------

#[derive(Serialize)]
struct ErreurIA {
    message: String,
    code: String,
}
fn erreur(message: impl Into<String>, code: &str) -> ErreurIA {
    ErreurIA { message: message.into(), code: code.into() }
}

/// Une seule connexion gardée ouverte d'un morceau à l'autre, au lieu d'en refaire une à chaque envoi.
fn client_mistral() -> &'static reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT.get_or_init(|| reqwest::Client::builder().timeout(Duration::from_secs(90)).pool_idle_timeout(Duration::from_secs(60)).build().unwrap_or_default())
}
fn adresse_mistral(adresse: Option<&str>) -> String {
    adresse.filter(|a| !a.is_empty()).unwrap_or("https://api.mistral.ai").trim_end_matches('/').to_string()
}

/// Ouvre la connexion pendant qu'on parle (une fois par minute au plus). Rien n'est envoyé, la réponse ne compte pas.
#[tauri::command]
async fn prechauffer_mistral(adresse: Option<String>) {
    static DERNIER: Mutex<Option<Instant>> = Mutex::new(None);
    {
        let mut d = DERNIER.lock().unwrap();
        if d.is_some_and(|t| t.elapsed() < Duration::from_secs(55)) {
            return;
        }
        *d = Some(Instant::now());
    }
    let _ = client_mistral().get(adresse_mistral(adresse.as_deref())).timeout(Duration::from_secs(10)).send().await;
}

/// Même requête que IA.transcrireMistral (appli iPhone) : model, file, language, context_bias.
/// Codes rendus à la page : « format » (elle renvoie le son en WAV), « pause » (le secours prend le relais),
/// « definitif » (clé refusée), « illisible », « erreur ».
#[tauri::command]
async fn transcrire_mistral(cle: String, adresse: Option<String>, audio: String, nom: String, langue: Option<String>, contexte: Option<Vec<String>>) -> Result<Value, ErreurIA> {
    if cle.is_empty() {
        return Err(erreur("Clé Mistral manquante.", "definitif"));
    }
    let octets = base64::engine::general_purpose::STANDARD.decode(audio.as_bytes()).map_err(|_| erreur("Audio illisible.", "illisible"))?;
    let url = format!("{}/v1/audio/transcriptions", adresse_mistral(adresse.as_deref()));
    let wav = nom.ends_with(".wav");
    let mime = if wav { "audio/wav" } else if nom.ends_with(".webm") { "audio/webm" } else if nom.ends_with(".ogg") { "audio/ogg" } else { "audio/mp4" };
    let client = client_mistral();
    let mut derniere = "Mistral n'a pas répondu.".to_string();
    for modele in ["voxtral-small-transcribe-3", "voxtral-mini-transcribe-3"] {
        let fichier = reqwest::multipart::Part::bytes(octets.clone()).file_name(nom.clone()).mime_str(mime).map_err(|e| erreur(e.to_string(), "erreur"))?;
        let mut form = reqwest::multipart::Form::new().part("file", fichier).text("model", modele);
        if let Some(l) = langue.as_deref().filter(|l| !l.is_empty()) {
            form = form.text("language", l.to_string());
        }
        for c in contexte.iter().flatten().filter(|c| !c.trim().is_empty()).take(141) { // 100 mots du dictionnaire, 40 termes, la phrase d'avant (biaisVoxtral dans js/app.js)
            form = form.text("context_bias", c.clone());
        }
        let rep = client.post(&url).bearer_auth(&cle).multipart(form).send().await.map_err(|_| erreur("Pas de connexion à Mistral.", "erreur"))?;
        let code = rep.status().as_u16();
        let corps = rep.text().await.unwrap_or_default();
        let j: Value = serde_json::from_str(&corps).unwrap_or(Value::Null);
        if code == 200 {
            let texte = j["text"].as_str().unwrap_or("").trim().to_string();
            return Ok(json!({ "text": texte, "modele": modele }));
        }
        match code {
            401 | 403 => return Err(erreur("Clé Mistral refusée.", "definitif")),
            402 => return Err(erreur("Mistral : plus de crédit.", "pause")),
            429 => return Err(erreur("Mistral : quota atteint pour l'instant.", "pause")),
            _ => {}
        }
        let detail = j["message"].as_str().or(j["error"]["message"].as_str()).map(str::to_string).unwrap_or_else(|| corps.chars().take(200).collect());
        derniere = format!("Mistral ({modele}) : erreur {code} {}", detail.chars().take(200).collect::<String>());
        if code == 404 {
            continue; // modèle inconnu : le suivant
        }
        if code == 400 || code == 422 {
            return Err(erreur(derniere, if wav { "illisible" } else { "format" }));
        }
        break;
    }
    Err(erreur(derniere, "erreur"))
}

// ---------- Mises à jour automatiques ----------

/// Installeur de la nouvelle version, déjà téléchargé, prêt à lancer dès que PerfecType ne travaille pas.
static MAJ_PRETE: Mutex<Option<std::path::PathBuf>> = Mutex::new(None);
const RELEASES: &str = "https://api.github.com/repos/Shopatat/PerfecType/releases/latest";

fn version_num(v: &str) -> Vec<u64> {
    v.trim_start_matches("pc-v").trim_start_matches('v').split('.').map(|x| x.parse().unwrap_or(0)).collect()
}

/// Dernière release publique du dépôt (créée par appli-pc.yml sur main, tag pc-vX.Y.Z) : si elle est plus récente,
/// on télécharge son installeur dans le dossier temporaire. Pas de signature à gérer : téléchargement HTTPS depuis GitHub,
/// la même source que le premier installeur.
async fn chercher_maj(actuelle: &str) -> Result<Option<(String, std::path::PathBuf)>, String> {
    let client = reqwest::Client::builder().timeout(Duration::from_secs(120)).user_agent("PerfecType-PC").build().map_err(|e| e.to_string())?;
    let r: Value = client.get(RELEASES).header("Accept", "application/vnd.github+json").send().await.map_err(|e| e.to_string())?.json().await.map_err(|e| e.to_string())?;
    let tag = r["tag_name"].as_str().unwrap_or("");
    if !tag.starts_with("pc-v") || version_num(tag) <= version_num(actuelle) {
        return Ok(None);
    }
    let Some(exe) = r["assets"].as_array().into_iter().flatten().find(|a| a["name"].as_str().map_or(false, |n| n.ends_with("-setup.exe"))) else { return Ok(None) };
    let url = exe["browser_download_url"].as_str().ok_or("adresse manquante")?;
    let taille = exe["size"].as_u64().unwrap_or(0);
    let octets = client.get(url).send().await.map_err(|e| e.to_string())?.error_for_status().map_err(|e| e.to_string())?.bytes().await.map_err(|e| e.to_string())?;
    // Fichier complet et vrai exécutable Windows (commence par « MZ »)
    if octets.len() as u64 != taille || !octets.starts_with(b"MZ") {
        return Err("téléchargement incomplet".into());
    }
    let chemin = std::env::temp_dir().join(format!("PerfecType-maj-{}.exe", tag.trim_start_matches("pc-v")));
    std::fs::write(&chemin, &octets).map_err(|e| e.to_string())?;
    Ok(Some((tag.to_string(), chemin)))
}

/// 20 s après le lancement, puis toutes les 6 h. Une fois l'installeur prêt, on prévient la page,
/// qui lance l'installation quand aucune dictée n'est en cours.
fn surveiller_maj(app: AppHandle) {
    tauri::async_runtime::spawn(async move {
        let mut attente = Duration::from_secs(20);
        loop {
            let _ = tauri::async_runtime::spawn_blocking(move || std::thread::sleep(attente)).await;
            attente = Duration::from_secs(6 * 3600);
            if MAJ_PRETE.lock().unwrap().is_none() {
                if let Ok(Some((_, chemin))) = chercher_maj(&app.package_info().version.to_string()).await {
                    *MAJ_PRETE.lock().unwrap() = Some(chemin);
                }
            }
            if MAJ_PRETE.lock().unwrap().is_some() {
                let _ = app.emit_to("main", "maj", ());
            }
        }
    });
}

/// Lance l'installeur sans fenêtre (/S) en mode mise à jour, avec relance de PerfecType à la fin (/R),
/// comme le fait le module de mise à jour officiel de Tauri (mêmes arguments), puis ferme l'appli.
#[tauri::command]
fn installer_maj(app: AppHandle) -> Result<(), String> {
    let Some(chemin) = MAJ_PRETE.lock().unwrap().take() else { return Ok(()) };
    let mut args = vec!["/S".to_string(), "/R".to_string(), "/UPDATE".to_string(), "/ARGS".to_string()];
    args.extend(std::env::args().skip(1));
    // Fenêtre fermée : la nouvelle version se relance fermée aussi, sans passer par-dessus ce qu'on fait
    let cachee = app.get_webview_window("main").is_some_and(|w| !w.is_visible().unwrap_or(true));
    if cachee && !args.iter().any(|a| a == "--cache") {
        args.push("--cache".into());
    }
    std::process::Command::new(&chemin).args(&args).spawn().map_err(|e| e.to_string())?;
    app.exit(0);
    Ok(())
}

#[tauri::command]
fn version(app: AppHandle) -> String {
    app.package_info().version.to_string() // tauri.conf.json, le numéro que porte la release
}

/// Secondes sans clavier ni souris : une mise à jour attend une pause.
#[tauri::command]
fn inactif() -> u64 {
    #[cfg(windows)]
    unsafe {
        use windows::Win32::UI::Input::KeyboardAndMouse::{GetLastInputInfo, LASTINPUTINFO};
        let mut i = LASTINPUTINFO { cbSize: std::mem::size_of::<LASTINPUTINFO>() as u32, dwTime: 0 };
        if GetLastInputInfo(&mut i).as_bool() {
            return (windows::Win32::System::SystemInformation::GetTickCount().wrapping_sub(i.dwTime) / 1000) as u64;
        }
    }
    0
}

// ---------- Fenêtres ----------

#[tauri::command]
fn montrer(app: AppHandle) {
    montrer_fenetre(&app);
}

fn montrer_fenetre(app: &AppHandle) {
    if let Some(w) = app.get_webview_window("main") {
        let _ = w.unminimize();
        let _ = w.show();
        let _ = w.set_focus();
    }
}

fn creer_fenetres(app: &AppHandle, visible: bool) -> tauri::Result<()> {
    WebviewWindowBuilder::new(app, "main", WebviewUrl::App("index.html".into()))
        .title("PerfecType")
        .inner_size(460.0, 860.0)
        .min_inner_size(380.0, 600.0)
        .center()
        .visible(visible)
        .additional_browser_args(ARGS_WEBVIEW)
        .build()?;
    WebviewWindowBuilder::new(app, "pastille", WebviewUrl::App("pastille.html".into()))
        .title("PerfecType · écoute")
        .inner_size(PASTILLE_L, PASTILLE_H)
        .decorations(false)
        .transparent(true)
        .shadow(false)
        .resizable(false)
        .maximizable(false)
        .minimizable(false)
        .closable(false)
        .always_on_top(true)
        .skip_taskbar(true)
        .focusable(false)
        .focused(false)
        .visible(false)
        .additional_browser_args(ARGS_WEBVIEW)
        .build()?;
    Ok(())
}

/// Valeur de l'entrée de démarrage automatique (HKCU\Software\Microsoft\Windows\CurrentVersion\Run), si elle existe.
#[cfg(windows)]
fn entree_demarrage(nom: &str) -> Option<String> {
    use windows::core::{w, HSTRING};
    use windows::Win32::Foundation::ERROR_SUCCESS;
    use windows::Win32::System::Registry::{RegGetValueW, HKEY_CURRENT_USER, RRF_RT_REG_SZ};
    let cle = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Run");
    let valeur = HSTRING::from(nom);
    let mut taille: u32 = 0;
    unsafe {
        if RegGetValueW(HKEY_CURRENT_USER, cle, &valeur, RRF_RT_REG_SZ, None, None, Some(&mut taille)) != ERROR_SUCCESS || taille == 0 {
            return None;
        }
        let mut tampon = vec![0u16; (taille as usize).div_ceil(2) + 1];
        let mut octets = (tampon.len() * 2) as u32;
        if RegGetValueW(HKEY_CURRENT_USER, cle, &valeur, RRF_RT_REG_SZ, None, Some(tampon.as_mut_ptr().cast()), Some(&mut octets)) != ERROR_SUCCESS {
            return None;
        }
        let n = tampon.iter().position(|&c| c == 0).unwrap_or(tampon.len());
        Some(String::from_utf16_lossy(&tampon[..n]))
    }
}

pub fn run() {
    tauri::Builder::default()
        // Deuxième lancement (icône du menu Démarrer) : on montre la fenêtre déjà ouverte
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| montrer_fenetre(app)))
        .plugin(tauri_plugin_autostart::init(tauri_plugin_autostart::MacosLauncher::LaunchAgent, Some(vec!["--cache"])))
        // Micro : accordé sans fenêtre de demande (l'appli ne charge que ses propres pages)
        .on_permission_request(|_, kind| match kind {
            PermissionKind::Microphone | PermissionKind::ClipboardRead => PermissionResponse::Allow,
            _ => PermissionResponse::Default,
        })
        .invoke_handler(tauri::generate_handler![pastille, cacher_pastille, coller, selection, appli, transcrire_mistral, prechauffer_mistral, inactif, montrer, etat_raccourci, installer_maj, version])
        .setup(|app| {
            let h = app.handle().clone();
            // Lancé au démarrage de Windows (--cache) : rien à l'écran, juste l'icône près de l'horloge
            let cache = std::env::args().any(|a| a == "--cache");
            creer_fenetres(&h, !cache)?;

            /* Démarrage avec Windows, vérifié à chaque lancement (bug du 10/12 chez Fabien et Adeline) : réinstaller
               à la main par-dessus une ancienne version lance l'ancien désinstalleur de Tauri sans /UPDATE, et lui retire
               l'entrée « PerfecType » de HKCU\…\Run. L'ancienne marque « une seule fois » (fichier demarrage-auto, gardé
               avec les données) empêchait ensuite de la remettre. Coupé exprès dans le Gestionnaire des tâches › Démarrage :
               l'entrée reste là (seul StartupApproved change), donc on n'y touche pas. */
            #[cfg(windows)]
            {
                use tauri_plugin_autostart::ManagerExt;
                let exe = std::env::current_exe().map(|p| p.display().to_string()).unwrap_or_default();
                match entree_demarrage(&h.package_info().name) {
                    Some(v) if !exe.is_empty() && v.to_lowercase().contains(&exe.to_lowercase()) => {}
                    _ => { let _ = h.autolaunch().enable(); }
                }
            }

            let ouvrir = MenuItem::with_id(app, "ouvrir", "Ouvrir PerfecType", true, None::<&str>)?;
            let quitter = MenuItem::with_id(app, "quitter", "Quitter", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&ouvrir, &quitter])?;
            TrayIconBuilder::with_id("perfectype")
                .icon(app.default_window_icon().unwrap().clone())
                .tooltip("PerfecType · Ctrl + Win pour dicter")
                .menu(&menu)
                .show_menu_on_left_click(false)
                .on_menu_event(|app, e| match e.id.as_ref() {
                    "ouvrir" => montrer_fenetre(app),
                    "quitter" => app.exit(0),
                    _ => {}
                })
                .on_tray_icon_event(|tray, e| {
                    if let TrayIconEvent::Click { button: MouseButton::Left, button_state: MouseButtonState::Up, .. } = e {
                        montrer_fenetre(tray.app_handle());
                    }
                })
                .build(app)?;

            lancer_raccourci(h.clone());
            surveiller_maj(h);
            Ok(())
        })
        // Fermer la fenêtre la cache : PerfecType continue d'écouter le raccourci (Quitter depuis l'icône près de l'horloge)
        .on_window_event(|w, e| {
            if let WindowEvent::CloseRequested { api, .. } = e {
                if w.label() == "main" {
                    api.prevent_close();
                    let _ = w.hide();
                }
            }
        })
        .run(tauri::generate_context!())
        .expect("PerfecType n'a pas pu démarrer");
}
