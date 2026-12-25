// A click on the mod's page.
fn shield_attack_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::shield_attack_glue::page_click(game, mod_id, button);
}
