fn orbital_screen_char_typed(
    game: &crate::game::Game<'_>,
    screen: &mod_api::ScreenView<'_>,
    c: char,
    canceled: &mut bool,
) {
    crate::game::orbital_glue::screen_char_typed(game, screen, c, canceled);
}
