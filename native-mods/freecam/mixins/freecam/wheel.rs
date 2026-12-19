// The wheel while flying: the camera's speed, kept from the hotbar.
fn freecam_wheel(steps: f32, claimed: &mut bool) {
    if crate::game::freecam_glue::wheel(steps) {
        *claimed = true;
    }
}
