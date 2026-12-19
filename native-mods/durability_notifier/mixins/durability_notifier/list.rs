// The mod's row in Options > Mods.
fn durability_notifier_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::durability_notifier_glue::list(mods);
}
