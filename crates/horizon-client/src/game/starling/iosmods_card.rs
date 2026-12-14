// game-module-cfg: target_os = "ios"
//! Horizon PE: the iOSMods card that greets the player every time the app opens, over the setup
//! screen or over the title. It names iosmods.xyz in its own blue; a tap on its button opens the
//! site in the system's browser (Safari, or whatever opens `https://`), and a tap beside the card,
//! or Later, puts it away for this run. Every start shows it again: it is a greeting, not a
//! setting, so nothing about it is saved.
use super::Game;
use horizon_client::{
    hud::HudBatch,
    ui_theme::{Face, Ui, color},
};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, Ordering};
use winit::event::{Touch, TouchPhase};

/// The site, opened in the browser.
const SITE: &str = "https://iosmods.xyz";

/// iOSMods' blue, and the shades the card is built from.
const BRAND: u32 = color::hex(0x0A6CFF, 255);
const BRAND_DEEP: u32 = color::hex(0x0950C4, 255);
const BRAND_EDGE: u32 = color::hex(0x4D9BFF, 255);
const BRAND_SOFT: u32 = color::hex(0x0B3D8C, 255);
const INK: u32 = color::hex(0xFFFFFF, 255);
const INK_SOFT: u32 = color::hex(0xCFE4FF, 255);
const ON_BUTTON: u32 = color::hex(0x062F73, 255);

/// Put away for this run (a new process shows it again).
static DISMISSED: AtomicBool = AtomicBool::new(false);

thread_local! {
    /// The two buttons as last drawn (dp): [Mở iosmods.xyz, Để sau].
    static BUTTONS: Cell<[Option<[f32; 4]>; 2]> = const { Cell::new([None, None]) };
}

/// The card greets this run: over the setup, or over the title.
pub(super) fn visible() -> bool {
    !DISMISSED.load(Ordering::Relaxed)
}

/// The card greets a screen the game drew itself (the setup, whose UI is already open).
pub(super) fn draw_in(ui: &mut Ui<'_>) -> bool {
    if !visible() {
        return false;
    }
    let (w, h) = (ui.w, ui.h);
    // The screen behind dims so the card reads on its own.
    ui.fill(0.0, 0.0, w, h, color::with_alpha(0x000000, 0.42));

    let card_w = (w - 40.0).min(420.0);
    let pad = 22.0;
    let inner = card_w - 2.0 * pad;
    let body = [
        "Kho IPA, mod và tiện ích cho iPhone.",
        "Tải miễn phí, cập nhật mỗi ngày.",
    ];
    let lines: Vec<String> = body
        .iter()
        .flat_map(|line| wrap(ui, Face::Regular, 13.5, line, inner))
        .collect();
    let button_h = 44.0;
    let card_h = pad
        + 30.0            // the wordmark
        + 18.0            // the address
        + 12.0
        + lines.len() as f32 * 19.0
        + 14.0
        + 20.0            // the small print
        + 18.0
        + button_h
        + pad;
    let (x, y) = ((w - card_w) / 2.0, ((h - card_h) / 2.0).max(16.0));

    // The card: brand blue, a lighter edge, and a darker band at its foot for the buttons.
    ui.rounded(x, y, card_w, card_h, 20.0, BRAND);
    ui.border(
        x,
        y,
        card_w,
        card_h,
        20.0,
        color::with_alpha(BRAND_EDGE, 0.55),
    );
    let band = y + card_h - pad - button_h - 12.0;
    ui.rounded(
        x + 8.0,
        band,
        card_w - 16.0,
        button_h + 12.0,
        14.0,
        BRAND_SOFT,
    );

    // The wordmark, the address under it.
    let title_y = y + pad - 4.0;
    ui.text_centered(
        Face::Semibold,
        27.0,
        x + card_w / 2.0,
        title_y,
        INK,
        "iOSMODS",
    );
    ui.text_centered(
        Face::Medium,
        13.0,
        x + card_w / 2.0,
        title_y + 34.0,
        INK_SOFT,
        SITE,
    );

    // What the site is, said plainly.
    let mut ty = title_y + 34.0 + 24.0;
    for line in &lines {
        ui.text_centered(Face::Regular, 13.5, x + card_w / 2.0, ty, INK, line);
        ty += 19.0;
    }
    ui.text_centered(
        Face::Regular,
        11.0,
        x + card_w / 2.0,
        ty + 14.0,
        color::with_alpha(INK_SOFT, 0.85),
        "Mở trang bằng trình duyệt của máy",
    );

    // Two buttons, the main one on the right.
    let by = y + card_h - pad - button_h;
    let gap = 12.0;
    let bw = (card_w - 2.0 * pad - gap) / 2.0;
    let main = [x + card_w - pad - bw, by, bw, button_h];
    let later = [x + pad, by, bw, button_h];
    ui.rounded(main[0], main[1], main[2], main[3], 12.0, INK);
    ui.text_centered(
        Face::Semibold,
        15.0,
        main[0] + main[2] / 2.0,
        main[1] + (main[3] - 15.0) / 2.0 - 2.0,
        ON_BUTTON,
        "Mở iosmods.xyz",
    );
    ui.rounded(later[0], later[1], later[2], later[3], 12.0, BRAND_DEEP);
    ui.text_centered(
        Face::Medium,
        15.0,
        later[0] + later[2] / 2.0,
        later[1] + (later[3] - 15.0) / 2.0 - 2.0,
        INK,
        "Để sau",
    );
    BUTTONS.with(|b| b.set([Some(main), Some(later)]));
    true
}

