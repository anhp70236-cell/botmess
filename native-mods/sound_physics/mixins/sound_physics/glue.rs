// Sound Physics in the game: once a frame, the world between the listener and every
// positional sound the mixer is playing, and the space around the listener, measured
// and handed to the mixer (horizon_client::audio::sound_physics), with the mod's row
// and page in Options > Mods.
//
// Occlusion: a sound's straight path to the listener is walked block by block (three
// rays, a little apart, so a corner does not hide it), adding each block's absorption
// by what it is made of: wool and snow swallow sound, stone stops it, glass and leaves
// hardly do. The direct path is turned down and low-passed by it.
// Reverb: rays cast all around the listener find how enclosed the space is, how big,
// and how hard its walls: a stone cave rings long, a wool room hardly at all, the open
// sky not at all. Under water everything is dull and quiet.
// Distant echo: rays sent out level and a little up all around find the far walls, cliffs
// and hillsides (from 9 to 128 blocks off). Grouped by how far they are, they become the
// mixer's echo taps: the time sound takes there and back, the way to them and how strong
// (how much rock there is, how hard, and how open the space between). Two walls facing
// each other, as in a ravine, send the echo back and forth.
//
// Inspired by Sound Physics Remastered (henkelmax, sonicether); written anew here.
use super::Game;
use glam::DVec3;
use horizon_client::audio::sound_physics as sp;
use horizon_client::blocks::{Fluid, StateFacts};
use horizon_client::mod_api::NativeMod;
use std::cell::RefCell;
use std::collections::HashMap;
use std::sync::Mutex;

pub(super) const ID: &str = "sound_physics";
const NAME: &str = "Sound Physics";
const VERSION: &str = "1.1.0";

/// Sounds farther than this are left as they are: distance has all but silenced them.
const RANGE: f64 = 64.0;
/// The most sounds measured in a frame (the nearest).
const MAX_SOURCES: usize = 40;
/// How far the room rays look.
const ROOM_RANGE: f64 = 28.0;
/// How far the echo rays look, and the nearest wall that echoes (nearer is the room's).
const ECHO_RANGE: f64 = 128.0;
const ECHO_NEAR: f64 = 9.0;
/// The echo taps' distance bands, in blocks.
const ECHO_BANDS: [f64; 5] = [9.0, 22.0, 42.0, 75.0, 129.0];
/// Blocks per second.
const SOUND_SPEED: f64 = 343.0;

// ---- settings -----------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) struct Settings {
    pub enabled: bool,
    /// Occlusion: 0 light, 1 normal, 2 strong.
    pub strength: u8,
    /// Reverb: 0 off, 1 low, 2 normal, 3 high.
    pub reverb: u8,
    /// Distant echo: 0 off, 1 low, 2 normal, 3 high.
    pub echo: u8,
}

impl Default for Settings {
    fn default() -> Self {
        Self { enabled: true, strength: 1, reverb: 2, echo: 2 }
    }
}

static SETTINGS: Mutex<Option<Settings>> = Mutex::new(None);

fn read_level(game: &Game<'_>, key: &str, default: u8, max: u8) -> u8 {
    game.native_setting(ID, key)
        .and_then(|v| v.trim().parse::<u8>().ok())
        .filter(|v| *v <= max)
        .unwrap_or(default)
}

pub(super) fn settings(game: &Game<'_>) -> Settings {
    let mut kept = SETTINGS.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(s) = *kept {
        return s;
    }
    let d = Settings::default();
    let s = Settings {
        enabled: game.native_setting(ID, "enabled").map_or(d.enabled, |v| v.trim() != "false"),
        strength: read_level(game, "strength", d.strength, 2),
        reverb: read_level(game, "reverb", d.reverb, 3),
        echo: read_level(game, "echo", d.echo, 3),
    };
    *kept = Some(s);
    s
}

fn store(game: &Game<'_>, s: Settings) {
    *SETTINGS.lock().unwrap_or_else(|e| e.into_inner()) = Some(s);
    game.native_set_setting(ID, "enabled", if s.enabled { "true" } else { "false" });
    game.native_set_setting(ID, "strength", &s.strength.to_string());
    game.native_set_setting(ID, "reverb", &s.reverb.to_string());
    game.native_set_setting(ID, "echo", &s.echo.to_string());
}

