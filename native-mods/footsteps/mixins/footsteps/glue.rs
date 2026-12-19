// Footsteps in the game, in the spirit of Presence Footsteps: each of the player's steps is
// a heel and a toe on the block walked on, harder when sprinting and soft when sneaking;
// armour clinks with the steps (leather creaks, chain jingles, iron and diamond clank);
// grass, flowers and leaves rustle as they are walked through; wading splashes, wet feet
// squelch for a while after the water; and a jump or a short drop lands with a thud.
//
// It listens where the game plays the player's own step (`play_client_player_sound`, which
// single player's window plays as well, since it joins its own server) and lays the extra
// sounds over it, some a moment later (`frame`). With Sound Physics on they go through its
// walls, rooms and echoes like every other sound.
use super::Game;
use horizon_client::blocks::Fluid;
use horizon_client::mod_api::NativeMod;
use std::sync::{Mutex, MutexGuard};
use std::time::Duration;

pub(super) const ID: &str = "footsteps";
const NAME: &str = "Footsteps";
const VERSION: &str = "1.0.0";

/// The most sounds waiting at once.
const MAX_LATER: usize = 32;

// ---- settings -----------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) struct Settings {
    pub enabled: bool,
    /// 0 quiet, 1 normal, 2 loud.
    pub volume: u8,
    pub armor: bool,
    pub landing: bool,
    /// Plants, wading and wet feet.
    pub nature: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self { enabled: true, volume: 1, armor: true, landing: true, nature: true }
    }
}

impl Settings {
    fn gain(self) -> f32 {
        [0.6, 1.0, 1.5][usize::from(self.volume.min(2))]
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
        volume: game
            .native_setting(ID, "volume")
            .and_then(|v| v.trim().parse::<u8>().ok())
            .filter(|v| *v <= 2)
            .unwrap_or(d.volume),
        armor: flag(game, "armor", d.armor),
        landing: flag(game, "landing", d.landing),
        nature: flag(game, "nature", d.nature),
    };
    *kept = Some(s);
    s
}

fn store(game: &Game<'_>, s: Settings) {
    *SETTINGS.lock().unwrap_or_else(|e| e.into_inner()) = Some(s);
    let b = |v: bool| if v { "true" } else { "false" };
    game.native_set_setting(ID, "enabled", b(s.enabled));
    game.native_set_setting(ID, "volume", &s.volume.to_string());
    game.native_set_setting(ID, "armor", b(s.armor));
    game.native_set_setting(ID, "landing", b(s.landing));
    game.native_set_setting(ID, "nature", b(s.nature));
}

fn vietnamese() -> bool {
    horizon_client::lang::code().to_ascii_lowercase().starts_with("vi")
}

// ---- the sounds that wait -----------------------------------------------------------

struct Later {
    wait: f32,
    event: String,
    at: [f64; 3],
    volume: f32,
    pitch: f32,
}

struct State {
    later: Vec<Later>,
    random: u64,
    /// Seconds the feet stay wet.
    wet: f32,
    /// While in the air: the longest fall so far.
    airborne: Option<f64>,
}

impl State {
    fn later(&mut self, wait: f32, event: &str, at: [f64; 3], volume: f32, pitch: f32) {
        if volume <= 0.001 {
            return;
        }
        if self.later.len() >= MAX_LATER {
            self.later.remove(0);
        }
        self.later.push(Later { wait, event: event.to_owned(), at, volume, pitch });
    }

    /// 0..1, xorshift.
    fn random(&mut self) -> f32 {
        let mut x = self.random;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.random = x;
        (x >> 40) as f32 / (1u64 << 24) as f32
    }
}

static STATE: Mutex<State> = Mutex::new(State {
    later: Vec::new(),
    random: 0x9E37_79B9_7F4A_7C15,
    wet: 0.0,
    airborne: None,
});

fn state() -> MutexGuard<'static, State> {
    STATE.lock().unwrap_or_else(|e| e.into_inner())
}

// ---- the layers ---------------------------------------------------------------------

/// The armour worn below the head that sounds the most, and how much of it there is.
fn armor_sound(game: &Game<'_>) -> Option<(&'static str, f32)> {
    const KINDS: [(&str, &str, f32); 8] = [
        ("netherite", "minecraft:item.armor.equip_netherite", 1.0),
        ("diamond", "minecraft:item.armor.equip_diamond", 0.9),
        ("iron", "minecraft:item.armor.equip_iron", 0.9),
        ("copper", "minecraft:item.armor.equip_iron", 0.8),
        ("golden", "minecraft:item.armor.equip_gold", 0.8),
        ("chainmail", "minecraft:item.armor.equip_chain", 1.0),
        ("turtle", "minecraft:item.armor.equip_turtle", 0.6),
        ("leather", "minecraft:item.armor.equip_leather", 0.7),
    ];
    let mut best: Option<(usize, f32)> = None;
    let mut pieces = 0.0f32;
    for stack in game.armor[1..].iter().flatten() {
        let Some(kind) = KINDS.iter().position(|(word, _, _)| stack.item.contains(word)) else {
            continue;
        };
        pieces += 1.0;
        if best.is_none_or(|(b, _)| kind < b) {
            best = Some((kind, KINDS[kind].2));
        }
    }
    best.map(|(kind, weight)| (KINDS[kind].1, weight * (0.5 + pieces / 6.0)))
}

