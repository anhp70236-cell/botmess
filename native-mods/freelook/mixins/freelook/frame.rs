// Each frame: the eased return of the look.
fn freelook_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::freelook_glue::frame(game, elapsed);
}
