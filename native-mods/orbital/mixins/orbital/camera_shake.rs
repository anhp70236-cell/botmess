fn orbital_camera_shake(game: &crate::game::Game<'_>, partial: f32, shake: &mut mod_api::Shake) {
    crate::game::orbital_glue::camera_shake(game, partial, shake);
}
