// The mod's page (Options > Mods > Freelook).
fn freelook_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::freelook_glue::page(game, mod_id, buttons);
}
