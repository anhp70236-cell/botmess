//! OptiFine random entity textures on mobs: which variant of each of its textures a mob wears
//! (`horizon_optifine::random_textures` finds them in the packs).
//!
//! [`choose`] runs when the client first sees a mob, about once a second after that, and on the
//! next tick when the mob draws a texture with rules it hasn't chosen for (a wolf just tamed;
//! at most once between those checks), never per frame. The spawn-time facts (biome, height, blocks, moon, time, weather) are fixed
//! when the mob is first seen; the others (name, profession, colour, baby, health, size) are
//! read fresh each time. Drawing only looks the choice up ([`texture`]). It walks the textures
//! drawing does ([`super::render::drawn_textures`]): a custom model's own texture and the
//! warden's glowing layers included.
//!
//! Each texture with its own rules (or those of the name it extends) wears that rule file's
//! pick. A texture without rules follows the body's variant, so a sheep wearing `sheep3` has
//! `sheep_wool3` (ETF), or an even choice when the body has no variants; villagers' layers each
//! choose their own, as ETF does.

use super::render::DYE_NAMES;
use super::{Mob, MobData, Species};
use horizon_optifine::random::{self, Block, Clock, Facts, Items, Weather};
use horizon_optifine::random_textures::RandomTextures;
use std::sync::atomic::{AtomicBool, Ordering};

/// Where the mob was when the client first saw it.
#[derive(Clone, Debug)]
pub struct Seen {
    /// `minecraft:plains`; `None` in an unloaded chunk.
    pub biome: Option<String>,
    pub y: i32,
    /// The block it stood on and the block it stood in: ids and state properties.
    pub blocks: Vec<(String, Vec<(String, String)>)>,
    pub moon_phase: i32,
    pub day_time: i32,
    pub weather: Weather,
}

/// What the world says of the mob at each check, for ETF's conditions: read fresh every time.
#[derive(Clone, Debug, Default)]
pub struct Live {
    /// `minecraft:overworld`.
    pub dimension: Option<&'static str>,
    /// The light level where it is (0-15).
    pub light: Option<i32>,
    /// Its distance from the client's player, in blocks.
    pub distance: Option<f32>,
    /// Its scoreboard team, and whether that is the client player's.
    pub team: Option<String>,
    pub teammate: Option<bool>,
    /// The game's language (`en_us`).
    pub language: Option<String>,
    /// The wall clock, when a rule asks for it.
    pub clock: Option<Clock>,
    /// The seed of what it rides.
    pub vehicle_seed: Option<i32>,
}

/// The wall clock now, as ETF numbers it.
pub fn clock_now() -> Clock {
    use chrono::{Datelike, Timelike};
    let now = chrono::Local::now();
    Clock {
        hour: now.hour() as i32,
        minute: now.minute() as i32,
        second: now.second() as i32,
        month: now.month0() as i32,
        year: now.year(),
        week_day: now.weekday().number_from_sunday() as i32,
        month_day: now.day() as i32,
        year_day: now.ordinal() as i32,
    }
}

/// A mob's variants.
#[derive(Debug, Default)]
pub struct Choice {
    seen: Option<Seen>,
    seed: i32,
    /// The [`RandomTextures::generation`] the picks are from: another (a pack reload) makes
    /// them stale.
    generation: u64,
    /// The variant each rule file chose, by its index in [`RandomTextures::rules`].
    picks: Vec<(usize, u32)>,
    /// The body texture's variant.
    primary: Option<u32>,
    /// The random model number of each custom model layer that has them (`cow#main`).
    models: Vec<(String, u32)>,
    /// Ticks until the next check of the facts that change.
    countdown: u8,
    /// Drawing found a texture with rules and no pick: choose on the next tick, unless a miss
    /// was answered since the last regular check.
    missed: AtomicBool,
    /// A miss was answered since the last regular check: one per check, so a texture that
    /// drawing keeps missing (one `drawn_textures` doesn't list) can't make the mob choose
    /// every tick.
    answered: bool,
}

