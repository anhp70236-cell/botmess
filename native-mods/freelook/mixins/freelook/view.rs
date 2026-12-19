// perspective::Game::camera_view HEAD (pinned): the camera turned to the look.
fn freelook_view(
    game: &mut crate::game::Game<'_>,
    partial: f32,
) -> core::ops::ControlFlow<Option<(glam::DVec3, f32, f32)>> {
    match crate::game::freelook_glue::view(game, partial) {
        Some(view) => core::ops::ControlFlow::Break(view),
        None => core::ops::ControlFlow::Continue(()),
    }
}
