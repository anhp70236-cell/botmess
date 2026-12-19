// Each frame: the toes and clinks that waited their moment, and the landing.
fn footsteps_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::footsteps_glue::frame(game, elapsed);
}
