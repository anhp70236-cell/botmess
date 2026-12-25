// Attack while blocking with a shield. Vanilla drops every attack click while an item is in
// use; this takes those clicks first and attacks the entity under the crosshair.
use super::{Game, Screen};
use horizon_client::interaction_input::InteractionWorld;
use horizon_client::mod_api::NativeMod;

const ID: &str = "shield_attack";

// ---- settings (both off until the player turns them on) ------------------------------

fn flag(game: &Game<'_>, key: &str) -> bool {
    game.native_setting(ID, key).is_some_and(|v| v.trim() == "true")
}

fn toggle(game: &Game<'_>, key: &str) {
    let next = if flag(game, key) { "false" } else { "true" };
    game.native_set_setting(ID, key, next);
}

// ---- the attack ----------------------------------------------------------------------

/// Counts the queued attack clicks by running them against a world that does nothing else.
#[derive(Default)]
struct Clicks(u32);

impl InteractionWorld for Clicks {
    fn pick_hit_result(&mut self) {}
    fn release_hit_result(&mut self) {}
    fn using_item(&self) -> bool {
        false
    }
    fn release_using(&mut self) {}
    fn start_attack(&mut self) -> bool {
        self.0 += 1;
        false
    }
    fn start_use(&mut self, _: bool) {}
    fn pick(&mut self) {}
    fn use_delay(&self) -> u32 {
        1
    }
    fn continue_attack(&mut self, _: bool) {}
}

fn shield_raised(game: &Game<'_>) -> bool {
    let Some((slot, _)) = game.using else {
        return false;
    };
    let stack = if slot == super::shield::OFFHAND_SLOT {
        game.offhand.as_ref()
    } else {
        game.inventory.get(slot).and_then(Option::as_ref)
    };
    stack.is_some_and(|s| &*s.item == "minecraft:shield")
}

pub(super) fn before_input(game: &mut Game<'_>) {
    if !game.native_on(ID) || !flag(game, "enabled") || !shield_raised(game) {
        return;
    }
    // Someone else's server: only if the player asked for it.
    if game.integrated.is_none() && !flag(game, "servers") {
        return;
    }
    if game.screen != Screen::Playing || game.sleeping.is_some() || game.screen_over_playing() {
        return;
    }
    let Some(remote) = game.remote.as_mut() else {
        return;
    };
    // The game would clear all three queues this tick anyway (an item is in use).
    let mut queued = remote.input.take_queued();
    let mut clicks = Clicks::default();
    queued.tick(&mut clicks, false, false);
    for _ in 0..clicks.0 {
        // Entities only: mining cannot continue while an item is in use.
        if game.pick_entity_hit().is_some() {
            game.remote_start_attack();
        }
    }
}

// ---- the mod's row and page ----------------------------------------------------------

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    mods.push(NativeMod {
        id: ID.into(),
        title: "Shield Attack 1.0.0".into(),
        description: "Đang giơ khiên vẫn chém được mob và người chơi. Mặc định TẮT. \
            Bật trên server người khác có thể bị cấm vì tính là hack."
            .into(),
        keys: Vec::new(),
    });
}

pub(super) fn page(game: &Game<'_>, mod_id: &str, labels: &mut Vec<String>) {
    if mod_id != ID {
        return;
    }
    let word = |key| if flag(game, key) { "BẬT" } else { "TẮT" };
    labels.push(format!("Giơ khiên vẫn chém: {}", word("enabled")));
    labels.push(format!("Cả trên server người khác: {}", word("servers")));
}

pub(super) fn page_click(game: &Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    match button {
        0 => toggle(game, "enabled"),
        1 => toggle(game, "servers"),
        _ => {}
    }
}
