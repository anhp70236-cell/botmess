fn orbital_page_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::orbital_glue::page_click(game, mod_id, button);
}
