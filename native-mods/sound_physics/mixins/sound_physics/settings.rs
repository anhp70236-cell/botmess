// The mod's page (Options > Mods > Sound Physics).
fn sound_physics_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::sound_physics_glue::page(game, mod_id, buttons);
}
