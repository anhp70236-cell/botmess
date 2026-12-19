// A click on the mod's page.
fn freecam_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::freecam_glue::page_click(game, mod_id, button);
}
