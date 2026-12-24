// first_person::attack_while_blocking RETURN: theo công tắc "Chém khi giơ khiên" của Punchy PE.
fn punchy_pe_shield(value: bool) -> bool {
    value || crate::first_person::punchy_pe::shield_attack()
}
