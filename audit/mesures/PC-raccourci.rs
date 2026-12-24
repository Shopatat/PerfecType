mod essai_perfectype {
    use super::*;
    use crate::platform::state::swallow_modifier_event;
    use crate::types::{Key, Modifiers};
    // Rejoue l'ordre du crochet Windows (platform/windows/listener.rs, keyboard_hook_proc)
    struct C { cur: Modifiers, avales: Modifiers, m: ManagerState, h: Hotkey }
    impl C {
        fn touche(&mut self, nom: &str, md: Modifiers, bas: bool) {
            let avant = self.cur;
            if bas { self.cur |= md } else { self.cur &= !md }
            let change = self.cur != avant;
            let complete = bas && change && self.h.modifiers.matches(self.cur);
            let bloque = swallow_modifier_event(&mut self.avales, md, bas, complete);
            let ev = if change { self.m.process_event(&KeyEvent { modifiers: self.cur, key: None, is_key_down: bas, changed_modifier: Some(md) }) } else { vec![] };
            println!("  {nom:28} vu par l'appli : {:5} evenement PerfecType : {:?}", !bloque, ev.iter().map(|e| e.state).collect::<Vec<_>>());
        }
        fn lettre(&mut self) {
            let bloque = self.h.modifiers.matches(self.cur) && self.h.key == Some(Key::C);
            println!("  {:28} vu par l'appli : {:5}", "C (injecte)", !bloque);
        }
    }
    #[test]
    fn rejoue() {
        let (ctrl, win) = (Modifiers::CTRL_LEFT, Modifiers::CMD_LEFT);
        for (titre, a, na, b, nb) in [("Ctrl puis Win, Ctrl lache en premier", ctrl, "Ctrl", win, "Win"), ("Win puis Ctrl, Win lache en premier", win, "Win", ctrl, "Ctrl")] {
            println!("{titre}");
            let h: Hotkey = "Ctrl+Super".parse().unwrap();
            let mut c = C { cur: Modifiers::empty(), avales: Modifiers::empty(), m: ManagerState::new(), h };
            c.m.hotkeys.insert(HotkeyId(0), h);
            c.touche(&format!("{na} appuye"), a, true); c.touche(&format!("{nb} appuye"), b, true);
            c.touche(&format!("{na} relache"), a, false);
            println!("  -- {nb} encore tenu > 50 ms : capturer_selection envoie Ctrl+C");
            c.touche("Ctrl appuye (injecte)", ctrl, true); c.lettre(); c.touche("Ctrl relache (injecte)", ctrl, false);
            c.touche(&format!("{nb} relache"), b, false);
        }
        println!("Raccourci Windows Ctrl+Win+Fleche (changer de bureau)");
        let h: Hotkey = "Ctrl+Super".parse().unwrap();
        let mut c = C { cur: Modifiers::empty(), avales: Modifiers::empty(), m: ManagerState::new(), h };
        c.m.hotkeys.insert(HotkeyId(0), h);
        c.touche("Ctrl appuye", ctrl, true); c.touche("Win appuye", win, true);
        let e = c.m.process_event(&KeyEvent { modifiers: c.cur, key: Some(Key::RightArrow), is_key_down: true, changed_modifier: None });
        println!("  Fleche                       evenement {:?}", e.len());
        c.touche("Win relache", win, false); c.touche("Ctrl relache", ctrl, false);
    }
}
