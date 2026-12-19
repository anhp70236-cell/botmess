// Vein Miner in the game: sneak and break one block of an ore and the whole vein of it
// that touches (deepslate ores with their stone ones) comes out with it, each block broken
// as the player breaks it: the tool wears, the drops and experience fall as if each were
// mined by hand, and a tool too weak for the ore takes nothing.
//
// It listens where a player's break is allowed (the destroy hook, on the world's own
// server: single player's server thread too) and breaks the rest of the vein there through
// the game's own player break (`player_break_block`). Off a world's server (a guest of
// another's world) it does nothing.
use super::Game;
use horizon_client::mod_api::NativeMod;
use horizon_world::registry::BlockStateId;
use std::cell::Cell;
use std::collections::{HashSet, VecDeque};
use std::sync::Mutex;
use std::sync::atomic::{AtomicU8, Ordering};

pub(super) const ID: &str = "vein_miner";
const NAME: &str = "Vein Miner";
const VERSION: &str = "1.0.0";

/// How far from the first block a vein reaches, each way.
const RANGE: i32 = 16;
/// The most blocks at each limit setting.
const LIMITS: [usize; 4] = [16, 32, 64, 128];

// ---- settings -----------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) struct Settings {
    pub enabled: bool,
    /// 0 while sneaking, 1 always.
    pub when: u8,
    /// An index of `LIMITS`.
    pub limit: u8,
    /// 0 ores, 1 any block the tool is right for.
    pub what: u8,
    /// Stop before the tool breaks.
    pub protect: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self { enabled: true, when: 0, limit: 2, what: 0, protect: true }
    }
}

impl Settings {
    fn max(self) -> usize {
        LIMITS[usize::from(self.limit.min(3))]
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
        when: read_level(game, "when", d.when, 1),
        limit: read_level(game, "limit", d.limit, 3),
        what: read_level(game, "what", d.what, 1),
        protect: game.native_setting(ID, "protect").map_or(d.protect, |v| v.trim() != "false"),
    };
    *kept = Some(s);
    s
}

fn store(game: &Game<'_>, s: Settings) {
    *SETTINGS.lock().unwrap_or_else(|e| e.into_inner()) = Some(s);
    game.native_set_setting(ID, "enabled", if s.enabled { "true" } else { "false" });
    game.native_set_setting(ID, "when", &s.when.to_string());
    game.native_set_setting(ID, "limit", &s.limit.to_string());
    game.native_set_setting(ID, "what", &s.what.to_string());
    game.native_set_setting(ID, "protect", if s.protect { "true" } else { "false" });
    WINDOW.store(if s.enabled { ON } else { OFF }, Ordering::Relaxed);
}

fn vietnamese() -> bool {
    horizon_client::lang::code().to_ascii_lowercase().starts_with("vi")
}

// ---- on and off, across the window and its server thread ------------------------------

/// Whether the window has the mod on: single player's server thread hears the breaks,
/// the window knows the mod's switch.
static WINDOW: AtomicU8 = AtomicU8::new(UNSEEN);
const UNSEEN: u8 = 0;
const ON: u8 = 1;
const OFF: u8 = 2;

thread_local! {
    /// Set while the vein is broken: the breaks inside are the vein's own.
    static BUSY: Cell<bool> = const { Cell::new(false) };
}

fn on(game: &Game<'_>) -> bool {
    match WINDOW.load(Ordering::Relaxed) {
        UNSEEN => game.native_on(ID) && settings(game).enabled,
        seen => seen == ON,
    }
}

/// Each frame of the window: its on/off for the server thread.
pub(super) fn frame(game: &Game<'_>) {
    let on = game.native_on(ID) && settings(game).enabled;
    WINDOW.store(if on { ON } else { OFF }, Ordering::Relaxed);
}

// ---- the vein -----------------------------------------------------------------------

/// The block's kind for the vein: deepslate ores join their stone ones.
fn family(name: &str) -> String {
    name.replacen("deepslate_", "", 1)
}

fn is_ore(name: &str) -> bool {
    let path = name.rsplit(':').next().unwrap_or(name);
    path.ends_with("_ore") || path == "ancient_debris"
}

/// Blocks a vein never takes in "any block": what holds things, and TreeFall's trees.
fn kept_out(game: &Game<'_>, name: &str) -> bool {
    let items = game.res.items();
    let path = name.rsplit(':').next().unwrap_or(name);
    items.block_in_tag("minecraft:logs", name)
        || items.block_in_tag("minecraft:leaves", name)
        || path.contains("chest")
        || path.contains("shulker_box")
        || path.contains("barrel")
        || path.contains("furnace")
        || path.contains("hopper")
        || path.contains("spawner")
        || path == "bedrock"
}

/// Whether the held item is a tool right for `block`, and strong enough for it.
fn tool_fits(game: &Game<'_>, block: &str, item: &str) -> bool {
    let items = game.res.items();
    let holds = |tag: &str, suffix: &str| match items.item_tags.get(tag) {
        Some(members) => members.contains(item),
        None => item.ends_with(suffix),
    };
    let kinds = [
        ("minecraft:mineable/pickaxe", "minecraft:pickaxes", "_pickaxe"),
        ("minecraft:mineable/axe", "minecraft:axes", "_axe"),
        ("minecraft:mineable/shovel", "minecraft:shovels", "_shovel"),
        ("minecraft:mineable/hoe", "minecraft:hoes", "_hoe"),
    ];
    let right = kinds
        .iter()
        .any(|(mineable, tools, suffix)| items.block_in_tag(mineable, block) && holds(tools, suffix));
    if !right {
        return false;
    }
    // `incorrect_for_<material>_tool`: a wooden pickaxe takes no iron ore.
    let path = item.rsplit(':').next().unwrap_or(item);
    let material = path.split('_').next().unwrap_or("");
    let material = if material == "golden" { "gold" } else { material };
    !items.block_in_tag(&format!("minecraft:incorrect_for_{material}_tool"), block)
}

