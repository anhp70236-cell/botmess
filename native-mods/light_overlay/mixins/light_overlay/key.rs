// A key press: the Light Overlay key hides and shows the readout.
fn light_overlay_key(game: &mut crate::game::Game<'_>, key: &str, pressed: bool) {
    crate::game::light_overlay_glue::key(game, key, pressed);
}
