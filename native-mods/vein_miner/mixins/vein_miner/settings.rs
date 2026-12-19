// The mod's page (Options > Mods > Vein Miner).
fn vein_miner_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::vein_miner_glue::page(game, mod_id, buttons);
}
