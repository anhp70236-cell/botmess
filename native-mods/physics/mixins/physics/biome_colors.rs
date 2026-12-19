fn physics_biome_colors(
    game: &crate::game::Game<'_>,
    biome: &str,
    colors: &mut horizon_client::biome::BiomeColors,
) {
    let _ = biome;
    crate::game::physics_glue::biome_colors(game, colors);
}