/// The vein's other blocks from `origin`, nearest first.
fn find(game: &Game<'_>, origin: [i32; 3], kind: &str, max: usize) -> Vec<[i32; 3]> {
    let mut seen = HashSet::from([origin]);
    let mut queue = VecDeque::from([origin]);
    let mut out = Vec::new();
    let (min_y, max_y) = (game.world.bottom_y(), game.world.top_y() - 1);
    while let Some(p) = queue.pop_front() {
        for dx in -1..=1 {
            for dy in -1..=1 {
                for dz in -1..=1 {
                    if out.len() >= max {
                        return out;
                    }
                    let q = [p[0] + dx, p[1] + dy, p[2] + dz];
                    if (q[0] - origin[0]).abs() > RANGE
                        || (q[1] - origin[1]).abs() > RANGE
                        || (q[2] - origin[2]).abs() > RANGE
                        || q[1] < min_y
                        || q[1] > max_y
                        || !seen.insert(q)
                        || !game.world.loaded(q[0], q[2])
                    {
                        continue;
                    }
                    let state = game.world.block(q[0], q[1], q[2]);
                    if game.res.facts().is_air(state) {
                        continue;
                    }
                    let name: &str = &game.res.facts().get(state).name;
                    if family(name) != kind {
                        continue;
                    }
                    out.push(q);
                    queue.push_back(q);
                }
            }
        }
    }
    out
}

/// The held tool's item and the uses it has left (None: it doesn't wear).
fn tool(game: &Game<'_>) -> Option<(String, Option<u32>)> {
    let stack = game.held()?;
    let max = game.res.items().get(&stack.item).map_or(0, |i| i.max_damage);
    Some((
        stack.item.to_string(),
        (max > 0).then(|| max.saturating_sub(stack.damage)),
    ))
}

/// A player breaks `state` at `pos`: the rest of its vein too, when it is one.
pub(super) fn destroy(game: &mut Game<'_>, pos: [i32; 3], state: BlockStateId, canceled: &mut bool) {
    if *canceled || BUSY.get() || game.remote.is_some() || !on(game) {
        return;
    }
    if game.creative || game.spectator() {
        return;
    }
    let s = settings(game);
    // Sneak is the left shift key; a guest's (and single player's own window's) sneak is
    // put on it for their turn.
    let sneaking = game.keys.contains(&winit::keyboard::KeyCode::ShiftLeft)
        || game.player.as_ref().is_some_and(|p| p.shift_key_down);
    if s.when == 0 && !sneaking {
        return;
    }
    let name = game.res.facts().get(state).name.to_string();
    let wanted = if s.what == 0 { is_ore(&name) } else { !kept_out(game, &name) };
    if !wanted {
        return;
    }
    let Some((item, _)) = tool(game) else {
        return;
    };
    if !tool_fits(game, &name, &item) {
        return;
    }
    let vein = find(game, pos, &family(&name), s.max());
    if vein.is_empty() {
        return;
    }
    BUSY.set(true);
    for p in vein {
        // The same tool, with uses left to spare (the first block takes one more after).
        match tool(game) {
            Some((now, left)) if now == item => {
                if s.protect && left.is_some_and(|left| left <= 2) {
                    break;
                }
            }
            _ => break,
        }
        if game.player_break_block(p).is_err() {
            break;
        }
    }
    BUSY.set(false);
}

// ---- the mod's row and page ---------------------------------------------------------

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    let description = if vietnamese() {
        "Đào cả mạch quặng: ngồi (sneak) rồi đào một khối quặng là cả mạch quặng liền kề \
         (kể cả quặng đá sâu) vỡ theo, công cụ mòn và rơi đồ như đào từng khối. Có thể chọn \
         luôn bật, giới hạn số khối, đào mọi loại khối và bảo vệ công cụ khỏi bị gãy."
    } else {
        "Mine a whole ore vein: sneak and break one ore block and every touching block of \
         the same ore (deepslate too) comes out with it, wearing the tool and dropping as \
         if mined one by one. Always-on, the block limit, any-block veins and tool \
         protection can be set."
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
    let limit = s.max();
    if vi {
        labels.push(format!("Vein Miner: {}", if s.enabled { on } else { off }));
        labels.push(format!("Kích hoạt: {}", if s.when == 0 { "Khi ngồi" } else { "Luôn luôn" }));
        labels.push(format!("Tối đa: {limit} khối"));
        labels.push(format!(
            "Loại khối: {}",
            if s.what == 0 { "Chỉ quặng" } else { "Mọi khối hợp công cụ" }
        ));
        labels.push(format!("Bảo vệ công cụ: {}", if s.protect { on } else { off }));
    } else {
        labels.push(format!("Vein Miner: {}", if s.enabled { on } else { off }));
        labels.push(format!("Active: {}", if s.when == 0 { "While sneaking" } else { "Always" }));
        labels.push(format!("Limit: {limit} blocks"));
        labels.push(format!(
            "Blocks: {}",
            if s.what == 0 { "Ores only" } else { "Any the tool fits" }
        ));
        labels.push(format!("Protect tool: {}", if s.protect { on } else { off }));
    }
}

pub(super) fn page_click(game: &Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    let mut s = settings(game);
    match button {
        0 => s.enabled = !s.enabled,
        1 => s.when = (s.when + 1) % 2,
        2 => s.limit = (s.limit + 1) % 4,
        3 => s.what = (s.what + 1) % 2,
        4 => s.protect = !s.protect,
        _ => return,
    }
    store(game, s);
}
