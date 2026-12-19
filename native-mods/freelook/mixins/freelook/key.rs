// A key: the Freelook key starts and ends the look.
fn freelook_key(game: &mut crate::game::Game<'_>, key: &str, pressed: bool) {
    crate::game::freelook_glue::key(game, key, pressed);
}
