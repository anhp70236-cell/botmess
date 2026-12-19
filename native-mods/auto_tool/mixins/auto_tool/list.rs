// The mod's row in Options > Mods.
fn auto_tool_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::auto_tool_glue::list(mods);
}
