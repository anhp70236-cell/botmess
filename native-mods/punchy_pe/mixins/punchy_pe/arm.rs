// first_person::player_arm_pose RETURN: the bare first-person arm at the length set on Punchy
// PE's page.
fn punchy_pe_arm(value: glam::Mat4) -> glam::Mat4 {
    crate::first_person::punchy_pe::stretch(value)
}