/// A plant or leaves at the feet or the body, which rustle as they are walked through.
fn brushed(game: &Game<'_>, feet: [f64; 3]) -> Option<([i32; 3], horizon_world::registry::BlockStateId)> {
    let [x, y, z] = [feet[0].floor() as i32, (feet[1] + 0.05).floor() as i32, feet[2].floor() as i32];
    for dy in 0..2 {
        let state = game.world.block(x, y + dy, z);
        if game.res.facts().is_air(state) {
            continue;
        }
        let name: &str = &game.res.facts().get(state).name;
        let path = name.rsplit(':').next().unwrap_or(name);
        let plant = (path.contains("grass") && path != "grass_block")
            || path.contains("fern")
            || path.contains("bush")
            || path.contains("leaves")
            || path.contains("flower")
            || path.contains("tulip")
            || path.contains("vine")
            || path.contains("berry")
            || path.contains("wheat")
            || path.contains("carrots")
            || path.contains("potatoes")
            || path.contains("dripleaf")
            || path.contains("azalea")
            || matches!(
                path,
                "poppy"
                    | "dandelion"
                    | "allium"
                    | "azure_bluet"
                    | "oxeye_daisy"
                    | "cornflower"
                    | "lily_of_the_valley"
                    | "kelp"
                    | "seagrass"
            );
        if plant {
            return Some(([x, y + dy, z], state));
        }
    }
    None
}

fn play(game: &mut Game<'_>, event: &str, at: [f64; 3], volume: f32, pitch: f32) {
    if volume > 0.001 {
        game.audio.play(event, Some(at), volume.min(1.0), pitch.clamp(0.5, 2.0));
    }
}

/// The game played the player's own step `event` (a block's step sound): its layers.
pub(super) fn step(game: &mut Game<'_>, event: &str, volume: f32, pitch: f32) {
    if !event.ends_with(".step") || !game.native_on(ID) {
        return;
    }
    let s = settings(game);
    if !s.enabled {
        return;
    }
    let Some(p) = game.player.as_ref() else {
        return;
    };
    let at = [p.position.x, p.position.y, p.position.z];
    let sprinting = p.sprinting;
    let sneaking = p.shift_key_down;
    let swimming = p.swimming;
    let gain = s.gain() * if sneaking { 0.45 } else if sprinting { 1.35 } else { 1.0 };
    let feet = game.world.block(at[0].floor() as i32, (at[1] + 0.1).floor() as i32, at[2].floor() as i32);
    let wading = !swimming && game.res.facts().get(feet).fluid == Fluid::Water;
    let armor = if s.armor { armor_sound(game) } else { None };
    let brush = if s.nature { brushed(game, at) } else { None };
    let brush = brush.map(|(cell, state)| game.own_sound_type(cell, state, mod_api::BlockSoundCause::Step));

    let mut st = state();
    let r = [st.random(), st.random(), st.random(), st.random()];
    // The heel is the game's own step; a sprint lands it harder.
    let heel = volume.max(0.05);
    if sprinting {
        st.later(0.0, event, at, heel * 0.6 * gain, pitch * 0.82);
    }
    // The toe, a moment after the heel.
    let toe_wait = if sprinting { 0.045 } else if sneaking { 0.11 } else { 0.075 } + r[0] * 0.02;
    st.later(toe_wait, event, at, heel * 0.7 * gain, pitch * (1.04 + r[1] * 0.06));
    if let Some((clank, weight)) = armor {
        let loud = 0.07 * weight * gain * if sprinting { 1.5 } else { 1.0 };
        st.later(0.015 + r[2] * 0.03, clank, at, loud, 1.45 + r[3] * 0.3);
    }
    if let Some(sounds) = brush {
        st.later(0.0, &sounds.step, at, 0.12 * gain, sounds.pitch * (1.15 + r[2] * 0.15));
    }
    if s.nature && wading {
        st.later(0.02, "minecraft:entity.player.swim", at, 0.12 * gain, 1.25 + r[1] * 0.2);
    } else if s.nature && st.wet > 0.0 {
        let damp = (st.wet / 8.0).min(1.0);
        st.later(toe_wait * 0.5, "minecraft:block.mud.step", at, 0.15 * damp * gain, 1.1 + r[3] * 0.15);
    }
}