impl Clone for Choice {
    fn clone(&self) -> Self {
        Self {
            seen: self.seen.clone(),
            seed: self.seed,
            generation: self.generation,
            picks: self.picks.clone(),
            primary: self.primary,
            models: self.models.clone(),
            countdown: self.countdown,
            missed: AtomicBool::new(self.missed.load(Ordering::Relaxed)),
            answered: self.answered,
        }
    }
}

/// Ticks between checks of the facts that change.
const RECHECK: u8 = 20;

impl Choice {
    /// Whether the mob's first sighting is recorded.
    pub fn has_seen(&self) -> bool {
        self.seen.is_some()
    }

    /// The random model number chosen for the custom model layer `key`, if it has them.
    pub fn model(&self, key: &str) -> Option<u32> {
        self.models.iter().find(|(k, _)| k == key).map(|&(_, n)| n)
    }

    /// Called once a tick: whether [`choose`] should run now. It does on first sight, after the
    /// packs changed, every [`RECHECK`] ticks (the first spread by `stagger`, the entity id, so
    /// a crowd seen at once doesn't check at once), and when drawing missed a pick, once
    /// between those checks.
    pub fn due(&mut self, textures: &RandomTextures, stagger: u32) -> bool {
        let fresh = !self.has_seen() || self.generation != textures.generation();
        if fresh || self.countdown == 0 {
            self.countdown = if fresh {
                (stagger % u32::from(RECHECK)) as u8
            } else {
                RECHECK - 1
            };
            self.answered = false;
            self.missed.store(false, Ordering::Relaxed);
            return true;
        }
        self.countdown -= 1;
        if self.missed.swap(false, Ordering::Relaxed) && !self.answered {
            self.answered = true;
            return true;
        }
        false
    }
}

/// An entity's seed from the UUID ints the client keeps (`UUIDUtil.uuidToIntArray`, most
/// significant first); its entity id when the UUID is unknown.
pub fn seed(m: &Mob, uuid: Option<[i32; 4]>) -> i32 {
    entity_seed(m.id, uuid)
}

/// [`seed`] for any entity: from its UUID ints, else its entity id.
pub fn entity_seed(id: u32, uuid: Option<[i32; 4]>) -> i32 {
    let long = |hi: i32, lo: i32| (i64::from(hi) << 32) | i64::from(lo as u32);
    uuid.map_or(id as i32, |u| {
        random::seed(long(u[0], u[1]), long(u[2], u[3]))
    })
}

/// Chooses the variant of each texture `m` draws now (its custom models' from `data`).
/// `seen` describes its surroundings the first time (when [`Choice::has_seen`] is false);
/// later calls keep that.
pub fn choose(
    m: &mut Mob,
    textures: &RandomTextures,
    data: &MobData,
    seen: Option<Seen>,
    seed: i32,
) {
    choose_with(m, textures, data, seen, seed, &Live::default());
}

