// frame_geometry::Game::hand_geometry HEAD (pinned): no first-person hands while flying.
fn freecam_hands(
    game: &crate::game::Game<'_>,
) -> core::ops::ControlFlow<(Vec<Vertex>, Vec<(u32, i32)>)> {
    if game.native_on(crate::game::freecam_glue::ID) && crate::game::freecam_glue::active() {
        core::ops::ControlFlow::Break((Vec::new(), Vec::new()))
    } else {
        core::ops::ControlFlow::Continue(())
    }
}
