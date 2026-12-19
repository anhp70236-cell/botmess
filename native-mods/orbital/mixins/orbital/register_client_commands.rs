fn orbital_register_client_commands(
    game: &mut crate::game::Game<'_>,
    commands: &mut Vec<mod_api::Command>,
) {
    crate::game::orbital_glue::register_client_commands(game, commands);
}
