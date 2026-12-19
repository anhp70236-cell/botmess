// A key: the Freecam key turns the flying camera on and off.
fn freecam_key(game: &mut crate::game::Game<'_>, key: &str, pressed: bool) {
    crate::game::freecam_glue::key(game, key, pressed);
}
