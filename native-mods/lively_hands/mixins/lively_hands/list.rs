// The mod's row in Options > Mods.
fn lively_hands_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::lively_hands_glue::list(mods);
}
