fn orbital_screen_mouse_down(
    game: &crate::game::Game<'_>,
    screen: &mod_api::ScreenView<'_>,
    button: i32,
    canceled: &mut bool,
) {
    crate::game::orbital_glue::screen_mouse_down(game, screen, button, canceled);
}
