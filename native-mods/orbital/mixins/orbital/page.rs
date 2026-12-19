fn orbital_page(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::orbital_glue::page(game, mod_id, buttons);
}
