// perspective::Game::turn_player HEAD (pinned): the mouse turns the flying camera.
fn freecam_turn(xo: f64, yo: f64) -> core::ops::ControlFlow<()> {
    if crate::game::freecam_glue::turn(xo, yo) {
        core::ops::ControlFlow::Break(())
    } else {
        core::ops::ControlFlow::Continue(())
    }
}
