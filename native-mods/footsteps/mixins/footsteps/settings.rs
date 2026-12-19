// The mod's page (Options > Mods > Footsteps).
fn footsteps_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::footsteps_glue::page(game, mod_id, buttons);
}
