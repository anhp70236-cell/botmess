// Tay Punch: a click on the mod's page.
fn tay_punch_click(game: &mut crate::game::Game<'_>, mod_id: &str, button: usize) {
    crate::game::tay_punch_glue::page_click(game, mod_id, button);
}
