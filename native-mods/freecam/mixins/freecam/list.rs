// The mod's row in Options > Mods.
fn freecam_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::freecam_glue::list(mods);
}
