// Draws Orbital Laser's `Shape` list into a `HudBatch` using anti-aliased `hud_vector` primitives.
use crate::game::orbital_core::horizon_sdk::ui::{
    Align, Draw, LabelStyle, Point, Rect, Shape, Stroke, label_size,
};
use horizon_client_render::hud::{HudAtlas, HudBatch, HudVertex, rgba};
use horizon_client_render::hud_vector::{Line, Pen, argb, white_uv};

fn color(c: u32) -> u32 {
    let [a, r, g, b] = c.to_be_bytes();
    rgba(r, g, b, a)
}

fn to_line(s: Stroke) -> Option<Line> {
    if !s.width.is_finite() || s.width <= 0.0 || s.color >> 24 == 0 {
        return None;
    }
    let dash =
        (s.dash_on.is_finite() && s.dash_off.is_finite() && s.dash_on > 0.0 && s.dash_off > 0.0)
            .then_some((s.dash_on, s.dash_off));
    Some(Line {
        width: s.width,
        color: argb(s.color),
        dash,
    })
}

fn angle_close(a: f32, b: f32, tol: f32) -> bool {
    let d = (a - b).rem_euclid(std::f32::consts::TAU);
    d <= tol || std::f32::consts::TAU - d <= tol
}

fn find_shared_edges(scale: f32, sectors: &[([f32; 2], f32, f32, f32, f32)]) -> Vec<[bool; 4]> {
    let s = if scale.is_finite() && scale > 0.0 {
        scale
    } else {
        1.0
    };
    let pos_tol = 0.75 / s;
    let mut out = vec![[false; 4]; sectors.len()];
    for i in 0..sectors.len() {
        let (ci, r0i, r1i, a0i, a1i) = sectors[i];
        if r1i.is_nan() || r0i.is_nan() || a1i.is_nan() || a0i.is_nan() || r1i <= r0i || a1i <= a0i
        {
            continue;
        }
        let ang_tol = (0.75 / (r1i.max(1.0) * s)).min(0.05);
        for j in (i + 1)..sectors.len() {
            let (cj, r0j, r1j, a0j, a1j) = sectors[j];
            if (ci[0] - cj[0]).abs() > pos_tol || (ci[1] - cj[1]).abs() > pos_tol {
                continue;
            }
            if r1j.is_nan()
                || r0j.is_nan()
                || a1j.is_nan()
                || a0j.is_nan()
                || r1j <= r0j
                || a1j <= a0j
            {
                continue;
            }
            let same_radii = (r0i - r0j).abs() <= pos_tol && (r1i - r1j).abs() <= pos_tol;
            if same_radii {
                if angle_close(a1i, a0j, ang_tol) {
                    out[i][3] = true;
                    out[j][2] = true;
                }
                if angle_close(a0i, a1j, ang_tol) {
                    out[i][2] = true;
                    out[j][3] = true;
                }
            }
            let same_angles = angle_close(a0i, a0j, ang_tol) && angle_close(a1i, a1j, ang_tol);
            if same_angles {
                if (r1i - r0j).abs() <= pos_tol {
                    out[i][1] = true;
                    out[j][0] = true;
                }
                if (r0i - r1j).abs() <= pos_tol {
                    out[i][0] = true;
                    out[j][1] = true;
                }
            }
        }
    }
    out
}

fn draw_image(
    batch: &mut HudBatch,
    atlas: &HudAtlas,
    name: &str,
    r: Rect,
    cx: f32,
    cy: f32,
    tint: u32,
    angle: f32,
) {
    if !(r.w > 0.0
        && r.h > 0.0
        && r.x.is_finite()
        && r.y.is_finite()
        && r.w.is_finite()
        && r.h.is_finite())
    {
        return;
    }
    let x = cx + r.x;
    let y = cy + r.y;
    let start = batch.vertices.len();
    if let Some(sp) = atlas.sprites.get(name).or_else(|| {
        name.strip_prefix("minecraft:")
            .and_then(|s| atlas.sprites.get(s))
    }) {
        batch.rect_uv(x, y, r.w, r.h, *sp, color(tint));
    } else {
        batch.picture(atlas, name, x, y, r.w, r.h, color(tint));
    }
    if angle.is_finite() && angle != 0.0 && batch.vertices.len() > start {
        let (mx, my) = (x + r.w * 0.5, y + r.h * 0.5);
        let (sn, cs) = angle.sin_cos();
        for v in &mut batch.vertices[start..] {
            let dx = v.pos[0] - mx;
            let dy = v.pos[1] - my;
            v.pos = [mx + dx * cs - dy * sn, my + dx * sn + dy * cs];
        }
    }
}

