// The mod's page (Options > Mods > Block Debris).
fn block_debris_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::block_debris_glue::page(game, mod_id, buttons);
}
