// A block broke: its pieces start where its particles do.
fn block_debris_spawn(game: &crate::game::Game<'_>, pos: [i32; 3], state: horizon_world::registry::BlockStateId) {
    crate::game::block_debris_glue::spawn(game, pos, state);
}
