// The mod's row in Options > Mods.
fn sound_physics_list(mods: &mut Vec<crate::game::native_hooks::NativeMod>) {
    crate::game::sound_physics_glue::list(mods);
}
