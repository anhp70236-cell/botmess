fn orbital_screen_render_post(
    game: &crate::game::Game<'_>,
    draw: &mut horizon_client::hud::HudBatch,
    screen: &mod_api::ScreenView<'_>,
) {
    crate::game::orbital_glue::screen_render_post(game, draw, screen);
}
