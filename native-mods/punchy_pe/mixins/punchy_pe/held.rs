// first_person::held_arm_pose RETURN: cánh tay dưới vật phẩm đang cầm, theo công tắc của
// Punchy PE.
fn punchy_pe_held(value: Option<glam::Mat4>, arm: glam::Mat4) -> Option<glam::Mat4> {
    crate::first_person::punchy_pe::held(arm).or(value)
}
