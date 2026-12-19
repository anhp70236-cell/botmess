// Each frame of the window: its on/off, for single player's server thread.
fn vein_miner_frame(game: &mut crate::game::Game<'_>) {
    crate::game::vein_miner_glue::frame(game);
}
