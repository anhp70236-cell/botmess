// first_person::player_arm_scale RETURN
fn tay_punch_arm(value: glam::Mat4) -> glam::Mat4 {
    crate::first_person::tay_punch::stretch(value)
}
