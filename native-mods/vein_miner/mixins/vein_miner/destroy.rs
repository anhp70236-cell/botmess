// A player breaks a block (the destroy hook, once the game allowed it): its vein too.
fn vein_miner_destroy(
    game: &mut crate::game::Game<'_>,
    pos: [i32; 3],
    state: horizon_world::registry::BlockStateId,
    canceled: &mut bool,
) {
    crate::game::vein_miner_glue::destroy(game, pos, state, canceled);
}
