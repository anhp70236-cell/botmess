// first_person::HandSway::to_world RETURN (pinned): the hands' view space with Lively
// Hands' pose of this frame put on.
fn lively_hands_to_world(value: glam::Mat4) -> glam::Mat4 {
    crate::first_person::lively_hands::apply(value)
}
