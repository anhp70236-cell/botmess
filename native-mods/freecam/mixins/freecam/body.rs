// perspective::Game::own_body_in_view HEAD (pinned): the body left behind shows.
fn freecam_body(game: &crate::game::Game<'_>) -> core::ops::ControlFlow<bool> {
    if game.native_on(crate::game::freecam_glue::ID) && crate::game::freecam_glue::active() {
        core::ops::ControlFlow::Break(true)
    } else {
        core::ops::ControlFlow::Continue(())
    }
}
