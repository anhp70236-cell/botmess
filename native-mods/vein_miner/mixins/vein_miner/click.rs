// A click on the mod's page.
fn vein_miner_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::vein_miner_glue::page_click(game, mod_id, button);
}
