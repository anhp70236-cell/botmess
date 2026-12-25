// Before remote::Game::remote_handle_input: attack clicks made while the shield is raised.
fn shield_attack_attack(game: &mut crate::game::Game<'_>) {
    crate::game::shield_attack_glue::before_input(game);
}