fn vietnamese() -> bool {
    horizon_client::lang::code().to_ascii_lowercase().starts_with("vi")
}

// ---- the mod's row and page ---------------------------------------------------------

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    let description = if vietnamese() {
        "Âm thanh thật: tiếng bị khối chặn sẽ nhỏ và đục đi (len hút âm, đá chặn, kính gần \
         như không), hang động và phòng đá vang dội, vách núi và hẻm vực xa dội lại tiếng \
         vọng, dưới nước mọi thứ nghe ù đi. Bật cùng Footsteps để nghe bước chân vọng lại."
    } else {
        "Realistic sound: sounds behind blocks are quieter and muffled (wool absorbs, stone \
         blocks, glass barely does), caves and stone rooms ring, far cliffs and ravines send \
         back a distant echo, and under water everything is dull. Pair it with Footsteps."
    };
    mods.push(NativeMod {
        id: ID.into(),
        title: format!("{NAME} {VERSION}"),
        description: description.into(),
        keys: Vec::new(),
    });
}

pub(super) fn page(game: &Game<'_>, mod_id: &str, labels: &mut Vec<String>) {
    if mod_id != ID {
        return;
    }
    let s = settings(game);
    let vi = vietnamese();
    let (on, off) = if vi { ("BẬT", "TẮT") } else { ("ON", "OFF") };
    let strength = if vi { ["Nhẹ", "Vừa", "Mạnh"] } else { ["Light", "Normal", "Strong"] };
    let reverb = if vi { ["Tắt", "Ít", "Vừa", "Nhiều"] } else { ["Off", "Low", "Normal", "High"] };
    let names = if vi {
        ["Vật lý âm thanh", "Che chắn âm", "Tiếng vang", "Tiếng vọng xa"]
    } else {
        ["Sound Physics", "Occlusion", "Reverb", "Distant echo"]
    };
    labels.push(format!("{}: {}", names[0], if s.enabled { on } else { off }));
    labels.push(format!("{}: {}", names[1], strength[usize::from(s.strength.min(2))]));
    labels.push(format!("{}: {}", names[2], reverb[usize::from(s.reverb.min(3))]));
    labels.push(format!("{}: {}", names[3], reverb[usize::from(s.echo.min(3))]));
}

pub(super) fn page_click(game: &Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    let mut s = settings(game);
    match button {
        0 => s.enabled = !s.enabled,
        1 => s.strength = (s.strength + 1) % 3,
        2 => s.reverb = (s.reverb + 1) % 4,
        3 => s.echo = (s.echo + 1) % 4,
        _ => return,
    }
    store(game, s);
}

// ---- materials ----------------------------------------------------------------------

/// A block's `(absorption, reflectivity)`: how much of a sound one block of it stops,
/// and how much it gives back to a room.
fn material(f: &StateFacts) -> (f32, f32) {
    let name: &str = &f.name;
    let name = name.strip_prefix("minecraft:").unwrap_or(name);
    let has = |k: &str| name.contains(k);
    if !f.full_collision {
        if f.fluid != Fluid::None {
            return (0.45, 0.25);
        }
        if has("door") {
            return (0.6, 0.5);
        }
        if has("glass_pane") || has("bars") || has("leaves") {
            return (0.1, 0.3);
        }
        if f.can_occlude {
            // Slabs, stairs and the like: part of a block.
            return (0.5, 0.6);
        }
        return (0.0, 0.0);
    }
    if has("wool") || has("carpet") {
        (1.5, 0.08)
    } else if has("glass") {
        (0.12, 0.7)
    } else if has("leaves") {
        (0.2, 0.25)
    } else if has("snow") || has("sponge") || has("moss") || has("hay") || has("honey") || has("slime") {
        (1.1, 0.15)
    } else if has("ice") {
        (0.6, 0.9)
    } else if has("planks")
        || has("log")
        || has("wood")
        || has("stem")
        || has("hyphae")
        || has("bamboo")
        || has("bookshelf")
    {
        (0.8, 0.55)
    } else if !has("sandstone")
        && (has("dirt")
            || has("grass_block")
            || has("sand")
            || has("gravel")
            || has("mud")
            || has("clay")
            || has("podzol")
            || has("mycelium")
            || has("soul_soil")
            || has("farmland"))
    {
        (0.9, 0.35)
    } else {
        // Stone, deepslate, bricks, ores, concrete, metal: hard and loud.
        (1.0, 0.9)
    }
}

