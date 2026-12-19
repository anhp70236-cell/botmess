// Freelook in the game: hold the Freelook key (Left Alt unless changed in Controls, or a
// touch button bound to it) and the mouse or a finger looks around the player while they
// keep walking the way they faced, as Perspective Mod and Freelook do. Let go and the view
// eases back behind the player.
//
// While it looks, the turn moves the look instead of the player (`turn_player`), and the
// frame is drawn from the player's camera turned to the look (`camera_view`, asked again
// with the look in place of the player's yaw and pitch).
use super::Game;
use glam::DVec3;
use horizon_client::camera::CameraType;
use horizon_client::mod_api::NativeMod;
use std::cell::Cell;
use std::sync::Mutex;
use std::time::Duration;

pub(super) const ID: &str = "freelook";
const NAME: &str = "Freelook";
const VERSION: &str = "1.0.0";
pub(super) const KEY: &str = "look";
pub(super) const DEFAULT_KEY: &str = "key.keyboard.left.alt";

// ---- settings -----------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) struct Settings {
    pub enabled: bool,
    /// A press turns it on and the next off, instead of holding the key.
    pub toggle: bool,
    /// 0: from behind the player (third person), 1: from the view as it is.
    pub view: u8,
    /// The view eases back to the player's when it ends.
    pub ease_back: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self { enabled: true, toggle: false, view: 0, ease_back: true }
    }
}

static SETTINGS: Mutex<Option<Settings>> = Mutex::new(None);

fn flag(game: &Game<'_>, key: &str, default: bool) -> bool {
    game.native_setting(ID, key).map_or(default, |v| v.trim() != "false")
}

pub(super) fn settings(game: &Game<'_>) -> Settings {
    let mut kept = SETTINGS.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(s) = *kept {
        return s;
    }
    let d = Settings::default();
    let s = Settings {
        enabled: flag(game, "enabled", d.enabled),
        toggle: flag(game, "toggle", d.toggle),
        view: game
            .native_setting(ID, "view")
            .and_then(|v| v.trim().parse::<u8>().ok())
            .filter(|v| *v <= 1)
            .unwrap_or(d.view),
        ease_back: flag(game, "ease_back", d.ease_back),
    };
    *kept = Some(s);
    s
}

fn store(game: &mut Game<'_>, s: Settings) {
    *SETTINGS.lock().unwrap_or_else(|e| e.into_inner()) = Some(s);
    let b = |v: bool| if v { "true" } else { "false" };
    game.native_set_setting(ID, "enabled", b(s.enabled));
    game.native_set_setting(ID, "toggle", b(s.toggle));
    game.native_set_setting(ID, "view", &s.view.to_string());
    game.native_set_setting(ID, "ease_back", b(s.ease_back));
    if !s.enabled {
        release(game, false);
    }
}

fn vietnamese() -> bool {
    horizon_client::lang::code().to_ascii_lowercase().starts_with("vi")
}

// ---- the look -----------------------------------------------------------------------

#[derive(Clone, Copy)]
struct Look {
    yaw: f32,
    pitch: f32,
    /// Let go: easing back to the player's view.
    returning: bool,
    /// The camera this put on, and the one it was before.
    camera: Option<(CameraType, CameraType)>,
}

static LOOK: Mutex<Option<Look>> = Mutex::new(None);

thread_local! {
    /// Set while the game is asked for the camera with the look in place.
    static ASKING: Cell<bool> = const { Cell::new(false) };
}

fn look() -> std::sync::MutexGuard<'static, Option<Look>> {
    LOOK.lock().unwrap_or_else(|e| e.into_inner())
}

fn wrap(d: f32) -> f32 {
    let d = d.rem_euclid(360.0);
    if d >= 180.0 { d - 360.0 } else { d }
}

fn start(game: &mut Game<'_>) {
    if game.player.is_none() || game.studio.flying() {
        return;
    }
    let s = settings(game);
    let mut camera = None;
    if s.view == 0 && game.camera_type.is_first_person() {
        let before = game.camera_type;
        game.apply_camera_type(CameraType::ThirdPersonBack);
        camera = Some((CameraType::ThirdPersonBack, before));
    }
    // Still easing back from the last look: it goes on from there.
    let (yaw, pitch) = match *look() {
        Some(l) => (l.yaw, l.pitch),
        None => (game.yaw, game.pitch),
    };
    let camera = match *look() {
        Some(l) if l.camera.is_some() => l.camera,
        _ => camera,
    };
    *look() = Some(Look { yaw, pitch, returning: false, camera });
}

/// Ends the look: eased back, or at once.
fn release(game: &mut Game<'_>, ease: bool) {
    let mut kept = look();
    let Some(l) = kept.as_mut() else {
        return;
    };
    if ease {
        l.returning = true;
        return;
    }
    let camera = l.camera;
    *kept = None;
    drop(kept);
    if let Some((put, before)) = camera
        && game.camera_type == put
    {
        game.apply_camera_type(before);
    }
}

