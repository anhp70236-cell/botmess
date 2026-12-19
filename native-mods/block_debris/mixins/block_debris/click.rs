// A click on the mod's page.
fn block_debris_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::block_debris_glue::page_click(game, mod_id, button);
}