thread_local! {
    /// Each block state's material, worked out once.
    static MATERIALS: RefCell<HashMap<u32, (f32, f32)>> = RefCell::new(HashMap::new());
    /// The frame's sounds and targets, kept between frames.
    static SCRATCH: RefCell<(Vec<(u64, [f32; 3])>, Vec<(u64, [f32; 3], [f32; 3])>)> =
        const { RefCell::new((Vec::new(), Vec::new())) };
    /// The room as last measured, and frames since.
    static ROOM: RefCell<([f32; 3], u32)> = const { RefCell::new(([0.8, 0.4, 0.0], u32::MAX)) };
    /// The echo as last measured (taps and feedback), and frames since.
    static ECHO: RefCell<(Vec<[f32; 4]>, f32, u32)> = const { RefCell::new((Vec::new(), 0.0, u32::MAX)) };
}

fn block_material(game: &Game<'_>, x: i32, y: i32, z: i32) -> (f32, f32) {
    let state = game.world.block(x, y, z);
    MATERIALS.with(|m| {
        let mut m = m.borrow_mut();
        if m.len() > 200_000 {
            m.clear();
        }
        *m.entry(state.0).or_insert_with(|| material(game.res.facts().get(state)))
    })
}

fn cell(p: DVec3) -> [i32; 3] {
    [p.x.floor() as i32, p.y.floor() as i32, p.z.floor() as i32]
}

/// Walks the blocks from `from` to `to` (neither end's own block counted), calling `each`
/// with every block passed and how far along it is; stops when `each` says so.
fn walk(from: DVec3, to: DVec3, mut each: impl FnMut([i32; 3], f64) -> bool) {
    let d = to - from;
    let len = d.length();
    if len < 1e-6 {
        return;
    }
    let dir = d / len;
    let mut at = cell(from);
    let end = cell(to);
    let mut step = [0i32; 3];
    let mut t_max = [f64::INFINITY; 3];
    let mut t_delta = [f64::INFINITY; 3];
    for i in 0..3 {
        if dir[i] > 0.0 {
            step[i] = 1;
            t_max[i] = (f64::from(at[i]) + 1.0 - from[i]) / dir[i];
            t_delta[i] = 1.0 / dir[i];
        } else if dir[i] < 0.0 {
            step[i] = -1;
            t_max[i] = (f64::from(at[i]) - from[i]) / dir[i];
            t_delta[i] = -1.0 / dir[i];
        }
    }
    for _ in 0..512 {
        let i = if t_max[0] < t_max[1] {
            if t_max[0] < t_max[2] { 0 } else { 2 }
        } else if t_max[1] < t_max[2] {
            1
        } else {
            2
        };
        let t = t_max[i];
        if t >= len {
            return;
        }
        at[i] += step[i];
        t_max[i] += t_delta[i];
        if at == end {
            return;
        }
        if !each(at, t) {
            return;
        }
    }
}

/// The absorption along the path from `from` to `to`.
fn path_occlusion(game: &Game<'_>, from: DVec3, to: DVec3) -> f32 {
    let mut total = 0.0;
    walk(from, to, |[x, y, z], _| {
        total += block_material(game, x, y, z).0;
        total < 12.0
    });
    total
}

/// A sound's absorption: the straight path, and two beside it, so an edge or a corner in
/// the way does not stop it all.
fn occlusion(game: &Game<'_>, listener: DVec3, source: DVec3) -> f32 {
    let main = path_occlusion(game, listener, source);
    if main <= 0.0 {
        return 0.0;
    }
    let dir = (source - listener).normalize_or_zero();
    let side = dir.cross(DVec3::Y).try_normalize().unwrap_or(DVec3::X);
    let up = side.cross(dir).try_normalize().unwrap_or(DVec3::Y);
    let a = path_occlusion(game, listener, source + up * 0.45);
    let b = path_occlusion(game, listener, source + side * 0.45);
    let c = path_occlusion(game, listener, source - side * 0.45);
    let least = main.min(a).min(b).min(c);
    least * 0.6 + main * 0.4
}