/// [`choose`], with what the world says of the mob now (`live`).
pub fn choose_with(
    m: &mut Mob,
    textures: &RandomTextures,
    data: &MobData,
    seen: Option<Seen>,
    seed: i32,
    live: &Live,
) {
    let names = super::render::drawn_textures(m, data);
    let mut choice = std::mem::take(&mut m.random_textures);
    if choice.seen.is_none() {
        choice.seen = seen;
    }
    let Some(seen) = choice.seen.take() else {
        m.random_textures = choice;
        return;
    };
    choice.seed = seed;
    choice.generation = textures.generation();
    choice.picks.clear();
    choice.primary = None;
    let states: Vec<Vec<(&str, &str)>> = seen
        .blocks
        .iter()
        .map(|(_, s)| s.iter().map(|(k, v)| (k.as_str(), v.as_str())).collect())
        .collect();
    let blocks: Vec<Block> = seen
        .blocks
        .iter()
        .zip(&states)
        .map(|((id, _), states)| Block { id, states })
        .collect();
    let profession =
        matches!(m.species(), Species::Villager | Species::ZombieVillager).then(|| {
            let name = super::villager::profession(m.extra.profession.index().unwrap_or(0))
                .id
                .as_str();
            (format!("minecraft:{name}"), m.extra.villager_level.max(1))
        });
    let (held, worn) = items(m);
    let held: Vec<&str> = held.iter().map(|i| &**i).collect();
    let worn: Vec<&str> = worn.iter().map(|i| &**i).collect();
    let facts = Facts {
        biome: seen.biome.as_deref(),
        y: Some(seen.y),
        blocks: &blocks,
        name: m.custom_name.as_deref(),
        profession: profession.as_ref().map(|(p, level)| (p.as_str(), *level)),
        color: color(m),
        baby: Some(m.is_baby()),
        health: Some((m.health, super::finalize::max_health(m))),
        moon_phase: Some(seen.moon_phase),
        day_time: Some(seen.day_time),
        weather: Some(seen.weather),
        size: size(m),
        creeper_charged: (m.species() == Species::Creeper).then_some(m.extra.charged),
        angry: Some(angry(m)),
        player_created: (m.species() == Species::IronGolem).then_some(m.extra.player_created),
        screaming_goat: (m.species() == Species::Goat).then_some(m.extra.screaming),
        moving: Some(moving(m)),
        spawner: Some(false),
        client_player: Some(false),
        teammate: Some(live.teammate.unwrap_or(false)),
        hidden_gene: (m.species() == Species::Panda)
            .then(|| {
                super::panda::GENES
                    .get(usize::from(m.extra.variant2))
                    .copied()
            })
            .flatten(),
        speed: Some(super::finalize::value(m, super::finalize::Attr::MovementSpeed) as f32),
        jump_strength: Some(super::finalize::value(m, super::finalize::Attr::JumpStrength) as f32),
        llama_inventory: matches!(m.species(), Species::Llama | Species::TraderLlama)
            .then(|| super::llama::strength(m)),
        items: Some(Items {
            held: &held,
            worn: &worn,
        }),
        team: live.team.as_deref(),
        dimension: live.dimension,
        light: live.light,
        distance: live.distance,
        language: live.language.as_deref(),
        clock: live.clock,
        vehicle_seed: live.vehicle_seed,
    };
    // Random models, chosen by the same facts (1 is the `.jem` itself).
    choice.models.clear();
    {
        let cem = data
            .cem
            .read()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        for (key, rules) in cem.random_layers(&m.kind.id) {
            let number = rules.matching(&facts, seed).unwrap_or(1);
            choice.models.push((key.to_owned(), number));
        }
    }
    for (i, name) in names.iter().enumerate() {
        let Some(entry) = textures.get(name) else {
            continue;
        };
        let index = match entry.rules {
            Some(id) => match choice.picks.iter().find(|p| p.0 == id) {
                Some(&(_, index)) => index,
                None => {
                    // No rule matching is the texture itself, as is ETF's 0.
                    let index = textures.rules(id).matching(&facts, seed).unwrap_or(0);
                    choice.picks.push((id, index));
                    index
                }
            },
            None => entry.even(seed),
        };
        if i == 0 {
            choice.primary = Some(index);
        }
    }
    choice.seen = Some(seen);
    m.random_textures = choice;
}

/// The atlas name of the variant `m` wears for `texture`, or `None` for the texture itself.
pub fn texture<'a>(m: &Mob, textures: &'a RandomTextures, texture: &str) -> Option<&'a str> {
    let entry = textures.get(texture)?;
    let choice = &m.random_textures;
    if !choice.has_seen() || choice.generation != textures.generation() {
        return None;
    }
    let index = match entry.rules {
        Some(id) => match choice.picks.iter().find(|p| p.0 == id) {
            Some(&(_, index)) => index,
            None => {
                choice.missed.store(true, Ordering::Relaxed);
                return None;
            }
        },
        None => match choice.primary {
            Some(primary)
                if !matches!(m.species(), Species::Villager | Species::ZombieVillager) =>
            {
                primary
            }
            _ => entry.even(choice.seed),
        },
    };
    entry.texture(index)
}

