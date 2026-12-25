// Tay Punch in the game: settings, the punch motion, the row and page.
use super::Game;
use horizon_client::first_person::tay_punch::{self, Pose};
use horizon_client::mod_api::NativeMod;

const ID: &str = "tay_punch";

/// A number kept by the mod, or `default`.
fn number(game: &Game<'_>, key: &str, default: f32) -> f32 {
    game.native_setting(ID, key)
        .and_then(|v| v.trim().parse::<f32>().ok())
        .filter(|v| v.is_finite())
        .map_or(default, |v| v.clamp(0.5, 3.0))
}

fn on(game: &Game<'_>, key: &str) -> bool {
    game.native_setting(ID, key).is_none_or(|v| v.trim() != "false")
}

pub(super) fn frame(game: &mut Game<'_>) {
    if !game.native_on(ID) {
        tay_punch::set(None);
        return;
    }
    let swing = game.swing.animation.clamp(0.0, 1.0);
    let punch = if on(game, "punch") {
        (swing * std::f32::consts::PI).sin()
    } else {
        0.0
    };
    tay_punch::set(Some(Pose {
        length: number(game, "length", 1.4),
        size: number(game, "size", 1.0),
        held_arm: on(game, "held"),
        punch,
    }));
}

pub(super) fn list(mods: &mut Vec<NativeMod>) {
    mods.push(NativeMod {
        id: ID.into(),
        title: "Tay Punch 1.0.0".into(),
        description: "Chỉnh tay dài và to bằng nút + và −, hiện tay khi cầm đồ, đấm vươn tới. \
            Hãy tắt Punchy PE và Punchy khi dùng."
            .into(),
        keys: Vec::new(),
    });
}

pub(super) fn page(game: &Game<'_>, mod_id: &str, labels: &mut Vec<String>) {
    if mod_id != ID {
        return;
    }
    let length = number(game, "length", 1.4);
    let size = number(game, "size", 1.0);
    let word = |v| if v { "BẬT" } else { "TẮT" };
    labels.push(format!("Tay dài hơn (+): {length:.1}"));
    labels.push(format!("Tay ngắn lại (−): {length:.1}"));
    labels.push(format!("Tay to hơn (+): {size:.1}"));
    labels.push(format!("Tay nhỏ lại (−): {size:.1}"));
    labels.push(format!("Hiện tay khi cầm đồ: {}", word(on(game, "held"))));
    labels.push(format!("Đấm vươn tới: {}", word(on(game, "punch"))));
}

pub(super) fn page_click(game: &Game<'_>, mod_id: &str, button: usize) {
    if mod_id != ID {
        return;
    }
    let step = |key, default, by: f32| {
        let next = (number(game, key, default) + by).clamp(0.5, 3.0);
        game.native_set_setting(ID, key, &format!("{next:.1}"));
    };
    let flip = |key| {
        let next = if on(game, key) { "false" } else { "true" };
        game.native_set_setting(ID, key, next);
    };
    match button {
        0 => step("length", 1.4, 0.2),
        1 => step("length", 1.4, -0.2),
        2 => step("size", 1.0, 0.1),
        3 => step("size", 1.0, -0.1),
        4 => flip("held"),
        5 => flip("punch"),
        _ => {}
    }
}