/// Rays all around the listener: `[feedback, damping, wetness 0..1]` of the space.
fn measure_room(game: &Game<'_>, listener: DVec3) -> [f32; 3] {
    let mut rays = 0u32;
    let mut hits = 0u32;
    let mut distance = 0.0f64;
    let mut reflect = 0.0f32;
    for dx in -1i32..=1 {
        for dy in -1i32..=1 {
            for dz in -1i32..=1 {
                if dx == 0 && dy == 0 && dz == 0 {
                    continue;
                }
                rays += 1;
                let dir = DVec3::new(f64::from(dx), f64::from(dy), f64::from(dz)).normalize();
                let mut hit = None;
                walk(listener, listener + dir * ROOM_RANGE, |[x, y, z], t| {
                    let (absorb, refl) = block_material(game, x, y, z);
                    if absorb >= 0.5 {
                        hit = Some((t, refl));
                        return false;
                    }
                    true
                });
                if let Some((t, refl)) = hit {
                    hits += 1;
                    distance += t;
                    reflect += refl;
                }
            }
        }
    }
    if hits == 0 {
        return [0.7, 0.5, 0.0];
    }
    let enclosed = hits as f32 / rays as f32;
    let reflect = reflect / hits as f32;
    let size = ((distance / f64::from(hits)) / 18.0).clamp(0.0, 1.0) as f32;
    let feedback = ((0.62 + 0.3 * size) * (0.78 + 0.22 * reflect)).clamp(0.5, 0.93);
    let damp = 0.15 + 0.6 * (1.0 - reflect);
    // The open sky gives nothing back: only a space mostly closed in rings.
    let wet = (((enclosed - 0.3) / 0.7).max(0.0)).powf(1.2) * (0.35 + 0.65 * reflect);
    [feedback, damp, wet]
}

/// Rays out level and a little up all around: the far walls as echo taps
/// `[delay s, x, z, strength]`, nearest band first, and the feedback for walls facing each
/// other. `open` is how open the space around the listener is (0 closed in, 1 open sky).
fn measure_echo(game: &Game<'_>, listener: DVec3, open: f32) -> (Vec<[f32; 4]>, f32) {
    const AZIMUTHS: usize = 16;
    const ELEVATIONS: [f64; 3] = [2.0, 10.0, 24.0];
    // Per azimuth: the strength, distance and way of its wall.
    let mut walls = [(0.0f32, 0.0f64, 0.0f64, 0.0f64); AZIMUTHS];
    for (i, wall) in walls.iter_mut().enumerate() {
        let a = i as f64 / AZIMUTHS as f64 * std::f64::consts::TAU;
        let (x, z) = (a.cos(), a.sin());
        let mut hits = 0u32;
        let mut distance = 0.0f64;
        let mut reflect = 0.0f32;
        for elevation in ELEVATIONS {
            let e = elevation.to_radians();
            let dir = DVec3::new(x * e.cos(), e.sin(), z * e.cos());
            let mut hit = None;
            walk(listener, listener + dir * ECHO_RANGE, |[bx, by, bz], t| {
                let (absorb, refl) = block_material(game, bx, by, bz);
                if absorb >= 0.5 {
                    hit = Some((t, refl));
                    return false;
                }
                true
            });
            // A wall close by is the room's: no far echo past it.
            if let Some((t, refl)) = hit
                && t >= ECHO_NEAR
            {
                hits += 1;
                distance += t;
                reflect += refl;
            }
        }
        if hits == 0 {
            continue;
        }
        let d = distance / f64::from(hits);
        let cover = hits as f32 / ELEVATIONS.len() as f32;
        let reflect = reflect / hits as f32;
        let strength = cover.powf(0.6) * reflect / (1.0 + d as f32 / 70.0);
        *wall = (strength, d, x, z);
    }
    // Walls on opposite sides keep the echo going.
    let facing = (0..AZIMUTHS / 2)
        .map(|i| walls[i].0.min(walls[i + AZIMUTHS / 2].0))
        .sum::<f32>()
        / (AZIMUTHS / 2) as f32;
    let feedback = (0.12 + 0.3 * facing.min(1.0) * open) * f32::from(u8::from(facing > 0.05));
    let mut taps = Vec::new();
    for band in ECHO_BANDS.windows(2) {
        let (mut sum, mut d, mut x, mut z) = (0.0f32, 0.0f64, 0.0f64, 0.0f64);
        for &(strength, wd, wx, wz) in &walls {
            if strength > 0.0 && wd >= band[0] && wd < band[1] {
                sum += strength;
                d += wd * f64::from(strength);
                x += wx * f64::from(strength);
                z += wz * f64::from(strength);
            }
        }
        if sum <= 0.0 {
            continue;
        }
        let d = d / f64::from(sum);
        let way = glam::DVec2::new(x, z).try_normalize().unwrap_or(glam::DVec2::ZERO);
        let gain = (sum / 6.0).min(1.0) * open;
        if gain > 0.01 {
            taps.push([(2.0 * d / SOUND_SPEED) as f32, way.x as f32, way.y as f32, gain]);
        }
    }
    (taps, feedback)
}

