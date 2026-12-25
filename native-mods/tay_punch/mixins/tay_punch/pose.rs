// Tay Punch: what the game works out each frame and the hands take on when drawn.
use glam::{Mat4, Vec3};
use std::sync::Mutex;

#[derive(Clone, Copy)]
pub struct Pose {
    pub length: f32,
    pub size: f32,
    pub held_arm: bool,
    /// The punch now: 0 at rest, 1 at full reach.
    pub punch: f32,
}

const REST: Pose = Pose { length: 1.0, size: 1.0, held_arm: false, punch: 0.0 };

static POSE: Mutex<Pose> = Mutex::new(REST);

pub fn set(pose: Option<Pose>) {
    *POSE.lock().unwrap_or_else(|e| e.into_inner()) = pose.unwrap_or(REST);
}

fn get() -> Pose {
    *POSE.lock().unwrap_or_else(|e| e.into_inner())
}

/// The arm longer (from the shoulder, at the model's origin) and thicker (about its own axis).
pub fn stretch(arm: Mat4) -> Mat4 {
    let p = get();
    // Which arm this is: the one whose resting pose is nearer.
    let near = |left| {
        crate::first_person::player_arm_pose(left, 0.0, 0.0)
            .w_axis
            .distance_squared(arm.w_axis)
    };
    // The arm's own axis is 6 model pixels to the side of the origin.
    let x = if near(true) < near(false) { 6.0 } else { -6.0 } / 16.0;
    let axis = Vec3::new(x, 0.0, 0.0);
    arm * Mat4::from_translation(axis)
        * Mat4::from_scale(Vec3::new(p.size, p.length, p.size))
        * Mat4::from_translation(-axis)
}

/// The arm under a held item, when switched on.
pub fn held(arm: Mat4) -> Option<Mat4> {
    get()
        .held_arm
        .then(|| Mat4::from_translation(Vec3::new(0.0, -0.08, 0.05)) * arm)
}

/// The hands pushed into the screen by the punch.
pub fn apply(to_world: Mat4) -> Mat4 {
    let k = get().punch;
    to_world
        * Mat4::from_translation(Vec3::new(0.0, 0.02 * k, -0.14 * k))
        * Mat4::from_rotation_x((-8.0 * k).to_radians())
}
