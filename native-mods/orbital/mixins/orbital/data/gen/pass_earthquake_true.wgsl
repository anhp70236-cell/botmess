// Orbital Laser's post pass (capability `render`): one full-screen pass over the
// world, drawn after any shader pack. Everything is anchored in the world by
// rebuilding each pixel's position from the depth buffer and the camera
// matrices, or by tracing the view ray against shapes placed in the world
// (planes, cylinders, a volume). Nothing is painted flat on the screen except
// the lens: bloom, a streak, the flash.
//
// The mod hands it sixteen numbers each frame, `frame.mod_params`:
//   [0] target x, y, z (the point hit), strike clock in seconds
//   [1] hit block centre x, z, the wings' facing (radians: towards the player, the mothership points away), laser
//   [2] seed, intensity, capture mode (0 off, 3 video capture), hit block y
//   [3] the mothership's approach (0 towards the player, 1 from behind them, 2 from their left, 3 from their right,
//       4 from overhead), and how it arrives (0 snap, 1 unfold, 2 warp); unused by the others
//
// Lasers:
//   0 Plasma   a raging plasma beam, forked lightning, a churning fireball, a smoke plume
//   1 Godly    the clouds part, a calm pillar of light comes down, halo rings and wings stand
//              in the sky, six pillars of light land round a golden sigil, a dome of light
//   2 Black hole  a singularity over the target bends the light round it; an accretion disk, a jet
//              out of both poles, the land dragged in, and it evaporates in a flash (`singularity`)
//   3 Meteor storm  meteors pound the land round the target, then one the size of a hill lands on it: a
//              fireball, a shockwave, ejecta across the sky and a sky gone brown with dust (`meteor_storm`)
//   4 Mothership  a slab of dark metal a kilometre long drops out of hyperspace over the target and stops dead, its
//              shadow on the land; its emitters' green beams meet under it, and one beam comes down and sweeps away,
//              cutting a molten trench; then it is gone (`mothership`)
//   5 Downfall  its own pass (shaders/downfall.wgsl, after everything here up to fs_main): the mothership brought down
//              by a meteor, its black hole engine rupturing (`downfall`). [3].z there is how far downrange its stern
//              comes to rest. Kept out of this pass so its size costs the other lasers nothing.

// A live-tuned number (mod/src/tune.rs): the value in `slot` of the block at the end of mod_data, or `d` when the
// laser sends none. A pass that reads tune_knob must not size its own tables by arrayLength(&mod_data).
const TUNE_SLOTS: u32 = 16u;
fn tune_knob(slot: u32, d: f32) -> f32 {
    let n = arrayLength(&mod_data);
    if (n < TUNE_SLOTS + 1u || mod_data[n - 1u] != 0x54554E45u || slot >= TUNE_SLOTS) {
        return d;
    }
    return bitcast<f32>(mod_data[n - 1u - TUNE_SLOTS + slot]);
}
fn target_x() -> f32 { return frame.mod_params[0].x; }
fn target_y() -> f32 { return frame.mod_params[0].y; }
fn target_z() -> f32 { return frame.mod_params[0].z; }
fn anchor_x() -> f32 { return frame.mod_params[1].x; }
fn anchor_z() -> f32 { return frame.mod_params[1].y; }
fn wing_a() -> f32 { return frame.mod_params[1].z; }
fn laser() -> f32 { return frame.mod_params[1].w; }
fn seed_v() -> f32 { return frame.mod_params[2].x; }
fn intensity_v() -> f32 { return max(frame.mod_params[2].y, 0.05); }
fn capture() -> f32 { return frame.mod_params[2].z; }
fn block_y() -> f32 { return frame.mod_params[2].w; }
fn approach() -> i32 { return i32(frame.mod_params[3].x + 0.5); }
// The ship lasers' own light, in the colour picked for them (frame.mod_params[3].w: 0 green, the Mothership's own, 1 red,
// 2 amber, 3 blue, 4 violet, 5 white): their green lights taken through a matrix (each column what that channel turns
// into). Green leaves them exactly as they are.
fn ship_tint(c: vec3<f32>) -> vec3<f32> {
    let i = i32(frame.mod_params[3].w + 0.5);
    if (i <= 0) {
        return c;
    }
    var m = mat3x3<f32>(0.25, 0.25, 0.25, 0.62, 0.65, 0.68, 0.1, 0.1, 0.1);
    switch i {
        case 1: { m = mat3x3<f32>(0.2, 0.35, 0.0, 1.0, 0.1, 0.03, 0.0, 0.0, 0.2); }
        case 2: { m = mat3x3<f32>(0.2, 0.3, 0.0, 1.0, 0.55, 0.05, 0.0, 0.0, 0.15); }
        case 3: { m = mat3x3<f32>(0.1, 0.1, 0.2, 0.12, 0.45, 1.0, 0.0, 0.1, 0.3); }
        case 4: { m = mat3x3<f32>(0.2, 0.2, 0.1, 0.7, 0.12, 1.0, 0.0, 0.0, 0.3); }
        default: {}
    }
    return m * c;
}
fn arrival_style() -> i32 { return i32(frame.mod_params[3].y + 0.5); }

const TAU: f32 = 6.2831853;
const T_FIRE: f32 = 4.0;
const PILLAR_R: f32 = 40.0;       // keep in step with strike.py: GODLY_PILLAR_R, GODLY_PILLAR_A0
const PILLAR_A0: f32 = 0.5235988;
const SIGIL_R1: f32 = 31.0;       // the inner etched ring (godly bowl_r + 3)

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn hash31(p: vec3<f32>) -> f32 {
    return fract(sin(dot(p, vec3<f32>(127.1, 311.7, 74.7))) * 43758.5453);
}

fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = hash21(i);
    let b = hash21(i + vec2<f32>(1.0, 0.0));
    let c = hash21(i + vec2<f32>(0.0, 1.0));
    let d = hash21(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    let o = vec2<f32>(17.3, 9.1);
    let q1 = p * 2.03 + o;
    let q2 = q1 * 2.03 + o;
    let q3 = q2 * 2.03 + o;
    let q4 = q3 * 2.03 + o;
    return 0.5 * vnoise(p) + 0.25 * vnoise(q1) + 0.125 * vnoise(q2) + 0.0625 * vnoise(q3) + 0.03125 * vnoise(q4);
}

fn vnoise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = mix(hash31(i), hash31(i + vec3<f32>(1.0, 0.0, 0.0)), u.x);
    let b = mix(hash31(i + vec3<f32>(0.0, 1.0, 0.0)), hash31(i + vec3<f32>(1.0, 1.0, 0.0)), u.x);
    let c = mix(hash31(i + vec3<f32>(0.0, 0.0, 1.0)), hash31(i + vec3<f32>(1.0, 0.0, 1.0)), u.x);
    let d = mix(hash31(i + vec3<f32>(0.0, 1.0, 1.0)), hash31(i + vec3<f32>(1.0, 1.0, 1.0)), u.x);
    return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}

fn fbm3(p: vec3<f32>) -> f32 {
    let q = p * 2.07 + vec3<f32>(5.1, 1.3, 7.7);
    let r = q * 2.11 + vec3<f32>(2.9, 8.3, 4.1);
    return 0.55 * vnoise3(p) + 0.3 * vnoise3(q) + 0.15 * vnoise3(r);
}

// Cheaper noise for the heavy passes (the black hole, the meteor storm): an integer hash (PCG) instead of sin.
fn pcg(x: u32) -> u32 {
    let s = x * 747796405u + 2891336453u;
    let w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}
fn fh21(p: vec2<f32>) -> f32 {
    let q = bitcast<vec2<u32>>(vec2<i32>(floor(p)));
    return f32(pcg(q.x ^ pcg(q.y))) * (1.0 / 4294967295.0);
}
fn fh31(p: vec3<f32>) -> f32 {
    let q = bitcast<vec3<u32>>(vec3<i32>(floor(p)));
    return f32(pcg(q.x ^ pcg(q.y ^ pcg(q.z)))) * (1.0 / 4294967295.0);
}
fn fvnoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(fh21(i), fh21(i + vec2<f32>(1.0, 0.0)), u.x), mix(fh21(i + vec2<f32>(0.0, 1.0)), fh21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn ffbm(p: vec2<f32>) -> f32 {
    return 0.55 * fvnoise(p) + 0.3 * fvnoise(p * 2.03 + vec2<f32>(17.3, 9.1)) + 0.15 * fvnoise(p * 4.1 + vec2<f32>(3.1, 5.7));
}
fn fvnoise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = mix(fh31(i), fh31(i + vec3<f32>(1.0, 0.0, 0.0)), u.x);
    let b = mix(fh31(i + vec3<f32>(0.0, 1.0, 0.0)), fh31(i + vec3<f32>(1.0, 1.0, 0.0)), u.x);
    let c = mix(fh31(i + vec3<f32>(0.0, 0.0, 1.0)), fh31(i + vec3<f32>(1.0, 0.0, 1.0)), u.x);
    let d = mix(fh31(i + vec3<f32>(0.0, 1.0, 1.0)), fh31(i + vec3<f32>(1.0, 1.0, 1.0)), u.x);
    return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}
fn ffbm3(p: vec3<f32>) -> f32 {
    return 0.62 * fvnoise3(p) + 0.38 * fvnoise3(p * 2.07 + vec3<f32>(5.1, 1.3, 7.7));
}

fn lava_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.02, 0.0, 0.0), vec3<f32>(0.7, 0.05, 0.0), smoothstep(0.0, 0.3, h));
    c = mix(c, vec3<f32>(1.0, 0.38, 0.02), smoothstep(0.25, 0.55, h));
    c = mix(c, vec3<f32>(1.0, 0.85, 0.35), smoothstep(0.5, 0.8, h));
    c = mix(c, vec3<f32>(1.0, 1.0, 1.0), smoothstep(0.8, 1.0, h));
    return c;
}

fn gold_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.12, 0.05, 0.0), vec3<f32>(0.85, 0.45, 0.05), smoothstep(0.0, 0.3, h));
    c = mix(c, vec3<f32>(1.0, 0.82, 0.3), smoothstep(0.25, 0.6, h));
    c = mix(c, vec3<f32>(1.0, 0.98, 0.9), smoothstep(0.6, 1.0, h));
    return c;
}

// The plasma fireball's colour by temperature: smoke, a violet-blue body, cyan, then white.
fn plasma_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.0), vec3<f32>(0.35, 0.08, 0.6), smoothstep(0.05, 0.3, h));
    c = mix(c, vec3<f32>(0.3, 0.6, 2.2), smoothstep(0.25, 0.55, h));
    c = mix(c, vec3<f32>(1.2, 2.0, 3.0), smoothstep(0.5, 0.8, h));
    c = mix(c, vec3<f32>(4.0, 4.0, 4.2), smoothstep(0.8, 1.0, h));
    return c;
}

// 1 when `theme` is i, else 0 (the option arrives as a float).
fn th_is(i: f32) -> f32 {
    return 1.0 - step(0.5, abs(laser() - i));
}

fn pick2(a: vec3<f32>, b: vec3<f32>) -> vec3<f32> {
    return a * th_is(0.0) + b * th_is(1.0);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

fn target_pos() -> vec3<f32> {
    var v = vec3<f32>(0.0);
    v.x = target_x();
    v.y = target_y();
    v.z = target_z();
    return v;
}

fn anchor_xz() -> vec2<f32> {
    var v = vec2<f32>(0.0);
    v.x = anchor_x();
    v.y = anchor_z();
    return v;
}

fn wing_dirs() -> vec4<f32> {
    // xy: the wings' facing (towards the shooter), zw: the span direction, both in the xz plane
    let a = wing_a();
    let c = cos(a);
    let s = sin(a);
    return vec4<f32>(c, s, -s, c);
}

// The strike's clock (it starts at 0 when the designator fires): the mod gives its whole ticks, and the frame's partial
// tick (frame.time.w, the one the camera is drawn at) carries it on between them, so what it moves stays in step with a
// moving camera (the mod's own count of the time since its tick ran ahead of or behind the camera's by up to a frame:
// what flies jittered against the camera as it moved).
fn now() -> f32 {
    return frame.mod_params[0].w + frame.time.w * 0.05;
}

// What frame.camera_position's f32 rounding leaves out of where the camera is (the fork's api-10 prelude): for a
// difference from it taken first, then less this, exact far from the world's origin.
fn camera_rest() -> vec3<f32> {
    return frame.camera_rest.xyz;
}

fn phase_time() -> f32 {
    return now();
}

// Screen uv of a camera-relative world point; z < 0 when behind the camera.
fn project_rel(p: vec3<f32>) -> vec3<f32> {
    let clip = frame.projection * (frame.view * vec4<f32>(p, 1.0));
    let ndc = clip.xy / max(abs(clip.w), 1e-4);
    return vec3<f32>(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5, select(-1.0, 1.0, clip.w > 0.0));
}

fn bolt_disp(len: f32, u: f32, seed: f32, tq: f32) -> f32 {
    let amp = len * 0.2;
    let n1 = (vnoise(vec2<f32>(u * 4.0 + seed, tq)) - 0.5) * 2.0;
    let n2 = (vnoise(vec2<f32>(u * 13.0 + seed * 3.1, tq * 1.7)) - 0.5) * 2.0;
    let n3 = (vnoise(vec2<f32>(u * 41.0 + seed * 5.3, tq * 2.3)) - 0.5) * 2.0;
    return (n1 * amp + n2 * amp * 0.38 + n3 * amp * 0.12) * smoothstep(0.0, 0.1, u);
}

// x: hot core, y: soft glow, z: position along the bolt (0 at its root)
fn bolt_line(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, seed: f32, tq: f32, wid: f32) -> vec3<f32> {
    let ab = b - a;
    let len = max(length(ab), 1.0e-4);
    let dir = ab / len;
    let nrm = vec2<f32>(-dir.y, dir.x);
    let ap = p - a;
    let u = clamp(dot(ap, dir) / len, 0.0, 1.0);
    let off = dot(ap, nrm) - bolt_disp(len, u, seed, tq);
    let along = dot(ap, dir) - u * len;
    let d = length(vec2<f32>(off, along));
    let w = wid * (1.0 - 0.75 * u);
    let core = exp(-pow(d / w, 2.0));
    let g = 1.0 / (1.0 + pow(d / (w * 3.0), 2.0));
    return vec3<f32>(core, g * g, u);
}

// Soft capsule between two points of a plane (world units): x = hot core, y = glow. Thinner towards the far end.
fn seg_soft(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, w: f32) -> vec2<f32> {
    let ab = b - a;
    let l2 = max(dot(ab, ab), 1.0e-8);
    let u = clamp(dot(p - a, ab) / l2, 0.0, 1.0);
    let d = length(p - (a + ab * u));
    let ww = w * (1.0 - 0.65 * u);
    return vec2<f32>(exp(-pow(d / ww, 2.0)), 1.0 / (1.0 + pow(d / (ww * 4.0), 2.0)));
}

// Distance-based edge of one equilateral triangle (circumradius R) at polar (r, ang); its edges face ang = 0, 120, 240 degrees.
fn tri_line(r: f32, ang: f32, R: f32, w: f32) -> f32 {
    let sector = TAU / 3.0;
    let a = ang - floor(ang / sector + 0.5) * sector;
    let d = r * cos(a) - R * 0.5;
    return exp(-pow(d / w, 2.0)) * (1.0 - smoothstep(R * 0.98, R * 1.04, r));
}

// Distance from the view ray to a vertical axis at xz `c` (camera-relative): x = ray distance at closest approach,
// y = distance from the axis there, z = height of that point. x < 0 when the axis is behind.
fn axis_hit(c: vec2<f32>, v2: vec2<f32>, vv: f32, cam_y: f32, rdy: f32) -> vec3<f32> {
    var t = length(c);
    var d = length(c);
    if (vv > 1.0e-5) {
        t = dot(c, v2) / vv;
        d = length(c - v2 * t);
    }
    return vec3<f32>(t, d, cam_y + rdy * t);
}

// ---- laser 2: the black hole ----------------------------------------------------------------
// A singularity hangs over the target. Light is bent round it by marching each view ray that passes near it through
// the hole's gravity (the photon orbit equation, r'' = -1.5 h^2 r / |r|^5, in horizon radii): rays that fall in are
// black, rays that cross the disk pick up its light, and the rest resample the scene (or the starry sky) in the
// direction they leave in. Its jet is a vertical column like the other lasers' beams.

const HOLE_H: f32 = 28.0;         // keep in step with strike.rs: HOLE_H, BH_END
const BH_END: f32 = 10.0;
const BH_RS: f32 = 3.6;           // the horizon's radius, in blocks
const DISK_IN: f32 = 2.6;         // the accretion disk, in horizon radii
const DISK_OUT: f32 = 9.0;
const LENS_R: f32 = 12.0;         // how far out light is bent, in horizon radii

// A dark sky of stars and violet haze, looking along `d`.
fn bh_sky(d: vec3<f32>, seed: f32) -> vec3<f32> {
    let q = d * 140.0;
    let f = fract(q) - 0.5;
    let h = fh31(floor(q) + vec3<f32>(seed));
    let star = step(0.975, h) * exp(-dot(f, f) * 40.0) * (0.5 + 4.0 * fract(h * 37.0));
    let tint = mix(vec3<f32>(0.7, 0.8, 1.25), vec3<f32>(1.25, 0.9, 0.7), fract(h * 91.0));
    let neb = ffbm3(d * 2.6 + vec3<f32>(seed * 0.01));
    let neb2 = ffbm3(d * 6.0 - vec3<f32>(2.0, 0.0, 1.0));
    let haze = vec3<f32>(0.10, 0.02, 0.17) * smoothstep(0.4, 0.85, neb) + vec3<f32>(0.02, 0.04, 0.13) * smoothstep(0.5, 0.9, neb2);
    return tint * star + haze;
}

// The disk's colour by temperature: dull red at the rim, orange, white, then blue-white at the inner edge.
fn disk_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.0), vec3<f32>(0.7, 0.07, 0.02), smoothstep(0.0, 0.25, h));
    c = mix(c, vec3<f32>(2.4, 0.75, 0.12), smoothstep(0.2, 0.5, h));
    c = mix(c, vec3<f32>(3.4, 2.5, 1.35), smoothstep(0.45, 0.75, h));
    c = mix(c, vec3<f32>(3.2, 3.6, 5.0), smoothstep(0.75, 1.0, h));
    return c;
}

// The scene at `uvs`, dimmed, its sky turned to the black hole's starry dark (seen along `dir`).
fn bh_scene(uvs: vec2<f32>, dir: vec3<f32>, seed: f32, sky_env: f32, dim: f32) -> vec3<f32> {
    let c = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uvs, 0.0).rgb) * dim;
    if (is_sky(depth_at(uvs))) {
        return mix(c, bh_sky(dir, seed), sky_env * 0.94);
    }
    return c;
}

// ---- the black hole's debris: blocks torn out of the ground, spiralling in, eaten or flung ----
// strike.rs tears the same blocks out of the ground at the same moments (debris_*): keep the formulas in step.
const DEBRIS: i32 = 160;

fn debris_angle(fi: f32, seed: f32) -> f32 { return fract(fi * 0.381966 + seed * 0.1137) * TAU; }
fn debris_r0(fi: f32, seed: f32) -> f32 { return 35.0 + 15.0 * fract(fi * 0.618034 + seed * 0.1234); }
fn debris_t(fi: f32) -> f32 { return 0.4 + 6.0 * fi / f32(DEBRIS) + 0.3 * fract(fi * 0.7548777); }
fn debris_big(fi: f32, seed: f32) -> bool { return fract(fi * 0.2763932 + seed * 0.0517) > 0.78; }

fn rot_axis(v: vec3<f32>, a: vec3<f32>, ang: f32) -> vec3<f32> {
    let c = cos(ang);
    let s = sin(ang);
    return v * c + cross(a, v) * s + a * dot(a, v) * (1.0 - c);
}

// ---- falling into a black hole (the Black Hole's and the Downfall's debris, and the Downfall's wreck) ----
// How far out a piece is `u` (0 to 1) of the way through its fall from `r0`: from rest, slowly at first, then faster and
// faster, through the horizon and into the middle by u = 1 (r0 (1 - u²)^(2/3), close to a free fall's).
fn bh_fall(r0: f32, u: f32) -> f32 {
    return r0 * pow(max(1.0 - u * u, 0.0), 0.6667);
}
// How many times as long a piece `l0` long is drawn out at `u` through its fall from `r0` (its near end at `r`, bh_fall):
// its far end falls the same way from further out, so later (`lag` times as long: the free fall's time goes as r^1.5),
// and the gap between them grows faster and faster as they near the hole; at most 6 times.
fn bh_tide(r0: f32, l0: f32, r: f32, u: f32, lag: f32) -> f32 {
    return clamp((bh_fall(r0 + l0, u / lag) - r) / l0, 1.0, 6.0);
}
// No less than bh_tide, without its pow (the far end's fall to first order): for culling.
fn bh_tide_max(r0: f32, l0: f32, r: f32, u: f32, lag: f32) -> f32 {
    let rt = (r0 + l0) / r0 * r * (1.0 + 1.3333 * u * u * (1.0 - 1.0 / lag) / max(1.0 - u * u, 1.0e-4));
    return select(clamp((rt - r) / l0, 1.0, 6.0), 6.0, u > 0.97);
}
// The light from something `r` from the hole: redder and dimmer nearer the horizon (climbing out of the hole's pull),
// none from the horizon in.
fn bh_redshift(r: f32, rs: f32) -> vec3<f32> {
    let z = sqrt(saturate(1.0 - rs / max(r, 1.0e-3)));
    return vec3<f32>(pow(z, 0.7), pow(z, 1.6), pow(z, 2.6));
}
// A ray from the camera (`rd`) against a piece falling in: a box of half-size `hs`, turned `ang` about `ax`, drawn out
// `k` times along `u` (out from the hole) and thinned across about its middle `c` (camera-relative); none of it from the
// horizon (`rs` round `H`) in. How far (x, -1: missed), and where on it in its own space (yzw, the box -1 to 1).
fn bh_chunk(c: vec3<f32>, rd: vec3<f32>, u: vec3<f32>, k: f32, hs: f32, ax: vec3<f32>, ang: f32, H: vec3<f32>, rs: f32) -> vec4<f32> {
    let sk = sqrt(k);
    let ro = -c;
    let ro_s = (ro - u * dot(u, ro)) * sk + u * dot(u, ro) / k;
    let rd_s = (rd - u * dot(u, rd)) * sk + u * dot(u, rd) / k;
    let ro_l = rot_axis(ro_s, ax, -ang) / hs;
    let rd_l = rot_axis(rd_s, ax, -ang) / hs;
    let inv = 1.0 / select(rd_l, vec3<f32>(1.0e-6), abs(rd_l) < vec3<f32>(1.0e-6));
    let ta = (vec3<f32>(-1.0) - ro_l) * inv;
    let tb = (vec3<f32>(1.0) - ro_l) * inv;
    let tlo = min(ta, tb);
    let thi = max(ta, tb);
    let tn = max(max(tlo.x, tlo.y), tlo.z);
    let tf = min(min(thi.x, thi.y), thi.z);
    // (where the ray meets it inside the horizon, what is behind is in the hole's shadow)
    if (tf < tn || tn < 0.0 || length(rd * tn - H) < rs) {
        return vec4<f32>(-1.0);
    }
    return vec4<f32>(tn, ro_l + rd_l * tn);
}
// The world normal of the face of a bh_chunk box at `lp` (its own space).
fn bh_chunk_n(lp: vec3<f32>, u: vec3<f32>, k: f32, ax: vec3<f32>, ang: f32) -> vec3<f32> {
    let al = abs(lp);
    var nl = vec3<f32>(0.0, sign(lp.y), 0.0);
    if (al.x >= al.y && al.x >= al.z) {
        nl = vec3<f32>(sign(lp.x), 0.0, 0.0);
    } else if (al.z >= al.y) {
        nl = vec3<f32>(0.0, 0.0, sign(lp.z));
    }
    // (the stretch is symmetric, so normals go back through it as it is)
    let ns = rot_axis(nl, ax, ang);
    return normalize((ns - u * dot(u, ns)) * sqrt(k) + u * dot(u, ns) / k);
}

