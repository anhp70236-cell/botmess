// The mod's page (Options > Mods > Auto Tool).
fn auto_tool_settings(game: &mut crate::game::Game<'_>, mod_id: &str, buttons: &mut Vec<String>) {
    crate::game::auto_tool_glue::page(game, mod_id, buttons);
}
