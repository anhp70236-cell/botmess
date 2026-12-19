// Each frame: the camera flies on.
fn freecam_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::freecam_glue::frame(game, elapsed);
}
