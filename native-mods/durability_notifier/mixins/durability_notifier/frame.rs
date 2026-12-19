// Each frame.
fn durability_notifier_frame(game: &mut crate::game::Game<'_>, elapsed: std::time::Duration) {
    crate::game::durability_notifier_glue::frame(game, elapsed);
}
