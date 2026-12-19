// The mod's page (Options > Mods > Death Coordinates).
fn death_coords_settings(
    game: &mut crate::game::Game<'_>,
    mod_id: &str,
    buttons: &mut Vec<String>,
) {
    crate::game::death_coords_glue::page(game, mod_id, buttons);
}
