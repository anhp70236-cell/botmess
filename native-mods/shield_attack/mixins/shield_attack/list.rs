// The mod's row in Options > Mods.
fn shield_attack_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::shield_attack_glue::list(mods);
}