/// Each frame: the mixer's sounds measured against the world.
pub(super) fn frame(game: &mut Game<'_>) {
    let s = settings(game);
    let on = s.enabled && game.native_on(ID);
    sp::set_enabled(on);
    if !on {
        return;
    }
    let game: &Game<'_> = game;
    SCRATCH.with(|scratch| {
        let mut scratch = scratch.borrow_mut();
        let (sources, targets) = &mut *scratch;
        let l = sp::snapshot(sources);
        let listener = DVec3::new(l[0], l[1], l[2]);

        // The room, every few frames.
        let room = ROOM.with(|room| {
            let mut room = room.borrow_mut();
            if room.1 >= 8 {
                room.0 = measure_room(game, listener);
                room.1 = 0;
            } else {
                room.1 += 1;
            }
            room.0
        });

        let [x, y, z] = cell(listener);
        let underwater = game.res.facts().get(game.world.block(x, y, z)).fluid == Fluid::Water;
        let strength = [0.6f32, 1.0, 1.6][usize::from(s.strength.min(2))];
        let level = [0.0f32, 0.6, 1.0, 1.5][usize::from(s.reverb.min(3))];

        sources.sort_by(|a, b| {
            let da = DVec3::new(f64::from(a.1[0]), f64::from(a.1[1]), f64::from(a.1[2])).distance_squared(listener);
            let db = DVec3::new(f64::from(b.1[0]), f64::from(b.1[1]), f64::from(b.1[2])).distance_squared(listener);
            da.total_cmp(&db)
        });
        targets.clear();
        for &(id, at) in sources.iter().take(MAX_SOURCES) {
            let source = DVec3::new(f64::from(at[0]), f64::from(at[1]), f64::from(at[2]));
            let distance = source.distance(listener);
            if distance > RANGE {
                continue;
            }
            let occluded = occlusion(game, listener, source);
            let mut gain = (-occluded * 0.85 * strength).exp().max(0.04);
            let mut cutoff = (20_000.0 * gain * gain).clamp(300.0, 20_000.0);
            // Air takes the highs of far sounds a little.
            cutoff = cutoff.min(20_000.0 * (1.0 - (distance as f32 / 96.0).min(0.6)));
            let mut send = (room[2] * (0.6 + 0.7 * (1.0 - gain))).clamp(0.0, 1.0);
            if underwater {
                gain *= 0.5;
                cutoff = cutoff.min(450.0);
                send *= 0.4;
            }
            targets.push((id, at, [gain, cutoff, send]));
        }
        sp::publish(targets, [room[0], room[1], level]);

        // The distant echo, every 15 frames; none under water.
        let echo_level = [0.0f32, 0.55, 1.0, 1.6][usize::from(s.echo.min(3))] * 0.55;
        ECHO.with(|echo| {
            let mut echo = echo.borrow_mut();
            if echo_level <= 0.0 || underwater {
                echo.0.clear();
                echo.1 = 0.0;
                echo.2 = u32::MAX;
            } else if echo.2 >= 15 {
                // Closed in (a cave, a room) the reverb takes over: the echo is of open spaces.
                let open = (1.0 - room[2] * 1.4).clamp(0.0, 1.0);
                let (taps, feedback) = measure_echo(game, listener, open);
                echo.0 = taps;
                echo.1 = feedback;
                echo.2 = 0;
            } else {
                echo.2 += 1;
            }
            let taps: Vec<[f32; 4]> = echo
                .0
                .iter()
                .map(|&[delay, x, z, gain]| [delay, x, z, gain * echo_level])
                .collect();
            sp::publish_echo(&taps, echo.1);
        });
    });
}
