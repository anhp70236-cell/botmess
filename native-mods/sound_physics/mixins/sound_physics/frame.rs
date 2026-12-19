// Each frame: the mixer's sounds measured against the world around the listener.
fn sound_physics_frame(game: &mut crate::game::Game<'_>) {
    crate::game::sound_physics_glue::frame(game);
}
