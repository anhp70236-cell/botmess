// perspective::Game::turn_player HEAD (pinned): the mouse turns the look.
fn freelook_turn(xo: f64, yo: f64) -> core::ops::ControlFlow<()> {
    if crate::game::freelook_glue::turn(xo, yo) {
        core::ops::ControlFlow::Break(())
    } else {
        core::ops::ControlFlow::Continue(())
    }
}
