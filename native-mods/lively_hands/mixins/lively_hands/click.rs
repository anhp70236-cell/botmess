// A click on the mod's page.
fn lively_hands_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::lively_hands_glue::page_click(game, mod_id, button);
}