/// `colors`: a sheep's wool, a wolf's or cat's collar, a llama's carpet, a shulker's shell.
fn color(m: &Mob) -> Option<&str> {
    match m.species() {
        Species::Sheep | Species::Wolf | Species::Cat => {
            Some(DYE_NAMES[usize::from(m.extra.color & 15)])
        }
        Species::Shulker => DYE_NAMES.get(usize::from(m.extra.color)).copied(),
        Species::Llama | Species::TraderLlama => super::llama::carpet(m),
        _ => None,
    }
}

/// ETF's `items`: the ids of what `m` holds (both hands) and wears (armour, body, saddle).
fn items(m: &Mob) -> (Vec<std::sync::Arc<str>>, Vec<std::sync::Arc<str>>) {
    use horizon_items::equipment::{MAINHAND, OFFHAND};
    let id = |slot| {
        m.extra
            .equipment
            .get(slot)
            .filter(|s| s.count > 0 && !matches!(&*s.item, "air" | "minecraft:air"))
            .map(|s| s.item.clone())
    };
    let held = [MAINHAND, OFFHAND].into_iter().filter_map(id).collect();
    let worn = (0..8)
        .filter(|&slot| slot != MAINHAND && slot != OFFHAND)
        .filter_map(id)
        .collect();
    (held, worn)
}

/// ETF's `angry`: an enderman's open mouth, an aggressive panda, a mob angry at or attacking
/// something.
fn angry(m: &Mob) -> bool {
    match m.species() {
        Species::Enderman => m.extra.flag,
        Species::Panda => super::panda::is_aggressive(m),
        _ => m.extra.anger > 0 || m.extra.angry_at.is_some() || m.ai.target.is_some(),
    }
}

/// ETF's `moving`: sideways movement since the last tick (ETF ignores vertical movement).
fn moving(m: &Mob) -> bool {
    const STILL: f64 = 1.0e-4;
    let (dx, dz) = (m.position.x - m.previous.x, m.position.z - m.previous.z);
    dx * dx + dz * dz > STILL * STILL
        || m.velocity.x * m.velocity.x + m.velocity.z * m.velocity.z > STILL * STILL
}

