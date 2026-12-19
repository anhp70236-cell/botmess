// The mod's page (Options > Mods > Light Overlay).
fn light_overlay_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::light_overlay_glue::page(game, mod_id, buttons);
}
