// perspective::Game::camera_view HEAD (pinned): the flying camera, while it flies.
fn freecam_view(
    game: &mut crate::game::Game<'_>,
) -> core::ops::ControlFlow<Option<(glam::DVec3, f32, f32)>> {
    match crate::game::freecam_glue::view(game) {
        Some(view) => core::ops::ControlFlow::Break(Some(view)),
        None => core::ops::ControlFlow::Continue(()),
    }
}
