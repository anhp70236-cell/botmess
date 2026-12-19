// The mod's page (Options > Mods > Freecam).
fn freecam_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::freecam_glue::page(game, mod_id, buttons);
}