// One piece of debris: where its near end is (camera-relative), its radial direction from the hole, how stretched it
// is (or below 0: drawn out by the tides, worked out by bh_tide from `tide` (r0, l0, u, lag) and `r` only once the ray is
// known to pass near it), how hot, how present (0: not there).
struct Piece {
    c: vec3<f32>,
    u: vec3<f32>,
    k: f32,
    glow: f32,
    alive: f32,
    tide: vec4<f32>,
    r: f32,
}

fn debris_piece(i: i32, ft: f32, seed: f32, cam: vec3<f32>, tgt: vec3<f32>, H: vec3<f32>, n: vec3<f32>, rs: f32) -> Piece {
    var pc: Piece;
    pc.alive = 0.0;
    pc.k = 1.0;
    pc.glow = 0.0;
    pc.u = vec3<f32>(0.0, 1.0, 0.0);
    pc.c = vec3<f32>(0.0);
    let fi = f32(i);
    let t_rip = debris_t(fi);
    let s = min(ft, BH_END) - t_rip;
    if (s <= 0.0) {
        return pc;
    }
    let a0 = debris_angle(fi, seed);
    let R0 = debris_r0(fi, seed);
    let big = debris_big(fi, seed);
    let h1 = fh21(vec2<f32>(fi, seed + 5.0));
    let h2 = fh21(vec2<f32>(fi, seed + 9.0));
    let T_in = 2.6 + 1.4 * h2;
    let flung = h1 < 0.28;
    let u_f = 0.5 + 0.2 * h2;
    let ub = s / T_in;
    let l0 = select(1.0, 2.0, big);
    let lag = (R0 + l0) / R0 * sqrt((R0 + l0) / R0);
    let u = min(ub, select(lag, u_f, flung));
    // the disk's plane, with world x and z laid onto it so the orbit starts where the block was torn out
    let E1 = normalize(vec3<f32>(1.0, 0.0, 0.0) - n * n.x);
    let E2 = normalize(vec3<f32>(0.0, 0.0, 1.0) - n * n.z - E1 * dot(vec3<f32>(0.0, 0.0, 1.0), E1));
    let rsn = max(rs, 0.6);
    // its near end falls from rest, faster and faster, through the horizon to the middle; its far end, a block or two
    // further out, falls in a little after it (the free fall's time goes as r^1.5): so the tides draw it out along the
    // way in, more and more as it nears the hole
    let r = bh_fall(R0, u);
    let th = a0 - (3.0 + 3.0 * h1) * u * u;                    // the same way round as the disk turns
    let lift = smoothstep(0.0, 0.45, u);
    // torn out of the ground where strike.rs removes it (block-aligned), then up into the disk's plane
    let src = floor(tgt.xz + vec2<f32>(cos(a0), sin(a0)) * R0) + select(vec2<f32>(0.5), vec2<f32>(0.0), big);
    let gy = block_y() + select(0.5, 0.0, big);           // the hit block's layer, which the blast levels the ground to
    let ground = vec3<f32>(src.x, gy, src.y) - cam;
    let ground_r = vec3<f32>(tgt.x - cam.x, gy - cam.y, tgt.z - cam.z) + vec3<f32>(cos(th), 0.0, sin(th)) * r;
    let gp = mix(ground, ground_r, smoothstep(0.0, 0.15, u));
    let dp = H + (E1 * cos(th) + E2 * sin(th)) * r;
    var c = mix(gp, dp, lift) + vec3<f32>(0.0, sin(lift * 3.14159) * 7.0, 0.0);
    var alive = smoothstep(0.0, 0.05, s);
    var stretch = select(1.0, -bh_tide_max(R0, l0, r, u, lag), !flung || ub < u_f);
    if (flung && ub > u_f) {
        // slingshot round the hole and away
        let dt = (ub - u_f) * T_in;
        let tdir = E1 * sin(th) - E2 * cos(th);
        c = c + (tdir * 65.0 + n * 16.0) * dt;
        alive = alive * (1.0 - smoothstep(2.5, 4.0, dt));
        stretch = 1.0;
    } else if (!flung) {
        // eaten: gone once its far end too is through the horizon
        alive = alive * (1.0 - step(lag, ub));
    }
    if (ft > BH_END) {
        // what was still circling when it evaporated is thrown outwards
        let ef = ft - BH_END;
        c = c + normalize(c - H) * ef * 70.0;
        alive = alive * (1.0 - smoothstep(1.0, 2.5, ef));
        stretch = 1.0;
    }
    pc.u = normalize(c - H + vec3<f32>(1.0e-4));
    pc.c = c;
    pc.k = stretch;
    pc.tide = vec4<f32>(R0, l0, u, lag);
    pc.r = r;
    pc.glow = select(smoothstep(rsn * 4.0, rsn * 1.2, r), 0.0, flung && ub > u_f) * f32(ft <= BH_END);
    pc.alive = alive;
    return pc;
}

// A block's face colour (sRGB) at face pixel `px`: grass, dirt, stone, deepslate, log or leaves.
fn debris_tex(kind: i32, px: vec2<f32>, top: bool, side_y: f32, seed: f32) -> vec3<f32> {
    let nz = fh21(px + vec2<f32>(seed * 3.1, f32(kind) * 17.0));
    let nz2 = fh21(px * 1.7 + vec2<f32>(5.0, seed));
    switch kind {
        case 0: {
            if (top || side_y > 0.8) {
                return vec3<f32>(0.33, 0.55, 0.2) * (0.75 + 0.45 * nz);
            }
            return vec3<f32>(0.52, 0.36, 0.24) * (0.75 + 0.45 * nz);
        }
        case 1: { return vec3<f32>(0.52, 0.36, 0.24) * (0.75 + 0.45 * nz); }
        case 2: { return vec3<f32>(0.5, 0.5, 0.5) * (0.78 + 0.35 * nz) * (0.9 + 0.1 * nz2); }
        case 3: { return vec3<f32>(0.27, 0.27, 0.3) * (0.75 + 0.4 * nz); }
        case 4: {
            if (top) {
                let ring = fract(length(px - vec2<f32>(7.5)) * 0.35);
                return mix(vec3<f32>(0.68, 0.55, 0.34), vec3<f32>(0.5, 0.38, 0.22), step(0.5, ring)) * (0.9 + 0.2 * nz);
            }
            return vec3<f32>(0.4, 0.31, 0.19) * (0.7 + 0.5 * hash21(vec2<f32>(px.x, seed))) * (0.9 + 0.2 * nz);
        }
        default: {
            return vec3<f32>(0.2, 0.42, 0.13) * (0.5 + 0.8 * nz) * (0.6 + 0.4 * step(0.25, nz2));
        }
    }
}

// What a view ray brings back past a black hole at `H` (camera-relative) of horizon radius `rs_l`: it is marched through
// the hole's gravity (the photon orbit equation, in horizon radii), picking up the disk's light (`acc`, seen through
// `trans` of it) where it crosses the disk's plane (normal `n`, `e1` `e2` in it), and either falls in (`captured`), ends
// on the scene (`hit`), or leaves along `v` from `p` (camera-relative) and resamples the scene that way (`bent`; `w`
// how much the bending counts). `on`: whether the ray came near enough to be bent at all.
struct BhLens {
    on: bool,
    captured: bool,
    hit: bool,
    bent: vec3<f32>,
    trans: f32,
    acc: vec3<f32>,
    rmin: f32,
    p: vec3<f32>,
    v: vec3<f32>,
    w: f32,
}
fn bh_lens(H: vec3<f32>, rs_l: f32, rd: vec3<f32>, uv2: vec2<f32>, scene_len: f32, sky: bool, n: vec3<f32>, e1: vec3<f32>,
           e2: vec3<f32>, disk_env: f32, hot: f32, seed: f32, time: f32, sky_env: f32, dim: f32) -> BhLens {
    var L: BhLens;
    L.on = false;
    L.captured = false;
    L.hit = false;
    L.bent = vec3<f32>(0.0);
    L.trans = 1.0;
    L.acc = vec3<f32>(0.0);
    L.rmin = 1.0e9;
    L.p = vec3<f32>(0.0);
    L.v = rd;
    L.w = 0.0;
    let infl = LENS_R * rs_l;
    let tc = dot(H, rd);
    let b = length(H - rd * tc);
    let t0 = max(tc - infl, 0.0);
    if (b < infl && tc + infl > 0.0 && scene_len > t0) {
        L.on = true;
        var pp = (rd * t0 - H) / rs_l;                     // the ray, relative to the hole, in horizon radii
        var v = rd;
        var travel = t0;
        let hv = cross(pp, v);
        let h2 = dot(hv, hv);
        var trans = 1.0;
        var acc = vec3<f32>(0.0);
        var captured = false;
        var hit = false;
        var rmin = 1.0e9;
        for (var i = 0; i < 96; i = i + 1) {
            let r = length(pp);
            rmin = min(rmin, r);
            if (r < 1.0) {
                captured = true;
                break;
            }
            if (r > LENS_R + 0.5 && dot(pp, v) > 0.0) {
                break;
            }
            let dt = clamp((r - 0.9) * 0.16, 0.03, 1.5);
            let prev = pp;
            let r2 = r * r;
            v = normalize(v - 1.5 * h2 * pp / (r2 * r2 * r) * dt);
            pp = pp + v * dt;
            travel = travel + dt * rs_l;
            if (!sky && travel > scene_len) {
                hit = true;
                break;
            }
            // crossing the disk's plane: its light, seen through whatever bending got the ray here
            let s0 = dot(prev, n);
            let s1 = dot(pp, n);
            if (disk_env > 0.001 && s0 * s1 < 0.0) {
                let x = mix(prev, pp, s0 / (s0 - s1));
                let dr = length(x);
                if (dr > DISK_IN * 0.9 && dr < DISK_OUT) {
                    let dx = vec2<f32>(dot(x, e1), dot(x, e2));
                    // inner rings turn faster than outer ones (Kepler), so the gas shears into streaks
                    let rot = -time * 5.5 / pow(dr, 1.5);
                    let q = vec2<f32>(dx.x * cos(rot) - dx.y * sin(rot), dx.x * sin(rot) + dx.y * cos(rot));
                    let nz = fbm(q * 0.9 + vec2<f32>(seed, 3.0));
                    let bands = 0.55 + 0.45 * sin(dr * 7.0 + nz * 7.0);
                    let dens = saturate(bands * (0.35 + 1.1 * nz));
                    let edge = smoothstep(DISK_IN * 0.9, DISK_IN * 1.15, dr) * (1.0 - smoothstep(DISK_OUT * 0.55, DISK_OUT, dr));
                    // the side turning towards you is brighter and bluer (relativistic beaming)
                    let tdir = normalize(cross(n, x));
                    let beta = 0.62 * sqrt(DISK_IN / dr);
                    let g = sqrt(1.0 - beta * beta) / (1.0 - beta * dot(tdir, -v));
                    let temp = pow(DISK_IN / dr, 0.85) * (0.7 + 0.4 * nz) * g * 0.95 * hot;
                    let a_d = saturate(dens * edge * 1.1) * disk_env;
                    acc = acc + trans * a_d * disk_ramp(temp) * min(g * g * g, 4.0) * 1.6;
                    trans = trans * (1.0 - a_d * 0.92);
                }
            }
            if (trans < 0.02) {
                break;
            }
        }
        // how much the bending counts: all of it near the hole, none at the edge, so it meets the unbent world
        let w = 1.0 - smoothstep(LENS_R * 0.35, LENS_R * 0.95, rmin);
        var bent = vec3<f32>(0.0);
        if (!captured) {
            let dir_b = normalize(mix(rd, v, w));
            var far = H + pp * rs_l + v * 4000.0;
            if (hit) {
                far = H + pp * rs_l;
            }
            let pr = project_rel(far);
            let uvb = mix(uv2, pr.xy, w);
            let on = pr.z > 0.0 && all(uvb > vec2<f32>(0.001)) && all(uvb < vec2<f32>(0.999));
            if (on || w < 0.01) {
                bent = bh_scene(clamp(uvb, vec2<f32>(0.001), vec2<f32>(0.999)), dir_b, seed, sky_env, dim);
            } else if (dir_b.y > -0.03) {
                bent = bh_sky(dir_b, seed) * sky_env + vec3<f32>(0.03, 0.025, 0.04) * (1.0 - sky_env);
            } else {
                bent = vec3<f32>(0.02, 0.016, 0.022) * dim;
            }
        }
        L.captured = captured;
        L.hit = hit;
        L.bent = bent;
        L.trans = trans;
        L.acc = acc;
        L.rmin = rmin;
        L.p = H + pp * rs_l;
        L.v = v;
        L.w = w;
    }
    return L;
}


