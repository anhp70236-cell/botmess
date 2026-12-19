// A click on the mod's page.
fn sound_physics_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::sound_physics_glue::page_click(game, mod_id, button);
}
