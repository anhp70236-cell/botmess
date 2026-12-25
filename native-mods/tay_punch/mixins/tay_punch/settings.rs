// Tay Punch: the mod's page (Options > Mods > Tay Punch).
fn tay_punch_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::tay_punch_glue::page(game, mod_id, buttons);
}