fn draw_label(
    batch: &mut HudBatch,
    atlas: &HudAtlas,
    text: &str,
    at: Point,
    style: LabelStyle,
    cx: f32,
    cy: f32,
) {
    if style.color >> 24 == 0 || text.is_empty() || !at.x.is_finite() || !at.y.is_finite() {
        return;
    }
    let size = label_size(style.size, batch.scale);
    let w = HudBatch::text_width(atlas, text) * size;
    let x = cx + at.x
        - match style.align {
            Align::Left => 0.0,
            Align::Center => w * 0.5,
            Align::Right => w,
        };
    let y = cy + at.y;
    let start = batch.vertices.len();
    batch.text(atlas, text, x, y, color(style.color), style.shadow);
    if (size - 1.0).abs() > 1e-4 {
        batch.scale_since(start, x, y, size, size);
    }
}

fn draw_basic(
    batch: &mut HudBatch,
    atlas: &HudAtlas,
    d: &Draw,
    cx: f32,
    cy: f32,
    draw_item: &mut impl FnMut(&mut HudBatch, &str, &str, f32, f32, f32),
) {
    match d {
        Draw::Fill((r, c)) => {
            batch.fill(
                atlas,
                cx + r.x,
                cy + r.y,
                r.w.max(0.0),
                r.h.max(0.0),
                color(*c),
            );
        }
        Draw::Quad((p, c)) if p.len() >= 4 => {
            let uv = white_uv(atlas);
            let col = color(*c);
            let v = |q: Point| HudVertex {
                pos: [cx + q.x, cy + q.y],
                uv,
                color: col,
                depth: 0.0,
                glint_uv: [0.0; 2],
                text: 0,
            };
            batch.vertices.extend_from_slice(&[
                v(p[0]),
                v(p[1]),
                v(p[2]),
                v(p[0]),
                v(p[2]),
                v(p[3]),
            ]);
        }
        Draw::Quad(_) => {}
        Draw::Sprite((name, r, c)) => {
            if let Some(sp) = atlas.sprites.get(name.as_str()).or_else(|| {
                name.strip_prefix("minecraft:")
                    .and_then(|s| atlas.sprites.get(s))
            }) {
                batch.rect_uv(
                    cx + r.x,
                    cy + r.y,
                    r.w.max(0.0),
                    r.h.max(0.0),
                    *sp,
                    color(*c),
                );
            }
        }
        Draw::Item((item, model, at, scale)) => {
            let scale = if scale.is_finite() {
                scale.clamp(0.25, 8.0)
            } else {
                1.0
            };
            draw_item(batch, item, model, cx + at.x, cy + at.y, scale);
        }
        Draw::Text((text, at, c, centred)) => {
            let x = if *centred {
                cx + at.x - (HudBatch::text_width(atlas, text) * 0.5).floor()
            } else {
                cx + at.x
            };
            batch.text(atlas, text, x, cy + at.y, color(*c), true);
        }
    }
}

