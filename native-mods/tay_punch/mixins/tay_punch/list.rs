// Tay Punch: the mod's row.
fn tay_punch_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::tay_punch_glue::list(mods);
}