/// Each frame: the sounds that waited their moment, the landing, and the wet feet drying.
pub(super) fn frame(game: &mut Game<'_>, elapsed: Duration) {
    let dt = elapsed.as_secs_f32().min(0.25);
    let s = settings(game);
    let on = s.enabled && game.native_on(ID);
    let due: Vec<Later> = {
        let mut st = state();
        if !on {
            st.later.clear();
            st.airborne = None;
            return;
        }
        for l in &mut st.later {
            l.wait -= dt;
        }
        let (due, waiting): (Vec<Later>, Vec<Later>) =
            std::mem::take(&mut st.later).into_iter().partition(|l| l.wait <= 0.0);
        st.later = waiting;
        due
    };
    for l in due {
        play(game, &l.event, l.at, l.volume, l.pitch);
    }

    let Some(p) = game.player.as_ref() else {
        state().airborne = None;
        return;
    };
    let at = [p.position.x, p.position.y, p.position.z];
    let on_ground = p.ground.on_ground;
    let fall = p.fall_distance;
    let floating = p.flying || p.fall_flying || p.swimming;
    let [x, y, z] = [at[0].floor() as i32, (at[1] + 0.1).floor() as i32, at[2].floor() as i32];
    let in_water = game.res.facts().get(game.world.block(x, y, z)).fluid == Fluid::Water
        || game.res.facts().get(game.world.block(x, y + 1, z)).fluid == Fluid::Water;

    let landed = {
        let mut st = state();
        st.wet = if in_water { 8.0 } else { (st.wet - dt).max(0.0) };
        if floating || in_water {
            st.airborne = None;
            None
        } else if on_ground {
            st.airborne.take()
        } else {
            let most = st.airborne.unwrap_or(0.0).max(fall);
            st.airborne = Some(most);
            None
        }
    };
    // A landing from a jump or a short drop (the game's own fall sound takes the longer ones).
    if let Some(fall) = landed
        && s.landing
        && fall >= 0.5
    {
        let below = [x, (at[1] - 0.2).floor() as i32, z];
        let state_below = game.world.block(below[0], below[1], below[2]);
        if game.res.facts().is_air(state_below) {
            return;
        }
        let sounds = game.own_sound_type(below, state_below, mod_api::BlockSoundCause::Step);
        let hard = (fall as f32 / 3.0).min(1.0);
        let gain = s.gain();
        play(
            game,
            &sounds.step,
            at,
            (0.25 + 0.35 * hard) * sounds.volume * gain,
            sounds.pitch * (0.8 - 0.1 * hard),
        );
        let mut st = state();
        let r = st.random();
        st.later(0.05, &sounds.step, at, (0.15 + 0.2 * hard) * sounds.volume * gain, sounds.pitch * 0.95);
        drop(st);
        if s.armor
            && let Some((clank, weight)) = armor_sound(game)
        {
            play(game, clank, at, (0.08 + 0.1 * hard) * weight * gain, 1.25 + r * 0.25);
        }
    }
}

// ---- the mod's row and page ---------------------------------------------------------

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    let description = if vietnamese() {
        "Tiếng bước chân sống động (kiểu Presence Footsteps): gót rồi mũi chân trên từng loại \
         khối, nặng hơn khi chạy, nhẹ khi ngồi; giáp kêu theo bước (da cót két, xích leng \
         keng, sắt và kim cương lách cách); cỏ, hoa và lá xào xạc khi đi qua; lội nước bì \
         bõm, chân ướt kêu lép nhép một lúc sau khi lên bờ; nhảy hay rơi thấp đáp đất có \
         tiếng thịch. Bật cùng Sound Physics để nghe tiếng vọng và vang trong hang."
    } else {
        "Lively footsteps (in the spirit of Presence Footsteps): a heel and a toe on every \
         block, heavier when sprinting and soft when sneaking; armour sounds with the steps \
         (leather creaks, chain jingles, iron and diamond clank); grass, flowers and leaves \
         rustle as you walk through; wading splashes, wet feet squelch for a while after; a \
         jump or a short drop lands with a thud. Pair it with Sound Physics for echoes."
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
    let volumes = if vi { ["Nhỏ", "Vừa", "Lớn"] } else { ["Quiet", "Normal", "Loud"] };
    let names = if vi {
        ["Footsteps", "Âm lượng", "Tiếng giáp", "Tiếng đáp đất", "Cỏ lá, lội nước, chân ướt"]
    } else {
        ["Footsteps", "Volume", "Armour sounds", "Landing thud", "Plants, wading, wet feet"]
    };
    labels.push(format!("{}: {}", names[0], if s.enabled { on } else { off }));
    labels.push(format!("{}: {}", names[1], volumes[usize::from(s.volume.min(2))]));
    labels.push(format!("{}: {}", names[2], if s.armor { on } else { off }));
    labels.push(format!("{}: {}", names[3], if s.landing { on } else { off }));
    labels.push(format!("{}: {}", names[4], if s.nature { on } else { off }));
}

pub(super) fn page_click(game: &Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    let mut s = settings(game);
    match button {
        0 => s.enabled = !s.enabled,
        1 => s.volume = (s.volume + 1) % 3,
        2 => s.armor = !s.armor,
        3 => s.landing = !s.landing,
        4 => s.nature = !s.nature,
        _ => return,
    }
    store(game, s);
}
