fn orbital_hud_panel(
    game: &mut crate::game::Game<'_>,
    batch: &mut horizon_client::hud::HudBatch,
    corners: &mut horizon_client::extras_hud::Corners,
) {
    crate::game::orbital_glue::hud_panel(game, batch, corners);
}
