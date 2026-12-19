// A click on the mod's page.
fn durability_notifier_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::durability_notifier_glue::page_click(game, mod_id, button);
}
