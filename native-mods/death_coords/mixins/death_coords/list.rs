// The mod's row in Options > Mods.
fn death_coords_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::death_coords_glue::list(mods);
}
