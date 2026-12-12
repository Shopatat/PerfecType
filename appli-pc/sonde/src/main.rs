// Même code que l'appli (src-tauri/src/lecture.rs), appelé tel quel.
#[path = "../../src-tauri/src/lecture.rs"]
#[allow(dead_code)]
mod lecture;

fn main() {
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
