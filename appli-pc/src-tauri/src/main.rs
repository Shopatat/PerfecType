// Pas de console noire derrière l'appli sous Windows
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    perfectype_pc_lib::run()
}
