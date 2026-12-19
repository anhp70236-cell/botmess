// A click on the mod's page.
fn freelook_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::freelook_glue::page_click(game, mod_id, button);
}
