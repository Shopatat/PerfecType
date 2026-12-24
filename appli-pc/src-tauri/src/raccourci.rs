// Le geste Ctrl + Win, sans rien de Windows ici : des touches et l'heure en entrée, des actions en sortie (testé tout seul).
//
// Depuis la 0.3.5 on ne cache plus aucune touche à Windows (avant, handy-keys avalait la deuxième) : cachée, elle passait pour
// lâchée, et le Ctrl+C de la Demande devenait un « c » qui remplaçait la sélection ; Ctrl + Win + flèche n'arrivait plus entière.
// Pour que Windows n'ouvre pas le menu Démarrer au relâchement, une touche neutre est envoyée dès que Ctrl + Win est complet
// (procédé d'AutoHotkey).

/// Durée d'appui au-delà de laquelle le raccourci ouvre une Demande (même valeur que DUREE_APPUI_LONG dans js/app.js).
pub const APPUI_LONG: u64 = 650;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Action {
    /// Touche neutre, pendant que Win est encore tenue.
    Neutre,
    /// Ctrl + Win enfoncés : allumer le micro, ou arrêter s'il écoute.
    Appui,
    /// Lâchés avant 0,65 s : dicter.
    Court,
    /// Tenus : Demande.
    Long,
    /// Lâchés après une Demande : lire la sélection.
    Relache,
    /// Une autre touche est venue après « Long » (Ctrl + Win + flèche…) : c'était un raccourci de Windows.
    Annule,
}

#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub struct Tenues {
    pub ctrl: bool,
    pub win: bool,
    pub autre: bool, // Maj ou Alt
}

#[derive(Default)]
pub struct Geste {
    depuis: Option<u64>,
    long: bool,
    gache: bool,
}

impl Geste {
    /// Ctrl, Win, Maj ou Alt vient de changer. `bas` : enfoncée. `simulee` : c'est nous qui tapons (Ctrl+V…).
    pub fn modificateur(&mut self, t: Tenues, bas: bool, simulee: bool, ms: u64) -> Vec<Action> {
        if self.depuis.is_some() {
            if !(t.ctrl && t.win) {
                let (long, gache) = (self.long, self.gache);
                *self = Geste::default();
                return if gache { vec![] } else if long { vec![Action::Relache] } else { vec![Action::Court] };
            }
            return if t.autre { self.gacher() } else { vec![] };
        }
        if bas && !simulee && t.ctrl && t.win && !t.autre {
            *self = Geste { depuis: Some(ms), long: false, gache: false };
            return vec![Action::Neutre, Action::Appui];
        }
        vec![]
    }

    /// Une touche ordinaire est enfoncée (pas la souris).
    pub fn touche(&mut self, simulee: bool) -> Vec<Action> {
        if self.depuis.is_some() && !simulee { self.gacher() } else { vec![] }
    }

    fn gacher(&mut self) -> Vec<Action> {
        if std::mem::replace(&mut self.gache, true) || !self.long { vec![] } else { vec![Action::Annule] }
    }

    /// À appeler régulièrement pendant l'appui.
    pub fn temps(&mut self, ms: u64) -> Vec<Action> {
        match self.depuis {
            Some(d) if !self.long && !self.gache && ms.saturating_sub(d) >= APPUI_LONG => {
                self.long = true;
                vec![Action::Long]
            }
            _ => vec![],
        }
    }

    pub fn en_cours(&self) -> bool {
        self.depuis.is_some()
    }
}

#[cfg(test)]
mod tests {
    use super::{Action::*, *};
    const RIEN: Tenues = Tenues { ctrl: false, win: false, autre: false };
    const CTRL: Tenues = Tenues { ctrl: true, win: false, autre: false };
    const WIN: Tenues = Tenues { ctrl: false, win: true, autre: false };
    const DEUX: Tenues = Tenues { ctrl: true, win: true, autre: false };
    const TROIS: Tenues = Tenues { ctrl: true, win: true, autre: true };

    #[test]
    fn court_dans_les_quatre_ordres() {
        for un in [CTRL, WIN] {
            for reste in [CTRL, WIN] {
                let mut g = Geste::default();
                assert_eq!(g.modificateur(un, true, false, 0), vec![]);
                assert_eq!(g.modificateur(DEUX, true, false, 20), vec![Neutre, Appui]);
                assert_eq!(g.temps(200), vec![]);
                assert_eq!(g.modificateur(reste, false, false, 210), vec![Court]);
                assert_eq!(g.modificateur(RIEN, false, false, 260), vec![]);
                assert!(!g.en_cours());
            }
        }
    }
    #[test]
    fn long_puis_relache_une_seule_fois() {
        let mut g = Geste::default();
        g.modificateur(DEUX, true, false, 0);
        assert_eq!(g.temps(649), vec![]);
        assert_eq!(g.temps(650), vec![Long]);
        assert_eq!(g.temps(900), vec![]);
        assert_eq!(g.modificateur(WIN, false, false, 1000), vec![Relache]);
        // Le Ctrl du Ctrl+C simulé, Win pas encore lâchée : surtout pas un nouvel appui
        assert_eq!(g.modificateur(DEUX, true, true, 1010), vec![]);
        assert_eq!(g.modificateur(WIN, false, true, 1030), vec![]);
    }
    #[test]
    fn raccourcis_de_windows() {
        // Ctrl + Win + flèche : ni dictée ni Demande
        let mut g = Geste::default();
        g.modificateur(DEUX, true, false, 0);
        assert_eq!(g.touche(false), vec![]);
        assert_eq!(g.temps(2000), vec![]);
        assert_eq!(g.modificateur(CTRL, false, false, 2100), vec![]);
        // Flèche venue tard, la Demande était partie : on l'annule, une fois
        g.modificateur(DEUX, true, false, 3000);
        assert_eq!(g.temps(3700), vec![Long]);
        assert_eq!(g.touche(false), vec![Annule]);
        assert_eq!(g.touche(false), vec![]);
        assert_eq!(g.modificateur(CTRL, false, false, 3900), vec![]);
        // Avec Maj ou Alt : jamais, même en lâchant Maj d'abord
        assert_eq!(g.modificateur(TROIS, true, false, 5000), vec![]);
        assert_eq!(g.modificateur(DEUX, false, false, 5100), vec![]);
        assert!(!g.en_cours());
    }
}
