// The mod's page (Options > Mods > Shield Attack).
fn shield_attack_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::shield_attack_glue::page(game, mod_id, buttons);
}
