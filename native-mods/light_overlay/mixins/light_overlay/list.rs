// The mod's row in Options > Mods.
fn light_overlay_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::light_overlay_glue::list(mods);
}
