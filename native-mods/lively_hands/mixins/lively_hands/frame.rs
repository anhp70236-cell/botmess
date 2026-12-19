// Each frame: the hands' pose from how the player moves.
fn lively_hands_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::lively_hands_glue::frame(game, elapsed);
}
