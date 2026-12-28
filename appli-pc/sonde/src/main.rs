// Même code que l'appli (src-tauri/src/lecture.rs), appelé tel quel.
#[path = "../../src-tauri/src/lecture.rs"]
#[allow(dead_code)]
mod lecture;

fn main() {
    // « minutage » : navigateur tout juste ouvert, au bout de combien de temps Windows sait répondre ?
    if std::env::args().any(|a| a == "minutage") {
        let debut = std::time::Instant::now();
        while debut.elapsed().as_millis() < 4000 {
            let (r, vu) = lecture::sonder();
            if r.is_some() {
                println!("  réponse au bout de {} ms : {r:?} ({vu})", debut.elapsed().as_millis());
                return;
            }
            std::thread::sleep(std::time::Duration::from_millis(50));
        }
        println!("  pas de réponse en 4 s");
        return;
    }
    // « appli » : la fonction de l'appli, réessais compris, sur un navigateur tout juste ouvert
    if std::env::args().any(|a| a == "appli") {
        let debut = std::time::Instant::now();
        println!("  lecture_seule() = {:?} en {} ms", lecture::lecture_seule(), debut.elapsed().as_millis());
        return;
    }
    // « champ » : juste après un Ctrl+V, le verdict de l'appli (sans_champ)
    if std::env::args().any(|a| a == "champ") {
        let debut = std::time::Instant::now();
        println!("{} ({} ms) {}", if lecture::sans_champ() { "SANS_CHAMP" } else { "CHAMP" }, debut.elapsed().as_millis(), lecture::sonder().1);
        return;
    }
    let titre = titre_devant();
    let (r, vu) = lecture::sonder();
    println!("fenêtre devant : {titre:?}\n  résultat : {r:?}\n  vu : {vu}");
}

#[cfg(windows)]
fn titre_devant() -> String {
    use windows::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowTextW};
    unsafe {
        let mut b = [0u16; 200];
        let n = GetWindowTextW(GetForegroundWindow(), &mut b);
        String::from_utf16_lossy(&b[..n as usize])
    }
}
#[cfg(not(windows))]
fn titre_devant() -> String {
    String::new()
}