// Gradient noise (smooth, without the square grid value noise shows), from a cheap integer hash, for the meteor
// storm's fire and smoke. Each octave is turned so their grids never line up.
fn pcg3d(v0: vec3<u32>) -> vec3<u32> {
    var v = v0 * 1664525u + 1013904223u;
    v.x = v.x + v.y * v.z;
    v.y = v.y + v.z * v.x;
    v.z = v.z + v.x * v.y;
    v = v ^ (v >> vec3<u32>(16u));
    v.x = v.x + v.y * v.z;
    v.y = v.y + v.z * v.x;
    v.z = v.z + v.x * v.y;
    return v;
}
fn grad3(i: vec3<f32>) -> vec3<f32> {
    return vec3<f32>(pcg3d(bitcast<vec3<u32>>(vec3<i32>(i)))) * (2.0 / 4294967295.0) - 1.0;
}
fn gnoise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let n000 = dot(grad3(i), f);
    let n100 = dot(grad3(i + vec3<f32>(1.0, 0.0, 0.0)), f - vec3<f32>(1.0, 0.0, 0.0));
    let n010 = dot(grad3(i + vec3<f32>(0.0, 1.0, 0.0)), f - vec3<f32>(0.0, 1.0, 0.0));
    let n110 = dot(grad3(i + vec3<f32>(1.0, 1.0, 0.0)), f - vec3<f32>(1.0, 1.0, 0.0));
    let n001 = dot(grad3(i + vec3<f32>(0.0, 0.0, 1.0)), f - vec3<f32>(0.0, 0.0, 1.0));
    let n101 = dot(grad3(i + vec3<f32>(1.0, 0.0, 1.0)), f - vec3<f32>(1.0, 0.0, 1.0));
    let n011 = dot(grad3(i + vec3<f32>(0.0, 1.0, 1.0)), f - vec3<f32>(0.0, 1.0, 1.0));
    let n111 = dot(grad3(i + vec3<f32>(1.0, 1.0, 1.0)), f - vec3<f32>(1.0, 1.0, 1.0));
    let x0 = mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y);
    let x1 = mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y);
    return mix(x0, x1, u.z) * 0.75 + 0.5;
}
fn gfbm3(p: vec3<f32>, octaves: i32) -> f32 {
    let m = mat3x3<f32>(0.00, 0.80, 0.60, -0.80, 0.36, -0.48, -0.60, -0.48, 0.64);
    var q = p;
    var a = 0.5;
    var s = 0.0;
    var w = 0.0;
    for (var o = 0; o < octaves; o = o + 1) {
        s = s + a * gnoise3(q);
        w = w + a;
        q = m * q * 2.03 + vec3<f32>(1.7, 9.2, 5.3);
        a = a * 0.5;
    }
    return s / w;
}
fn grad2(i: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(pcg3d(bitcast<vec3<u32>>(vec3<i32>(vec2<i32>(i), 7))).xy) * (2.0 / 4294967295.0) - 1.0;
}
fn gnoise2(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let a = dot(grad2(i), f);
    let b = dot(grad2(i + vec2<f32>(1.0, 0.0)), f - vec2<f32>(1.0, 0.0));
    let c = dot(grad2(i + vec2<f32>(0.0, 1.0)), f - vec2<f32>(0.0, 1.0));
    let d = dot(grad2(i + vec2<f32>(1.0, 1.0)), f - vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.9 + 0.5;
}
fn gfbm2(p: vec2<f32>) -> f32 {
    let m = mat2x2<f32>(0.8, 0.6, -0.6, 0.8);
    let q1 = m * p * 2.03 + vec2<f32>(1.7, 9.2);
    let q2 = m * q1 * 2.01 + vec2<f32>(5.3, 2.8);
    return (0.5 * gnoise2(p) + 0.25 * gnoise2(q1) + 0.125 * gnoise2(q2)) / 0.875;
}
// A dither that changes from pixel to pixel without clumping, to hide the steps of a march.
fn ign(px: vec2<f32>) -> f32 {
    return fract(52.9829189 * fract(dot(px, vec2<f32>(0.06711056, 0.00583715))));
}

// ---- laser 3: the meteor storm ------------------------------------------------------------------
// Seventy-two meteors come in from one direction and land over the land round the target, then one the size of a
// hill comes down on the target itself. Each meteor is a glowing head and a trail on its path, hidden by the terrain
// in front of it (so it disappears into the ground where it really hits), a fireball and a ring on the ground where it
// lands. strike.rs digs the craters at the same places and moments (met_*): keep the formulas in step.

const MET_N: i32 = 72;             // keep in step with strike.rs: MET_N, MET_SPAN, BIG_T
const MET_SPAN: f32 = 120.0;
const BIG_T: f32 = 13.5;           // the big one lands this long after the fire, on the target
const BIG_R: f32 = 16.0;           // its radius, in blocks
const MET_V: f32 = 150.0;          // how fast the small ones are going when they land, blocks a second
const MET_A: f32 = 45.0;           // how hard the air slows them (they come in four times faster)
const MET_ENTRY: f32 = 5.0;        // seconds from the top of their path to the ground
const BIG_V: f32 = 260.0;
const MET_END: f32 = 34.0;         // when everything has faded (the strike runs 38 s)

// A meteor's own random numbers (`k` picks which): an integer hash, so strike.rs gets exactly the same ones.
fn mh(i: u32, seed: u32, k: u32) -> f32 { return f32(pcg(i ^ pcg(seed ^ pcg(k)))) * (1.0 / 4294967296.0); }
// Where a meteor lands (x, z off the target) and when (seconds after the fire). A third of them come down together,
// the fragments of one that broke up, close to one another and within a second or so of each other; the rest
// anywhere, at any time.
fn met_where(fi: f32, seed: f32) -> vec3<f32> {
    let i = u32(fi);
    let s = u32(seed);
    if (mh(i, s, 5u) < 0.33) {
        let c = 100u + min(u32(mh(i, s, 6u) * 6.0), 5u);
        let ca = mh(c, s, 1u) * TAU;
        let cr = 24.0 + (MET_SPAN - 30.0) * sqrt(mh(c, s, 2u));
        let oa = mh(i, s, 7u) * TAU;
        let orr = 3.0 + 11.0 * mh(i, s, 8u);
        let pos = vec2<f32>(cos(ca), sin(ca)) * cr + vec2<f32>(cos(oa), sin(oa)) * orr;
        return vec3<f32>(pos, 3.0 + 8.5 * mh(c, s, 3u) + 1.4 * mh(i, s, 9u));
    }
    let a = mh(i, s, 1u) * TAU;
    let r = 14.0 + (MET_SPAN - 14.0) * sqrt(mh(i, s, 2u));
    return vec3<f32>(cos(a) * r, sin(a) * r, 2.5 + 9.5 * mh(i, s, 3u));
}
fn met_t(fi: f32, seed: f32) -> f32 { return met_where(fi, seed).z; }
// How far up its path a meteor is `tau` seconds before it lands, and when (seconds before landing) it passed `l`.
fn met_path(tau: f32) -> f32 { return MET_V * tau + MET_A * tau * tau; }
fn met_when(l: f32) -> f32 { return (sqrt(MET_V * MET_V + 4.0 * MET_A * l) - MET_V) / (2.0 * MET_A); }
fn met_off(fi: f32, seed: f32) -> vec2<f32> { return met_where(fi, seed).xy; }
fn met_class(fi: f32, seed: f32) -> i32 {
    let h = mh(u32(fi), u32(seed), 4u);
    return select(select(2, 1, h < 0.87), 0, h < 0.6);
}
// Where a meteor comes from (pointing back up its path): all from one part of the sky, a little scattered.
fn met_dir(fi: f32, seed: f32, elev: f32, spread: f32) -> vec3<f32> {
    let phi = fract(seed * 0.0911) * TAU + (fh21(vec2<f32>(fi, 31.0)) - 0.5) * 0.45 * spread;
    let e = elev + (fh21(vec2<f32>(fi, 37.0)) - 0.5) * 0.3 * spread;
    return vec3<f32>(cos(e) * cos(phi), sin(e), cos(e) * sin(phi));
}

// The closest approach of the view ray (from the eye, along `rd`) to the segment ab (camera-relative):
// x = the distance between them, y = how far along the ray, z = where along ab (0 at a).
fn ray_seg(rd: vec3<f32>, a: vec3<f32>, b: vec3<f32>) -> vec3<f32> {
    let ab = b - a;
    let l2 = max(dot(ab, ab), 1.0e-6);
    let rab = dot(rd, ab);
    let den = l2 - rab * rab;
    var s = clamp(select(0.0, (rab * dot(rd, a) - dot(a, ab)) / den, den > 1.0e-6), 0.0, 1.0);
    let t = max(dot(rd, a + ab * s), 0.0);
    s = clamp(dot(rd * t - a, ab) / l2, 0.0, 1.0);
    return vec3<f32>(length(rd * t - (a + ab * s)), t, s);
}


const CLOUD_Y: f32 = 192.0;        // the vanilla cloud layer

// The Earthquake's plates: the one definition of them, plain functions and constants with no bindings. mod/build.rs puts
// this file before the world warp (shaders/earthquake_warp.wgsl) and before the post pass's own (shaders/earthquake.wgsl);
// strike/earthquake.rs's `EqPlates` mirrors it step for step (`eq_wgsl_in_step` holds the constants and the hashes to it).
//
// The land splits along a main fault and one side is thrust up into a cliff. In fault coordinates (u along the main
// fault, v across it, the up side v > 0; the level point pushed about by smooth noise first, `eq_bent`, then turned onto
// the fault and moved by the strike's (u0, v0)), the zone is a stadium EQ_CAP * reach long each side of its straight
// part and about `reach` round (a ragged rim, `eq_rim`). It is cut in bands parallel to the fault (four on the up side,
// three on the down side, `EQ_UP_EDGE`, `EQ_DN_EDGE`) and each band in three segments along it (the middle one out to
// EQ_SEG * reach each side): plate i is band i / 3 and segment i % 3, found in O(1) (`eq_cell`).
// Each plate has a whole-block offset (`eq_offset`, integer arithmetic only, so the plan and the shaders agree to the
// block): the up side in giant steps rising to the cliff at the fault, the canyon floor dropping on the other side, each
// side moving away from the fault (less each band out) and along it (the two sides opposite ways), the end segments half.
// Its share of that at t is the sum of its lurches (`eq_lurch`): the first heave at EQ_HEAVE, three as the plates work,
// the climax at EQ_CLIMAX; each with a hard start and an overshoot of about 8% that settles (`eq_ease`). Before the
// climax every plate shudders harder (`eq_build`). From EQ_STILL the displacement is exactly the whole-block offset
// (`rest`: the real land is moved there by EQ_REST); with the terrain left alone two more lurches set every plate back
// home by EQ_BACK_END.
// Everything that must agree exactly (offsets, lurch times and shares) comes from the strike's seed through u32 hashing
// (`eq_hash`), never from fract(sin()).

// ---- the beats, strike seconds (strike/earthquake.rs: EQ_*) ----------------------------------------------------------
const EQ_LEN: f32 = 50.0;          // the strike's length (lasers.rs)
const EQ_CRACK: f32 = 0.8;         // the main fault's crack starts racing out from the target
const EQ_CRACK_V: f32 = 110.0;     // blocks a second (faster when the zone is too big to be cut through by EQ_CRACK_BY)
const EQ_CRACK_BY: f32 = 5.5;      // every cut reached by now
const EQ_LIPS: f32 = 0.6;          // the world warp on: the land beside each crack heaves as the crack passes it
const EQ_WARP_START: f32 = 5.6;    // the plates drawn moved from here (the first heave is at EQ_HEAVE)
const EQ_HEAVE: f32 = 6.0;         // the first heave: 35% of every plate's offset in about a second
const EQ_CLIMAX: f32 = 18.5;       // THE CLIMAX: the last 37% of the rise in one thrust
const EQ_STILL: f32 = 21.0;        // every plate exactly on its final place, still
const EQ_REST: f32 = 31.0;         // the real land in under the drawn land: the two swapped
const EQ_WARP_END: f32 = 31.0;     // the world warp off (the real land swapped in under it)
const EQ_BACK_END: f32 = 43.0;     // the terrain left alone: every plate back home, the warp off
// ---- the plates ------------------------------------------------------------------------------------------------------
const EQ_PLATES: i32 = 21;         // seven bands of three segments
const EQ_CAP: f32 = 0.45;          // the stadium's straight part, each side of the target, times the reach
const EQ_SEG: f32 = 0.75;          // the middle segment's half length, times the reach
const EQ_ROCK: f32 = 0.026;        // a slipping plate's rock: up to 1.5 degrees of vertical shear about its middle
const EQ_SHUD: f32 = 0.14;         // and its shudder, blocks
const EQ_OFF_SCALE: f32 = 1.0;     // the terrain left alone: the plates drawn at this share of their offsets
const EQ_K_CLIMAX: i32 = 4;        // the climax's number among the lurches
const EQ_K_HOME: i32 = 5;          // the first lurch back home's (the terrain left alone)
// ---- the build before the climax -------------------------------------------------------------------------------------
const EQ_BUILD_T: f32 = 14.0;      // every plate shuddering from here, harder and harder to the climax
const EQ_BUILD_SHUD: f32 = 0.06;   // blocks, at its hardest

const EQ_PI: f32 = 3.14159265;

// What the plates are made from: the warp builds it from its params, the post pass from its table.
struct EqCfg {
    seed: u32,
    reach: f32,
    pace: f32,
    fdir: vec2<f32>,        // the main fault's direction (unit), +u
    fi: vec2<i32>,          // the same as integers about 256 long (the offsets are worked out from these)
    slip_q: i32,            // the knobs `slip` and `heave`, hundredths
    heave_q: i32,
    rest: bool,             // the plates come to rest displaced (the real land is moved); else they ease back
    rider: i32,             // the plate the player stands on (kept from rocking by rider_k, 0 to 1), or -1
    rider_k: f32,
    prev: i32,              // the plate they stood on before (kept from rocking by prev_k while the view eases off it)
    prev_k: f32,
    shift: vec2<f32>,       // (u0, v0): the fault coordinates' origin from the target block's corner, whole blocks
}

// ---- hashing (u32, the same in strike/earthquake.rs) -------------------------------------------------------------------
fn eq_hash(x: u32) -> u32 {
    var h = x;
    h = h ^ (h >> 16u);
    h = h * 0x7feb352du;
    h = h ^ (h >> 15u);
    h = h * 0x846ca68bu;
    h = h ^ (h >> 16u);
    return h;
}
fn eq_h(seed: u32, a: u32, b: u32) -> u32 {
    return eq_hash(eq_hash(seed * 0x9e3779b1u + a) ^ (b * 0x85ebca77u + 0x165667b1u));
}
// 0 to 1 (exact in f32: 24 bits).
fn eq_u(h: u32) -> f32 {
    return f32(h >> 8u) / 16777216.0;
}
// Value noise, 0 to 1, smooth; `k` picks an independent field (one hash a lattice point: the warp runs it per vertex).
fn eq_lat(seed: u32, i: vec2<i32>, k: u32) -> f32 {
    return eq_u(eq_hash((bitcast<u32>(i.x) * 0x8da6b343u) ^ (bitcast<u32>(i.y) * 0xd8163841u) ^ (seed * 0x9e3779b1u + k * 0x85ebca77u)));
}
fn eq_vn(seed: u32, p: vec2<f32>, k: u32) -> f32 {
    let fl = floor(p);
    let i = vec2<i32>(fl);
    let f = p - fl;
    let u = f * f * (3.0 - 2.0 * f);
    let a = eq_lat(seed, i, k);
    let b = eq_lat(seed, i + vec2<i32>(1, 0), k);
    let c = eq_lat(seed, i + vec2<i32>(0, 1), k);
    let d = eq_lat(seed, i + vec2<i32>(1, 1), k);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// ---- where the plates are -----------------------------------------------------------------------------------------------
// A level point (blocks from the target block's corner, x and z) pushed about by smooth noise: up to 7 blocks at a
// 90-block scale and 2 at 22, so the faults run as natural traces, not ruler lines (its slope stays under about a half,
// so a distance in fault coordinates is a true one to within that before strike/earthquake.rs corrects it).
fn eq_bent(c: EqCfg, p: vec2<f32>) -> vec2<f32> {
    let a = p * (1.0 / 90.0);
    let b = p * (1.0 / 22.0);
    let n1 = vec2<f32>(eq_vn(c.seed, a, 1u), eq_vn(c.seed, a, 2u)) - 0.5;
    let n2 = vec2<f32>(eq_vn(c.seed, b, 3u), eq_vn(c.seed, b, 4u)) - 0.5;
    return p + n1 * 14.0 + n2 * 4.0;
}
// A bent point in fault coordinates: (u along the fault, v across it, the up side positive).
fn eq_uv(c: EqCfg, q: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(dot(q, c.fdir), dot(q, vec2<f32>(-c.fdir.y, c.fdir.x))) - c.shift;
}
// The zone's ragged rim at bent point q: its radius round the stadium's straight part there.
fn eq_rim(c: EqCfg, q: vec2<f32>) -> f32 {
    return c.reach * (0.93 + 0.14 * eq_vn(c.seed, q * (1.0 / 90.0), 5u));
}
// The bands' edges across the fault, times the reach: the up side's (from the fault out; the last band runs to the rim)
// and the down side's.
const EQ_UP_E1: f32 = 0.2125;
const EQ_UP_E2: f32 = 0.4625;
const EQ_UP_E3: f32 = 0.73125;
const EQ_DN_E1: f32 = 0.225;
const EQ_DN_E2: f32 = 0.6;
struct EqWhere {
    plate: i32,             // 0 to EQ_PLATES - 1, or -1: fixed land
    edge: f32,              // in fault coordinates, to the nearest boundary: another plate's, or the rim
    kind: i32,              // which that is: 0 the main fault, 1 a band's edge, 2 a segment's, 3 the rim
}
// The cell of fault point w, the rim there `rim`.
fn eq_cell(c: EqCfg, w: vec2<f32>, rim: f32) -> EqWhere {
    let r = c.reach;
    let cap = length(vec2<f32>(max(abs(w.x) - EQ_CAP * r, 0.0), w.y));
    if (cap >= rim) {
        return EqWhere(-1, cap - rim, 3);
    }
    var band = 0;
    var lo = 0.0;
    var hi = 1.0e9;
    if (w.y >= 0.0) {
        let a = w.y;
        if (a < EQ_UP_E1 * r) {
            band = 0;
            lo = a;
            hi = EQ_UP_E1 * r - a;
        } else if (a < EQ_UP_E2 * r) {
            band = 1;
            lo = a - EQ_UP_E1 * r;
            hi = EQ_UP_E2 * r - a;
        } else if (a < EQ_UP_E3 * r) {
            band = 2;
            lo = a - EQ_UP_E2 * r;
            hi = EQ_UP_E3 * r - a;
        } else {
            band = 3;
            lo = a - EQ_UP_E3 * r;
        }
    } else {
        let a = -w.y;
        if (a < EQ_DN_E1 * r) {
            band = 4;
            lo = a;
            hi = EQ_DN_E1 * r - a;
        } else if (a < EQ_DN_E2 * r) {
            band = 5;
            lo = a - EQ_DN_E1 * r;
            hi = EQ_DN_E2 * r - a;
        } else {
            band = 6;
            lo = a - EQ_DN_E2 * r;
        }
    }
    let s = EQ_SEG * r;
    var seg = 1;
    var ds = min(w.x + s, s - w.x);
    if (w.x < -s) {
        seg = 0;
        ds = -s - w.x;
    } else if (w.x > s) {
        seg = 2;
        ds = w.x - s;
    }
    var e = lo;
    var kind = select(1, 0, band == 0 || band == 4);
    if (hi < e) {
        e = hi;
        kind = 1;
    }
    if (ds < e) {
        e = ds;
        kind = 2;
    }
    if (rim - cap < e) {
        e = rim - cap;
        kind = 3;
    }
    return EqWhere(band * 3 + seg, e, kind);
}
// When the crack reaches fault point w on a boundary of kind `kind` (strike/earthquake.rs's `arrive`): the main fault from
// the target both ways, and past the zone toward the player faster, to its end `cend` (u); a segment's edge from where
// it leaves the main fault; a band's edge (and the rim) from where it leaves a segment's, those at the side cracks'
// speed.
fn eq_arrive(c: EqCfg, cend: f32, w: vec2<f32>, kind: i32) -> f32 {
    let R = c.reach;
    let sv = 2.6 * R / (EQ_CRACK_BY - 0.3 - EQ_CRACK);
    let s = EQ_SEG * R;
    if (kind == 0) {
        let v = max(EQ_CRACK_V, sv);
        let uz = (EQ_CAP + 1.07) * R;
        let u = abs(w.x);
        if (u > uz) {
            let tz = EQ_CRACK + uz / v;
            let v2 = max(v, (cend - uz) / (EQ_CRACK_BY - 0.3 - tz));
            return min(tz + (u - uz) / v2, EQ_CRACK_BY - 0.3);
        }
        return EQ_CRACK + u / v;
    }
    var path = s + abs(w.y);
    if (kind != 2) {
        path = path + abs(abs(w.x) - s);
    }
    return EQ_CRACK + path / sv;
}
// Which plate the level point p (blocks from the target block's corner) lies on, and how far (in fault coordinates)
// it is from the nearest boundary.
fn eq_where(c: EqCfg, p: vec2<f32>) -> EqWhere {
    let q = eq_bent(c, p);
    return eq_cell(c, eq_uv(c, q), eq_rim(c, q));
}
fn eq_plate(c: EqCfg, p: vec2<f32>) -> i32 {
    return eq_where(c, p).plate;
}
// Plate i's middle in fault coordinates (what it rocks about).
fn eq_mid(c: EqCfg, i: i32) -> vec2<f32> {
    let r = c.reach;
    var vm = array<f32, 7>(0.5 * EQ_UP_E1, 0.5 * (EQ_UP_E1 + EQ_UP_E2), 0.5 * (EQ_UP_E2 + EQ_UP_E3), 0.5 * (EQ_UP_E3 + 1.0), -0.5 * EQ_DN_E1, -0.5 * (EQ_DN_E1 + EQ_DN_E2), -0.5 * (EQ_DN_E2 + 1.0));
    let s = i % 3;
    let um = select(0.0, select(-1.0, 1.0, s == 2) * 0.5 * (EQ_SEG + EQ_CAP + 1.0), s != 1);
    return vec2<f32>(um, vm[i / 3]) * r;
}

// ---- how each plate moves -----------------------------------------------------------------------------------------------
// a / b rounded to the nearest, halves away from zero (b > 0); i32 division truncates in WGSL as in Rust.
fn eq_rdiv(a: i32, b: i32) -> i32 {
    if (a >= 0) {
        return (a + b / 2) / b;
    }
    return -((-a + b / 2) / b);
}
// Plate i's offset at rest, whole blocks. Its rise (the up side's bands from the fault out 54, 38, 22, 8; the down
// side's -38, -14, -5; a block or two of jitter) times `heave`; away from the fault (10, 7, 4, 1 and 9, 6, 3) and along
// it (6, the two sides opposite ways) times `slip`; the end segments half of each. Fixed land: none.
fn eq_offset(c: EqCfg, i: i32) -> vec3<i32> {
    if (i < 0 || i >= EQ_PLATES) {
        return vec3<i32>(0);
    }
    var rises = array<i32, 7>(54, 38, 22, 8, -38, -14, -5);
    var aways = array<i32, 7>(10, 7, 4, 1, 9, 6, 3);
    let b = i / 3;
    let up = b < 4;
    var rise = rises[b];
    var away = aways[b];
    var along = select(-6, 6, up);
    if (i % 3 != 1) {
        rise = eq_rdiv(rise, 2);
        away = eq_rdiv(away, 2);
        along = along / 2;
    }
    let h = eq_h(c.seed, 100u + u32(i), 7u);
    rise = rise + select(i32(h % 3u) - 1, i32(h % 5u) - 2, abs(rise) >= 20);
    let aw = select(-away, away, up) * c.slip_q;
    let al = along * c.slip_q;
    let x = eq_rdiv(al * c.fi.x - aw * c.fi.y, 25600);
    let z = eq_rdiv(al * c.fi.y + aw * c.fi.x, 25600);
    return vec3<i32>(x, eq_rdiv(rise * c.heave_q, 100), z);
}
struct EqLurch {
    t: f32,                 // when it starts, strike seconds
    w: f32,                 // its share of the plate's offset (the last two negative when the plates ease back)
    d: f32,                 // how long it takes, seconds
    s: f32,                 // the way it rocks the plate (+-1)
}
// How many lurches a plate has: the first heave, three as the plates work, the climax; and with the terrain left alone
// two more back home.
fn eq_lurches(c: EqCfg) -> i32 {
    return select(7, EQ_K_HOME, c.rest);
}
// Plate i's lurch k (0 the first heave, 1-3 the plates working, EQ_K_CLIMAX the climax, EQ_K_HOME on back home with the
// terrain left alone).
fn eq_lurch(c: EqCfg, i: i32, k: i32) -> EqLurch {
    var base = array<f32, 7>(6.0, 8.5, 11.0, 13.5, 18.5, 33.5, 38.4);
    var share = array<f32, 7>(0.35, 0.12, 0.1, 0.06, 0.37, -0.6, -0.4);
    var long = array<f32, 7>(1.2, 1.2, 1.1, 0.9, 1.4, 3.6, 3.6);
    let ku = u32(k);
    // (the plates' order in each lurch a permutation of the 21: never two at once)
    var units = array<u32, 12>(1u, 2u, 4u, 5u, 8u, 10u, 11u, 13u, 16u, 17u, 19u, 20u);
    let hk = eq_h(c.seed, 20u, ku);
    let a = units[hk % 12u];
    let rank = f32((u32(i) * a + (hk >> 8u) % 21u) % 21u) - 10.0;
    // (one hash a plate and lurch for the rest: the warp works this out for every vertex)
    let hp = eq_h(c.seed, 22u + u32(i), ku);
    var t = base[k];
    var d = long[k];
    if (k == 0 || k == EQ_K_CLIMAX) {
        t = t + rank * 0.012;
    } else {
        t = t + rank * 0.037 + (eq_u(hp) - 0.5) * 0.04;
        d = d * (0.9 + 0.2 * f32(hp & 255u) / 255.0);
    }
    let end = select(EQ_STILL, EQ_BACK_END, k >= EQ_K_HOME);
    d = min(d * c.pace, end - 0.05 - t);
    return EqLurch(t, share[k], d, select(-1.0, 1.0, (hp & 256u) == 0u));
}
// One lurch's share of its weight u of the way through it: 0 at 0, 1 from 1, a hard start (its speed peaking about a
// sixth of the way through, from none), an overshoot of about 8% halfway that settles from above, no velocity jump at
// either end. The very last lurch home has none: it settles the land back exactly where it was.
fn eq_ease(u: f32) -> f32 {
    if (u <= 0.0) {
        return 0.0;
    }
    if (u >= 1.0) {
        return 1.0;
    }
    let a = 1.0 - u;
    let a2 = a * a;
    return 1.0 + a2 * a2 * (-1.0 - 4.0 * u + 17.0 * u * u);
}
fn eq_ease_last(u: f32) -> f32 {
    let x = clamp(u, 0.0, 1.0);
    return x * x * x * (x * (6.0 * x - 15.0) + 10.0);
}
fn eq_ease_k(k: i32, u: f32) -> f32 {
    if (k == EQ_K_HOME + 1) {
        return eq_ease_last(u);
    }
    return eq_ease(u);
}
// Plate i's share of its offset at t (0 before its first lurch; from EQ_STILL exactly 1, with the terrain left alone
// until its lurches home, and exactly 0 from EQ_BACK_END).
fn eq_share(c: EqCfg, i: i32, t: f32) -> f32 {
    if (!c.rest && t >= EQ_BACK_END) {
        return 0.0;
    }
    var s = 0.0;
    var k0 = 0;
    var k1 = EQ_K_HOME;
    if (t >= EQ_STILL) {
        s = 1.0;
        k0 = EQ_K_HOME;
        k1 = eq_lurches(c);
    }
    for (var k = k0; k < k1; k = k + 1) {
        let l = eq_lurch(c, i, k);
        s = s + l.w * eq_ease_k(k, (t - l.t) / l.d);
    }
    return s;
}
// The build before the climax, 0 to 1: growing from EQ_BUILD_T to the climax, gone over the climax's thrust, nothing
// from EQ_STILL.
fn eq_build(t: f32) -> f32 {
    let g = smoothstep(EQ_BUILD_T, EQ_CLIMAX, t);
    return g * g * (1.0 - smoothstep(EQ_CLIMAX + 0.2, EQ_STILL - 0.6, t));
}
// Plate i's motion at t in one walk over its lurches: x its share of its offset (eq_share), y how hard it slips (0 to
// 1: its shudder, the dust and the rubble to come), z its rock (radians of vertical shear about its middle). Still from
// EQ_STILL until any lurch home.
fn eq_motion(c: EqCfg, i: i32, t: f32) -> vec3<f32> {
    if ((c.rest && t >= EQ_STILL) || t >= EQ_BACK_END || t < EQ_HEAVE - 0.5) {
        return vec3<f32>(eq_share(c, i, t), 0.0, 0.0);
    }
    var s = 0.0;
    var slip = 0.0;
    var a = 0.0;
    var k0 = 0;
    var k1 = EQ_K_HOME;
    if (t >= EQ_STILL) {
        s = 1.0;
        k0 = EQ_K_HOME;
        k1 = eq_lurches(c);
    }
    for (var k = k0; k < k1; k = k + 1) {
        let l = eq_lurch(c, i, k);
        let u = (t - l.t) / l.d;
        s = s + l.w * eq_ease_k(k, u);
        if (u > 0.0 && u < 1.0) {
            let b = sin(EQ_PI * u);
            let m = b * b * min(abs(l.w) / 0.15, 1.0);
            slip = slip + m;
            a = a + l.s * m;
        }
    }
    let rigid = min(select(0.0, c.rider_k, i == c.rider) + select(0.0, c.prev_k, i == c.prev), 1.0);
    let rock = EQ_ROCK * clamp(a, -1.0, 1.0) * (1.0 - rigid);
    return vec3<f32>(s, min(slip, 1.0), rock);
}
// The way plate i rocks about (unit, in fault coordinates).
fn eq_rock_dir(c: EqCfg, i: i32) -> vec2<f32> {
    let a = 6.2831853 * eq_u(eq_h(c.seed, 90u + u32(i), 0u));
    return vec2<f32>(cos(a), sin(a));
}
// Where a point of plate i, at fault point w, is drawn at t, from where it is: its plate's share of its offset, its rock
// about its middle and its shudder (while it slips, and the build's before the climax, each plate on its own phase).
// From EQ_STILL exactly the whole-block offset (or none from EQ_BACK_END).
fn eq_disp(c: EqCfg, i: i32, t: f32, w: vec2<f32>) -> vec3<f32> {
    if (i < 0 || i >= EQ_PLATES) {
        return vec3<f32>(0.0);
    }
    let off = vec3<f32>(eq_offset(c, i));
    let m = eq_motion(c, i, t);
    let scale = select(EQ_OFF_SCALE, 1.0, c.rest);
    var d = off * (scale * m.x);
    let sh = EQ_SHUD * m.y + EQ_BUILD_SHUD * eq_build(t);
    if (sh > 0.0) {
        let ph = 6.2831853 * eq_u(eq_h(c.seed, 95u + u32(i), 0u));
        d = d + sh * vec3<f32>(sin(t * 45.0 + ph), 0.6 * sin(t * 57.0 + 2.0 * ph), sin(t * 51.0 + 3.0 * ph));
        d.y = d.y + m.z * dot(w - eq_mid(c, i), eq_rock_dir(c, i));
    }
    return d;
}
// Orbital Laser's post pass for the Earthquake (laser 21). The mod builds it from shaders/strike.wgsl up to its fs_main
// less the other lasers' own functions, then shaders/earthquake_plates.wgsl (the plates, shared with the world warp),
// then this file, and sets it for an earthquake strike only. Validate with tools/check-shader.sh.
//
// The land itself moves through the world warp (shaders/earthquake_warp.wgsl): the game's own blocks, trees and water;
// the faults are cut open in real blocks (strike/eq_land.rs). This pass draws what is laid over the picture: a short hard
// jolt of the picture at the blow, the first heave, each lurch and the climax (the hardest; the game's shake tops out at
// a few degrees), shaped as the Payload's and the Nuke's (their passes' pl_jolt), and nothing between them.
//
// The file is laid out to be split later: the shared head (`[eq shared]`: the table, the view of the pixel), then the
// stages (`[eq stages]`: fs_main, and at QUALITY FAST fs_half and fs_join), each built only from what it draws. The dust
// in the air (shaders/earthquake_dust.wgsl) is joined in at the `[eq stages]` line: fs_half marches it at QUALITY FAST,
// fs_main at FULL, and fs_join lays the half-size stage over the picture. The fissure eruption along the lake from the
// climax (`[eq erupt]`): its clots and bombs at full size, its glow and smoke with the dust.

// ==== [eq shared] =====================================================================================================
// The table (mod_data from word 0, strike/earthquake.rs's eq_table): word 0 EQ_MAGIC once it is in; 1-2 the main fault's
// direction as integers about 256 long (fx, fz); 3 the reach; 4 the pace; 5-6 slip and heave, hundredths; 7 whether
// the plates rest displaced (1) or ease back (0); 8 the plate the player rides (-1 none); 9-11 where the player stood
// as it fired; 12 the jolts' strength there (the knob `jolt` and the distance); 13 how many jolts follow; 14-15 the
// fault coordinates' origin (u0, v0); 16 where the main crack ends along the fault (u, blocks); at 17 the jolts, two
// words each: when it reaches the player, strike seconds, and how hard (0 to 1).
const EQ_MAGIC: f32 = 5151.0;
const EQ_T_EV: u32 = 17u;
const EQ_EV_MAX: u32 = 16u;

fn eq_w(i: u32) -> f32 {
    if (i >= arrayLength(&mod_data)) {
        return 0.0;
    }
    return bitcast<f32>(mod_data[i]);
}
fn eq_ready() -> bool {
    return abs(eq_w(0u) - EQ_MAGIC) < 0.5;
}
fn eq_cfg() -> EqCfg {
    let fi = vec2<i32>(i32(round(eq_w(1u))), i32(round(eq_w(2u))));
    var c: EqCfg;
    c.seed = u32(max(seed_v(), 0.0) + 0.5);
    c.reach = eq_w(3u);
    c.pace = eq_w(4u);
    c.fdir = vec2<f32>(fi) / max(length(vec2<f32>(fi)), 1.0);
    c.fi = fi;
    c.slip_q = i32(round(eq_w(5u)));
    c.heave_q = i32(round(eq_w(6u)));
    c.rest = eq_w(7u) > 0.5;
    c.rider = i32(round(eq_w(8u)));
    c.rider_k = 1.0;
    c.prev = -1;
    c.prev_k = 0.0;
    c.shift = vec2<f32>(round(eq_w(14u)), round(eq_w(15u)));
    return c;
}
// The strike's clock.
fn eq_clock() -> f32 {
    return now();
}
// The target block's corner (the land one over it), camera-relative.
fn eq_origin() -> vec3<f32> {
    let anc = anchor_xz();
    return vec3<f32>(anc.x - 0.5, block_y() + 1.0, anc.y - 0.5) - frame.camera_position.xyz;
}

// What the parts read about the pixel.
struct EqView {
    t: f32,
    rel: vec3<f32>,           // the scene point under the pixel, camera-relative
    sky: bool,
    O: vec3<f32>,             // the target block's corner, camera-relative
    day: f32,
}
// ==== [end eq shared] =================================================================================================

// The Earthquake's pass, the dust: what the breaking land throws into the air. Joined into shaders/earthquake.wgsl at its
// `[eq stages]` line (mod/build.rs, tools/check-shader.sh, tools/preview.py), so it reads `[eq shared]` and the plates
// (shaders/earthquake_plates.wgsl). Drawn by fs_half at QUALITY FAST (half size) and by fs_main at QUALITY FULL, through
// the one march `eqd_march`, called once in each.
//
// Its sources, all from the plates' own times (every one thinning away, none ending in a frame):
//   the crack's breath (from EQ_CRACK to a few seconds past the first heave): grit jetting out of the cut just behind the crack's front as it races out (the plates'
//     crack time, `eqd_arrive`, mirrors strike/earthquake.rs's `arrive`), tallest on the main fault, then hanging and
//     thinning;
//   each lurch (EQ_HEAVE to EQ_STILL): along the boundaries of the plates that slip, dust boiling up from the foot of the moving wall
//     (the lower side's ground) to about a third of the wall's height, the canyon side wider, a thin skin rolling off
//     the higher side's lip; never over its top;
//   the climax (EQ_CLIMAX): a low front rolling out from the main fault over both sides to about 220 blocks, hugging each
//     plate's ground as drawn, thinning as it goes;
//   after (from just past the climax to the end): a haze over the canyon and the cliff's foot drifting off and settling.
// Cost: the ray is clipped to a box round the zone in fault coordinates and to a band of heights by the time; the march
// has a fixed run-time count of steps, a share of them placed in a window round the ray's crossing of the main fault's
// plane (its curtain is thin and the heaviest); a sample works out its plate and its nearest boundary in O(1) through
// the plates' own lookup (`eq_cell`) and its neighbour's by one more; the plates' lurches are read from the table
// (strike/eq_fx.rs: no hashing of lurches per sample), only the two lurches round the moment; the light is worked out
// outside the loop and only mixed in it.
// ==== [eq dust] =======================================================================================================
// The table's dust words (strike/eq_fx.rs: EQ_FX, EQ_FX_STRIDE): a block a plate, its offset (x, y, z), its lurch count,
// then each lurch's start and length.
const EQD_FX: u32 = 64u;
const EQD_STRIDE: u32 = 20u;
const EQD_STEPS: u32 = 16u;          // samples a ray, all told
const EQD_MAIN_STEPS: u32 = 7u;      // of them in the window round the main fault
const EQD_SIGMA: f32 = 0.32;         // extinction a block at density 1
// (the preview only: the land under the dust left where it lies, for a renderer with no world warp: tools/preview.py)
const EQD_STILL_LAND: bool = false;
const EQD_ALB: vec3<f32> = vec3<f32>(0.5, 0.42, 0.32);   // the dust's own colour (soil and stone, linear)
// The land's own heights (strike/eq_ground.rs: EQ_H, EQ_HU, EQ_HV, EQ_HALF_V): from word EQD_H 1 once they are in, u's
// two ends along the fault, the lowest and the highest, then after EQD_HEAD words EQD_HU x EQD_HV heights over the
// target's level, a row a v (EQD_HALF_V to each side of the fault).
const EQD_H: u32 = 512u;
const EQD_HEAD: u32 = 8u;
const EQD_HU: u32 = 64u;
const EQD_HV: u32 = 56u;
const EQD_HALF_V: f32 = 250.0;

struct EqdCtx {
    c: EqCfg,
    t: f32,
    k1: i32,            // the latest lurch begun (or about to), -1 none
    cum: f32,           // the plates' share from the lurches before the two round the moment
    rest_one: bool,     // every plate exactly on its offset (or exactly home)
    hon: bool,          // the land's heights are in
    hu: vec2<f32>,      // their grid's two ends along the fault
    hy: vec2<f32>,      // the lowest and the highest of them
    wind: vec2<f32>,
    cend: f32,          // where the main crack ends toward the player (u)
    amt: f32,           // the knob `dust`
    clear: f32,         // how far the main fault's own dust has thinned for the eruption (0 none, 1 all it does)
}
struct EqdPl {
    dy: f32,            // how far its ground has gone up (or down) at t
    lift: f32,          // how far its ground is drawn up (or down): dy (the preview's still land: none)
    slid: vec2<f32>,    // how far it is drawn across the land (x, z)
    act: f32,           // the dust its lurches have thrown, still in the air (0 to ~1.6)
    grow: f32,          // how far that dust has boiled up (0 to 1)
}

// The lurches' base times and shares (earthquake_plates.wgsl's eq_lurch, the same arrays).
fn eqd_base(k: i32) -> f32 {
    var b = array<f32, 7>(6.0, 8.5, 11.0, 13.5, 18.5, 33.5, 38.4);
    return b[clamp(k, 0, 6)];
}
fn eqd_share_k(k: i32) -> f32 {
    var s = array<f32, 7>(0.35, 0.12, 0.1, 0.06, 0.37, -0.6, -0.4);
    return s[clamp(k, 0, 6)];
}
// How much dust lurch k throws, by its share (the climax most, the first heave a little less).
fn eqd_kick(k: i32) -> f32 {
    var m = array<f32, 7>(1.45, 0.8, 0.7, 0.45, 1.7, 0.55, 0.4);
    return m[clamp(k, 0, 6)];
}

// What the march needs about the moment and the pixel, once.
fn eqd_ctx(v: EqView) -> EqdCtx {
    var x: EqdCtx;
    let c = eq_cfg();
    x.c = c;
    x.t = v.t;
    let n = eq_lurches(c);
    var k1 = -1;
    for (var k = 0; k < n; k = k + 1) {
        if (eqd_base(k) - 0.7 <= v.t) {
            k1 = k;
        }
    }
    x.k1 = k1;
    var cum = 0.0;
    for (var k = 0; k < k1 - 1; k = k + 1) {
        cum = cum + eqd_share_k(k);
    }
    x.cum = cum;
    x.rest_one = (c.rest && v.t >= EQ_STILL) || v.t >= EQ_BACK_END;
    let a = 6.2831853 * eq_u(eq_h(c.seed, 300u, 1u));
    x.wind = vec2<f32>(cos(a), sin(a)) * 2.2;
    x.cend = eq_w(16u);
    x.amt = eq_k_dust();
    // (with the lake erupting the cliff's foot stands in lava: what the last thrust grinds up there is the eruption's
    // smoke, and the lip's blocks go into the lake in the open)
    x.clear = select(0.0, smoothstep(EQ_CLIMAX - 0.9, EQ_CLIMAX + 0.1, v.t), eq_w(EQE) > 0.5);
    // (the land's own heights, once the world has answered: until then level)
    x.hon = eq_w(EQD_H) > 0.5;
    x.hu = vec2<f32>(eq_w(EQD_H + 1u), eq_w(EQD_H + 2u));
    x.hy = select(vec2<f32>(0.0), vec2<f32>(eq_w(EQD_H + 3u), eq_w(EQD_H + 4u)), x.hon);
    return x;
}
// The land's own height over the target's level at p (target-relative x, z, where the land lay before it moved): the
// grid between its four points; level until it is in.
fn eqd_land(x: EqdCtx, p: vec2<f32>) -> f32 {
    if (!x.hon) {
        return 0.0;
    }
    let u = dot(p, x.c.fdir) - x.c.shift.x;
    let v = dot(p, vec2<f32>(-x.c.fdir.y, x.c.fdir.x)) - x.c.shift.y;
    let g = vec2<f32>(saturate((u - x.hu.x) / max(x.hu.y - x.hu.x, 1.0)) * f32(EQD_HU - 1u), saturate((v + EQD_HALF_V) / (2.0 * EQD_HALF_V)) * f32(EQD_HV - 1u));
    let i = min(vec2<u32>(g), vec2<u32>(EQD_HU - 2u, EQD_HV - 2u));
    let f = g - vec2<f32>(i);
    let b = EQD_H + EQD_HEAD + i.y * EQD_HU + i.x;
    return mix(mix(eq_w(b), eq_w(b + 1u), f.x), mix(eq_w(b + EQD_HU), eq_w(b + EQD_HU + 1u), f.x), f.y);
}
// Plate i at the moment: its ground's rise, the dust its two lurches round the moment have thrown, how far it has boiled up.
fn eqd_pl(x: EqdCtx, i: i32) -> EqdPl {
    var o: EqdPl;
    o.dy = 0.0;
    o.lift = 0.0;
    o.slid = vec2<f32>(0.0);
    o.act = 0.0;
    o.grow = 0.0;
    if (i < 0 || i >= EQ_PLATES) {
        return o;
    }
    let b = EQD_FX + u32(i) * EQD_STRIDE;
    let oy = eq_w(b + 1u);
    let t = x.t;
    var share = x.cum;
    var gw = 0.0;
    for (var j = 0; j < 2; j = j + 1) {
        let k = x.k1 - 1 + j;
        if (k >= 0) {
            let lt = eq_w(b + 4u + 2u * u32(k));
            let ld = max(eq_w(b + 5u + 2u * u32(k)), 0.1);
            let s = t - lt;
            share = share + eqd_share_k(k) * eq_ease_k(k, s / ld);
            if (s > 0.0) {
                let tau = select(3.0, 5.5, k == EQ_K_CLIMAX);
                let a = eqd_kick(k) * smoothstep(0.0, 0.25 * ld + 0.1, s) * exp(-max(s - 0.6 * ld, 0.0) / tau);
                o.act = o.act + a;
                gw = gw + a * (1.0 - exp(-s / 0.9));
            }
        }
    }
    if (x.rest_one) {
        share = select(0.0, 1.0, x.c.rest);
    }
    o.dy = oy * share;
    o.lift = select(o.dy, 0.0, EQD_STILL_LAND);
    o.slid = select(vec2<f32>(eq_w(b), eq_w(b + 2u)) * share, vec2<f32>(0.0), EQD_STILL_LAND);
    o.grow = gw / max(o.act, 1.0e-4);
    return o;
}
// When the crack reaches fault point w on a boundary of kind `kind` (strike/earthquake.rs's `arrive`).
fn eqd_arrive(x: EqdCtx, w: vec2<f32>, kind: i32) -> f32 {
    return eq_arrive(x.c, x.cend, w, kind);
}
// The band (0-3 the up side from the fault out, 4-6 the down side) and the segment (0-2 along) of fault point w, as
// eq_cell finds them, the rim aside.
fn eqd_band(w: vec2<f32>, R: f32) -> i32 {
    let a = abs(w.y);
    if (w.y >= 0.0) {
        return select(select(select(3, 2, a < EQ_UP_E3 * R), 1, a < EQ_UP_E2 * R), 0, a < EQ_UP_E1 * R);
    }
    return select(select(6, 5, a < EQ_DN_E2 * R), 4, a < EQ_DN_E1 * R);
}
fn eqd_seg(w: vec2<f32>, R: f32) -> i32 {
    let s = EQ_SEG * R;
    return select(select(1, 2, w.x > s), 0, w.x < -s);
}
// The plate across the nearest boundary from fault point w (its cell `cl`), -1 fixed land: worked out from the bands'
// and segments' order, with no second lookup.
fn eqd_nb(R: f32, w: vec2<f32>, cl: EqWhere) -> i32 {
    let band = eqd_band(w, R);
    let seg = eqd_seg(w, R);
    if (cl.plate < 0) {
        // (past the rim: the plate inside it)
        return band * 3 + seg;
    }
    if (cl.kind == 0) {
        return select(seg, 12 + seg, band == 0);
    }
    if (cl.kind == 1) {
        var lo = array<f32, 7>(0.0, EQ_UP_E1, EQ_UP_E2, EQ_UP_E3, 0.0, EQ_DN_E1, EQ_DN_E2);
        var hi = array<f32, 7>(EQ_UP_E1, EQ_UP_E2, EQ_UP_E3, 1.0e6, EQ_DN_E1, EQ_DN_E2, 1.0e6);
        let a = abs(w.y) / R;
        let first = band == 0 || band == 4;
        let last = band == 3 || band == 6;
        let out = !last && (first || hi[band] - a < a - lo[band]);
        return (band + select(-1, 1, out)) * 3 + seg;
    }
    if (cl.kind == 2) {
        let ns = select(select(2, 0, w.x < 0.0), 1, seg != 1);
        return band * 3 + ns;
    }
    return -1;
}

// The dust at P (target-relative): its density, how lit it is (0 shade to 1 the sun's full face) and how high P stands
// over its ground.
fn eqd_density(x: EqdCtx, P: vec3<f32>) -> vec3<f32> {
    let c = x.c;
    let t = x.t;
    let q = eq_bent(c, P.xz);
    let w = eq_uv(c, q);
    let rim = eq_rim(c, q);
    let cl = eq_cell(c, w, rim);
    let R = c.reach;
    let main_ext = cl.plate < 0 && w.x > 0.0 && w.x < x.cend && abs(w.y) < 14.0;
    let kind = select(cl.kind, 0, main_ext);
    let e = select(cl.edge, abs(w.y), main_ext);
    let is_main = kind == 0;
    let own = eqd_pl(x, cl.plate);
    // (the ground here: the land's own height where this point lay before its plate moved, and the plate's rise)
    let hb = eqd_land(x, P.xz - own.slid);
    let ground = own.lift + hb;
    var dens = 0.0;
    var lit = 0.0;
    var wsum = 0.0;
    // (the dust's own big lumps, drifting with the wind and rising: where each cloud's top and its front stand wanders
    // with them, so a top is heads of cloud and never a level sheet)
    let dr = P - vec3<f32>(x.wind.x, 0.0, x.wind.y) * t;
    let n1 = fvnoise3(dr * vec3<f32>(1.0 / 10.0, 1.0 / 7.0, 1.0 / 10.0) + vec3<f32>(0.0, -0.32 * t, 0.0));
    let bil = n1 - 0.5;
    // ---- the boundary's dust: the crack's breath and the lurches' -------------------------------------------------
    if (e < 34.0) {
        let nb = select(eqd_nb(R, w, cl), -1, main_ext);
        let other = eqd_pl(x, nb);
        // (no dust where neither side moves: the rim of a plate that stays)
        let moves = cl.plate >= 0 || nb >= 0 || main_ext;
        let side_nb = 0.5 * exp(-e / 4.0);
        // (the boils along the boundary: where it jets hardest, each its own column)
        let along = select(w.y, w.x, kind == 0 || kind == 1);
        let boil = fvnoise(vec2<f32>(along * (1.0 / 16.0), 0.35 * t + f32(kind) * 7.3));
        // the crack's breath
        let at = eqd_arrive(x, w, kind);
        let a = t - at;
        if (moves && a > 0.0 && t < EQ_HEAVE + 3.0) {
            let hmax = select(select(8.0, 5.0, kind == 3), 14.0, is_main) * (0.55 + 0.9 * boil);
            let hb_ = hmax * (0.3 + 0.7 * (1.0 - exp(-a / 0.55)));
            let wb = min(2.6 + 1.5 * sqrt(a) + 0.25 * max(P.y - ground, 0.0), 10.0);
            let h = P.y - ground;
            let amt = (3.2 * exp(-a / 0.45) + 1.1 * exp(-a / 3.2)) * (1.0 - smoothstep(EQ_HEAVE - 0.5, EQ_HEAVE + 3.0, t)) * smoothstep(0.0, 0.08, a);
            let prof = exp(-(e * e) / (wb * wb)) * smoothstep(hb_, 0.25 * hb_, h) * smoothstep(-8.0, -1.0, h);
            let d = amt * prof * select(0.7, 1.0, is_main);
            dens = dens + d;
            lit = lit + d * saturate(h / max(hb_, 1.0));
            wsum = wsum + d;
        }
        // the lurches' dust: from the foot of the moving wall, the lower side wider (the canyon), a skin off the lip
        let act = mix(own.act, other.act, side_nb);
        if (act > 0.003 && moves) {
            let cliff = abs(own.dy - other.dy);
            let g_lo = min(own.lift, other.lift) + hb;
            let g_hi = max(own.lift, other.lift) + hb;
            let grow = mix(own.grow, other.grow, side_nb);
            let hl = (3.0 + cliff * 0.34) * (0.35 + 0.65 * grow) * (0.55 + 0.75 * boil);
            let low_side = own.dy <= other.dy;
            let wl = select(3.0 + 0.04 * cliff, 6.0 + 0.2 * cliff + 3.0 * grow, low_side) * select(0.8, 1.0, is_main);
            let h = P.y - g_lo;
            let prof = exp(-(e * e) / (wl * wl)) * smoothstep(hl, 0.3 * hl, h - 1.1 * bil * hl) * smoothstep(-6.0, 0.0, h);
            // (the lip: a thin skin over the higher side's edge, rolling off it)
            let hl2 = P.y - g_hi;
            let lip = select(0.0, 0.45, !low_side) * exp(-e / 6.0) * smoothstep(4.0 + 3.0 * grow, 0.5, hl2) * smoothstep(-1.0, 0.5, hl2) * min(cliff / 10.0, 1.0);
            let k = act * min(0.35 + cliff / 30.0, 1.1) * select(0.6, 1.0, is_main) * (0.5 + boil);
            let d = k * (prof * select(1.0, 1.0 - 0.75 * x.clear, is_main) + lip);
            dens = dens + d;
            lit = lit + d * (0.35 + 0.65 * saturate((P.y - g_lo) / max(cliff, 6.0)));
            wsum = wsum + d;
        }
    }
    // ---- the climax's front, rolling out over the land from the main fault ---------------------------------------------
    let sc = t - EQ_CLIMAX;
    if (sc > 0.0 && sc < 14.0) {
        let dm = abs(w.y);
        let rf = 232.0 * (1.0 - exp(-sc / 1.6));
        let xb = rf - dm + 22.0 * bil;
        let ends = 1.0 - smoothstep((EQ_CAP + 0.8) * R, (EQ_CAP + 1.12) * R, abs(w.x) - select(0.0, max(x.cend - (EQ_CAP + 1.0) * R, 0.0), w.x > 0.0));
        if (xb > -4.0 && ends > 0.0) {
            let h = P.y - ground;
            let hf = (9.0 + 4.0 * smoothstep(0.0, 40.0, xb)) * (1.0 - 0.35 * smoothstep(80.0, 220.0, dm));
            let wall = exp(-max(xb, 0.0) / 22.0) * smoothstep(-4.0, 1.5, xb) + 0.18 * exp(-max(xb, 0.0) / 80.0);
            let fade = (1.0 - 0.7 * smoothstep(60.0, 200.0, dm)) * (1.0 - smoothstep(205.0, 240.0, dm)) * exp(-max(sc - 3.5, 0.0) / 3.0);
            let d = 0.9 * wall * fade * ends * smoothstep(hf, 0.2 * hf, h - 1.3 * bil * hf) * smoothstep(-3.0, 0.0, h);
            dens = dens + d;
            lit = lit + d * saturate(0.3 + h / hf);
            wsum = wsum + d;
        }
    }
    // ---- after: a haze over the canyon and the cliff's foot -----------------------------------------------------------
    if (t > EQ_CLIMAX + 1.5 && cl.plate >= 0) {
        let canyon = smoothstep(-0.32 * R, -0.12 * R, w.y) * (1.0 - smoothstep(-2.0, 6.0, w.y));
        if (canyon > 0.0) {
            let h = P.y - ground;
            let ht = 18.0 * (1.0 - 0.4 * smoothstep(EQ_CLIMAX + 5.5, EQ_LEN - 2.0, t));
            let life = smoothstep(EQ_CLIMAX + 1.5, EQ_CLIMAX + 5.5, t) * (1.0 - smoothstep(EQ_CLIMAX + 9.5, EQ_LEN, t));
            // (thinner while the lake erupts: the fountains and the land going into the lava are seen through it)
            let d = 0.09 * (1.0 - 0.5 * x.clear * (1.0 - smoothstep(EQE_DEAD, EQE_DEAD + 2.5, t))) * canyon * life * smoothstep(ht, 0.0, h - 0.8 * bil * ht) * smoothstep(-4.0, 0.0, h) * (1.0 - smoothstep(0.85 * R, 1.05 * R, abs(w.x)));
            dens = dens + d;
            lit = lit + d * 0.45;
            wsum = wsum + d;
        }
    }
    if (dens <= 1.0e-4) {
        return vec3<f32>(0.0);
    }
    // ---- its grain: lumps that boil up, drift with the wind and fold in ---------------------------------------------
    let n2 = fvnoise3(dr * (1.0 / 3.1) + vec3<f32>(4.1, -0.7 * t, 1.7));
    let n = 0.68 * n1 + 0.32 * n2;
    let dd = dens * saturate(0.15 + (n - 0.5) * 2.6 + 0.35 * min(dens, 1.0));
    return vec3<f32>(dd * x.amt, lit / max(wsum, 1.0e-4) * (0.75 + 0.5 * n1), P.y - ground);
}

// The ray (camera-relative direction `rd`, ending at `tmax`) through the dust: premultiplied colour and transmittance.
// `j`: where in its stride each sample of this pixel's ray lies (0 to 1).
fn eqd_march(v: EqView, rd: vec3<f32>, tmax: f32, j: f32) -> vec4<f32> {
    let t = v.t;
    if (t < EQ_CRACK || t >= EQ_LEN || eq_k_dust() <= 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    var x = eqd_ctx(v);
    let c = x.c;
    let R = c.reach;
    // (the box round everything that throws dust, in the unbent fault's frame: the bending moves it by at most ~10)
    let o3 = -v.O;
    let perp = vec2<f32>(-c.fdir.y, c.fdir.x);
    let ou = dot(o3.xz, c.fdir) - c.shift.x;
    let ov = dot(o3.xz, perp) - c.shift.y;
    let du = dot(rd.xz, c.fdir);
    let dv = dot(rd.xz, perp);
    let pre = t < EQ_HEAVE - 0.7;
    let U0 = (EQ_CAP + 1.07) * R + 24.0;
    let U1 = max(U0, x.cend + 24.0);
    let V = select(1.07 * R + 20.0, 250.0, t > EQ_CLIMAX);
    // (over and under the land's own heights)
    let y0 = select(-56.0, -26.0, pre) + x.hy.x;
    let y1 = select(74.0, 24.0, pre) + x.hy.y;
    let lo = vec3<f32>(-U0, y0, -V);
    let hi = vec3<f32>(U1, y1, V);
    let ro = vec3<f32>(ou, o3.y, ov);
    let rv = vec3<f32>(du, rd.y, dv);
    let inv = 1.0 / select(rv, vec3<f32>(1.0e-6), abs(rv) < vec3<f32>(1.0e-6));
    let ta = (lo - ro) * inv;
    let tb = (hi - ro) * inv;
    let tn = min(ta, tb);
    let tf = max(ta, tb);
    var t0 = max(max(max(tn.x, tn.y), tn.z), 0.0);
    var t1 = min(min(min(tf.x, tf.y), tf.z), tmax);
    if (t1 <= t0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    // (on land with relief the box is tall: the stretch of the ray that runs within the dust's reach of the land's own
    // height under it, by a few probes, so the samples are not spent on air far over a valley or rock deep under a hill)
    if (x.hon && x.hy.y - x.hy.x > 12.0) {
        let dp = (t1 - t0) * 0.125;
        let slack = 0.5 * abs(rd.y) * dp + 14.0;
        var a = t1;
        var b = t0;
        for (var k = 0; k < 8; k = k + 1) {
            let ts = t0 + (f32(k) + 0.5) * dp;
            let P = rd * ts - v.O;
            let h = P.y - eqd_land(x, P.xz);
            if (h < select(74.0, 24.0, pre) + slack && h > select(-56.0, -26.0, pre) - slack) {
                a = min(a, ts - 0.5 * dp);
                b = max(b, ts + 0.5 * dp);
            }
        }
        if (b <= a) {
            return vec4<f32>(0.0, 0.0, 0.0, 1.0);
        }
        t0 = a;
        t1 = b;
    }
    // (the window round the main fault's crossing)
    let W = select(30.0, 16.0, pre);
    var m0 = t0;
    var m1 = t0;
    var nm = 0u;
    if (abs(dv) > 1.0e-4) {
        let tm = -ov / dv;
        let hw = W / abs(dv);
        let a = max(tm - hw, t0);
        let b = min(tm + hw, t1);
        if (b > a && (b - a) < 0.7 * (t1 - t0)) {
            m0 = a;
            m1 = b;
            nm = EQD_MAIN_STEPS;
        }
    }
    // (the count read at run time: the loop stays a loop)
    // (fewer where the dust is thin and low: the breath before the heave's dust and the haze after the climax's front)
    let thin = t < EQ_HEAVE - 1.5 || t > EQ_CLIMAX + 9.0;
    let total = select(EQD_STEPS, EQD_STEPS - 5u, thin) + u32(frame.resolution.x < 0.0);
    let rest_n = total - nm;
    let la = m0 - t0;
    let lb = t1 - m1;
    let na = u32(round(f32(rest_n) * la / max(la + lb, 1.0e-3)));
    let nb = rest_n - na;
    // (the light, outside the loop: the sun's colour by its height, the sky's)
    let sy = frame.sun.y;
    let sunc = mix(vec3<f32>(1.0, 0.5, 0.25), vec3<f32>(1.0, 0.95, 0.86), smoothstep(0.0, 0.45, sy)) * 1.35 * smoothstep(-0.06, 0.12, sy);
    // (the sky's light, and the land's own bounced up into it)
    let amb = srgb_to_linear(frame.sky_color.rgb) * 0.3 + vec3<f32>(0.11, 0.09, 0.065) * (0.3 + 0.7 * smoothstep(-0.05, 0.3, sy));
    let sxz = normalize(frame.sun.xz + vec2<f32>(1.0e-4, 0.0));
    let face = 0.5 + 0.5 * dot(-rd.xz, sxz) * length(rd.xz);
    var col = vec3<f32>(0.0);
    var tr = 1.0;
    var tw = 0.0;
    var tsum = 0.0;
    for (var i = 0u; i < total; i = i + 1u) {
        var s0 = t0;
        var len = la;
        var k = i;
        var cnt = na;
        if (i >= na && i < na + nm) {
            s0 = m0;
            len = m1 - m0;
            k = i - na;
            cnt = nm;
        } else if (i >= na + nm) {
            s0 = m1;
            len = lb;
            k = i - na - nm;
            cnt = nb;
        }
        let dt = len / f32(max(cnt, 1u));
        let ts = s0 + (f32(k) + j) * dt;
        let P = rd * ts - v.O;
        let d = eqd_density(x, P);
        if (d.x > 1.0e-4) {
            let a = 1.0 - exp(-d.x * EQD_SIGMA * dt);
            // (darker down in the canyon, under the land)
            let deep = smoothstep(-40.0, 2.0, d.z);
            // (and lit from under by the lava that lies in it, the more the deeper)
            let glow = vec3<f32>(1.0, 0.42, 0.1) * 0.6 * (1.0 - deep) * (1.0 - deep);
            let lc = EQD_ALB * (amb * (0.55 + 0.45 * deep) + sunc * d.y * deep * (0.55 + 0.45 * face) + glow);
            col = col + tr * a * lc;
            tw = tw + tr * a;
            tsum = tsum + tr * a * ts;
            tr = tr * (1.0 - a);
            if (tr < 0.02) {
                break;
            }
        }
    }
    // (the game's fog over it, by how far off it mostly is)
    let dist = tsum / max(tw, 1.0e-4);
    let rdist = max(frame.view_params.z, 64.0);
    let fog = smoothstep(0.55 * rdist, 1.05 * rdist, dist);
    col = mix(col, srgb_to_linear(frame.fog_color.rgb) * (1.0 - tr), fog);
    return vec4<f32>(col, tr);
}
// The dust over the scene's colour (linear): what the march gave laid over it.
fn eqd_over(scene: vec3<f32>, d: vec4<f32>) -> vec3<f32> {
    return scene * d.w + d.rgb;
}
// ==== [end eq dust] ===================================================================================================
// ==== [eq stages] =====================================================================================================
// The knob (`/orbital tune`: dust), read once a pixel by eq_view: a tune_knob call at each place a value is used slows
// the whole pass several times over.
var<private> eq_tune: f32 = 1.0;
fn eq_k_dust() -> f32 { return eq_tune; }

// The view of the pixel, at full size (stage 0, 2) or for the half-size stage's two by two (stage 1: alternately the
// nearest and the farthest of their depths).
fn eq_view(in: StageIn, stage: u32) -> EqView {
    var uv = in.uv;
    var d = 0.0;
    if (stage == 1u) {
        let full = vec2<i32>(frame.resolution.xy);
        let q = vec2<i32>(floor(in.position.xy)) * 2;
        let q1 = min(q + vec2<i32>(1), full - vec2<i32>(1));
        let d0 = depth_at((vec2<f32>(q) + 0.5) * frame.resolution.zw);
        let d1 = depth_at((vec2<f32>(f32(q1.x), f32(q.y)) + 0.5) * frame.resolution.zw);
        let d2 = depth_at((vec2<f32>(f32(q.x), f32(q1.y)) + 0.5) * frame.resolution.zw);
        let d3 = depth_at((vec2<f32>(q1) + 0.5) * frame.resolution.zw);
        let hq = vec2<i32>(floor(in.position.xy));
        d = select(min(min(d0, d1), min(d2, d3)), max(max(d0, d1), max(d2, d3)), ((hq.x + hq.y) & 1) == 0);
        uv = (vec2<f32>(q) + 1.0) * frame.resolution.zw;
    } else {
        d = depth_at(uv);
    }
    eq_tune = tune_knob(0u, 1.0);
    var v: EqView;
    v.t = eq_clock();
    v.sky = is_sky(d);
    v.rel = world_offset(uv, select(d, 0.5, v.sky));
    v.O = eq_origin();
    v.day = saturate(frame.sun.y * 2.5 + 0.35);
    return v;
}
// Nothing to draw: the table is not in yet, or the strike is over.
fn eq_idle() -> bool {
    return !eq_ready() || intensity_v() <= 0.0;
}
// The jolt on the picture: each beat in the table as it reaches the player, a hard hit swinging fast and dying in under
// a second, then a short shudder (longer and heavier the bigger the beat: the climax's some two seconds); shifted only,
// never turned, and zoomed in just enough that no edge shows. Nothing between the beats.
fn eq_jolt(in: StageIn) -> StageIn {
    let res = frame.resolution.xy;
    let asp = res.x / res.y;
    var o = in;
    let t = eq_clock();
    if (!eq_ready() || t <= 0.0 || t >= EQ_LEN) {
        return o;
    }
    let g0 = eq_w(12u);
    if (g0 <= 0.0) {
        return o;
    }
    var off = vec2<f32>(0.0);
    var hitz = 0.0;
    let n = min(u32(eq_w(13u) + 0.5), EQ_EV_MAX);
    for (var i = 0u; i < n; i = i + 1u) {
        let s = t - eq_w(EQ_T_EV + 2u * i);
        if (s > 0.0 && s < 4.0) {
            let k = eq_w(EQ_T_EV + 2u * i + 1u);
            let g = g0 * k;
            let fi = f32(i);
            // (the hit: a slam, then swinging hard and fast three or four times)
            let hit = 0.03 * g * exp(-s / (0.2 + 0.1 * k)) * smoothstep(0.0, 0.02, s);
            let ring = vec2<f32>(0.65 * sin(s * 47.0 + 0.6 + fi) + 0.35 * sin(s * 83.0 + 2.1 * fi), 0.65 * cos(s * 41.0 + 1.3 * fi) + 0.35 * sin(s * 71.0 + 0.4));
            // (the shudder: heavier and slower, the ground still heaving, gone in a second or two)
            let shud = 0.0065 * g * exp(-s / (0.35 + 0.6 * k)) * smoothstep(0.08, 0.35, s);
            let sh = vec2<f32>(0.55 * sin(s * 17.0 + 0.3 * fi) + 0.3 * sin(s * 29.0 + 1.9) + 0.15 * sin(s * 53.0), 0.55 * cos(s * 15.0 + 2.2 + fi) + 0.3 * sin(s * 31.0 + 0.7) + 0.15 * cos(s * 59.0));
            off = off + ring * hit + sh * shud;
            hitz = hitz + hit + shud;
        }
    }
    if (hitz <= 1.0e-5) {
        return o;
    }
    let zoom = 1.0 + 2.2 * hitz;
    let q = (o.uv - 0.5) * vec2<f32>(asp, 1.0) / zoom + off;
    o.uv = clamp(q / vec2<f32>(asp, 1.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    o.position = vec4<f32>(o.uv * res, in.position.zw);
    return o;
}
// ---- the water the main fault cut into, pouring into it (strike/eq_land.rs's falls, from word EQ_WF of the table:
//      the count, three spares, the middle of them all (x, z from the target block's corner) and how far round it;
//      from EQ_WF + 8, EQ_WF_STRIDE words a fall: its two ends along the edge (x, z), the water's surface and where it
//      lands (over the target's ground), its plate (-1 none), when it starts, which side of its line it falls to, its
//      ends' fault coordinates, whether each end is the water's own, the plate what it lands on goes with and one
//      more (0: it lands on what stays where it is), how deep the water behind it stands. The Sinkhole's waterfall (shaders/sinkhole.wgsl)
//      along a straight edge that goes with its plate: from the water's own surface over a lip, falling faster and
//      faster a little out from the wall, in strands of the water's blue with darker gaps, breaking white lower down,
//      steam where it meets the lava. -----------------------------------------------------------------------------------
const EQ_WF: u32 = 4608u;
const EQ_WF_STRIDE: u32 = 16u;
const EQ_WF_MAX: u32 = 64u;
// How far out from its edge the water has come, d blocks down.
fn eq_fall_out(d: f32) -> f32 {
    return 0.55 * sqrt(d) + 0.012 * d;
}
// ---- the crack itself, ahead of the cut: the land's cut goes in a chunk at a time, blocks gone at once, so the eye
//      is given the fracture first. A hairline races out along every fault a little ahead of the crack's time
//      (`eqd_arrive`), jagged, on the land's own top, and widens toward the cut's width as the cut is made under it;
//      dark, with the lava's glow deep in the main fault's; gone a moment after, when the real cut stands open. Drawn
//      on quarter blocks, as the game's textures are.
const EQ_LINE_LEAD: f32 = 0.9;
fn eq_crack(col: vec3<f32>, v: EqView) -> vec3<f32> {
    let t = v.t;
    if (v.sky || t < EQ_CRACK - EQ_LINE_LEAD || t > EQ_CRACK_BY + 2.2) {
        return col;
    }
    let x = eqd_ctx(v);
    let c = x.c;
    let P = v.rel - v.O;
    let R = c.reach;
    if (max(abs(P.x), abs(P.z)) > 2.2 * R + abs(x.cend) + 40.0) {
        return col;
    }
    let pq = (floor(P.xz * 4.0) + 0.5) * 0.25;
    let q = eq_bent(c, pq);
    let w = eq_uv(c, q);
    let cl = eq_cell(c, w, eq_rim(c, q));
    let main_ext = cl.plate < 0 && w.x > 0.0 && w.x < x.cend && abs(w.y) < 14.0;
    let kind = select(cl.kind, 0, main_ext);
    let e = select(cl.edge, abs(w.y), main_ext);
    if (e > 4.0) {
        return col;
    }
    // (no crack where neither side moves: the rim of a plate that stays)
    if (!(cl.plate >= 0 || main_ext || eqd_nb(R, w, cl) >= 0)) {
        return col;
    }
    let ta = eqd_arrive(x, w, kind);
    let s = t - (ta - EQ_LINE_LEAD);
    let gone = 1.0 - smoothstep(ta + 0.5, ta + 1.7, t);
    if (s <= 0.0 || gone <= 0.0) {
        return col;
    }
    // (on the land, not on what stands over it)
    if (x.hon && P.y > eqd_land(x, pq) + 3.5) {
        return col;
    }
    let along = select(w.y, w.x, kind == 0 || kind == 1);
    let n = 0.65 * fvnoise(vec2<f32>(along * 0.5, f32(kind) * 3.1 + 1.7)) + 0.35 * fvnoise(vec2<f32>(along * 1.9, 9.0 + f32(kind)));
    let grow = smoothstep(0.0, EQ_LINE_LEAD + 0.4, s);
    let hw = mix(0.2, select(1.1, 1.7, kind == 0), grow * grow) * (0.45 + 1.1 * n);
    if (e > hw + 1.4) {
        return col;
    }
    let is_main = select(0.0, 1.0, kind == 0);
    let flick = 0.8 + 0.2 * sin(t * 9.0 + along * 0.7);
    // (the dark of it, and the lava's glow at its heart and a little on its lips)
    let body = 1.0 - smoothstep(hw * 0.6, hw, e);
    let heart = exp(-e / (0.3 * hw + 0.06)) * is_main * flick * smoothstep(0.15, 0.7, s);
    var o = mix(col, vec3<f32>(0.012, 0.01, 0.01) + vec3<f32>(1.0, 0.3, 0.05) * 1.6 * heart, body * gone);
    let lip = (1.0 - smoothstep(hw, hw + 1.4, e)) * (1.0 - body) * is_main * grow;
    o = o + vec3<f32>(1.0, 0.35, 0.08) * 0.22 * lip * flick * gone;
    return o;
}
// A plate's motion for the falls: how far it has gone, and its rock (its tilt a block across the fault's coordinates,
// about its middle).
struct EqFallPlate {
    mo: vec3<f32>,
    tl: vec4<f32>,
}
fn eq_fall_plate(c: EqCfg, plate: i32, t: f32) -> EqFallPlate {
    let m = eq_motion(c, plate, t);
    return EqFallPlate(vec3<f32>(eq_offset(c, plate)) * (select(EQ_OFF_SCALE, 1.0, c.rest) * m.x), vec4<f32>(m.z * eq_rock_dir(c, plate), eq_mid(c, plate)));
}
fn eq_falls(col0: vec3<f32>, rd: vec3<f32>, scene_len: f32, t: f32, O: vec3<f32>, px: vec2<f32>) -> vec3<f32> {
    let n = min(u32(eq_w(EQ_WF) + 0.5), EQ_WF_MAX);
    if (n == 0u || t >= EQ_LEN) {
        return col0;
    }
    // (none of them near this ray: nothing more is worked out)
    let hd = max(length(rd.xz), 1.0e-5);
    let mid = O.xz + vec2<f32>(eq_w(EQ_WF + 4u), eq_w(EQ_WF + 5u));
    let reach = eq_w(EQ_WF + 6u) + 80.0;
    if (abs(mid.x * rd.z - mid.y * rd.x) / hd > reach || (dot(mid, rd.xz) < 0.0 && length(mid) > reach)) {
        return col0;
    }
    var col = col0;
    let c = eq_cfg();
    let sy = frame.sun.y;
    let sunc = mix(vec3<f32>(1.0, 0.5, 0.25), vec3<f32>(1.0, 0.95, 0.86), smoothstep(0.0, 0.45, sy)) * 1.2 * smoothstep(-0.06, 0.12, sy);
    let amb = srgb_to_linear(frame.sky_color.rgb) * 0.45 + vec3<f32>(0.02, 0.022, 0.03);
    let blue0 = srgb_to_linear(vec3<f32>(0.247, 0.463, 0.894) * 0.62);
    let px_a = frame.view_params.w / frame.resolution.y;
    // (thinning away as the strike ends: the water the land lets in for real has taken its place by then)
    let fade = 1.0 - smoothstep(EQ_LEN - 9.0, EQ_LEN - 1.0, t);
    // (the plates whose falls this ray comes near: each one's motion worked out once)
    var pid = array<i32, 8>(-2, -2, -2, -2, -2, -2, -2, -2);
    var pls: array<EqFallPlate, 8>;
    var pn = 0;
    for (var i = 0u; i < n; i = i + 1u) {
        let b = EQ_WF + 8u + i * EQ_WF_STRIDE;
        let s = t - eq_w(b + 7u);
        if (s <= 0.0) {
            continue;
        }
        let a0 = vec2<f32>(eq_w(b), eq_w(b + 1u));
        let b0 = vec2<f32>(eq_w(b + 2u), eq_w(b + 3u));
        // (well clear of where the fall may be drawn, moved as far as a plate goes: left out)
        let m0 = O.xz + 0.5 * (a0 + b0);
        let half = 0.5 * length(b0 - a0);
        if (abs(m0.x * rd.z - m0.y * rd.x) / hd > half + 78.0) {
            continue;
        }
        // (its own plate, and the one what it lands on goes with)
        var two: array<EqFallPlate, 2>;
        for (var w = 0; w < 2; w = w + 1) {
            let plate = select(i32(round(eq_w(b + 6u))), i32(round(eq_w(b + 14u))) - 1, w == 1);
            if (plate < 0) {
                continue;
            }
            var k = 0;
            while (k < pn && pid[k] != plate) {
                k = k + 1;
            }
            if (k == pn) {
                two[w] = eq_fall_plate(c, plate, t);
                if (pn < 8) {
                    pid[pn] = plate;
                    pls[pn] = two[w];
                    pn = pn + 1;
                }
            } else {
                two[w] = pls[k];
            }
        }
        let mo = two[0].mo;
        let tl = two[0].tl;
        let wa = vec2<f32>(eq_w(b + 9u), eq_w(b + 10u));
        let wb = vec2<f32>(eq_w(b + 11u), eq_w(b + 12u));
        // (its two ends where its plate has taken them: the edge the water comes over)
        let A = O + vec3<f32>(a0.x, eq_w(b + 4u), a0.y) + mo + vec3<f32>(0.0, dot(wa - tl.zw, tl.xy), 0.0);
        let B = O + vec3<f32>(b0.x, eq_w(b + 4u), b0.y) + mo + vec3<f32>(0.0, dot(wb - tl.zw, tl.xy), 0.0);
        let L = max(length(B.xz - A.xz), 1.0e-3);
        let e = (B.xz - A.xz) / L;
        let nn = eq_w(b + 8u) * vec2<f32>(-e.y, e.x);
        let dr = dot(rd.xz, nn);
        if (abs(dr) < 1.0e-4) {
            continue;
        }
        // (where it lands: the lake's lava or the crack's floor, which stay where they are, or the lower side of a
        // step, which goes with its own plate)
        let foot = O.y + eq_w(b + 5u) + two[1].mo.y + dot(0.5 * (wa + wb) - two[1].tl.zw, two[1].tl.xy);
        // (nothing to pour down yet where the two sides are still level)
        let open = smoothstep(0.4, 2.5, 0.5 * (A.y + B.y) - foot);
        if (open <= 0.0) {
            continue;
        }
        let drop = max(0.5 * (A.y + B.y) - foot, 1.0);
        // (its front falling, faster and faster)
        let fall = min(0.5 * 30.0 * s * s, drop);
        let hot = select(0.0, 1.0, eq_w(b + 14u) < 0.5);
        // (from 4 up, its water's tint where the world has said it: six bits a channel)
        let ew = u32(eq_w(b + 13u) + 0.5);
        let ends = i32(ew & 3u);
        let tw = ew >> 2u;
        let blue = select(blue0, srgb_to_linear(vec3<f32>(f32((tw >> 12u) & 63u), f32((tw >> 6u) & 63u), f32(tw & 63u)) / 63.0 * 0.62), tw > 0u);
        // (how much water stands behind it: a deep lake's fall is thicker and stands further off its wall)
        let thick = clamp(eq_w(b + 15u) / 3.0, 0.45, 1.3);
        let pix = px_a;
        // ---- the spill: the water's own surface run on to the edge (the column at the edge is sealed with a block that
        //      draws nothing, so the game's water ends a block short of it), drawn down a little and quickening
        //      toward the lip, streaked the way it runs
        if (abs(rd.y) > 1.0e-4) {
            let ys = 0.5 * (A.y + B.y);
            let ts = ys / rd.y;
            if (ts > 0.0 && ts <= scene_len + 0.25) {
                let Xs = rd * ts;
                let p = dot(Xs.xz - A.xz, nn);
                let al = dot(Xs.xz - A.xz, e);
                if (p > -1.6 && p < 0.12 && al > -0.5 && al < L + 0.5) {
                    let aus = mix(wa.x, wb.x, clamp(al / L, 0.0, 1.0));
                    var eg = smoothstep(-1.6, -0.95, p) * open;
                    if ((ends & 1) != 0) {
                        eg = eg * smoothstep(-0.4, 0.6, al);
                    }
                    if ((ends & 2) != 0) {
                        eg = eg * smoothstep(-0.4, 0.6, L - al);
                    }
                    let run = fvnoise(vec2<f32>(aus * 1.4, p * 1.1 - t * 2.4)) * 0.6 + fvnoise(vec2<f32>(aus * 4.0 + 5.0, p * 2.6 - t * 4.2)) * 0.4;
                    let brink = smoothstep(-0.7, 0.05, p);
                    let ws = mix(blue * 1.05, vec3<f32>(0.85, 0.88, 0.9), saturate(0.55 * brink * smoothstep(0.45, 0.8, run) + 0.25 * brink)) * (amb * 1.4 + sunc * 0.75);
                    col = mix(col, ws, saturate(eg * mix(0.55, 0.9, brink)) * fade);
                }
            }
        }
        // ---- the fall: two sheets, the back one against the wall and the front one off it by the water's depth, so it
        //      has a thickness seen from the side and the strands of one show through the gaps of the other
        for (var layer = 0; layer < 2; layer = layer + 1) {
            let off = select(0.02, 0.02 + 0.6 * thick, layer == 1);
            let spread = select(0.8, 1.0 + 0.25 * thick, layer == 1);
            var tt = (dot(A.xz, nn) + off) / dr;
            if (tt <= 0.0) {
                continue;
            }
            for (var it = 0; it < 4; it = it + 1) {
                let X = rd * tt;
                let al = clamp(dot(X.xz - A.xz, e) / L, 0.0, 1.0);
                let d = max(mix(A.y, B.y, al) - X.y, 0.0);
                let f = dot(X.xz - A.xz, nn) - off - spread * eq_fall_out(d);
                let slope = dr + spread * (0.275 / sqrt(d + 0.08) + 0.012) * rd.y;
                tt = tt - f / select(slope, sign(slope + 1.0e-6) * 0.05, abs(slope) < 0.05);
            }
            if (tt <= 0.0 || tt > scene_len + 0.25) {
                continue;
            }
            let X = rd * tt;
            let along = dot(X.xz - A.xz, e);
            let top = mix(A.y, B.y, clamp(along / L, 0.0, 1.0));
            let d = top - X.y;
            if (along < -0.6 || along > L + 0.6 || d < -0.05 || d > fall) {
                continue;
            }
            // (along the fault, the same from one piece of an edge to the next)
            let au = mix(wa.x, wb.x, clamp(along / L, 0.0, 1.0)) + f32(layer) * 3.7;
            // (an end that is the water's own: ragged, narrowing a little as it falls)
            let rag = 0.5 + 0.9 * fvnoise(vec2<f32>(d * 0.08, f32(i) * 3.0)) + 0.5 * (fvnoise(vec2<f32>(d * 0.5 - t * 3.0, f32(i) * 7.0)) - 0.5) + 0.01 * d;
            var edge = 1.0;
            if ((ends & 1) != 0) {
                edge = edge * smoothstep(-0.4, rag, along);
            }
            if ((ends & 2) != 0) {
                edge = edge * smoothstep(-0.4, rag, L - along);
            }
            // (strands of different widths, sliding down faster as it falls; their gaps darker, showing through)
            let q = 4.0 * sqrt(max(d, 0.0)) - t * (5.5 - 0.8 * f32(layer));
            let fine = saturate(1.5 - tt * pix * 3.0);
            let st1 = fvnoise(vec2<f32>(au * 0.9, q * 0.35));
            let st2 = fvnoise(vec2<f32>(au * 2.6 + 7.0, q * 0.9));
            let st3 = fvnoise(vec2<f32>(au * 6.0 + 3.0, q * 2.2)) * fine;
            let strand = 0.5 * st1 + 0.32 * st2 + 0.18 * (st3 + 0.5 * (1.0 - fine));
            // (whole over the lip, breaking up into strands and then into drops the further it has fallen)
            let broken = smoothstep(4.0, 60.0, d) * (1.1 - 0.4 * thick);
            let body = smoothstep(0.2 + 0.3 * broken, 0.55 + 0.3 * broken, strand + 0.25 * (1.0 - smoothstep(0.0, 3.0, d)));
            // (white where it breaks up, lower down, and on the strands' crests)
            let foam = smoothstep(5.0, 36.0, d) * smoothstep(0.5, 0.78, strand) + 0.35 * smoothstep(0.7, 0.9, st3) * smoothstep(1.0, 8.0, d) + 0.5 * (1.0 - smoothstep(0.0, 0.9, d)) * smoothstep(0.4, 0.75, st2);
            let lip = 1.0 - smoothstep(0.0, 1.2, d);
            var wc = mix(blue * mix(0.72, 1.02, lip) * select(0.8, 1.0, layer == 1), vec3<f32>(0.85, 0.88, 0.9) * 0.9, saturate(foam)) * (amb * 1.4 + sunc * 0.75);
            // (lit from under by the lava it falls to)
            let low = 1.0 - smoothstep(0.0, 26.0, drop - d);
            wc = wc + vec3<f32>(0.5, 0.17, 0.04) * 0.22 * low * low * hot;
            var alpha = mix(0.22, select(0.8, 0.9, layer == 1), body) * edge * open;
            // (its front ragged as it first pours; thinning to spray far down)
            alpha = alpha * smoothstep(fall, fall - 6.0 - 4.0 * st1, d + select(0.0, 6.0, fall >= drop)) * (1.0 - 0.45 * smoothstep(40.0, 110.0, d));
            col = mix(col, wc, saturate(alpha) * fade);
            // (where it lands: the water thrown up white, boiling off as steam over the lava; drifting up a little way)
            if (layer == 1) {
                let reached = smoothstep(drop - 2.0, drop, fall);
                let up = drop - d;
                let churn = reached * (1.0 - smoothstep(0.0, select(5.0, 10.0, hot > 0.5) + 5.0 * st2, up)) * (0.45 + 0.55 * fvnoise(vec2<f32>(au * 0.35 + t * 0.4, up * 0.3 - t * 1.6)));
                let mc = vec3<f32>(0.8, 0.83, 0.86) * (amb * 1.6 + sunc * 0.6) + vec3<f32>(0.3, 0.1, 0.03) * 0.15 * hot;
                col = mix(col, mc, saturate(churn * mix(0.6, 0.85, hot) * edge) * fade * open * min(thick + 0.3, 1.0));
            }
        }
    }
    return col;
}
// ==== [eq erupt] ======================================================================================================
// The fissure eruption (strike/eq_erupt.rs gives its words, from word EQE of the table: a head, the vents, the bombs):
// from EQE_ON a curtain of lava fountains lights along the main fault's lake, out from the target both ways at EQE_V,
// down to spatter by EQE_SPATTER, a surge at the aftershock (EQ_AFTER), dead by EQE_DEAD and nothing of it drawn from
// EQE_END. Everything is in the fault's level frame at rest (u along the fault, v across it; `eqe_world`), where the
// lake lies once its halves have parted.
//   The clots (full size, `eqe_clots`): each of a vent's EQE_SLOTS slots throws a clump of one to three blocks or parts
//     of one about once a second (so the fountain answers the eruption's strength at once; its last EQE_GENS throws
//     may be in the air), up at the speed its vent's strength gave as it left (`eqe_vent_p`: the eruption's strength,
//     the vent's own slow pulse; most go about six tenths of the vent's height), a little outward, falling back
//     under EQE_G into the lake; lava as the game's (sixteen texels a block) while hot, crusting over texel by texel
//     as it cools. Opaque, world-aligned, hidden by the land in front.
//   The bombs (`eqe_bomb`): a block each on its own arc onto the land either side, a short glowing wake behind it,
//     hidden by the land as it comes down (so it lands where the land really is), its glow dying on the land there
//     (`eqe_splat`).
//   The soft part (half size at QUALITY FAST, `eqe_soft`): each fountain's incandescent spray as a glow about its
//     axis, worked out along the ray in one step, toned by how much of it the ray crosses (never white); the smoke
//     over the curtain, sampled only where the ray crosses its wall, each height of it as thick as the eruption was
//     when it left the lake (so the surge rises through it and it lifts off and thins once the vents die); the
//     heat's shimmer over the fountains.
//   The light (`eqe_light`): the land and the cliff's face near the curtain lit warm by it, most in the dark.
// Cost: a ray is clipped to the box the fountains stand in before anything else; only the vents along the ray's own
// stretch of the lake are looked at, at most EQE_EVALS of them in full, and a clot is dropped by the height it can be
// at before anything else of it is worked out. The half-size stage also says where a clot comes near a ray (the same
// walk, `eqe_clots`) and which bombs are near (`eqe_bomb_mask`): the join tries them only there, and works out
// nothing of the eruption for the rest of the picture. The light, the glow and the smoke are at half size; a bomb's
// glow on the land is the join's, where that bomb is near. What is left of the cost is mostly those two walks at
// half size: fewer slots (EQE_SLOTS), vents a ray (EQE_EVALS) or bombs (strike/eq_erupt.rs) make it cheaper.
// The dust the fault throws up (shaders/earthquake_dust.wgsl) is taken as half before the fountains and half behind
// them (`eqe_amid`), so they show through it and light it.
const EQE: u32 = 8192u;
const EQE_HEAD: u32 = 16u;
const EQE_VENTS: u32 = 64u;
const EQE_VENT_W: u32 = 6u;
const EQE_BOMBS: u32 = 64u;
const EQE_BOMB_W: u32 = 8u;
// The blocks of the low side that go into the lake (strike/eq_erupt.rs's `eqe_calve_words`): four words each (its
// middle along the lake, half its length, when it begins to go, when its last piece gives way; none: zeros).
const EQE_CALVE: u32 = 9104u;
const EQE_CALVES: u32 = 4u;
const EQE_CALVE_W: u32 = 4u;
const EQE_CALVE_LOW: f32 = 0.15;
const EQE_CALVE_PRE: f32 = 0.5;
const EQE_CALVE_IN: f32 = 1.5;
const EQE_CALVE_UNDER: f32 = 2.3;
const EQE_CALVE_FADE: f32 = 0.7;
const EQE_CALVE_EDGE: f32 = 5.0;
const EQE_ON: f32 = 18.9;
const EQE_V: f32 = 60.0;
const EQE_FULL: f32 = 22.0;
const EQE_SPATTER: f32 = 24.0;
const EQE_LOW: f32 = 0.14;
const EQ_AFTER: f32 = 25.5;
const EQE_SURGE: f32 = 0.7;
const EQE_SURGE_UP: f32 = 0.4;
const EQE_SURGE_HOLD: f32 = 1.1;
const EQE_SURGE_DOWN: f32 = 1.9;
const EQE_DIE: f32 = 27.6;
const EQE_DEAD: f32 = 28.8;
const EQE_END: f32 = 30.5;
const EQE_G: f32 = 45.0;
const EQE_BOMB_G: f32 = 26.0;
const EQE_SPLAT: f32 = 1.2;          // how long a bomb's glow takes to die on the land
const EQE_SLOTS: u32 = 9u;          // a vent's slots: each throws every EQE_P seconds
const EQE_GENS: u32 = 4u;            // and its last four throws may still be in the air
const EQE_P: f32 = 1.1;
const EQE_Q: f32 = 0.75;              // the step the strength a clot left by is kept to, seconds
const EQE_EVALS: u32 = 3u;           // vents a ray looks at in full, at most
const EQE_RISE: f32 = 19.0;          // the smoke's rise, blocks a second
const EQE_STEPS: u32 = 5u;          // the smoke's samples a ray at half size (twice as many at full size)

struct EqeCtx {
    on: bool,
    t: f32,
    O: vec3<f32>,
    fdir: vec2<f32>,
    perp: vec2<f32>,
    shift: vec2<f32>,
    n: u32,
    nb: u32,
    v: vec2<f32>,       // the lowest and the highest v of any vent
    u: vec2<f32>,       // and u
    y: vec2<f32>,       // the lowest and the highest base
    hmax: f32,
    ro: vec3<f32>,      // the eye in the fault's frame (u, the height over the target's land, v)
    fade: f32,          // everything's fade at the end
    seed: u32,
}
// How hard the fissure erupts at t, 0 to 1 (strike/eq_erupt.rs's `eqe_env`).
fn eqe_env(t: f32) -> f32 {
    if (t < EQE_ON || t >= EQE_DEAD) {
        return 0.0;
    }
    let base = mix(1.0, EQE_LOW, smoothstep(EQE_FULL, EQE_SPATTER, t));
    let s = smoothstep(EQ_AFTER, EQ_AFTER + EQE_SURGE_UP, t) * (1.0 - smoothstep(EQ_AFTER + EQE_SURGE_HOLD, EQ_AFTER + EQE_SURGE_DOWN, t));
    return mix(base, EQE_SURGE, s) * (1.0 - smoothstep(EQE_DIE, EQE_DEAD, t));
}
// Everything left of it fading out just before EQE_END (by then only thin smoke and dying glow are left to fade).
fn eqe_out(t: f32) -> f32 {
    return 1.0 - smoothstep(EQE_END - 0.6, EQE_END - 0.05, t);
}
fn eqe_ctx(v: EqView) -> EqeCtx {
    var x: EqeCtx;
    x.on = false;
    x.t = v.t;
    if (v.t < EQE_ON || v.t >= EQE_END || eq_w(EQE) < 0.5) {
        return x;
    }
    let c = eq_cfg();
    x.n = min(u32(eq_w(EQE + 1u) + 0.5), EQE_VENTS);
    if (x.n < 2u) {
        return x;
    }
    x.on = true;
    x.nb = min(u32(eq_w(EQE + 2u) + 0.5), EQE_BOMBS);
    x.O = v.O;
    x.fdir = c.fdir;
    x.perp = vec2<f32>(-c.fdir.y, c.fdir.x);
    x.shift = c.shift;
    x.v = vec2<f32>(eq_w(EQE + 3u), eq_w(EQE + 4u));
    x.y = select(vec2<f32>(eq_w(EQE + 5u), eq_w(EQE + 6u)), vec2<f32>(0.0), EQD_STILL_LAND);
    x.hmax = eq_w(EQE + 7u);
    x.u = vec2<f32>(eq_w(EQE + 8u), eq_w(EQE + 9u));
    x.ro = vec3<f32>(dot(-v.O.xz, x.fdir) - x.shift.x, -v.O.y, dot(-v.O.xz, x.perp) - x.shift.y);
    x.fade = eqe_out(v.t);
    x.seed = c.seed;
    return x;
}
// A direction in the fault's frame; a frame point from the eye, in the world's axes.
fn eqe_dir(x: EqeCtx, rd: vec3<f32>) -> vec3<f32> {
    return vec3<f32>(dot(rd.xz, x.fdir), rd.y, dot(rd.xz, x.perp));
}
fn eqe_world(x: EqeCtx, f: vec3<f32>) -> vec3<f32> {
    let p = x.fdir * (f.x + x.shift.x) + x.perp * (f.z + x.shift.y);
    return x.O + vec3<f32>(p.x, f.y, p.y);
}
// A vent's base over the target's land (the preview's still land: on it).
fn eqe_base(b: u32) -> f32 {
    return select(eq_w(b + 2u), 0.0, EQD_STILL_LAND);
}
// The stretch of a ray inside a box (x: where it enters, y: where it leaves; none when y <= x).
fn eqe_box(ro: vec3<f32>, rd: vec3<f32>, lo: vec3<f32>, hi: vec3<f32>) -> vec2<f32> {
    let inv = 1.0 / select(rd, vec3<f32>(1.0e-6), abs(rd) < vec3<f32>(1.0e-6));
    let a = (lo - ro) * inv;
    let b = (hi - ro) * inv;
    let tn = min(a, b);
    let tf = max(a, b);
    return vec2<f32>(max(max(tn.x, tn.y), max(tn.z, 0.0)), min(tf.x, min(tf.y, tf.z)));
}
// The vents along the stretch of the lake a ray crosses between ta and tb: the first and the last of them.
fn eqe_span(x: EqeCtx, rf: vec3<f32>, ta: f32, tb: f32) -> vec2<i32> {
    let k = f32(x.n - 1u) / max(x.u.y - x.u.x, 1.0);
    let ua = (x.ro.x + rf.x * ta - x.u.x) * k;
    let ub = (x.ro.x + rf.x * tb - x.u.x) * k;
    let last = i32(x.n) - 1;
    return vec2<i32>(clamp(i32(floor(min(ua, ub))) - 3, 0, last), clamp(i32(ceil(max(ua, ub))) + 3, 0, last));
}
// When the curtain reaches vent word block b.
fn eqe_ton(b: u32) -> f32 {
    return EQE_ON + abs(eq_w(b + 5u)) / EQE_V;
}
// The block of the low side that goes into the lake before the vent at u along it (strike/eq_erupt.rs's
// `eqe_calve_words`): how much the vent is its (1 before it, less past its ends; 0: none), when it begins to go, when
// its last piece gives way.
fn eqe_calve(u: f32) -> vec3<f32> {
    var r = vec3<f32>(0.0);
    for (var k = 0u; k < EQE_CALVES; k = k + 1u) {
        let b = EQE_CALVE + k * EQE_CALVE_W;
        let half = eq_w(b + 1u);
        let w = 1.0 - smoothstep(half, half + EQE_CALVE_EDGE, abs(u - eq_w(b)));
        if (half > 0.0 && w > r.x) {
            r = vec3<f32>(w, eq_w(b + 2u), eq_w(b + 3u));
        }
    }
    return r;
}
// How hard a vent throws at t where a block goes into the lake before it (`cv`: `eqe_calve`): the eruption's strength
// held down while the block gives way, so it is seen going, then a burst as it goes under, as strong as the
// aftershock's surge and dying with it (strike/eq_erupt.rs's `eqe_calve_p`).
fn eqe_calve_p(env: f32, t: f32, cv: vec3<f32>) -> f32 {
    if (cv.x <= 0.0 || cv.z <= 0.0) {
        return env;
    }
    let lull = smoothstep(cv.y - EQE_CALVE_PRE, cv.y, t) * (1.0 - smoothstep(cv.y + EQE_CALVE_IN - 0.2, cv.y + EQE_CALVE_IN + 0.1, t));
    let burst = smoothstep(cv.y + EQE_CALVE_IN - 0.1, cv.y + EQE_CALVE_IN + 0.15, t) * (1.0 - smoothstep(cv.z + EQE_CALVE_UNDER, cv.z + EQE_CALVE_UNDER + EQE_CALVE_FADE, t));
    let cap = EQE_SURGE * (1.0 - smoothstep(EQ_AFTER + EQE_SURGE_HOLD, EQ_AFTER + EQE_SURGE_DOWN, t));
    return max(env * (1.0 - (1.0 - EQE_CALVE_LOW) * cv.x * lull), cv.x * burst * cap);
}
// A vent's own hash, and how hard it throws at te (0 to 1): the eruption's strength then (`env`; where a block goes
// into the lake before it, `eqe_calve_p`) once the curtain has reached it, times its own slow pulse (two swells of its
// own, never in step with the next vent's).
fn eqe_vent_h(x: EqeCtx, i: i32) -> u32 {
    return pcg(x.seed ^ (u32(i) * 0x9e3779b9u + 0x51u));
}
fn eqe_vent_p(env: f32, te: f32, ton: f32, hv: u32, cv: vec3<f32>) -> f32 {
    let e = eqe_calve_p(env, te, cv) * smoothstep(0.0, 0.35, te - ton);
    if (e <= 0.0) {
        return 0.0;
    }
    let p1 = f32(hv & 255u) * (6.2831853 / 255.0);
    let p2 = f32((hv >> 8u) & 255u) * (6.2831853 / 255.0);
    let w1 = 0.9 + f32((hv >> 16u) & 255u) * (1.0 / 255.0);
    let w2 = 2.3 + f32(hv >> 24u) * (1.8 / 255.0);
    return e * (0.82 + 0.11 * sin(te * w1 + p1) + 0.07 * sin(te * w2 + p2));
}
// Lava by how hot it is (1 as it leaves the vent, 0 cold): white-yellow, orange, red, a dull ember.
fn eqe_hot(k: f32) -> vec3<f32> {
    let a = vec3<f32>(0.36, 0.045, 0.01);
    let b = vec3<f32>(0.9, 0.17, 0.02);
    let c = vec3<f32>(1.2, 0.42, 0.045);
    let d = vec3<f32>(1.35, 0.68, 0.11);
    return mix(mix(a, b, smoothstep(0.0, 0.35, k)), mix(c, d, smoothstep(0.65, 1.0, k)), smoothstep(0.3, 0.7, k));
}
// As far from its axis as any clot of a vent that throws H high gets (the widest of them land so; a clump's own reach
// in it), and as far as any gets at height y over its base or higher: the fountain narrows upward.
fn eqe_reach(H: f32) -> f32 {
    return 3.1 + 1.9 * sqrt(2.0 * H / EQE_G);
}
fn eqe_reach_at(R: f32, H: f32, y: f32) -> f32 {
    return mix(R, 5.3, saturate(y / (0.7 * H)));
}
// A block of it at the eye: what a ray hits.
struct EqeHit {
    t: f32,             // along the ray; under 0: none
    n: vec3<f32>,       // the face
    lp: vec3<f32>,      // where on the block, from its middle
    hs: f32,            // half its size
    heat: f32,          // how hot it still is, 1 to 0
    h: u32,             // its own hash
}
// A ray from the eye against the block of half size hs with its middle at C: where it enters (under 0: it misses, or
// the eye is in it) and the face it enters by.
fn eqe_cube(C: vec3<f32>, rd: vec3<f32>, inv: vec3<f32>, hs: f32) -> vec4<f32> {
    let m = inv * C;
    let k = abs(inv) * hs;
    let t1 = m - k;
    let t2 = m + k;
    let tn = max(max(t1.x, t1.y), t1.z);
    let tf = min(min(t2.x, t2.y), t2.z);
    if (tn > tf || tn <= 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, -1.0);
    }
    return vec4<f32>(-sign(rd) * step(t1.yzx, t1.xyz) * step(t1.zxy, t1.xyz), tn);
}
// A hit block's colour: the game's lava while it is hot (sixteen texels a block, lighter veins), a dark crust taking
// it texel by texel as it cools, lit as the world's blocks are by the face; `fine`: how much of the texels shows (none
// far off, where they would only shimmer).
fn eqe_shade(hit: EqeHit, rd: vec3<f32>, fine: f32) -> vec4<f32> {
    let n = hit.n;
    let q = hit.lp + vec3<f32>(hit.hs);
    let uv = select(select(q.xy, q.xz, abs(n.y) > 0.5), q.zy, abs(n.x) > 0.5);
    let tx = floor(uv * 16.0);
    let fseed = f32(hit.h & 4095u) + 7.0 * (n.x + 2.0 * n.y + 3.0 * n.z);
    let r1 = fh21(tx + vec2<f32>(fseed, 3.0));
    let r2 = fh21(floor(tx * 0.25) + vec2<f32>(11.0, fseed));
    let vein = mix(0.5, 0.62 * r1 + 0.38 * r2, fine);
    let heat = hit.heat;
    // (the crust: none while it is hot, most of it once it is cold, the texels going in their own order)
    let crust = 0.92 * (1.0 - smoothstep(0.08, 0.6, heat));
    let dark = select(0.0, 1.0, mix(0.5, 0.7 * r1 + 0.3 * r2, max(fine, 0.35)) < crust);
    let hot = eqe_hot(saturate(heat * (0.78 + 0.5 * vein))) * (0.8 + 0.45 * vein);
    // (the crust lit as the world: the sky and the sun by the face, and the fountain's own light from under)
    let sy = frame.sun.y;
    let sunc = mix(vec3<f32>(1.0, 0.5, 0.25), vec3<f32>(1.0, 0.95, 0.86), smoothstep(0.0, 0.45, sy)) * smoothstep(-0.06, 0.12, sy);
    let amb = srgb_to_linear(frame.sky_color.rgb) * 0.45 + vec3<f32>(0.02);
    let face = select(select(0.8, 0.6, abs(n.x) > 0.5), select(0.5, 1.0, n.y > 0.0), abs(n.y) > 0.5);
    let rock = vec3<f32>(0.085, 0.07, 0.072) * (0.75 + 0.5 * r2) * (face * (amb + sunc * max(dot(n, normalize(frame.sun.xyz)), 0.0) * 0.9) + vec3<f32>(1.0, 0.34, 0.06) * (0.25 + 0.75 * max(-n.y, 0.0)) * 0.9);
    // (in w how much it glows: what glows shows through the dust far better than what is only lit)
    return vec4<f32>(mix(hot, rock + eqe_hot(0.0) * 0.5 * smoothstep(0.0, 0.3, heat), dark), (1.0 - dark) * smoothstep(0.05, 0.45, heat));
}
// The clots of the vents a ray passes, the nearest it hits before `tmax`. With `wide` 0 or more it only says whether
// any clot comes within the width of the pixels the ray stands for (`wide` a block off; t = 1 then): the half-size
// stage's word to the join, which walks the same vents in the same order.
fn eqe_clots(x: EqeCtx, rd: vec3<f32>, tmax: f32, wide: f32) -> EqeHit {
    var hit: EqeHit;
    hit.t = -1.0;
    let flag = wide >= 0.0;
    let rf = eqe_dir(x, rd);
    let tb = eqe_box(x.ro, rf, vec3<f32>(x.u.x - 8.0, x.y.x - 0.8, x.v.x - 8.0), vec3<f32>(x.u.y + 8.0, x.y.y + x.hmax + 2.0, x.v.y + 8.0));
    if (min(tb.y, tmax) <= tb.x) {
        return hit;
    }
    var best = tmax;
    let span = eqe_span(x, rf, tb.x, min(tb.y, tmax));
    let cnt = span.y - span.x + 1;
    let hd2 = max(rf.x * rf.x + rf.z * rf.z, 1.0e-8);
    let inv = 1.0 / select(rd, vec3<f32>(1.0e-6), abs(rd) < vec3<f32>(1.0e-6));
    // (the eruption's strength each EQE_Q seconds back as far as a clot can still be in the air: a clot keeps the
    // strength of the moment it left by)
    let tq = floor(x.t / EQE_Q);
    var envq: array<f32, 6>;
    for (var j = 0; j < 6; j = j + 1) {
        envq[j] = eqe_env((tq - f32(j)) * EQE_Q);
    }
    // (every slot throws each EQE_P seconds, each on its own beat: how far into its beat the newest throw is)
    let beat = x.t / EQE_P;
    let rmax = eqe_reach(x.hmax);
    var evals = 0u;
    // (the vents in the order the ray passes them)
    for (var q = 0; q < i32(EQE_VENTS); q = q + 1) {
        if (q >= cnt || evals >= EQE_EVALS) {
            break;
        }
        let i = select(span.y - q, span.x + q, rf.x >= 0.0);
        let b = EQE + EQE_HEAD + u32(i) * EQE_VENT_W;
        let du = eq_w(b) - x.ro.x;
        let dv = eq_w(b + 1u) - x.ro.z;
        let tca = (du * rf.x + dv * rf.z) / hd2;
        let pad = select(0.0, 1.0 + max(tca, 0.0) * wide, flag);
        let d2 = du * du + dv * dv - tca * tca * hd2;
        if (d2 > (rmax + pad) * (rmax + pad)) {
            continue;
        }
        let ton = eqe_ton(b);
        if (x.t <= ton) {
            continue;
        }
        let H = eq_w(b + 3u);
        let R = eqe_reach(H) + pad;
        if (d2 > R * R) {
            continue;
        }
        let hc = sqrt((R * R - d2) / hd2);
        let ta = max(tca - hc, 0.0);
        let te1 = min(tca + hc, best);
        if (te1 <= ta) {
            continue;
        }
        let base = eqe_base(b);
        let ya = x.ro.y + rf.y * ta - base;
        let yb = x.ro.y + rf.y * te1 - base;
        // (the heights over its base the ray passes it at, and a clump's reach; the fountain is narrower higher up)
        let ylo = min(ya, yb) - 1.6 - pad;
        let yhi = max(ya, yb) + 1.6 + pad;
        let Rh = eqe_reach_at(R - pad, H, ylo) + pad;
        if (yhi < -0.8 || ylo > H + 1.0 || d2 > Rh * Rh) {
            continue;
        }
        evals = evals + 1u;
        let Bw = eqe_world(x, vec3<f32>(eq_w(b), base, eq_w(b + 1u)));
        let hv = eqe_vent_h(x, i);
        // (the root of how hard it threw at each of those moments)
        var sq: array<f32, 6>;
        let cv = eqe_calve(eq_w(b));
        for (var j = 0; j < 6; j = j + 1) {
            sq[j] = sqrt(eqe_vent_p(envq[j], (tq - f32(j)) * EQE_Q, ton, hv, cv));
        }
        let Vm = sqrt(2.0 * EQE_G * H);
        let vph = f32(hv & 1023u) * (1.0 / 1023.0);
        for (var k = 0u; k < EQE_SLOTS * EQE_GENS; k = k + 1u) {
            // (the slot's beat and how high it throws of its vent's most, and which of its last throws this is: by the
            // height it can be at now, at its fastest and its slowest, it is dropped before anything else of it is
            // worked out)
            let slot = f32(k / EQE_GENS);
            let cq = beat - fract(slot * 0.6180340 + vph);
            let cy = floor(cq) - f32(k % EQE_GENS);
            let a = (cq - cy) * EQE_P;
            let rS = sq[u32(clamp(tq - floor((x.t - a) / EQE_Q), 0.0, 5.0))];
            let r0 = fract(slot * 0.7548777 + 3.0 * vph);
            let f = 0.7 + 0.3 * r0 * (1.35 - 0.35 * r0);
            let Vf = Vm * f * rS;
            let fall = 0.5 * EQE_G * a * a;
            if (rS < 0.06 || Vf * a - fall < ylo || 0.9 * Vf * a - fall > yhi) {
                continue;
            }
            // (this throw of it)
            let hk = pcg(hv + (k / EQE_GENS) * 0x85ebca6bu);
            let hc2 = pcg(hk ^ (u32(i32(cy)) * 0xc2b2ae35u));
            let V = Vf * (0.9 + 0.1 * f32(hc2 & 255u) * (1.0 / 255.0));
            if (a * EQE_G >= 2.0 * V || f32((hc2 >> 8u) & 255u) > 255.0 * (0.3 + 0.7 * rS * rS)) {
                continue;
            }
            // (from within a block of the vent's middle, outward: the low ones wide, the tall jet near upright)
            let dir = vec2<f32>(f32((hc2 >> 16u) & 255u), f32(hc2 >> 24u)) * (2.0 / 255.0) - 1.0;
            let lat = dir * (2.0 - 1.5 * f);
            let C = Bw + vec3<f32>(dir.x * 0.6 + lat.x * a, V * a - fall, dir.y * 0.6 + lat.y * a);
            // (a clump of one to three blocks or parts of one, side by side)
            let big = hk & 3u;
            let hs = select(select(0.25, 0.375, big == 2u), 0.5, big < 2u);
            let cn = 1u + ((hk >> 2u) & 3u) % 3u;
            let rb = hs * select(1.75, 3.8, cn > 1u);
            let tc = dot(C, rd);
            let rr = rb + pad;
            if (dot(C, C) - tc * tc > rr * rr || tc - rr > best || tc + rr < 0.0) {
                continue;
            }
            if (flag) {
                hit.t = 1.0;
                return hit;
            }
            for (var m = 0u; m < cn; m = m + 1u) {
                // (the second beside the first, the third over or under it)
                let ax = (hk >> (4u + 2u * m)) & 3u;
                let sg = 2.0 * hs * select(-1.0, 1.0, ((hk >> (8u + m)) & 1u) == 0u);
                let off = select(vec3<f32>(0.0), select(select(vec3<f32>(sg, 0.0, 0.0), vec3<f32>(0.0, 0.0, sg), (ax & 1u) == 1u), vec3<f32>(0.0, sg, 0.0), m == 2u), m > 0u);
                let h4 = eqe_cube(C + off, rd, inv, hs);
                if (h4.w <= 0.0 || h4.w >= best) {
                    continue;
                }
                best = h4.w;
                hit.t = h4.w;
                hit.n = h4.xyz;
                hit.lp = rd * h4.w - C - off;
                hit.hs = hs;
                // (cooling from the moment it leaves: the big ones slower)
                let cool = 1.0 - saturate(a / ((1.8 + 4.5 * hs) * (0.75 + 0.5 * f32((hk >> 12u) & 255u) * (1.0 / 255.0))));
                hit.heat = cool * sqrt(cool);
                hit.h = hc2 + m;
            }
        }
    }
    return hit;
}
// Where bomb word block b is at s seconds after it was thrown, in the frame.
fn eqe_bomb_at(b: u32, s: f32) -> vec3<f32> {
    let y0 = select(eq_w(b + 3u), 1.0, EQD_STILL_LAND);
    return vec3<f32>(eq_w(b + 1u) + eq_w(b + 4u) * s, y0 + eq_w(b + 6u) * s - 0.5 * EQE_BOMB_G * s * s, eq_w(b + 2u) + eq_w(b + 5u) * s);
}
// How long bomb b is drawn: its flight and a while more, for land that lies lower than its plate's level.
fn eqe_bomb_live(b: u32) -> f32 {
    return eq_w(b + 7u) + 0.7;
}
// Whether a ray comes anywhere near where the bombs fly: over the lake and the land some way either side of it.
fn eqe_bombs_near(x: EqeCtx, rd: vec3<f32>) -> bool {
    if (x.nb == 0u || x.t > EQ_AFTER + 6.0) {
        return false;
    }
    let tb = eqe_box(x.ro, eqe_dir(x, rd), vec3<f32>(x.u.x - 45.0, x.y.x - 4.0, x.v.x - 85.0), vec3<f32>(x.u.y + 45.0, x.y.y + 175.0, x.v.y + 85.0));
    return tb.y > tb.x;
}
// The bombs near a ray (the pixels it stands for `spread` wide a block off): 0 none, one bomb's number and one, or 100
// for more than one. The half-size stage's, for the join.
fn eqe_bomb_mask(x: EqeCtx, rd: vec3<f32>, spread: f32) -> f32 {
    var m = 0.0;
    if (!eqe_bombs_near(x, rd)) {
        return m;
    }
    let rf = eqe_dir(x, rd);
    for (var j = 0u; j < EQE_BOMBS; j = j + 1u) {
        if (j >= x.nb) {
            break;
        }
        let b = EQE + EQE_HEAD + EQE_VENTS * EQE_VENT_W + j * EQE_BOMB_W;
        let s = x.t - eq_w(b);
        // (they are in the order they are thrown: none after this one is in the air yet)
        if (s <= 0.0) {
            break;
        }
        let fly = eq_w(b + 7u);
        if (s > fly + 0.7 + EQE_SPLAT) {
            continue;
        }
        // (round it and its wake, as long as it is fast)
        let M = eqe_bomb_at(b, max(s - 0.15, 0.0)) - x.ro;
        let tc = dot(M, rf);
        let r = 2.4 + 0.17 * (length(vec2<f32>(eq_w(b + 4u), eq_w(b + 5u))) + abs(eq_w(b + 6u) - EQE_BOMB_G * s)) + max(tc, 0.0) * spread;
        var near = s <= fly + 0.7 && tc > -r && dot(M, M) - tc * tc < r * r;
        // (and along the last of its path, where its glow lies on the land once it is down)
        if (!near && s > fly - 0.3) {
            let A = eqe_bomb_at(b, fly - 1.0) - x.ro;
            let u = eqe_bomb_at(b, fly + 0.7) - x.ro - A;
            let bb = dot(u, rf);
            let k = saturate((bb * dot(rf, A) - dot(u, A)) / max(dot(u, u) - bb * bb, 1.0e-4));
            let Q = A + u * k;
            let tq = dot(Q, rf);
            let rq = 2.8 + max(tq, 0.0) * spread;
            near = tq > -rq && dot(Q, Q) - tq * tq < rq * rq;
        }
        if (!near) {
            continue;
        }
        if (m > 0.0) {
            return 100.0;
        }
        m = f32(j + 1u);
    }
    return m;
}
// Bomb j over the picture: its block (the nearest hit kept in `hit`) and its wake's glow (returned, to add).
fn eqe_bomb(x: EqeCtx, j: u32, rd: vec3<f32>, inv: vec3<f32>, tmax: f32, hit: ptr<function, EqeHit>) -> vec3<f32> {
    let b = EQE + EQE_HEAD + EQE_VENTS * EQE_VENT_W + j * EQE_BOMB_W;
    let s = x.t - eq_w(b);
    if (s <= 0.0 || s > eqe_bomb_live(b)) {
        return vec3<f32>(0.0);
    }
    let C = eqe_world(x, eqe_bomb_at(b, s));
    let hs = 0.5 + 0.125 * f32(j & 1u);
    let best = select(tmax, (*hit).t, (*hit).t > 0.0);
    let h4 = eqe_cube(C, rd, inv, hs);
    if (h4.w > 0.0 && h4.w < best) {
        (*hit).t = h4.w;
        (*hit).n = h4.xyz;
        (*hit).lp = rd * h4.w - C;
        (*hit).hs = hs;
        // (a big block: hot all its flight, a crust starting on it as it comes down)
        (*hit).heat = 1.0 - 0.62 * smoothstep(0.3, 1.0, s / max(eq_w(b + 7u), 0.5));
        (*hit).h = pcg(j + 77u);
    }
    // (its wake: the air it has just come through, glowing, a quarter second long and thinning back along it)
    let B = eqe_world(x, eqe_bomb_at(b, max(s - 0.3, 0.0)));
    let u = B - C;
    let a = max(dot(u, u), 1.0e-4);
    let bb = dot(u, rd);
    let k = saturate((bb * dot(rd, C) - dot(u, C)) / max(a - bb * bb, 1.0e-4));
    let Q = C + u * k;
    let tc = dot(Q, rd);
    if (tc <= 0.0 || tc > tmax) {
        return vec3<f32>(0.0);
    }
    let w = 0.4 + 0.5 * k;
    let glow = exp(-(dot(Q, Q) - tc * tc) / (w * w)) * (1.0 - k) * (1.0 - k);
    return vec3<f32>(1.0, 0.42, 0.09) * glow * 0.8;
}
// Everything solid of the eruption over the picture `col0`: the clots (where `clots` says a ray of this pixel may meet
// one) and the bombs, each with its glow on the land where it came down (`mask`: what the half-size stage found near
// this pixel, `eqe_bomb_mask`; 100: every bomb is tried), seen through `thru` of the dust (they stand in the middle
// of it).
fn eqe_solid(col0: vec3<f32>, x: EqeCtx, v: EqView, rd: vec3<f32>, tmax: f32, clots: bool, mask: f32, thru: f32) -> vec3<f32> {
    var hit: EqeHit;
    hit.t = -1.0;
    if (clots) {
        hit = eqe_clots(x, rd, tmax, -1.0);
    }
    var glow = vec3<f32>(0.0);
    var down = 0.0;
    if (mask > 0.5) {
        let inv = 1.0 / select(rd, vec3<f32>(1.0e-6), abs(rd) < vec3<f32>(1.0e-6));
        // (the land under the pixel, on eighths of a block, in the frame: where a bomb's glow lies)
        let cam = frame.camera_position.xyz;
        let p = (floor((v.rel + cam) * 8.0) + 0.5) * 0.125 - cam - x.O;
        let pf = vec3<f32>(dot(p.xz, x.fdir) - x.shift.x, p.y, dot(p.xz, x.perp) - x.shift.y);
        if (mask > 99.5) {
            if (eqe_bombs_near(x, rd)) {
                for (var j = 0u; j < EQE_BOMBS; j = j + 1u) {
                    if (j >= x.nb) {
                        break;
                    }
                    glow = glow + eqe_bomb(x, j, rd, inv, tmax, &hit);
                    down = down + eqe_splat(j, x.t, pf);
                }
            }
        } else {
            let j = u32(mask + 0.5) - 1u;
            glow = glow + eqe_bomb(x, j, rd, inv, tmax, &hit);
            down = eqe_splat(j, x.t, pf);
        }
        down = select(down, 0.0, v.sky);
    }
    // (a bomb's glow on the land lies under all the dust)
    var col = col0 + eqe_hot(saturate(down) * 0.8) * (min(down, 1.0) * 1.2 * x.fade * thru * thru);
    if (hit.t > 0.0) {
        let px_a = frame.view_params.w / frame.resolution.y;
        let fine = saturate(1.6 - hit.t * px_a * 16.0 * 1.4);
        let c4 = eqe_shade(hit, rd, fine);
        // (the game's fog over it)
        let rdist = max(frame.view_params.z, 64.0);
        let c = mix(c4.rgb, srgb_to_linear(frame.fog_color.rgb), smoothstep(0.55 * rdist, 1.05 * rdist, hit.t) * 0.85);
        col = mix(col, c, x.fade * mix(thru, saturate(thru * 5.0), c4.w));
    }
    return col + glow * (x.fade * saturate(thru * 5.0));
}
// The curtain's light on the land and the cliff under the pixel, whose colour is `col`: what it adds. Warm, falling off
// with the distance from the glowing band over the lake's line, as bright along the lake as the fountains there stand.
// (Not by the way each face looks: a face's slope taken from the depth beside the pixel is noise far off.)
fn eqe_light(col: vec3<f32>, x: EqeCtx, v: EqView) -> vec3<f32> {
    if (v.sky) {
        return vec3<f32>(0.0);
    }
    let p = v.rel - x.O;
    let pf = vec3<f32>(dot(p.xz, x.fdir) - x.shift.x, p.y, dot(p.xz, x.perp) - x.shift.y);
    if (pf.z < x.v.x - 110.0 || pf.z > x.v.y + 110.0 || pf.x < x.u.x - 60.0 || pf.x > x.u.y + 60.0 || pf.y < x.y.x - 8.0 || pf.y > x.y.y + 150.0) {
        return vec3<f32>(0.0);
    }
    // (the lake's line and the fountains there)
    let k = f32(x.n - 1u) / max(x.u.y - x.u.x, 1.0);
    let fi = clamp((pf.x - x.u.x) * k, 0.0, f32(x.n) - 1.001);
    let b = EQE + EQE_HEAD + u32(fi) * EQE_VENT_W;
    let mid = mix(eq_w(b + 4u), eq_w(b + EQE_VENT_W + 4u), fract(fi));
    let ton = eqe_ton(b);
    let hh = eq_w(b + 3u);
    let base = x.y.x;
    // (what is thrown now and what is still in the air; wavering a little along the lake)
    let s = 0.5 * (eqe_env(x.t) * smoothstep(0.0, 0.7, x.t - ton) + eqe_env(x.t - 1.3) * smoothstep(0.0, 0.7, x.t - 1.3 - ton));
    let ends = 1.0 - smoothstep(0.0, 40.0, max(x.u.x - pf.x, pf.x - x.u.y));
    let amt = s * ends * (0.9 + 0.1 * sin(pf.x * 0.21 + x.t * 2.3) * sin(pf.x * 0.073 - x.t * 1.1));
    if (amt <= 0.003) {
        return vec3<f32>(0.0);
    }
    // (the nearest of the glowing band over the lake's line to this point)
    let yl = clamp(pf.y, base + 1.0, base + 3.0 + 0.6 * hh * sqrt(s));
    let to = vec3<f32>(0.0, yl - pf.y, mid - pf.z);
    let d = length(to);
    let e = min(amt * 14.0 / pow(1.0 + d * (1.0 / 14.0), 1.5), 4.5);
    if (e < 0.004) {
        return vec3<f32>(0.0);
    }
    // (what it is lit: the picture's own hue there, lifted)
    let hue = col / max(max(col.x, max(col.y, col.z)), 0.03);
    let alb = mix(vec3<f32>(0.3), hue * 0.5, 0.65);
    // (strongest in the dark: by day the sun has most of the say)
    return vec3<f32>(1.0, 0.36, 0.07) * alb * (e * (0.62 - 0.3 * v.day) * x.fade);
}
// Smoke's lumps: value noise with one hash a lattice point, 0 to 1.
fn eqe_h3(i: vec3<i32>) -> f32 {
    return f32(pcg((bitcast<u32>(i.x) * 0x8da6b343u) ^ (bitcast<u32>(i.y) * 0xd8163841u) ^ (bitcast<u32>(i.z) * 0xcb1ab31fu)) >> 8u) * (1.0 / 16777216.0);
}
fn eqe_n3(p: vec3<f32>) -> f32 {
    let fl = floor(p);
    let i = vec3<i32>(fl);
    let f = p - fl;
    let u = f * f * (3.0 - 2.0 * f);
    let a = mix(eqe_h3(i), eqe_h3(i + vec3<i32>(1, 0, 0)), u.x);
    let b = mix(eqe_h3(i + vec3<i32>(0, 1, 0)), eqe_h3(i + vec3<i32>(1, 1, 0)), u.x);
    let c = mix(eqe_h3(i + vec3<i32>(0, 0, 1)), eqe_h3(i + vec3<i32>(1, 0, 1)), u.x);
    let d = mix(eqe_h3(i + vec3<i32>(0, 1, 1)), eqe_h3(i + vec3<i32>(1, 1, 1)), u.x);
    return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}
// The soft part along a ray: the smoke as premultiplied colour and transmittance (c), the fountains' glow behind it,
// their light on the dust before them, and the heat's shimmer over the picture there (e.x).
struct EqeSoft {
    c: vec4<f32>,
    e: vec3<f32>,
    halo: vec3<f32>,    // the fountains' light on the dust before them
    glow: vec3<f32>,    // the fountains' own glow, behind the smoke
}
fn eqe_soft(x: EqeCtx, v: EqView, rd: vec3<f32>, tmax: f32, jit: f32, steps: u32) -> EqeSoft {
    var o: EqeSoft;
    o.c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    o.e = vec3<f32>(0.0);
    o.halo = vec3<f32>(0.0);
    o.glow = vec3<f32>(0.0);
    let t = x.t;
    let rf = eqe_dir(x, rd);
    let hd2 = max(rf.x * rf.x + rf.z * rf.z, 1.0e-8);
    let hd = sqrt(hd2);
    let kk = f32(x.n - 1u) / max(x.u.y - x.u.x, 1.0);
    // ---- the fountains' glow: each a column of spray about its axis, widening as it climbs, white-yellow at its foot
    var glow = vec2<f32>(0.0);
    var halo = 0.0;
    let tb = eqe_box(x.ro, rf, vec3<f32>(x.u.x - 11.0, x.y.x - 6.0, x.v.x - 11.0), vec3<f32>(x.u.y + 11.0, x.y.y + x.hmax * 1.5 + 8.0, x.v.y + 11.0));
    if (min(tb.y, tmax + 16.0) > tb.x) {
        let span = eqe_span(x, rf, tb.x, min(tb.y, tmax + 16.0));
        let cnt = span.y - span.x + 1;
        let env = eqe_env(t - 0.35);
        for (var q = 0; q < i32(EQE_VENTS); q = q + 1) {
            if (q >= cnt) {
                break;
            }
            let i = span.x + q;
            let b = EQE + EQE_HEAD + u32(i) * EQE_VENT_W;
            let du = eq_w(b) - x.ro.x;
            let dv = eq_w(b + 1u) - x.ro.z;
            var tca = (du * rf.x + dv * rf.z) / hd2;
            let d2 = max(du * du + dv * dv - tca * tca * hd2, 0.0);
            if (d2 > 110.0) {
                continue;
            }
            let ton = eqe_ton(b);
            if (t <= ton) {
                continue;
            }
            let H = eq_w(b + 3u);
            if (tca - 16.0 > tmax) {
                continue;
            }
            let hv = eqe_vent_h(x, i);
            // (as high as what it threw a little while ago stands)
            let s = eqe_vent_p(env, t - 0.35, ton, hv, eqe_calve(eq_w(b)));
            let Hc = H * s;
            if (Hc < 0.4) {
                continue;
            }
            let base = eqe_base(b);
            // (a ray down its axis: where it crosses the fountain's lower part)
            if (hd < 0.12) {
                tca = (base + 0.3 * Hc - x.ro.y) / select(rf.y, 1.0e-4, abs(rf.y) < 1.0e-4);
            }
            if (tca <= 0.0) {
                continue;
            }
            let yy = (x.ro.y + rf.y * tca - base) / Hc;
            let occ = saturate((tmax - tca) / 2.0 + 0.5);
            // (its light on the dust and the smoke round it)
            halo = halo + exp(-d2 * (1.0 / 50.0)) * smoothstep(-0.5, 0.1, yy) * (1.0 - smoothstep(0.4, 1.3, yy)) * sqrt(s) * occ * 0.2;
            let w = 1.2 + 2.6 * saturate(yy);
            let prof = smoothstep(-0.1, 0.03, yy) * (1.0 - smoothstep(0.5, 1.05, yy));
            if (prof <= 0.0 || d2 > 60.0) {
                continue;
            }
            // (wavering as it climbs, streaks rushing up it)
            let hy = yy * Hc;
            let side = sign(du * rf.z - dv * rf.x) * sqrt(d2) + (fvnoise(vec2<f32>(f32(i) * 3.3, hy * 0.22 - t * 2.6)) - 0.5) * 4.5 * saturate(yy * 1.6);
            let st = fvnoise(vec2<f32>(f32(i) * 7.1 + side * 0.9, hy * 0.42 - t * 7.0));
            // (and the spatter thick about its foot)
            let foot = 0.8 * exp(-side * side * (1.0 / 14.0)) * (1.0 - smoothstep(0.0, 0.3, yy)) * smoothstep(-0.1, 0.0, yy);
            let a = 1.0 - exp(-(exp(-side * side / (w * w)) * prof + foot) * (0.3 + 0.7 * sqrt(s)) * min(w / max(hd, 0.3), 5.0) * 0.42 * (0.45 + 1.1 * st));
            // (how much of it, and how much of that is the hot foot)
            glow = glow + vec2<f32>(1.0, 1.0 - smoothstep(0.0, 0.8, yy)) * (a * occ);
        }
    }
    // ---- the smoke over the curtain, and the heat's shimmer ---------------------------------------------------------
    let age0 = t - EQE_ON - 0.5;
    var sc = vec3<f32>(0.0);
    var tr = 1.0;
    var haze = 0.0;
    if (age0 > 0.0) {
        // (the dust's wind, in the frame: u, v a second)
        let wa = 6.2831853 * eq_u(eq_h(x.seed, 300u, 1u));
        let wd = vec2<f32>(cos(wa), sin(wa)) * 2.2;
        let wind = vec2<f32>(dot(wd, x.fdir), dot(wd, x.perp));
        let top = min(EQE_RISE * age0, 165.0) + 12.0;
        let W = 18.0 + 0.24 * top;
        let sb = eqe_box(x.ro, rf, vec3<f32>(x.u.x - 16.0, x.y.x + 1.0, x.v.x - W), vec3<f32>(x.u.y + 16.0, x.y.y + top, x.v.y + W));
        let s1 = min(sb.y, tmax);
        if (s1 > sb.x) {
            // (the smoke stands as a wall over the lake's line, leaning with the wind as it climbs: the samples are
            // spent where the ray crosses that wall, not on the air either side of it)
            let lean = wind.y * 1.6 / EQE_RISE;
            let slope = rf.z - lean * rf.y;
            var a0 = sb.x;
            var a1 = s1;
            if (abs(slope) > 0.05) {
                var tc = (0.5 * (x.v.x + x.v.y) - x.ro.z) / slope;
                for (var k = 0; k < 2; k = k + 1) {
                    let Pc = x.ro + rf * tc;
                    let fc = clamp((Pc.x - x.u.x) * kk, 0.0, f32(x.n) - 1.001);
                    let bc = EQE + EQE_HEAD + u32(fc) * EQE_VENT_W;
                    let midc = mix(eq_w(bc + 4u), eq_w(bc + EQE_VENT_W + 4u), fract(fc));
                    tc = tc - (Pc.z - midc - lean * (Pc.y - x.y.x)) / slope;
                }
                let hw = (1.8 * (5.5 + 0.16 * clamp(x.ro.y + rf.y * tc - x.y.x, 0.0, top)) + 5.0) / abs(slope);
                a0 = max(a0, tc - hw);
                a1 = min(a1, tc + hw);
            }
            if (a1 > a0) {
                // (more of them where the ray runs along the wall a long way)
                let nst = clamp(u32(ceil((a1 - a0) * (1.0 / 16.0))), steps, 2u * EQE_STEPS);
                let dt = (a1 - a0) / f32(nst);
                let sy = frame.sun.y;
                let sunc = mix(vec3<f32>(1.0, 0.5, 0.25), vec3<f32>(1.0, 0.95, 0.86), smoothstep(0.0, 0.45, sy)) * 1.3 * smoothstep(-0.06, 0.12, sy);
                let amb = srgb_to_linear(frame.sky_color.rgb) * 0.4 + vec3<f32>(0.02);
                let gone = 1.0 - smoothstep(EQE_DEAD - 0.2, EQE_END - 0.2, t);
                let env0 = eqe_env(t);
                let glows = sqrt(max(env0, eqe_env(t - 1.0)));
                // (it gathers over the fountains, not about them)
                let foot = 0.26 * x.hmax;
                for (var i = 0u; i < 2u * EQE_STEPS; i = i + 1u) {
                    if (i >= nst) {
                        break;
                    }
                    let ts = a0 + (f32(i) + jit) * dt;
                    let P = x.ro + rf * ts;
                    let fi = clamp((P.x - x.u.x) * kk, 0.0, f32(x.n) - 1.001);
                    let b = EQE + EQE_HEAD + u32(fi) * EQE_VENT_W;
                    let fr = fract(fi);
                    let ton = mix(eqe_ton(b), eqe_ton(b + EQE_VENT_W), fr);
                    let h = P.y - x.y.x;
                    // (this height of it left the lake at te)
                    let te = t - h / EQE_RISE;
                    if (h < 0.0 || te <= ton + 0.3) {
                        continue;
                    }
                    let ends = 1.0 - smoothstep(0.0, 14.0, max(x.u.x - P.x, P.x - x.u.y));
                    let dv = P.z - mix(eq_w(b + 4u), eq_w(b + EQE_VENT_W + 4u), fr) - lean * h;
                    // (the shimmer: low over the fountains, while they stand)
                    haze = haze + ends * env0 * exp(-dv * dv * (1.0 / 90.0)) * (1.0 - smoothstep(14.0, 60.0, h)) * dt * 0.03;
                    let w = 5.5 + 0.16 * h;
                    let shape = sqrt(eqe_env(te)) * smoothstep(ton + 0.3, ton + 1.4, te) * ends * exp(-dv * dv / (w * w)) * smoothstep(foot, foot + 14.0, h);
                    if (shape < 0.02) {
                        continue;
                    }
                    // (lumps that rise with it, boiling slowly)
                    let n = eqe_n3(vec3<f32>(P.x - wind.x * t, P.y - EQE_RISE * t, P.z - wind.y * t) * vec3<f32>(1.0 / 12.0, 1.0 / 9.0, 1.0 / 12.0) + vec3<f32>(0.0, 0.0, 0.06 * t));
                    let dens = shape * saturate((n - 0.5 + 0.3 * shape) * 2.4) * gone;
                    if (dens <= 1.0e-3) {
                        continue;
                    }
                    let a = 1.0 - exp(-dens * 0.07 * dt);
                    // (dark, its tops and its fuller lumps lit by the day, its underside by the fountains)
                    let lit = saturate(n * 1.7 - 0.55) * saturate(0.3 + h / 45.0);
                    let under = vec3<f32>(1.0, 0.36, 0.07) * 3.0 * exp(-max(h - foot, 0.0) * (1.0 / 18.0)) * glows;
                    let lc = vec3<f32>(0.1, 0.092, 0.09) * (amb * 0.9 + sunc * lit * 0.8 + under);
                    sc = sc + tr * a * lc;
                    tr = tr * (1.0 - a);
                    if (tr < 0.03) {
                        break;
                    }
                }
            }
        }
    }
    // (the smoke in front of the glow: it stands over the fountains)
    let rdist = max(frame.view_params.z, 64.0);
    let far = 1.0 - 0.8 * smoothstep(0.55 * rdist, 1.05 * rdist, max(tb.x, 0.0));
    // (never white however many fountains stand behind one another: by how much of it there is, from a dull red where
    // it is thin to the lava's own yellow at its thickest foot)
    let gi = 1.0 - exp(-glow.x * 1.1);
    o.glow = eqe_hot(0.22 + 0.5 * gi + 0.28 * gi * glow.y / max(glow.x, 1.0e-3)) * (gi * far * tr * x.fade);
    o.c = vec4<f32>(sc * x.fade, mix(1.0, tr, x.fade));
    o.e.x = min(haze, 1.0) * x.fade;
    o.halo = vec3<f32>(1.0, 0.3, 0.045) * ((1.0 - exp(-halo)) * far * x.fade);
    return o;
}
// Bomb j's glow where it came down, on the land point pf (in the frame): as bright as it passed near, dying over
// EQE_SPLAT.
fn eqe_splat(j: u32, t: f32, pf: vec3<f32>) -> f32 {
    let b = EQE + EQE_HEAD + EQE_VENTS * EQE_VENT_W + j * EQE_BOMB_W;
    let s = t - eq_w(b);
    let fly = eq_w(b + 7u);
    if (s < fly - 1.0 || s > fly + 0.7 + EQE_SPLAT) {
        return 0.0;
    }
    // (when it was nearest over this point, level)
    let vel = vec2<f32>(eq_w(b + 4u), eq_w(b + 5u));
    let sh = clamp(dot(pf.xz - vec2<f32>(eq_w(b + 1u), eq_w(b + 2u)), vel) / max(dot(vel, vel), 1.0e-3), fly - 1.0, min(s, fly + 0.7));
    let dd = eqe_bomb_at(b, sh) - pf;
    let d2 = dot(dd, dd);
    if (d2 > 3.2) {
        return 0.0;
    }
    let age = s - sh;
    return (1.0 - d2 * (1.0 / 3.2)) * exp(-age * 2.4) * (1.0 - smoothstep(0.6 * EQE_SPLAT, EQE_SPLAT, age));
}
// The dust (premultiplied colour and transmittance) with the eruption's soft part in the middle of it: the fountains
// stand in the dust the fault throws up, half of it before them and half behind, and light what is before them.
// `land`: what the eruption adds on the land itself under the pixel (its light, a bomb's glow), behind all of it.
fn eqe_amid(dust: vec4<f32>, soft: EqeSoft, land: vec3<f32>) -> vec4<f32> {
    let ah = sqrt(saturate(dust.a));
    let half = dust.rgb / (1.0 + ah);
    // (what glows is far brighter than the dust is: it shows through all but the thickest of it)
    let g = soft.glow * saturate(ah * 5.0);
    let gl = saturate(max(g.x, g.y));
    return vec4<f32>(half * (1.0 - 0.65 * gl) + soft.halo * (0.7 * (1.0 - ah)) + g + ah * (soft.c.rgb + soft.c.a * (half + ah * land)), dust.a * soft.c.a * (1.0 - 0.8 * gl));
}
// The heat's shimmer: the picture read a little off where it is, by `amt`.
fn eqe_shimmer(uv: vec2<f32>, amt: f32, t: f32) -> vec2<f32> {
    if (amt <= 0.004) {
        return uv;
    }
    let asp = frame.resolution.x / frame.resolution.y;
    let q = uv * vec2<f32>(asp, 1.0) * 85.0;
    let n = vec2<f32>(fvnoise(q + vec2<f32>(0.0, t * 5.0)), fvnoise(q + vec2<f32>(37.0, t * 5.0 + 11.0))) - 0.5;
    return uv + vec2<f32>(n.x / asp, n.y) * (amt * 0.0045);
}
// ==== [end eq erupt] ==================================================================================================
fn eq_out(in: StageIn, col: vec3<f32>) -> vec4<f32> {
    return vec4<f32>(linear_to_srgb(max(col, vec3<f32>(0.0))), 1.0);
}
@fragment
fn fs_main(in0: StageIn) -> @location(0) vec4<f32> {
    let in = eq_jolt(in0);
    if (eq_idle()) {
        return textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0);
    }
    let v = eq_view(in, 0u);
    let len0 = select(length(v.rel), 1.0e9, v.sky);
    let rd = normalize(v.rel);
    // (the eruption's soft part at full size, the picture read through its heat)
    let x = eqe_ctx(v);
    var soft: EqeSoft;
    var uv = in.uv;
    if (x.on) {
        soft = eqe_soft(x, v, rd, len0, ign(in.position.xy), 2u * EQE_STEPS);
        uv = eqe_shimmer(in.uv, soft.e.x, x.t);
    }
    var col = eq_falls(eq_crack(srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv, 0.0).rgb), v), rd, len0, v.t, v.O, in.position.xy);
    // (the dust in the air at full size: shaders/earthquake_dust.wgsl)
    let dust = eqd_march(v, rd, len0, ign(in.position.xy));
    if (x.on) {
        col = eqd_over(col, eqe_amid(dust, soft, eqe_light(col, x, v)));
        return eq_out(in, eqe_solid(col, x, v, rd, len0, true, 100.0, sqrt(dust.a)));
    }
    return eq_out(in, eqd_over(col, dust));
}

// [half stage]
// QUALITY FAST (mod/src/lib.rs keeps this only then): on a game with mod passes' half-size stage, the soft part (the
// dust) is drawn at half the width and height by fs_half and laid over the full-size picture by fs_join; a game
// without it compiles these too and draws fs_main alone, at full size.
@group(0) @binding(6) var half_picture: texture_2d<f32>;
@group(0) @binding(7) var half_extra: texture_2d<f32>;

struct EqHalf {
    @location(0) c: vec4<f32>,
    @location(1) e: vec4<f32>,
}
@fragment
fn fs_half(in: StageIn) -> EqHalf {
    if (eq_idle()) {
        return EqHalf(vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(1.0e9, 0.0, 0.0, 0.0));
    }
    // (the dust in the air at half size, marched to alternately the nearest and the farthest depth of its two by two:
    // shaders/earthquake_dust.wgsl); beside it how far its ray went, for the join
    let v = eq_view(in, 1u);
    let len = select(length(v.rel), 1.0e9, v.sky);
    // (each of a two by two of its pixels marches a quarter of a stride on from the last: the join lays every pixel of
    // the picture over a whole two by two of them, so the four phases are one ray sampled four times as finely and no
    // grain is left to show)
    let hq = vec2<i32>(floor(in.position.xy));
    let phase = f32(((hq.x & 1) * 2) ^ ((hq.y & 1) * 3));
    // (and each two by two starts its own way into the stride, so what the four still miss is a soft grain, not bands)
    let jit = (phase + ign(vec2<f32>(hq >> vec2<u32>(1u)))) * 0.25;
    let rd = normalize(v.rel);
    let dust = eqd_march(v, rd, len, jit);
    // (the eruption's soft part under the dust; beside the ray's length the heat's shimmer and the bombs near the ray)
    let x = eqe_ctx(v);
    if (x.on) {
        // (its smoke's few samples a ray nearly at the same places for every pixel, moved only a little from one to the
        // next: over far land seen low the join takes one of this stage's pixels alone, and samples a quarter stride
        // apart from pixel to pixel showed there as dots; with none moved at all the samples' own layers show)
        let soft = eqe_soft(x, v, rd, len, 0.5 + 0.4 * (ign(vec2<f32>(hq)) - 0.5), EQE_STEPS);
        // (where the join is to try the solid part, whatever land is in front: the bombs near a ray of these pixels,
        // and 128 where a clot comes near one. Said for every pixel of this stage: saying it for fewer saves the card
        // nothing, the pixels it works on side by side all wait for the slowest)
        let wide = 2.0 * frame.view_params.w / frame.resolution.y;
        let m = eqe_bomb_mask(x, rd, wide) + select(0.0, 128.0, eqe_clots(x, rd, 1.0e9, wide).t > 0.0);
        // (the curtain's light on the land under these pixels, by the picture's own colour there)
        let under = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, (vec2<f32>(hq) * 2.0 + 1.0) * frame.resolution.zw, 0.0).rgb);
        return EqHalf(eqe_amid(dust, soft, eqe_light(under, x, v)), vec4<f32>(min(len, 6.0e4), soft.e.x, m, dust.a));
    }
    return EqHalf(dust, vec4<f32>(min(len, 6.0e4), 0.0, 0.0, 0.0));
}
// The half-size stage at this pixel (whose ray goes `len` blocks): the nine of its pixels round it, each weighed by how
// much of a box two of them wide round this pixel it covers (always a whole two by two: the march's four phases in
// equal shares, so they never show as a stipple) and by how near the depth it was marched to is to this pixel's, so
// across the edge of a cliff or against the sky only those on this pixel's side count; if none is, the nearest in
// depth of them.
fn eq_up(pos: vec2<f32>, len: f32) -> vec4<f32> {
    let hs = vec2<i32>(textureDimensions(half_picture));
    let h = floor(pos) * 0.5 - 0.25;
    let i0 = vec2<i32>(floor(h + 0.5));
    let lp = min(len, 6.0e4);
    var acc = vec4<f32>(0.0);
    var sw = 0.0;
    var near_dz = 1.0e9;
    var near_c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    for (var k = 0; k < 9; k = k + 1) {
        let o = vec2<i32>(k % 3, k / 3) - vec2<i32>(1);
        let q = clamp(i0 + o, vec2<i32>(0), hs - vec2<i32>(1));
        let c = textureLoad(half_picture, q, 0);
        let e = textureLoad(half_extra, q, 0);
        let dq = h - vec2<f32>(i0);
        let bw = select(0.5 + f32(o.x) * dq.x, 1.0, o.x == 0) * select(0.5 + f32(o.y) * dq.y, 1.0, o.y == 0);
        let dz = abs(e.x - lp) / max(lp, 1.0);
        let w = bw * exp(-dz * 24.0);
        acc = acc + c * w;
        sw = sw + w;
        if (dz < near_dz) {
            near_dz = dz;
            near_c = c;
        }
    }
    if (sw < 1.0e-3) {
        return near_c;
    }
    return acc / sw;
}
@fragment
fn fs_join(in0: StageIn) -> @location(0) vec4<f32> {
    let in = eq_jolt(in0);
    if (eq_idle()) {
        return textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0);
    }
    let d = depth_at(in.uv);
    let rel = world_offset(in.uv, select(d, 0.5, is_sky(d)));
    let len0 = select(length(rel), 1.0e9, is_sky(d));
    var v: EqView;
    v.t = eq_clock();
    v.sky = is_sky(d);
    v.rel = rel;
    v.O = eq_origin();
    v.day = saturate(frame.sun.y * 2.5 + 0.35);
    // (the eruption: the picture read through its heat; its clots and bombs only where the half-size stage found that a
    // ray near this pixel may meet one, so nothing of it is worked out for the rest of the picture)
    let t = eq_clock();
    let erupts = t >= EQE_ON && t < EQE_END && eq_w(EQE) > 0.5;
    var uv = in.uv;
    var near = 0.0;
    var thru = 1.0;
    if (erupts) {
        let hs = vec2<i32>(textureDimensions(half_extra));
        near = textureLoad(half_extra, clamp(vec2<i32>(floor(in.position.xy * 0.5)), vec2<i32>(0), hs - vec2<i32>(1)), 0).z;
        let e = textureSampleLevel(half_extra, linear_sampler, in.uv, 0.0);
        thru = sqrt(saturate(e.w));
        uv = eqe_shimmer(in.uv, e.y, t);
    }
    var col = eq_falls(eq_crack(srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv, 0.0).rgb), v), normalize(rel), len0, v.t, v.O, in.position.xy);
    let dust = eq_up(in.position.xy, len0);
    if (near > 0.5) {
        let x = eqe_ctx(v);
        if (x.on) {
            let clots = near > 127.5;
            return eq_out(in, eqe_solid(eqd_over(col, dust), x, v, normalize(rel), len0, clots, near - select(0.0, 128.0, clots), thru));
        }
    }
    return eq_out(in, eqd_over(col, dust));
}
// [end half stage]
// ==== [end eq stages] =================================================================================================
