// Punchy PE: the extra pose of the first-person hands, which the game works out each frame
// (`crate::game::punchy_pe_glue`) and the hands' view space takes on here (`HandSway::to_world`).
// Translation in blocks (+x right, +y up, -z into the screen), then yaw, pitch and roll in
// degrees.
use std::sync::Mutex;

static POSE: Mutex<Option<[f32; 6]>> = Mutex::new(None);

/// The pose from now on; None leaves the hands as the game draws them.
pub fn set(pose: Option<[f32; 6]>) {
    *POSE.lock().unwrap_or_else(|e| e.into_inner()) = pose;
}

static ARM_LENGTH: Mutex<f32> = Mutex::new(1.0);

/// The bare arm's length from now on; 1.0 is the game's own.
pub fn set_arm_length(length: f32) {
    *ARM_LENGTH.lock().unwrap_or_else(|e| e.into_inner()) = length;
}

static HELD_ARM: Mutex<bool> = Mutex::new(false);

/// Có vẽ cánh tay dưới vật phẩm đang cầm hay không.
pub fn set_held_arm(on: bool) {
    *HELD_ARM.lock().unwrap_or_else(|e| e.into_inner()) = on;
}

static SHIELD_ATTACK: Mutex<bool> = Mutex::new(false);

pub fn set_shield_attack(on: bool) {
    *SHIELD_ATTACK.lock().unwrap_or_else(|e| e.into_inner()) = on;
}

pub fn shield_attack() -> bool {
    *SHIELD_ATTACK.lock().unwrap_or_else(|e| e.into_inner())
}

/// Tư thế cánh tay dưới vật phẩm: hạ thấp và lùi nhẹ để không che vật phẩm.
pub fn held(arm: glam::Mat4) -> Option<glam::Mat4> {
    let on = *HELD_ARM.lock().unwrap_or_else(|e| e.into_inner());
    on.then(|| glam::Mat4::from_translation(glam::Vec3::new(0.0, -0.08, 0.05)) * arm)
}

static PLACE: Mutex<[f32; 3]> = Mutex::new([0.0; 3]);

pub fn set_place(place: [f32; 3]) {
    *PLACE.lock().unwrap_or_else(|e| e.into_inner()) = place;
}

pub fn place(left: bool, to_world: glam::Mat4) -> glam::Mat4 {
    let [x, y, z] = *PLACE.lock().unwrap_or_else(|e| e.into_inner());
    let side = if left { -1.0 } else { 1.0 };
    to_world * glam::Mat4::from_translation(glam::Vec3::new(side * x, y, z))
}

/// The bare arm's pose with the arm stretched along its own length (its Y axis).
pub fn stretch(arm: glam::Mat4) -> glam::Mat4 {
    let length = *ARM_LENGTH.lock().unwrap_or_else(|e| e.into_inner());
    arm * glam::Mat4::from_scale(glam::Vec3::new(1.0, length, 1.0))
}

/// The hands' view space to world space with the pose put on.
pub fn apply(to_world: glam::Mat4) -> glam::Mat4 {
    let Some([x, y, z, pitch, yaw, roll]) = *POSE.lock().unwrap_or_else(|e| e.into_inner()) else {
        return to_world;
    };
    to_world
        * glam::Mat4::from_translation(glam::Vec3::new(x, y, z))
        * glam::Mat4::from_rotation_y(yaw.to_radians())
        * glam::Mat4::from_rotation_x(pitch.to_radians())
        * glam::Mat4::from_rotation_z(roll.to_radians())
}
