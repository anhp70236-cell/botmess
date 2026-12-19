fn orbital_screen_scrolled(
    game: &crate::game::Game<'_>,
    screen: &mod_api::ScreenView<'_>,
    scroll: [f64; 2],
    canceled: &mut bool,
) {
    crate::game::orbital_glue::screen_scrolled(game, screen, scroll, canceled);
}
