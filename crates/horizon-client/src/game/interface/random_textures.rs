//! OptiFine random entity textures: each mob's variants, chosen when this window first sees it
//! and checked again once a second, counted in this window's ticks so a frozen world still
//! checks (`horizon_client::mobs::random_textures`). ETF's live conditions (light, distance,
//! team, dimension, language, the wall clock) are read at each check.

use super::Game;
use horizon_client::mobs::Mob;
use horizon_client::mobs::random_textures::{
    Live, Seen, choose_with, clock_now, entity_seed, seed,
};
use horizon_core::geometry::Vec3;
use horizon_optifine::random::{Clock, Weather};

impl Game<'_> {
    pub(super) fn tick_random_textures(&mut self) {
        let res = self.res.clone();
        let textures = res
            .mob_data()
            .random_textures
            .read()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let random_models = res
            .mob_data()
            .cem
            .read()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
            .has_random_models();
        if textures.is_empty() && !random_models {
            return;
        }
        // Read once a tick, and only when some mob checks.
        let mut clock: Option<Clock> = None;
        for i in 0..self.mobs.len() {
            let m = &mut self.mobs[i];
            let id = m.id;
            if !m.random_textures.due(&textures, id) {
                continue;
            }
            let m = &self.mobs[i];
            let seed = seed(m, self.persist.uuids.get(&id).copied());
            let seen = (!m.random_textures.has_seen()).then(|| self.seen_at(m.position));
            let mut live = self.live_at(m);
            live.clock = Some(*clock.get_or_insert_with(clock_now));
            choose_with(
                &mut self.mobs[i],
                &textures,
                res.mob_data(),
                seen,
                seed,
                &live,
            );
        }
    }

    /// What ETF reads of a mob each time its textures are checked.
    fn live_at(&self, m: &Mob) -> Live {
        let at = m.position;
        let (x, y, z) = (
            at.x.floor() as i32,
            at.y.floor() as i32,
            at.z.floor() as i32,
        );
        let light = self.world.light(x, y, z);
        let block = i32::from(light & 15);
        let sky = i32::from(light >> 4) - self.sky_darken();
        let distance = self.player.as_ref().map(|p| {
            let (dx, dy, dz) = (
                p.position.x - at.x,
                p.position.y - at.y,
                p.position.z - at.z,
            );
            (dx * dx + dy * dy + dz * dz).sqrt() as f32
        });
        let (team, teammate) = if self.score.board.teams.is_empty() {
            (None, Some(false))
        } else {
            let team = self.team_with_owner(m.id, || None);
            let mine = self.player_team();
            (
                team.map(|t| t.name.clone()),
                Some(team.zip(mine).is_some_and(|(t, p)| t.name == p.name)),
            )
        };
        Live {
            dimension: Some(self.dim.id()),
            light: Some(block.max(sky).clamp(0, 15)),
            distance,
            team,
            teammate,
            language: Some(self.settings.language.clone()),
            clock: None,
            vehicle_seed: m
                .extra
                .mount
                .map(|v| entity_seed(v, self.persist.uuids.get(&v).copied())),
        }
    }

    /// What OptiFine reads of a mob's surroundings when it first appears.
    fn seen_at(&self, at: Vec3) -> Seen {
        let (x, y, z) = (
            at.x.floor() as i32,
            at.y.floor() as i32,
            at.z.floor() as i32,
        );
        let block = |y| {
            let state = self.pack.assets.registry.state(self.world.block(x, y, z))?;
            let properties = state
                .properties
                .iter()
                .map(|(k, v)| (k.clone(), v.clone()))
                .collect();
            Some((state.name.clone(), properties))
        };
        let weather = &self.world.weather;
        Seen {
            biome: self.biome_name_at(at),
            y,
            blocks: [block(y - 1), block(y)].into_iter().flatten().collect(),
            moon_phase: self.world.day_time.div_euclid(24_000).rem_euclid(8) as i32,
            day_time: self.world.day_time.rem_euclid(24_000) as i32,
            weather: if weather.thundering {
                Weather::Thunder
            } else if weather.raining {
                Weather::Rain
            } else {
                Weather::Clear
            },
        }
    }
}
