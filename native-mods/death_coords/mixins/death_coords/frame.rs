// Each frame.
fn death_coords_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::death_coords_glue::frame(game, elapsed);
}
