// Hook helper: native_hud
fn death_coords_hud(
    game: &mut crate::game::Game<'_>,
    batch: &mut horizon_client::hud::HudBatch,
    corners: &mut horizon_client::extras_hud::Corners,
) {
    crate::game::death_coords_glue::hud(game, batch, corners);
}
