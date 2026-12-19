// A key press: the left button's state and the Auto Tool key.
fn auto_tool_key(game: &mut crate::game::Game<'_>, key: &str, pressed: bool) {
    crate::game::auto_tool_glue::key(game, key, pressed);
}
