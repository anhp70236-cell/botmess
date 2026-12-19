fn physics_level_load(game: &mut crate::game::Game<'_>, dimension: &str) {
    crate::game::physics_glue::level_load(game, dimension);
}