/// `sizes`, as the docs number them: a slime's or magma cube's size less one (0 small, 1 medium,
/// 3 big), a phantom's size.
fn size(m: &Mob) -> Option<i32> {
    match m.species() {
        Species::Slime | Species::MagmaCube => Some((m.extra.size - 1).max(0)),
        Species::Phantom => Some(m.extra.size),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use horizon_core::geometry::Vec3;
    use std::sync::Arc;

    fn mob(species: Species) -> Mob {
        let mut kind = crate::mobs::sensor_scan_tests::kind();
        Arc::make_mut(&mut kind).species = species;
        Mob::new(1, kind, Vec3::ZERO, 0.0)
    }

    /// No custom models.
    fn data() -> MobData {
        MobData {
            states: Vec::new(),
            placements: Default::default(),
            heightmaps: Default::default(),
            animations: Default::default(),
            villager_hats: Default::default(),
            cem: Default::default(),
            random_textures: Default::default(),
            emissive: Default::default(),
            blinks: Default::default(),
            biome_tags: Default::default(),
            entity_tags: Default::default(),
            pois: Default::default(),
            species_placements: Default::default(),
            armor_atlases: Default::default(),
            equipment: Default::default(),
            mod_spawns: Default::default(),
            resolved: Default::default(),
        }
    }

    fn seen(biome: &str) -> Seen {
        Seen {
            biome: Some(biome.into()),
            y: 64,
            blocks: vec![(
                "minecraft:grass_block".into(),
                vec![("snowy".into(), "false".into())],
            )],
            moon_phase: 0,
            day_time: 1000,
            weather: Weather::Clear,
        }
    }

    /// A temp pack of `files` (path under `optifine/random/entity`, or from the root when it
    /// starts with `assets/`; contents), scanned.
    fn pack(name: &str, files: &[(&str, &str)]) -> RandomTextures {
        let root =
            std::env::temp_dir().join(format!("horizon-mob-random-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        for (path, text) in files {
            let path = if path.starts_with("assets/") {
                root.join(path)
            } else {
                root.join("assets/minecraft/optifine/random/entity")
                    .join(path)
            };
            std::fs::create_dir_all(path.parent().unwrap()).unwrap();
            std::fs::write(path, text).unwrap();
        }
        let textures = RandomTextures::scan(
            &horizon_assets::resource_source::ResourceSource::directory(root.to_owned()),
        );
        let _ = std::fs::remove_dir_all(&root);
        textures
    }

    const SHEEP: &str = "entity/sheep/sheep";
    const WOOL: &str = "entity/sheep/sheep_wool";
    fn variant(name: &str) -> String {
        format!("minecraft:optifine/random/{name}")
    }

    #[test]
    fn a_rule_picks_the_body_and_its_layers_and_follows_the_colour() {
        let t = pack(
            "colour",
            &[
                (
                    "sheep/sheep.properties",
                    "textures.1=3\ncolors.1=red\ntextures.2=2",
                ),
                ("sheep/sheep2.png", ""),
                ("sheep/sheep3.png", ""),
                ("sheep/sheep_wool2.png", ""),
                ("sheep/sheep_wool3.png", ""),
            ],
        );
        let data = data();
        let mut m = mob(Species::Sheep);
        assert_eq!(texture(&m, &t, SHEEP), None, "not chosen yet");
        // Entity 1: chosen at first sight, then 1 tick later (the stagger), then every 20.
        assert!(m.random_textures.due(&t, m.id));
        m.extra.color = 14; // red
        choose(&mut m, &t, &data, Some(seen("minecraft:plains")), 0);
        let sheep3 = variant("entity/sheep/sheep3");
        assert_eq!(texture(&m, &t, SHEEP), Some(sheep3.as_str()));
        let wool3 = variant("entity/sheep/sheep_wool3");
        assert_eq!(texture(&m, &t, WOOL), Some(wool3.as_str()));
        let ticks: Vec<bool> = (0..23).map(|_| m.random_textures.due(&t, 1)).collect();
        let due: Vec<usize> = (0..23).filter(|&i| ticks[i]).collect();
        assert_eq!(due, [1, 21]);
        m.extra.color = 0;
        choose(&mut m, &t, &data, None, 0);
        let sheep2 = variant("entity/sheep/sheep2");
        assert_eq!(texture(&m, &t, SHEEP), Some(sheep2.as_str()));
        // Another scan (a pack reload): nothing until chosen again, at once, from the same
        // first sighting.
        let reloaded = pack(
            "colour-again",
            &[
                ("sheep/sheep.properties", "textures.1=2"),
                ("sheep/sheep2.png", ""),
            ],
        );
        assert_eq!(texture(&m, &reloaded, SHEEP), None);
        assert!(m.random_textures.due(&reloaded, m.id));
        choose(&mut m, &reloaded, &data, None, 0);
        assert_eq!(texture(&m, &reloaded, SHEEP), Some(sheep2.as_str()));
    }

    #[test]
    fn no_rule_matching_is_the_texture_itself() {
        // ETF: `sheep1.png` replaces variant 1, but a mob no rule matches (or a rule's 0)
        // wears vanilla's texture, and so does the wool that follows it.
        let t = pack(
            "zero",
            &[
                (
                    "sheep/sheep.properties",
                    "textures.1=2\nbiomes.1=desert\ntextures.2=0\nbiomes.2=forest",
                ),
                ("sheep/sheep1.png", ""),
                ("sheep/sheep2.png", ""),
                ("sheep/sheep_wool1.png", ""),
            ],
        );
        let data = data();
        for biome in ["minecraft:plains", "minecraft:forest"] {
            let mut m = mob(Species::Sheep);
            choose(&mut m, &t, &data, Some(seen(biome)), 0);
            assert_eq!(texture(&m, &t, SHEEP), None, "{biome}");
            assert_eq!(texture(&m, &t, WOOL), None, "{biome}");
        }
    }

    #[test]
    fn the_first_sighting_is_kept() {
        let t = pack(
            "biome",
            &[
                ("sheep/sheep.properties", "textures.1=2\nbiomes.1=desert"),
                ("sheep/sheep2.png", ""),
            ],
        );
        let data = data();
        let mut m = mob(Species::Sheep);
        choose(&mut m, &t, &data, Some(seen("minecraft:desert")), 0);
        let sheep2 = variant("entity/sheep/sheep2");
        assert_eq!(texture(&m, &t, SHEEP), Some(sheep2.as_str()));
        // Walking into plains doesn't change it: biomes are read when first seen.
        choose(&mut m, &t, &data, Some(seen("minecraft:plains")), 0);
        assert_eq!(texture(&m, &t, SHEEP), Some(sheep2.as_str()));
        // Without a first sighting nothing is chosen.
        let mut unseen = mob(Species::Sheep);
        choose(&mut unseen, &t, &data, None, 0);
        assert_eq!(texture(&unseen, &t, SHEEP), None);
    }

    #[test]
    fn layers_without_rules_follow_the_body() {
        // No rules: an even choice of sheep 1-3 by seed, and the wool wears the same number.
        let t = pack(
            "even",
            &[
                ("sheep/sheep2.png", ""),
                ("sheep/sheep3.png", ""),
                ("sheep/sheep_wool2.png", ""),
            ],
        );
        let data = data();
        let mut m = mob(Species::Sheep);
        choose(&mut m, &t, &data, Some(seen("minecraft:plains")), 4);
        // 4 % 3 + 1 = 2.
        let wool2 = variant("entity/sheep/sheep_wool2");
        assert_eq!(texture(&m, &t, WOOL), Some(wool2.as_str()));
        choose(&mut m, &t, &data, None, 5);
        // 5 % 3 + 1 = 3: there is no sheep_wool3, so the wool is vanilla's.
        let sheep3 = variant("entity/sheep/sheep3");
        assert_eq!(texture(&m, &t, SHEEP), Some(sheep3.as_str()));
        assert_eq!(texture(&m, &t, WOOL), None);
    }

    #[test]
    fn a_layer_with_its_own_rules_and_a_warden_glow() {
        // The warden's pulsating spots, OptiFine's own example: a layer `render_visible` adds
        // with rules of its own (and a name ending in a digit).
        let t = pack(
            "warden",
            &[
                ("warden/warden_pulsating_spots_2.properties", "textures.1=2"),
                ("warden/warden_pulsating_spots_2.2.png", ""),
            ],
        );
        let mut m = mob(Species::Warden);
        choose(&mut m, &t, &data(), Some(seen("minecraft:deep_dark")), 0);
        let spots = variant("entity/warden/warden_pulsating_spots_2.2");
        assert_eq!(
            texture(&m, &t, "entity/warden/warden_pulsating_spots_2"),
            Some(spots.as_str())
        );
    }

    #[test]
    fn a_texture_drawn_without_a_pick_is_chosen_next_tick() {
        let t = pack(
            "missed",
            &[
                ("sheep/sheep.properties", "textures.1=2"),
                ("sheep/sheep2.png", ""),
                ("cow/cow.properties", "textures.1=2"),
                ("cow/cow2.png", ""),
            ],
        );
        let mut m = mob(Species::Sheep);
        choose(&mut m, &t, &data(), Some(seen("minecraft:plains")), 0);
        assert!(m.random_textures.due(&t, 1), "checked, then 19 quiet ticks");
        assert!(!m.random_textures.due(&t, 1));
        // The sheep never drew a cow texture: drawing one asks for a choice at once.
        assert_eq!(texture(&m, &t, "entity/cow/cow"), None);
        assert!(m.random_textures.due(&t, 1));
        assert!(!m.random_textures.due(&t, 1));
        // Still missing (never listed): no second choice until the regular check.
        assert_eq!(texture(&m, &t, "entity/cow/cow"), None);
        assert!(!m.random_textures.due(&t, 1));
        // 15 more quiet ticks, the regular check, then a miss is answered at once again.
        for _ in 0..15 {
            assert!(!m.random_textures.due(&t, 1));
        }
        assert!(m.random_textures.due(&t, 1));
        assert_eq!(texture(&m, &t, "entity/cow/cow"), None);
        assert!(m.random_textures.due(&t, 1));
    }

    #[test]
    fn a_layer_without_rules_follows_the_bodys_pick_or_miss() {
        // The wool's variants are in ETF's folder, which holds no rules, so it follows the body
        // (whose rules are in OptiFine's): `sheep_wool1.png` doesn't stand in for a miss.
        let t = pack(
            "follow",
            &[
                ("sheep/sheep.properties", "textures.1=2\nbiomes.1=desert"),
                ("sheep/sheep2.png", ""),
                (
                    "assets/minecraft/etf/random/entity/sheep/sheep_wool1.png",
                    "",
                ),
                (
                    "assets/minecraft/etf/random/entity/sheep/sheep_wool2.png",
                    "",
                ),
            ],
        );
        let mut plains = mob(Species::Sheep);
        choose(&mut plains, &t, &data(), Some(seen("minecraft:plains")), 0);
        assert_eq!(texture(&plains, &t, WOOL), None);
        let mut desert = mob(Species::Sheep);
        choose(&mut desert, &t, &data(), Some(seen("minecraft:desert")), 0);
        assert_eq!(
            texture(&desert, &t, WOOL),
            Some("minecraft:etf/random/entity/sheep/sheep_wool2")
        );
    }

    #[test]
    fn villager_layers_choose_for_themselves() {
        let t = pack(
            "villager",
            &[
                ("villager/villager2.png", ""),
                ("villager/type/plains2.png", ""),
                ("villager/type/plains3.png", ""),
            ],
        );
        let plains = "entity/villager/type/plains";
        let mut m = mob(Species::Villager);
        // Seed 2: the body 1 + 2 % 2 = 1 (itself), the plains layer its own 1 + 2 % 3 = 3.
        choose(&mut m, &t, &data(), Some(seen("minecraft:plains")), 2);
        assert_eq!(texture(&m, &t, "entity/villager/villager"), None);
        let plains3 = variant("entity/villager/type/plains3");
        assert_eq!(texture(&m, &t, plains), Some(plains3.as_str()));
        // Seed 3: the body's 2 would give plains2; the layer's own 1 + 3 % 3 = 1 is itself.
        choose(&mut m, &t, &data(), None, 3);
        let villager2 = variant("entity/villager/villager2");
        assert_eq!(
            texture(&m, &t, "entity/villager/villager"),
            Some(villager2.as_str())
        );
        assert_eq!(texture(&m, &t, plains), None);
    }

    #[test]
    fn the_facts_a_mob_gives() {
        let mut slime = mob(Species::Slime);
        slime.extra.size = 4;
        assert_eq!(size(&slime), Some(3), "big: the docs' 3");
        slime.extra.size = 1;
        assert_eq!(size(&slime), Some(0));
        let mut phantom = mob(Species::Phantom);
        phantom.extra.size = 5;
        assert_eq!(size(&phantom), Some(5));
        assert_eq!(size(&mob(Species::Sheep)), None);
        let mut shulker = mob(Species::Shulker);
        shulker.extra.color = 16;
        assert_eq!(color(&shulker), None, "16: no colour");
        shulker.extra.color = 3;
        assert_eq!(color(&shulker), Some("light_blue"));
        // A librarian of level 3 matches `professions.1=librarian:3`.
        let t = pack(
            "librarian",
            &[
                (
                    "villager/villager.properties",
                    "textures.1=2\nprofessions.1=librarian:3",
                ),
                ("villager/villager2.png", ""),
            ],
        );
        let mut m = mob(Species::Villager);
        m.extra.profession = crate::mobs::villager::ProfessionState::from_id("minecraft:librarian");
        m.extra.villager_level = 3;
        choose(&mut m, &t, &data(), Some(seen("minecraft:plains")), 0);
        let villager2 = variant("entity/villager/villager2");
        assert_eq!(
            texture(&m, &t, "entity/villager/villager"),
            Some(villager2.as_str())
        );
        m.extra.villager_level = 2;
        choose(&mut m, &t, &data(), None, 0);
        assert_eq!(texture(&m, &t, "entity/villager/villager"), None);
    }

    #[test]
    fn seeds_from_uuid_ints() {
        let m = mob(Species::Sheep);
        // new UUID(1, 2).hashCode() = 3.
        assert_eq!(seed(&m, Some([0, 1, 0, 2])), 3);
        // The low int is unsigned: UUID(0x00000000ffffffff, 0).hashCode() = 0 ^ 0xffffffff.
        assert_eq!(seed(&m, Some([0, -1, 0, 0])), -1);
        assert_eq!(seed(&m, None), 1, "the entity id");
    }

    #[test]
    fn etf_conditions_read_the_mob_and_the_world() {
        const CREEPER: &str = "entity/creeper/creeper";
        let t = pack(
            "etf",
            &[
                (
                    "creeper/creeper.properties",
                    "textures.1=2\ncreeperCharged.1=true\n\
                     textures.2=3\ndimension.2=the_nether\nlight.2=0-7",
                ),
                ("creeper/creeper2.png", ""),
                ("creeper/creeper3.png", ""),
            ],
        );
        let data = data();
        let mut m = mob(Species::Creeper);
        // A creeper draws its type's texture.
        Arc::make_mut(&mut m.kind).texture = CREEPER.into();
        choose(&mut m, &t, &data, Some(seen("minecraft:plains")), 0);
        assert_eq!(texture(&m, &t, CREEPER), None, "no rule matches");
        let dark_nether = Live {
            dimension: Some("minecraft:the_nether"),
            light: Some(4),
            ..Default::default()
        };
        choose_with(&mut m, &t, &data, None, 0, &dark_nether);
        let creeper3 = variant("entity/creeper/creeper3");
        assert_eq!(texture(&m, &t, CREEPER), Some(creeper3.as_str()));
        m.extra.charged = true;
        choose_with(&mut m, &t, &data, None, 0, &dark_nether);
        let creeper2 = variant("entity/creeper/creeper2");
        assert_eq!(texture(&m, &t, CREEPER), Some(creeper2.as_str()));
    }

    #[test]
    fn etf_mob_facts() {
        let mut m = mob(Species::Zombie);
        assert!(!moving(&m));
        m.position.x = 0.5;
        assert!(moving(&m), "sideways since the last tick");
        m.previous = m.position;
        m.position.y = 3.0;
        assert!(!moving(&m), "vertical movement doesn't count");
        assert!(!angry(&m));
        m.extra.anger = 100;
        assert!(angry(&m));
        let (held, worn) = items(&m);
        assert!(held.is_empty() && worn.is_empty());
        m.extra.equipment.set(
            horizon_items::equipment::HEAD,
            Some(horizon_items::items::ItemStack {
                item: "minecraft:carved_pumpkin".into(),
                count: 1,
                damage: 0,
                extra: None,
            }),
        );
        let (held, worn) = items(&m);
        assert!(held.is_empty());
        assert_eq!(worn.len(), 1);
        assert_eq!(&*worn[0], "minecraft:carved_pumpkin");
    }
}