/// A finger on the card: the button under a lifted finger acts, a tap beside it puts it away.
/// True when the card was up and took the touch (nothing under it sees it).
pub(super) fn touch(p: [f32; 2], phase: TouchPhase) -> bool {
    if !visible() {
        return false;
    }
    if phase != TouchPhase::Ended {
        return true;
    }
    let hit = BUTTONS.with(|b| {
        let drawn = b.get();
        drawn.iter().position(|r| r.is_some_and(|r| inside(p, r)))
    });
    if hit == Some(0) {
        // The site in the browser: the tap's own gesture, so iOS opens it where it asked.
        if horizon_client::platform::open_link(SITE) != Some(true) {
            log::warn!("Horizon: the browser did not open {SITE}");
        }
    }
    DISMISSED.store(true, Ordering::Relaxed);
    true
}

fn inside(p: [f32; 2], r: [f32; 4]) -> bool {
    p[0] >= r[0] && p[0] <= r[0] + r[2] && p[1] >= r[1] && p[1] <= r[1] + r[3]
}

/// `text` in lines no wider than `max`, broken between words.
fn wrap(ui: &Ui<'_>, face: Face, size: f32, text: &str, max: f32) -> Vec<String> {
    let mut lines = Vec::new();
    for paragraph in text.lines() {
        let mut line = String::new();
        for word in paragraph.split(' ') {
            let next = if line.is_empty() {
                word.to_owned()
            } else {
                format!("{line} {word}")
            };
            if !line.is_empty() && ui.measure(face, size, &next) > max {
                lines.push(std::mem::replace(&mut line, word.to_owned()));
            } else {
                line = next;
            }
        }
        lines.push(line);
    }
    lines
}

impl Game<'_> {
    /// The card over the title (the setup draws it in its own UI, `draw_in`).
    pub(super) fn draw_iosmods_card(&self, batch: &mut HudBatch) {
        if !visible() {
            return;
        }
        let mut ui = Ui::new(&self.gui.atlas, batch, (-1.0, -1.0));
        draw_in(&mut ui);
        ui.finish();
    }

    /// A finger on the card, before anything under it.
    pub(super) fn iosmods_touch(&mut self, finger: &Touch) -> bool {
        if !visible() {
            return false;
        }
        let [w, h] = self.touch_size();
        let d = density(w as f32, h as f32);
        let p = [finger.location.x as f32 / d, finger.location.y as f32 / d];
        touch(p, finger.phase)
    }
}

/// The dp scale the touch controls use (touch/mod.rs `density`).
fn density(w: f32, h: f32) -> f32 {
    (w / 1040.0).min(h / 700.0).clamp(1.0, 4.0)
}