/// `camera_view`: the player's camera turned to the look, while it looks.
pub(super) fn view(game: &mut Game<'_>, partial: f32) -> Option<Option<(DVec3, f32, f32)>> {
    if ASKING.get() || !game.native_on(ID) || game.studio.flying() {
        return None;
    }
    let (yaw, pitch) = look().as_ref().map(|l| (l.yaw, l.pitch))?;
    let kept = (game.yaw, game.pitch);
    game.yaw = yaw;
    game.pitch = pitch;
    ASKING.set(true);
    let view = game.camera_view(partial);
    ASKING.set(false);
    (game.yaw, game.pitch) = kept;
    Some(view)
}

/// `turn_player`: the mouse turns the look, not the player. True when it took the turn.
pub(super) fn turn(xo: f64, yo: f64) -> bool {
    let mut kept = look();
    let Some(l) = kept.as_mut().filter(|l| !l.returning) else {
        return false;
    };
    l.yaw += (xo * 0.15) as f32;
    l.pitch = (l.pitch + (yo * 0.15) as f32).clamp(-90.0, 90.0);
    true
}

/// Each frame: the eased return, and a screen over the world lets a held look go.
pub(super) fn frame(game: &mut Game<'_>, elapsed: Duration) {
    if look().is_none() {
        return;
    }
    let s = settings(game);
    if game.player.is_none() || !s.enabled || !game.native_on(ID) || game.studio.flying() {
        release(game, false);
        return;
    }
    if !s.toggle && !game.native_playing() {
        release(game, s.ease_back);
    }
    let (yaw, pitch) = (game.yaw, game.pitch);
    let done = {
        let mut kept = look();
        let Some(l) = kept.as_mut() else {
            return;
        };
        if !l.returning {
            return;
        }
        let t = 1.0 - (-elapsed.as_secs_f32() / 0.08).exp();
        let dyaw = wrap(yaw - l.yaw);
        let dpitch = pitch - l.pitch;
        l.yaw += dyaw * t;
        l.pitch += dpitch * t;
        dyaw.abs() < 0.5 && dpitch.abs() < 0.5
    };
    if done {
        release(game, false);
    }
}

/// A key: the Freelook key, while playing.
pub(super) fn key(game: &mut Game<'_>, key: &str, pressed: bool) {
    if !game.native_on(ID) {
        return;
    }
    let s = settings(game);
    if !s.enabled || key != game.native_mod_key(ID, KEY, DEFAULT_KEY) {
        return;
    }
    let now = look().as_ref().map(|l| l.returning);
    match (pressed, now, s.toggle) {
        // Held: down looks, up lets go.
        (true, None | Some(true), false) if game.native_playing() => start(game),
        (false, Some(false), false) => release(game, s.ease_back),
        // Toggled: each press.
        (true, None | Some(true), true) if game.native_playing() => start(game),
        (true, Some(false), true) => release(game, s.ease_back),
        _ => {}
    }
}

// ---- the mod's row and page ---------------------------------------------------------

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    let vi = vietnamese();
    let description = if vi {
        "Nhìn tự do: giữ phím Freelook (mặc định Alt trái, hoặc gán một nút cảm ứng) rồi dùng \
         chuột hoặc ngón tay để nhìn quanh nhân vật trong khi nhân vật vẫn đi theo hướng cũ. \
         Thả phím là góc nhìn trở về sau lưng nhân vật."
    } else {
        "Look around freely: hold the Freelook key (Left Alt by default, or a touch button \
         bound to it) and the mouse or a finger looks around the player while they keep \
         walking the way they faced. Let go and the view eases back behind them."
    };
    let label = if vi { "Nhìn tự do" } else { "Freelook" };
    mods.push(NativeMod {
        id: ID.into(),
        title: format!("{NAME} {VERSION}"),
        description: description.into(),
        keys: vec![[KEY.into(), label.into(), DEFAULT_KEY.into()]],
    });
}

pub(super) fn page(game: &Game<'_>, mod_id: &str, labels: &mut Vec<String>) {
    if mod_id != ID {
        return;
    }
    let s = settings(game);
    let vi = vietnamese();
    let (on, off) = if vi { ("BẬT", "TẮT") } else { ("ON", "OFF") };
    if vi {
        labels.push(format!("Freelook: {}", if s.enabled { on } else { off }));
        labels.push(format!("Phím: {}", if s.toggle { "Bấm để bật/tắt" } else { "Giữ" }));
        labels.push(format!(
            "Góc nhìn: {}",
            if s.view == 0 { "Sau lưng (ngôi thứ ba)" } else { "Giữ nguyên" }
        ));
        labels.push(format!("Trở về mượt: {}", if s.ease_back { on } else { off }));
    } else {
        labels.push(format!("Freelook: {}", if s.enabled { on } else { off }));
        labels.push(format!("Key: {}", if s.toggle { "Toggle" } else { "Hold" }));
        labels.push(format!(
            "View: {}",
            if s.view == 0 { "Behind (third person)" } else { "As it is" }
        ));
        labels.push(format!("Ease back: {}", if s.ease_back { on } else { off }));
    }
}

pub(super) fn page_click(game: &mut Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    let mut s = settings(game);
    match button {
        0 => s.enabled = !s.enabled,
        1 => s.toggle = !s.toggle,
        2 => s.view = (s.view + 1) % 2,
        3 => s.ease_back = !s.ease_back,
        _ => return,
    }
    store(game, s);
}
