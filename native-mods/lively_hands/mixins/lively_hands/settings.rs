// The mod's page (Options > Mods > Lively Hands).
fn lively_hands_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::lively_hands_glue::page(game, mod_id, buttons);
}
