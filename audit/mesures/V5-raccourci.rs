// V5 : rejoue le crochet clavier de handy-keys 0.3.6 + l'attente de capturer_selection (lib.rs:288-310).
// À ajouter à la fin de src/manager.rs d'une copie de handy-keys 0.3.6, puis `cargo test v5 -- --nocapture`.
// « bloque = true » : aujourd'hui (HotkeyManager::new_with_blocking). « false » : KeyboardListener::new() + touche neutre 0xE8.
#[cfg(test)]
mod v5 {
    use super::*;
    use crate::platform::state::{stale_modifiers, swallow_modifier_event};
    use crate::types::{Key, Modifiers};
    const CTRL: Modifiers = Modifiers::CTRL_LEFT;
    const WIN: Modifiers = Modifiers::CMD_LEFT;
    struct Pc { cur: Modifiers, avales: Modifiers, os: Modifiers, m: ManagerState, h: Hotkey, bloque: bool, vu: Vec<String>, ev: Vec<&'static str> }
    impl Pc {
        fn new(bloque: bool) -> Self {
            let h: Hotkey = "Ctrl+Super".parse().unwrap();
            let mut m = ManagerState::new(); m.hotkeys.insert(HotkeyId(0), h);
            Pc { cur: Modifiers::empty(), avales: Modifiers::empty(), os: Modifiers::empty(), m, h, bloque, vu: vec![], ev: vec![] }
        }
        fn emettre(&mut self, k: Option<Key>, bas: bool, ch: Option<Modifiers>) {
            for e in self.m.process_event(&KeyEvent { modifiers: self.cur, key: k, is_key_down: bas, changed_modifier: ch }) {
                self.ev.push(if e.state == HotkeyState::Pressed { "Pressed" } else { "Released" });
            }
        }
        fn modif(&mut self, md: Modifiers, bas: bool) {
            let avant = self.cur;
            if bas { self.cur |= md } else { self.cur &= !md }
            let change = self.cur != avant;
            let complete = self.bloque && bas && change && self.h.modifiers.matches(self.cur);
            let bloque = swallow_modifier_event(&mut self.avales, md, bas, complete);
            if change { self.emettre(None, bas, Some(md)); }
            if !bloque { if bas { self.os |= md } else { self.os &= !md } }
        }
        // touche ordinaire : réconciliation puis passage ; note ce que l'appli reçoit
        fn touche(&mut self, k: Key, nom: &str) {
            let vrais = self.os | self.avales;
            self.cur &= !stale_modifiers(self.cur, vrais);
            self.emettre(Some(k), true, None);
            let c = if self.os.intersects(Modifiers::CTRL) { "Ctrl+" } else { "" };
            let w = if self.os.intersects(Modifiers::CMD) { "Win+" } else { "" };
            self.vu.push(format!("{c}{w}{nom}"));
        }
    }
    fn demande(bloque: bool, p1: Modifiers, p2: Modifiers, l1: Modifiers, l2: Modifiers, ecart: u32) -> (Vec<String>, Vec<&'static str>) {
        let mut pc = Pc::new(bloque);
        pc.modif(p1, true); pc.modif(p2, true); pc.modif(l1, false);
        // t = 0 au premier relâchement ; détection ~10 ms ; boucle de 10 ms ; puis 40 ms + ~5 ms (presse-papiers, enigo)
        let (mut t, mut lache2) = (10, false);
        let mut avance = |pc: &mut Pc, t: u32| if !lache2 && t >= ecart { pc.modif(l2, false); lache2 = true; };
        avance(&mut pc, t);
        while t < 2000 && !pc.os.is_empty() { t += 10; avance(&mut pc, t); }
        t += 45; avance(&mut pc, t);
        pc.modif(CTRL, true); t += 20; avance(&mut pc, t);
        pc.touche(Key::C, "C"); t += 20; avance(&mut pc, t);
        pc.modif(CTRL, false); avance(&mut pc, 100000);
        (pc.vu, pc.ev)
    }
    #[test]
    fn v5() {
        for bloque in [true, false] {
            println!("== {}", if bloque { "AUJOURD'HUI" } else { "PROPOSÉ : écoute sans blocage" });
            for (n, a, b, c, d) in [("Ctrl,Win ; lâche Ctrl d'abord", CTRL, WIN, CTRL, WIN), ("Ctrl,Win ; lâche Win d'abord ", CTRL, WIN, WIN, CTRL),
                                    ("Win,Ctrl ; lâche Win d'abord ", WIN, CTRL, WIN, CTRL), ("Win,Ctrl ; lâche Ctrl d'abord", WIN, CTRL, CTRL, WIN)] {
                for e in [0, 30, 60, 120, 400] { println!("{n} écart {e:3} ms → appli reçoit {:?}  événements {:?}", demande(bloque, a, b, c, d, e).0, demande(bloque, a, b, c, d, e).1); }
            }
            for (n, a, b) in [("Ctrl puis Win", CTRL, WIN), ("Win puis Ctrl", WIN, CTRL)] {
                let mut pc = Pc::new(bloque); pc.modif(a, true); pc.modif(b, true); pc.touche(Key::RightArrow, "→ (ou D, F4, Entrée)"); pc.modif(b, false); pc.modif(a, false);
                println!("{n} + touche → Windows reçoit {:?}, événements {:?}", pc.vu, pc.ev);
            }
        }
    }
}
