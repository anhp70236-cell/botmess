// Tay Punch: each frame.
fn tay_punch_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    let _ = elapsed;
    crate::game::tay_punch_glue::frame(game);
}
