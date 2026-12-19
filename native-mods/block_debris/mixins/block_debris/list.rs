// The mod's row in Options > Mods.
fn block_debris_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::block_debris_glue::list(mods);
}
