// level_sounds::Game::play_client_player_sound HEAD (pinned): the player's own step, and
// its layers.
fn footsteps_step(game: &mut crate::game::Game<'_>, name: &str, volume: f32, pitch: f32) {
    crate::game::footsteps_glue::step(game, name, volume, pitch);
}
