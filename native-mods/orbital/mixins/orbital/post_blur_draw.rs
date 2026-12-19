fn orbital_post_blur_draw(game: &crate::game::Game<'_>, batch: &mut horizon_client::hud::HudBatch) {
    crate::game::orbital_glue::post_blur_draw(game, batch);
}
