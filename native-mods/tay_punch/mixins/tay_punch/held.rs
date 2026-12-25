// first_person::held_arm_pose RETURN
fn tay_punch_held(value: Option<glam::Mat4>, arm: glam::Mat4) -> Option<glam::Mat4> {
    crate::first_person::tay_punch::held(arm).or(value)
}
