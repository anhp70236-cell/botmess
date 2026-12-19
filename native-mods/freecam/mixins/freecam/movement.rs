// The old movement hook (pinned): the movement keys fly the camera, the player stands.
fn freecam_movement(forward: &mut f32, strafe: &mut f32, jump: &mut bool, sneak: &mut bool) {
    crate::game::freecam_glue::movement(forward, strafe, jump, sneak);
}
