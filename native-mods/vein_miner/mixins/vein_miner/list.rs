// The mod's row in Options > Mods.
fn vein_miner_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::vein_miner_glue::list(mods);
}
