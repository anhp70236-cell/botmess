// The mod's page (Options > Mods > Durability Notifier).
fn durability_notifier_settings(
    game: &mut crate::game::Game<'_>,
    mod_id: &str,
    buttons: &mut Vec<String>,
) {
    crate::game::durability_notifier_glue::page(game, mod_id, buttons);
}