pub fn draw(
    batch: &mut HudBatch,
    atlas: &HudAtlas,
    shapes: &[Shape],
    cx: f32,
    cy: f32,
    mut draw_item: impl FnMut(&mut HudBatch, &str, &str, f32, f32, f32),
) {
    let white = white_uv(atlas);
    let scale = batch.scale;
    let shared: Vec<[bool; 4]> = {
        let mut indices = Vec::with_capacity(shapes.len());
        let mut specs = Vec::with_capacity(shapes.len());
        for (i, s) in shapes.iter().enumerate() {
            if let Shape::Sector((sec, inner_c, outer_c, _)) = s
                && (*inner_c >> 24 != 0 || *outer_c >> 24 != 0)
                && sec.center.x.is_finite()
                && sec.center.y.is_finite()
                && sec.inner.is_finite()
                && sec.outer.is_finite()
                && sec.start.is_finite()
                && sec.end.is_finite()
            {
                let (a0, a1) = (sec.start.min(sec.end), sec.start.max(sec.end));
                indices.push(i);
                specs.push((
                    [cx + sec.center.x, cy + sec.center.y],
                    sec.inner.max(0.0),
                    sec.outer,
                    a0,
                    a1,
                ));
            }
        }
        let found = find_shared_edges(scale, &specs);
        let mut out = vec![[false; 4]; shapes.len()];
        for (idx, sh) in indices.into_iter().zip(found) {
            out[idx] = sh;
        }
        out
    };

    for (idx, shape) in shapes.iter().enumerate() {
        match shape {
            Shape::Basic(d) => draw_basic(batch, atlas, d, cx, cy, &mut draw_item),
            Shape::Sector((s, inner_c, outer_c, border)) => {
                if !(s.center.x.is_finite()
                    && s.center.y.is_finite()
                    && s.inner.is_finite()
                    && s.outer.is_finite()
                    && s.start.is_finite()
                    && s.end.is_finite())
                {
                    continue;
                }
                let c = [cx + s.center.x, cy + s.center.y];
                let (a0, a1) = (s.start.min(s.end), s.start.max(s.end));
                let mut pen = Pen::new(batch, white);
                pen.sector(
                    c,
                    s.inner.max(0.0),
                    s.outer,
                    a0,
                    a1,
                    argb(*inner_c),
                    argb(*outer_c),
                    shared[idx],
                );
                if let Some(st) = *border
                    && let Some(line) = to_line(st)
                {
                    pen.sector_outline(c, s.inner.max(0.0), s.outer, a0, a1, &line);
                }
            }
            Shape::Line((pts, st, closed)) => {
                if let Some(line) = to_line(*st) {
                    let pts: Vec<[f32; 2]> = pts
                        .iter()
                        .take(2048)
                        .filter(|p| p.x.is_finite() && p.y.is_finite())
                        .map(|p| [cx + p.x, cy + p.y])
                        .collect();
                    Pen::new(batch, white).line(&pts, *closed, &line);
                }
            }
            Shape::Fan((center, rim, center_c, rim_c)) => {
                if !(center.x.is_finite() && center.y.is_finite()) {
                    continue;
                }
                let rim: Vec<[f32; 2]> = rim
                    .iter()
                    .take(2048)
                    .filter(|p| p.x.is_finite() && p.y.is_finite())
                    .map(|p| [cx + p.x, cy + p.y])
                    .collect();
                Pen::new(batch, white).fan(
                    [cx + center.x, cy + center.y],
                    &rim,
                    argb(*center_c),
                    argb(*rim_c),
                );
            }
            Shape::Rounded((r, radius, fill, border)) => {
                if !(r.w > 0.0
                    && r.h > 0.0
                    && r.x.is_finite()
                    && r.y.is_finite()
                    && r.w.is_finite()
                    && r.h.is_finite())
                {
                    continue;
                }
                let line = border.and_then(to_line);
                Pen::new(batch, white).rounded(
                    cx + r.x,
                    cy + r.y,
                    r.w,
                    r.h,
                    *radius,
                    argb(*fill),
                    line.as_ref(),
                );
            }
            Shape::Image((name, r, tint, angle)) => {
                draw_image(batch, atlas, name, *r, cx, cy, *tint, *angle)
            }
            Shape::Label((text, at, style)) => draw_label(batch, atlas, text, *at, *style, cx, cy),
        }
    }
}

pub fn draw_shapes(game: &crate::game::Game<'_>, batch: &mut HudBatch, shapes: &[Shape]) {
    let atlas = game.orbital_gui_atlas();
    draw(
        batch,
        atlas,
        shapes,
        0.0,
        0.0,
        |b, item, model, x, y, scale| {
            game.orbital_draw_item_model(b, item, model, x, y, scale);
        },
    );
}
