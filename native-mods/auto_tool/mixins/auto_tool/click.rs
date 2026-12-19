// A click on the mod's page.
fn auto_tool_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::auto_tool_glue::page_click(game, mod_id, button);
}
