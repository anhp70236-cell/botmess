// Hook helper: native_hud
fn light_overlay_hud(
    game: &mut crate::game::Game<'_>,
    batch: &mut horizon_client::hud::HudBatch,
    corners: &mut horizon_client::extras_hud::Corners,
) {
    crate::game::light_overlay_glue::hud(game, batch, corners);
}
