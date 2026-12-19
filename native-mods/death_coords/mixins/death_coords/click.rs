// A click on the mod's page.
fn death_coords_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::death_coords_glue::page_click(game, mod_id, button);
}
