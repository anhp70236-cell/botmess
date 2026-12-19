// The mod's row in Options > Mods.
fn footsteps_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::footsteps_glue::list(mods);
}
