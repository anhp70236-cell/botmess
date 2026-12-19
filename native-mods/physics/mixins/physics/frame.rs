fn physics_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::physics_glue::frame(game, elapsed);
}
