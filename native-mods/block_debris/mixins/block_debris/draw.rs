// The frame's moving blocks: the pieces, moved on to now and drawn.
fn block_debris_draw(
    game: &crate::game::Game<'_>,
    camera: glam::DVec3,
    out: &mut Vec<horizon_client::mesher::Vertex>,
) {
    crate::game::block_debris_glue::draw(game, camera, out);
}
