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

// Orbital Laser's post pass for the Unloading (laser 24). The mod builds it from shaders/strike.wgsl up to its fs_main
// less the other lasers' own functions, then this file, and sets it for an unloading strike only. Validate with
// tools/check-shader.sh.
//
// The world stops being a world. First it is scanned (0 to UL_SCAN): a front leaves the middle of the target's chunk
// and runs out over the land, block by block, slowly and then faster and faster, the land behind it drawn for a moment
// as data (its block grid, its heights, a tag a chunk) and every chunk's border left lit; it reaches the horizon at
// UL_SCAN, and what it found is then taken apart: the chunks switch off in grid squares from the horizon inward, each
// losing its textures first (flat block colours, then the missing texture's checker), the sky goes the same way in
// tiles overhead, and behind both is the void (unloading_void.wgsl: the chunk grid carried on for ever, other worlds,
// and a sign hanging in it, "Unloading terrain" and a bar draining). One chunk is left: the target's. Then the world
// loads back (from UL_RELOAD, over UL_RELOAD_LEN): the fall played backwards, as a wave from the middle outward
// (`ul_back`). A plate of the sky does nothing until the wave is all but on it; then it comes up out of the depths it
// fell into, past the land's height and up to its place, tumbling the other way, in about a second, fast at first,
// and stops hard in its seat, the tile flashing as it locks. The four over the middle come first and lock before the
// next set off; then ring after ring outward, quickening to the horizon, the land under each rising into its place
// just behind its sky. Once the last of it has seated the scan is answered (the finale, from UL_FIN): the horizon
// lights, the sign shows once more through the sky ("Terrain loaded"), and one wave comes back in from the horizon
// over the land and the sky, a wall of the lattice between its two fronts, slowing as it comes, pouring down the
// sides of the hole, closing on the aimed block into a post of light; what it has passed is left dim and cold, the
// land and the sky over it, standing by. And from that post, at once, the world is switched on (the boot, from
// UL_SWP): a front runs back out over the land to the horizon in two seconds, slowly and then faster and faster, a
// curtain of light standing on it from the land to the sky's plane, white-hot at its foot where it hugs the land's
// every rise and fall (over the hole it hangs where the land was, and its light pours down the hole's sides a layer
// at a time and out over its floor). What it reaches is, for a moment, a drawing of itself in light: every chunk its
// blocks' outlines in the sign's own green, the sky's tiles dark behind their outlines, and on every chunk a pillar
// of light from the land to the sky (over the hole, from its floor), hundreds of them standing at once in a ring
// that runs outward. Then each chunk's textures slam back at their full brightness, its pillar lets go of the land
// and is drawn up into the sky, and behind the ring is the plain world for good.
//
// Everything is worked out from the depth: a pixel's point in the world says which chunk it is in, and `ul_when` when
// that chunk goes and comes back, the same schedule strike/unloading.rs takes the real chunks out by (terrain on: the
// chunks within UL_RC of the target are really deleted as the pass switches them off, so their neighbours' sides stand
// bare and what stood on them falls; those never come back). Keep the UL_* constants and ul_h, ul_tile and ul_when in
// step with strike/unloading.rs (`ul_pass_in_step`).
//
// The table (mod_data from word 0, strike/unloading.rs's ul_table): word 0 UL_MAGIC once it is in; 1 the dirt block's
// layer in the game's block sprites (0xFFFFFFFF none); 2: 1 when the terrain is on (the real chunks are really
// deleted and stay gone); 3-15 the anchor, the mod's every tick (unloading_void.wgsl's ULA_*: where the player is,
// eased, for the sky's plates to keep clear of); from UL_LAND (16) the falling land's own table
// (strike/ul_land.rs, read by unloading_fall.wgsl).
@group(0) @binding(8) var block_sprites: texture_2d_array<f32>;
@group(0) @binding(9) var block_sampler: sampler;

const UL_MAGIC: u32 = 0x554E4C44u;
// The clock: the scan out from the target (to UL_SCAN, when it reaches the horizon and sets the unloading off), the
// sweep in from past the horizon, the far land (seen only: UL_DF chunks out to UL_RC), the real chunks
// (UL_RC in to the last), the last chunk alone, the world loading back.
const UL_SCAN: f32 = 3.2;
const UL_SWEEP0: f32 = 3.5;
const UL_FAR0: f32 = 4.1;
const UL_T0: f32 = 9.2;
const UL_T1: f32 = 27.2;
const UL_RELOAD: f32 = 32.2;
const UL_RELOAD_LEN: f32 = 4.55;
const UL_LEN: f32 = 46.3;
// How the world comes back: a wave from the middle outward (`ul_back`: when what is so many chunks out is back in its
// place). The sky's tiles over the middle (those within UL_BACK_MID chunks: the four over the last chunk's corner)
// are back first, from UL_BACK0 after UL_RELOAD; nothing further out for UL_BACK_GAP more (it only sets off as those
// lock); then ring after ring outward over UL_BACK_RUN, a clear step apart near the middle and quickening all the
// way, half of that time gone by UL_BACK_D chunks out and the furthest by the reload's end: seen from under it, it
// crosses the sky at an even pace from overhead to the horizon. The land under each is back UL_BACK_LAND after its
// sky (the fall played backwards: the land went first).
const UL_BACK0: f32 = 0.95;
const UL_BACK_MID: f32 = 2.3;
const UL_BACK_GAP: f32 = 0.45;
const UL_BACK_D: f32 = 22.0;
const UL_BACK_LAND: f32 = 0.12;
const UL_BACK_RUN: f32 = UL_RELOAD_LEN - 0.1 - UL_BACK0 - UL_BACK_GAP;
// The finale: the horizon lights from UL_FIN (as the last far land seats), the wave leaves it (UL_FIN_R blocks out) at
// UL_FIN_GO and is at the aimed block UL_FIN_RUN later (UL_FIN_SEAT): UL_FIN_A * (exp(UL_FIN_K * (1 - u)) - 1) blocks
// out, u running 0 to 1 (UL_FIN_A is UL_FIN_R / (exp(UL_FIN_K) - 1)): the scan turned round, fast far off and slowing
// all the way in. What lies under the target's ground (the hole's sides and floor) it runs down at UL_FIN_DOWN blocks
// a second. Nothing of it is left by UL_FIN_OUT.
const UL_FIN: f32 = 36.75;
const UL_FIN_GO: f32 = 37.05;
const UL_FIN_RUN: f32 = 2.6;
const UL_FIN_R: f32 = 1200.0;
const UL_FIN_K: f32 = 4.0;
const UL_FIN_A: f32 = 22.3889;
const UL_FIN_DOWN: f32 = 240.0;
const UL_FIN_SEAT: f32 = UL_FIN_GO + UL_FIN_RUN;
const UL_FIN_OUT: f32 = UL_FIN_SEAT + 1.3;
// The boot, the last thing: the world switched on. Its front leaves the aimed block at UL_SWP, as the wave seats, and
// is UL_SWP_A * (exp(UL_SWP_K * s) - 1) blocks out s seconds later (112 blocks a second at first: 81 blocks at 0.5 s,
// 244 at 1, 573 at 1.5, 1,236 at 2), nothing waiting longer than UL_SWP_RUN for it; what lies under the target's ground
// round the middle (the hole) it pours down at UL_SWP_DOWN blocks a second, a layer of four blocks at a time down a
// side, and never longer than UL_SWP_POUR. On the front stands a curtain of light from the land to the sky's plane.
// A chunk the front has reached is a drawing of itself in light (its blocks' outlines, its border) and a pillar of
// light stands on it up to the sky; UL_SWP_HOLD later (and up to 0.25 more, each its own) its textures are back, and
// its pillar lets go of the land and is gone up into the sky UL_SWP_LIFT after that. All of it is in UL_OK_COL: the
// sign's bar's green, the colour of what is sound (the scan's is blue, the borders' yellow, the missing texture's
// magenta). Nothing is left of any of it by UL_SWP_END.
const UL_SWP: f32 = UL_FIN_SEAT + 0.1;
const UL_SWP_A: f32 = 80.0;
const UL_SWP_K: f32 = 1.4;
const UL_SWP_RUN: f32 = 2.05;
const UL_SWP_DOWN: f32 = 260.0;
const UL_SWP_POUR: f32 = 0.6;
const UL_SWP_HOLD: f32 = 0.4;
const UL_SWP_LIFT: f32 = 0.55;
const UL_SWP_END: f32 = UL_SWP_RUN + UL_SWP_HOLD + UL_SWP_LIFT + 0.3;
// (nothing of it is drawn further out than UL_SWP_FAR: it thins away from 900 blocks; and how far what the finale's
// wave has passed is dimmed until the boot switches it on)
const UL_SWP_FAR: f32 = 1280.0;
const UL_STANDBY: f32 = 0.8;
const UL_OK_COL: vec3<f32> = vec3<f32>(0.46, 1.0, 0.64);
// Chunks: the real zone's radius, the horizon's, how ragged the real zone's rim is, the front's easing.
const UL_RC: f32 = 11.0;
const UL_DF: f32 = 70.0;
const UL_RAG: f32 = 1.8;
const UL_P: f32 = 1.3;
// A chunk's last moments: its border lines, its textures gone flat, the missing texture, then nothing.
const UL_PRE_LINES: f32 = 1.4;
const UL_PRE_FLAT: f32 = 0.9;
const UL_PRE_CHECK: f32 = 0.45;
// The scan: its front leaves the aimed block (`ul_aim`) at UL_SCAN_T0 (a charge at the target until then) and is
// UL_SCAN_A * (exp(UL_SCAN_K * u) - 1) blocks out, u running 0 to 1 from UL_SCAN_T0 to UL_SCAN: some 14 blocks a
// second at first, UL_SCAN_R out at UL_SCAN (UL_SCAN_A is UL_SCAN_R / (exp(UL_SCAN_K) - 1)), and from there on
// UL_SCAN_FAST blocks a second, so everything in sight is scanned before the first of it goes at UL_SWEEP0.
const UL_SCAN_T0: f32 = 0.3;
const UL_SCAN_R: f32 = 1200.0;
const UL_SCAN_K: f32 = 5.0;
const UL_SCAN_A: f32 = 8.1404;
const UL_SCAN_FAST: f32 = 6400.0;
// The scan's own colour (the void's lattice, brighter) and the chunk borders'.
const UL_SCAN_COL: vec3<f32> = vec3<f32>(0.56, 0.80, 1.0);
const UL_GRID_COL: vec3<f32> = vec3<f32>(1.0, 0.92, 0.2);
// The sky's tiles lie on a plane this high over the target's ground.
const UL_SKY_H: f32 = 240.0;
// The game's cloud layer (its clouds are in the depth): what lies in it goes with the sky's tiles, not with the land's chunks.
const UL_CLOUD_Y: f32 = 194.0;

// ==== [ul shared] ====================================================================================================
// What unloading_void.wgsl (the void behind the world, the sky's falling plates) and unloading_fall.wgsl (the land
// that has let go and is falling) read: everything from here to `[ul stages]`. They are joined in at that line
// (mod/build.rs), and each is reached only through its own functions: `ulv_void`, `ulv_plates`, `ulf_fall`.

// Something in front of what the pixel shows: its colour, how far along the ray it is (blocks), and how much of it
// shows (0: nothing met; 1: solid; between: fading away). A miss is `UlHit(vec3(0), 1.0e9, 0.0)`.
struct UlHit {
    col: vec3<f32>,
    d: f32,
    a: f32,
}
// How a chunk (or a plate of the sky) falls once it has let go, `s` seconds ago: it gives for UL_GIVE, then drops under
// UL_G blocks a second squared; it is drawn for UL_FALL seconds, by when it is far down in the abyss. The same in
// strike/unloading.rs (`ul_drop`).
const UL_GIVE: f32 = 0.15;
const UL_G: f32 = 17.0;
const UL_FALL: f32 = 5.6;
fn ul_drop(s: f32) -> f32 {
    let u = max(s - UL_GIVE, 0.0);
    return 0.5 * UL_G * u * u;
}
// The camera in the world, the last chunk's index, and the middle of the last chunk on the target's ground.
// Where the camera is from the last chunk's low corner (y as it is in the world). The difference is taken first and
// the camera's rest added after, so it is exact however far from the world's origin the strike is; the camera's place
// in the world as one f32 is not (half a block's steps five million blocks out: everything of the pass anchored to the
// world then jumped as the camera moved).
fn ul_lcam() -> vec3<f32> {
    let cc = ul_cc();
    return (frame.camera_position.xyz - vec3<f32>(f32(cc.x) * 16.0, 0.0, f32(cc.y) * 16.0)) + camera_rest();
}
fn ul_cc() -> vec2<i32> {
    return vec2<i32>(floor(anchor_xz() / 16.0));
}
fn ul_mid() -> vec3<f32> {
    let c = vec2<f32>(ul_cc()) * 16.0 + 8.0;
    return vec3<f32>(c.x, block_y() + 1.0, c.y);
}
// The middle of the block aimed at, from the last chunk's low corner: where the scan leaves from and the finale's
// wave closes on.
fn ul_aim() -> vec2<f32> {
    return floor(anchor_xz() - vec2<f32>(ul_cc()) * 16.0) + 0.5;
}
fn ul_ready() -> bool {
    return arrayLength(&mod_data) > 1u && mod_data[0] == UL_MAGIC;
}
// A number in 0..1 for tile (i, j) of the strike's seed (strike/unloading.rs's ul_h).
fn ul_h(i: i32, j: i32, salt: u32) -> f32 {
    let s = u32(max(seed_v(), 0.0) + 0.5);
    let x = pcg(bitcast<u32>(i) ^ pcg(bitcast<u32>(j) ^ pcg(s ^ (salt * 0x9E3779B9u))));
    return f32(x >> 8u) / 16777216.0;
}
// The tile chunk `c` (from the target's) goes in: far off the chunks go in bigger squares, 2, 4 and 8 chunks a side.
struct UlTile {
    lvl: i32,
    q: vec2<i32>,
    d: f32,
}
fn ul_tile(c: vec2<i32>, least: i32) -> UlTile {
    var o: UlTile;
    for (var l = 3; l >= 1; l = l - 1) {
        let q = vec2<i32>(c.x >> u32(l), c.y >> u32(l));
        let side = f32(1 << u32(l));
        let d = length((vec2<f32>(q) + 0.5) * side - 0.5);
        let least_d = select(select(50.0, 26.0, l == 2), 14.0, l == 1);
        if (d >= least_d || l == least) {
            o.lvl = l;
            o.q = q;
            o.d = d;
            return o;
        }
    }
    o.lvl = 0;
    o.q = c;
    o.d = length(vec2<f32>(c));
    return o;
}
// When a chunk goes (`out`) and when it is back (`back`), strike seconds.
struct UlWhen {
    out: f32,
    back: f32,
}
// When what is `d` chunks out is back (the sky's tile there; its own lateness aside), and the same turned round: how
// far out it is all back at `tt` (0: none of it yet; 1e6: all of it).
fn ul_back(d: f32) -> f32 {
    return UL_RELOAD + UL_BACK0 + select(0.0, UL_BACK_GAP, d > UL_BACK_MID) + UL_BACK_RUN * d / (d + UL_BACK_D);
}
fn ul_back_d(tt: f32) -> f32 {
    return ul_wave_d(tt - UL_RELOAD - UL_BACK0, UL_BACK_RUN);
}
// (a front of that shape turned round: how far out it is `x` seconds after it left the middle, `run` its seconds from
// the middle to the furthest; it waits at UL_BACK_MID for UL_BACK_GAP)
fn ul_wave_d(x_in: f32, run: f32) -> f32 {
    let x0 = run * UL_BACK_MID / (UL_BACK_MID + UL_BACK_D);
    var x = x_in;
    if (x > x0) {
        x = max(x - UL_BACK_GAP, x0);
    }
    if (x <= 0.0) {
        return 0.0;
    }
    let u = x / run;
    return UL_BACK_D * u / max(1.0 - u, 1.0e-6);
}
fn ul_far(dd: f32, h: f32) -> UlWhen {
    var w: UlWhen;
    let u = log(max(dd, UL_RC) / UL_RC) / log(UL_DF / UL_RC);
    if (u <= 1.0) {
        w.out = UL_T0 - (UL_T0 - UL_FAR0) * u + 0.5 * (h - 0.5) * (1.0 - 0.5 * u);
    } else {
        let k = saturate((dd - UL_DF) / 100.0);
        w.out = UL_FAR0 - (UL_FAR0 - UL_SWEEP0) * k + 0.15 * (h - 0.5);
    }
    w.back = ul_back(dd) + UL_BACK_LAND + 0.15 * (h - 0.5);
    return w;
}
fn ul_when(c: vec2<i32>) -> UlWhen {
    var w: UlWhen;
    if (c.x == 0 && c.y == 0) {
        w.out = 1.0e9;
        w.back = 0.0;
        return w;
    }
    let tl = ul_tile(c, 0);
    let h = ul_h(tl.q.x, tl.q.y, u32(tl.lvl) * 16u + 2u);
    var dd = tl.d;
    if (tl.lvl == 0) {
        dd = dd + UL_RAG * (ul_h(c.x, c.y, 1u) - 0.5);
    }
    if (tl.lvl > 0 || dd > UL_RC) {
        return ul_far(dd, h);
    }
    // (the eight round the last: one at a time, in an order of the seed's)
    if (max(abs(c.x), abs(c.y)) == 1) {
        let a = atan2(f32(c.y), f32(c.x));
        let k = (i32(round(a / 0.7853982)) + 8) % 8;
        let rank = (k * 3 + i32(u32(max(seed_v(), 0.0) + 0.5) % 8u)) % 8;
        w.out = UL_T1 - 2.4 + 0.3 * f32(rank);
    } else {
        let u = 1.0 - pow(max(dd, 0.0) / UL_RC, 1.0 / UL_P);
        var t = UL_T0 + (UL_T1 - UL_T0) * u + 1.2 * (h - 0.5);
        if (ul_h(c.x, c.y, 3u) < 0.05) {
            t = t + 1.5 + 2.5 * ul_h(c.x, c.y, 4u);
        }
        w.out = clamp(t, UL_T0 - 0.6, UL_T1 - 2.8);
    }
    w.back = ul_back(max(dd, 0.0)) + UL_BACK_LAND;
    return w;
}
// Whether chunk `c` is one of the real ones (those `ul_when` takes one by one, within UL_RC of the last and ragged at
// the rim: with the terrain on, the hole).
fn ul_real(c: vec2<i32>) -> bool {
    let l = length(vec2<f32>(c));
    if (l > UL_RC + UL_RAG || (c.x == 0 && c.y == 0)) {
        return false;
    }
    return l + UL_RAG * (ul_h(c.x, c.y, 1u) - 0.5) <= UL_RC;
}
// The sky's tile over chunk `c`: the same front, a little behind the land's, every tile gone by UL_T1.
fn ul_sky_when(c: vec2<i32>) -> UlWhen {
    return ul_sky_tile_when(ul_tile(c, 1));
}
// (the same, of the tile itself: `ul_tile(c, 1)`)
fn ul_sky_tile_when(tl: UlTile) -> UlWhen {
    let h = ul_h(tl.q.x, tl.q.y, u32(tl.lvl) * 16u + 7u);
    var w: UlWhen;
    if (tl.d > UL_RC) {
        w = ul_far(tl.d, h);
        w.out = w.out + 0.35;
    } else {
        let u = 1.0 - pow(tl.d / UL_RC, 1.0 / UL_P);
        w.out = min(UL_T0 + 0.35 + (UL_T1 - 0.9 - UL_T0) * u + 0.8 * (h - 0.5), UL_T1 - 0.4);
    }
    w.back = ul_sky_back(tl.d, h);
    return w;
}
// When the sky's tile `d` chunks out is back in its place as the world loads back (`h` its own number, 0 to 1): the
// sky is put back from the middle outward, a wave that quickens as it goes and has reached the furthest of it by
// the reload's end (`ul_back`). Each tile's plate sets off about a second before, and not until then:
// unloading_void.wgsl.
fn ul_sky_back(d: f32, h: f32) -> f32 {
    return ul_back(d) + 0.12 * (h - 0.5);
}
// How far out (blocks from the middle of the last chunk) the scan's front is at strike second `t` (under 0: it has not
// left), and when it passes a point `r` blocks out.
fn ul_scan_r(t: f32) -> f32 {
    let u = (t - UL_SCAN_T0) / (UL_SCAN - UL_SCAN_T0);
    if (u <= 0.0) {
        return -1.0;
    }
    return UL_SCAN_A * (exp(UL_SCAN_K * min(u, 1.0)) - 1.0) + max(t - UL_SCAN, 0.0) * UL_SCAN_FAST;
}
fn ul_scan_at(r: f32) -> f32 {
    let tp = UL_SCAN_T0 + (UL_SCAN - UL_SCAN_T0) * log(1.0 + min(r, UL_SCAN_R) / UL_SCAN_A) / UL_SCAN_K;
    return min(tp + max(r - UL_SCAN_R, 0.0) / UL_SCAN_FAST, UL_SWEEP0 - 0.05);
}
// The finale's wave: how far out (blocks from the aimed block) its front is at strike second `t`, when it passes a
// point `r` blocks out, and how fast it is going there (blocks a second).
fn ul_fin_r(t: f32) -> f32 {
    let u = (t - UL_FIN_GO) / UL_FIN_RUN;
    if (u <= 0.0) {
        return UL_FIN_R + (UL_FIN_GO - t) * UL_SCAN_FAST;
    }
    return UL_FIN_A * (exp(UL_FIN_K * (1.0 - min(u, 1.0))) - 1.0);
}
fn ul_fin_at(r: f32) -> f32 {
    let tp = UL_FIN_GO + UL_FIN_RUN * (1.0 - log(1.0 + min(r, UL_FIN_R) / UL_FIN_A) / UL_FIN_K);
    return max(tp - max(r - UL_FIN_R, 0.0) / UL_SCAN_FAST, UL_FIN + 0.02);
}
fn ul_fin_v(r: f32) -> f32 {
    return select(UL_SCAN_FAST, (UL_FIN_K / UL_FIN_RUN) * (r + UL_FIN_A), r < UL_FIN_R);
}
// The boot: how long after UL_SWP its front passes a point `r` blocks out, and how fast it is going there.
fn ul_swp_at(r: f32) -> f32 {
    return min(log(1.0 + r / UL_SWP_A) / UL_SWP_K, UL_SWP_RUN);
}
fn ul_swp_v(r: f32) -> f32 {
    return UL_SWP_K * (r + UL_SWP_A);
}
// How far out the boot's front is `s` seconds after UL_SWP (`ul_swp_at` turned round).
fn ul_swp_r(s: f32) -> f32 {
    return UL_SWP_A * (exp(UL_SWP_K * max(s, 0.0)) - 1.0);
}
// What a chunk is at strike second `t`: 0 as the game draws it, 1 its border lines, 2 its textures flat, 3 the missing
// texture, 4 gone.
fn ul_stage(w: UlWhen, t: f32) -> i32 {
    if (t >= w.back) {
        let r = t - w.back;
        return select(select(0, 2, r < 0.2), 3, r < 0.1);
    }
    let s = t - w.out;
    return select(select(select(select(0, 1, s >= -UL_PRE_LINES), 2, s >= -UL_PRE_FLAT), 3, s >= -UL_PRE_CHECK), 4, s >= 0.0);
}

// ---- the sign's text (unloading_void.wgsl draws it, hanging in the void) --------------------------------------------
// The pixel font: a glyph's rows 0-3 and 4-7 (five bits a row, the left the highest) and its width.
const UL_GLYPHS: array<vec3<u32>, 14> = array<vec3<u32>, 14>(vec3<u32>(575025u, 14897u, 5u), vec3<u32>(541200u, 32272u, 5u), vec3<u32>(841728u, 17969u, 5u), vec3<u32>(541200u, 8720u, 2u), vec3<u32>(571392u, 14897u, 5u), vec3<u32>(47104u, 15919u, 5u), vec3<u32>(635937u, 15921u, 5u), vec3<u32>(540688u, 16912u, 1u), vec3<u32>(572416u, 984561u, 5u), vec3<u32>(291080u, 4360u, 3u), vec3<u32>(571392u, 14879u, 5u), vec3<u32>(841728u, 16912u, 5u), vec3<u32>(0u, 0u, 3u), vec3<u32>(135327u, 4228u, 5u));
// "Unloading terrain" (86 wide)
const UL_TXT_OUT: array<u32, 17> = array<u32, 17>(0u, 2u, 3u, 4u, 5u, 6u, 7u, 2u, 8u, 12u, 9u, 10u, 11u, 11u, 5u, 7u, 2u);
// "Loading terrain" (77 wide)
const UL_TXT_IN: array<u32, 15> = array<u32, 15>(1u, 4u, 5u, 6u, 7u, 2u, 8u, 12u, 9u, 10u, 11u, 11u, 5u, 7u, 2u);
// "Terrain loaded" (74 wide)
const UL_TXT_END: array<u32, 14> = array<u32, 14>(13u, 10u, 11u, 11u, 5u, 7u, 2u, 12u, 3u, 4u, 5u, 6u, 10u, 6u);
// Whether the text has a pixel at `g` (font pixels from its top left): `which` 0 as the world goes, 1 as it loads
// back, 2 once it is back.
fn ul_text(g: vec2<i32>, which: i32) -> bool {
    if (g.y < 0 || g.y > 7 || g.x < 0 || g.x > 90) {
        return false;
    }
    var x = 0;
    let n = select(select(17u, 15u, which == 1), 14u, which == 2);
    for (var i = 0u; i < n; i = i + 1u) {
        var k = 0u;
        if (which == 2) {
            k = UL_TXT_END[i];
        } else if (which == 1) {
            k = UL_TXT_IN[i];
        } else {
            k = UL_TXT_OUT[i];
        }
        let gl = UL_GLYPHS[k];
        let wd = i32(gl.z);
        if (g.x >= x && g.x < x + wd) {
            let rows = select(gl.y, gl.x, g.y < 4);
            let bit = u32(5 * (g.y % 4) + (4 - (g.x - x)));
            return ((rows >> bit) & 1u) == 1u;
        }
        x = x + wd + 1;
    }
    return false;
}
// The missing texture, in cells of `cell` blocks over the two axes of `p` across the face (its normal `n`).
fn ul_missing(p: vec3<f32>, n: vec3<f32>, cell: f32) -> vec3<f32> {
    let a = abs(n);
    var q = p.xz;
    if (a.x > a.y && a.x > a.z) {
        q = p.zy;
    } else if (a.z > a.y) {
        q = p.xy;
    }
    let k = vec2<i32>(floor(q / cell));
    return select(vec3<f32>(0.0), vec3<f32>(0.97, 0.0, 0.86), ((k.x + k.y) & 1) == 0);
}
// The land seen through a hole: through the clear texels of a cut-out block (leaves) a pixel shows what is behind it, a
// block or more further off, one pixel this and the next that; what is drawn by where each pixel's own land lies is
// then a noise that boils as the eye moves. A pixel (`uv`, its depth `depth`, its land `dist` blocks off) that lies
// further off than the pixels on both sides of it, one or two away, across or up and down, is one seen through such a
// hole: how far off the face in front of it lies there (half way between those two), as a part of how far off its
// own land does. 1: no hole.
fn ul_hole(uv: vec2<f32>, depth: f32, dist: f32) -> f32 {
    let l0 = linear_depth(depth);
    var lf = l0;
    for (var k = 1; k <= 2; k = k + 1) {
        for (var ax = 0; ax < 2; ax = ax + 1) {
            let off = select(vec2<f32>(0.0, f32(k)), vec2<f32>(f32(k), 0.0), ax == 0) * frame.resolution.zw;
            let da = depth_at(uv + off);
            let db = depth_at(uv - off);
            if (lf == l0 && !is_sky(da) && !is_sky(db)) {
                let la = linear_depth(da);
                let lb = linear_depth(db);
                if (l0 - max(la, lb) > 0.3 + 0.004 * dist) {
                    lf = 0.5 * (la + lb);
                }
            }
        }
    }
    return lf / l0;
}
// The face of a whole block a point `p` (blocks, from the last chunk's low corner; `dist` blocks from the eye) lies on:
// the axis along which it is at a whole number, as every face of a whole block is; `n` if it is at none (a plant, a
// slab, snow lying). The point must be a pixel's own (the depth at its middle), which is exact; one put together
// from another place on the picture and the nearest pixel's depth is off its face by a part of a block.
fn ul_face_of(p: vec3<f32>, dist: f32, n: vec3<f32>) -> vec3<f32> {
    let whole = abs(fract(p + 0.5) - 0.5);
    let least = min(whole.x, min(whole.y, whole.z));
    if (least >= 0.004 + 0.00003 * dist) {
        return n;
    }
    return vec3<f32>(f32(whole.x <= least), f32(whole.x > least && whole.y <= least), f32(whole.x > least && whole.y > least));
}

// The Unloading's void: what is behind the world once it has gone, and the sky's plates falling into it. Joined into
// the pass at unloading.wgsl's `[ul stages]` line; it reads only that file's `[ul shared]` head, and is reached only
// through `ulv_void` and `ulv_plates` (and `ulv_checker`, the sky's missing texture filtered by distance, which
// fs_main may use for the sky's tiles so they and the plates agree far off; and `ulv_sign_over`, the sign's last beat
// in the finale, laid over the sky that is back in front of it).
//
// The void is a place, fixed in the world: the game's chunk grid carried on for ever (a post at every chunk corner,
// coarser posts over finer ones further off, and the grid again on levels far below and above), and in it other
// loaded worlds, small discs of chunks in a ball of their sky's glow, some of them unloading too, and the lights of
// worlds too far to make out; and hanging in it round our world, four signs saying what is going on ("Unloading
// terrain" and a bar), built of the grid's own cells. Everything is found by walking grids along the ray, never by
// looping over what there is.
//
// In step with unloading.wgsl's `[ul shared]`: `ulv_ring` and `ulv_sky_ring` are `ul_when`'s and `ul_sky_when`'s
// schedules turned round (where the front is at a given second: they place the lattice's edge and bound the walk
// over the sky's tiles, with 0.45 s to spare for the tiles' own raggedness), and the plates' walk as the world loads
// back goes by `ul_back` and its inverse `ul_back_d` (and `ulv_rise_d`: which plates have set off). Change the
// schedule's shape there, change these.

// ---- shared by the void and the plates ------------------------------------------------------------------------------
fn ulv_seed() -> u32 {
    return u32(max(seed_v(), 0.0) + 0.5);
}
// The angle a pixel covers.
fn ulv_pa() -> f32 {
    return 2.0 * tan(0.5 * frame.view_params.w) * frame.resolution.w;
}
// The void's own dark, without anything in it: near black overhead, colder and faintly lit far below, a dim band a
// little under level where the levels below crowd together.
fn ulv_base(rd: vec3<f32>) -> vec3<f32> {
    var c = mix(vec3<f32>(0.026, 0.040, 0.082), vec3<f32>(0.007, 0.010, 0.023), pow(saturate(rd.y), 0.45));
    c = mix(c, vec3<f32>(0.024, 0.050, 0.100), smoothstep(0.0, 0.9, -rd.y));
    let b = rd.y + 0.025;
    return c + vec3<f32>(0.012, 0.024, 0.048) * exp(-b * b / 0.003);
}
// How far out (chunks from the last) the land's front is at strike second `tt`, without its raggedness: the inverse of
// `ul_when`. While the world loads back, how far out it has come back.
fn ulv_ring(tt: f32) -> f32 {
    if (tt >= UL_RELOAD) {
        return ul_back_d(tt - UL_BACK_LAND);
    }
    if (tt < UL_SWEEP0) {
        return 1.0e6;
    }
    if (tt < UL_FAR0) {
        return UL_DF + 100.0 * (UL_FAR0 - tt) / (UL_FAR0 - UL_SWEEP0);
    }
    if (tt < UL_T0) {
        return UL_RC * pow(UL_DF / UL_RC, (UL_T0 - tt) / (UL_T0 - UL_FAR0));
    }
    return UL_RC * pow(max(1.0 - (tt - UL_T0) / (UL_T1 - UL_T0), 0.0), UL_P);
}
// The same for the sky's tiles (`ul_sky_when`'s inverse).
fn ulv_sky_ring(tt: f32) -> f32 {
    let x = tt - 0.35;
    if (x < UL_T0) {
        return ulv_ring(x);
    }
    return UL_RC * pow(max(1.0 - (x - UL_T0) / (UL_T1 - 0.9 - UL_T0), 0.0), UL_P);
}

// ---- the lattice: the posts at the chunks' corners ------------------------------------------------------------------
// A post stands at every chunk corner, a heavier one at every fourth, sixteenth, 64th and 256th (of the world's own
// chunk numbers), each kind seen only so far that its posts are never closer than a few pixels. Level by level the
// ray's line over the ground is walked a grid line at a time: at each the one corner nearest it is tried.
const ULV_POSTS_K: f32 = 14.0;
const ULV_LINE: vec3<f32> = vec3<f32>(0.22, 0.42, 0.80);
// `o`: the camera from the last chunk's low corner (blocks, x and z), `cy` its height over the last chunk's ground;
// `rf` how far from the last chunk's middle the world still stands (blocks: no post stands inside it); `far`: nothing
// further than this shows. The light of the posts along the ray.
fn ulv_posts(o_in: vec2<f32>, cy: f32, rd: vec3<f32>, pa: f32, rf: f32, far: f32, t: f32) -> f32 {
    let m = length(rd.xz);
    if (m < 0.02) {
        return 0.0;
    }
    let swap = abs(rd.z) > abs(rd.x);
    var d = rd.xz;
    if (swap) {
        d = d.yx;
    }
    let inv = 1.0 / d.x;
    let sa = sign(d.x);
    let across = abs(d.x) / m;
    let cc = ul_cc();
    // (a post stands only where the world has gone: they come up in a band a little behind the front)
    let r0 = max(rf, 15.0);
    let r1 = r0 * 1.06 + 30.0;
    let kmax = i32(ULV_POSTS_K) + i32(frame.resolution.x < 0.0);
    var acc = 0.0;
    // (the count read as the pass runs, so the levels stay a loop: unrolled, five copies of the walk slow the whole pass)
    let levels = 5 + i32(frame.resolution.x < 0.0);
    for (var l = 0; l < levels; l = l + 1) {
        let n = 1 << u32(2 * l);
        let side = 16.0 * f32(n);
        let shift = 16.0 * vec2<f32>(cc & vec2<i32>(n - 1));
        var o = o_in + shift;
        if (swap) {
            o = o.yx;
        }
        let whole = side * ULV_POSTS_K;
        let reach = min(whole, far);
        let hw = 0.07 * exp2(f32(l));
        let gain = pow(0.8, f32(l));
        let a0 = (floor(o.x / side) + step(0.0, sa)) * side;
        for (var k = 0; k < kmax; k = k + 1) {
            let a = a0 + sa * f32(k) * side;
            let tk = max((a - o.x) * inv, 0.01);
            if (tk > reach) {
                break;
            }
            let b = o.y + d.y * tk;
            let bc = round(b / side) * side;
            // (how far the ray passes from the post, and a pixel's size there; its joints, every fourth of its
            // spacing up and down, are wider than it and never under three pixels)
            let e = abs(b - bc) * across;
            let w = tk * pa;
            let hn = max(3.2 * hw, 1.5 * w);
            if (e < hn + 0.5 * w) {
                let cov = saturate((max(hw, 0.75 * w) - e) / w + 0.5);
                let covn = saturate((hn - e) / w + 0.5);
                var cp = vec2<f32>(a, bc);
                if (swap) {
                    cp = cp.yx;
                }
                cp = cp - shift;
                let outw = cp - vec2<f32>(8.0);
                // (dimmer the further off of its kind's reach, thinner than a pixel dimmer still, and not at arm's length)
                let x = tk / whole;
                let nearest = 1.0 - x * x;
                let fade = nearest * nearest * gain * smoothstep(r0 * r0, r1 * r1, dot(outw, outw)) * smoothstep(2.0, 14.0, tk * m);
                // (a number of its own; two posts in five carry a pulse now and then, running down or up)
                let h0 = fract(dot(cp, vec2<f32>(0.04717986, 0.03561502)));
                let y = cy + rd.y * tk;
                let run = y / side * 0.045 + t * (0.2 - 0.6 * h0) + h0 * 7.0;
                let pulse = smoothstep(0.93, 1.0, 1.0 - abs(fract(run) - 0.5) * 2.0) * step(fract(h0 * 5.3), 0.4);
                let wy = w / m;
                let yy = abs(y - 4.0 * side * round(y / (4.0 * side)));
                let joint = covn * saturate((max(3.2 * hw, 1.5 * wy) - yy) / wy + 0.5) * min(3.2 * hw / (1.5 * w), 1.0);
                acc = acc + (cov * min(hw / (0.75 * w), 1.0) * (1.0 + 2.2 * pulse) + 1.3 * joint) * fade;
            }
        }
    }
    return acc;
}

// ---- the lattice: its levels ----------------------------------------------------------------------------------------
// The lines of one direction of the chunk grid on a level plane, at `x` blocks across them where a pixel covers `fx`
// blocks across them: every 16 blocks, or every 64, 256... where those would be closer than some 56 pixels, one spacing
// fading into the next.
fn ulv_rule(x: f32, fx: f32) -> f32 {
    let lod = max(0.5 * log2(fx * 56.0 / 16.0), 0.0);
    let l0 = floor(lod);
    let f = lod - l0;
    let s0 = 16.0 * exp2(2.0 * l0);
    let s1 = 4.0 * s0;
    let hp = 0.75 * fx;
    let c0 = saturate((hp - abs(x - s0 * round(x / s0))) / fx + 0.5);
    let c1 = saturate((hp - abs(x - s1 * round(x / s1))) / fx + 0.5);
    return max(c0 * (1.0 - f), c1) * (1.0 - smoothstep(4.0, 5.0, lod));
}
// The light of the levels along the ray: the grid drawn again on planes far under the world, each four times as deep as
// the one before, and two high over it. `o` as for the posts, `cy` the camera's height over the last chunk's ground.
fn ulv_levels(o_in: vec2<f32>, cy: f32, rd: vec3<f32>, pa: f32, far: f32) -> f32 {
    let m = max(length(rd.xz), 1.0e-4);
    let hd = rd.xz / m;
    let ay = max(abs(rd.y), 1.0e-4);
    // (a pixel's footprint on a level plane, across each direction of lines, for a ray a block long)
    let fx = pa * sqrt(hd.y * hd.y + hd.x * hd.x / (ay * ay));
    let fz = pa * sqrt(hd.x * hd.x + hd.y * hd.y / (ay * ay));
    let o = o_in + 16.0 * vec2<f32>(ul_cc() & vec2<i32>(255));
    var acc = 0.0;
    let n = 6 + i32(frame.resolution.x < 0.0);
    for (var k = 0; k < n; k = k + 1) {
        // (four below, from 256 under the ground down to 16,384; two above)
        var y = -256.0 * exp2(2.0 * f32(k));
        var gain = pow(0.8, f32(k));
        if (k >= 4) {
            y = UL_SKY_H + 784.0 * exp2(2.0 * f32(k - 4));
            gain = 0.45;
        }
        let tk = (y - cy) / rd.y;
        if (tk > 0.0 && tk < far) {
            let p = o + rd.xz * tk;
            let lum = max(ulv_rule(p.x, fx * tk), ulv_rule(p.y, fz * tk));
            // (dimmer far along it, and where it is seen edge on)
            acc = acc + lum * gain * exp(-tk / (abs(y - cy) * 9.0 + 600.0)) * smoothstep(0.004, 0.03, ay);
        }
    }
    return acc;
}

// ---- other loaded worlds --------------------------------------------------------------------------------------------
// The void is cut into cells this big; one in three or so holds a world: a rough disc of tiles (each a square of chunks)
// some 700 to 1,900 blocks across, strata under it, a dome of its sky's glow over it. Through the strike some of them
// unload, tile by tile from the rim in to one last tile; a few of those load back as ours does; a few load in new.
const ULV_CELL: vec3<f32> = vec3<f32>(9000.0, 4600.0, 9000.0);
const ULV_ISLE_FAR: f32 = 48000.0;
// What tile `g` of world `id` is at strike second `t`: x 1 if it is there, y how long it has been falling (under 0:
// it is not), z a number of its own, w how far out it is of the world's radius.
fn ulv_isle_tile(g: vec2<i32>, id: u32, kind: u32, t0: f32, dur: f32, tr: f32, t: f32) -> vec4<f32> {
    let hg = pcg(bitcast<u32>(g.x) ^ pcg(bitcast<u32>(g.y) ^ id));
    let h1 = f32(hg & 255u) / 255.0;
    let h2 = f32((hg >> 8u) & 255u) / 255.0;
    let x = length(vec2<f32>(g) + 0.5) * tr;
    var there = select(0.0, 1.0, x < 0.8 + 0.22 * h1);
    var fall = -1.0;
    if (kind == 1u || kind == 2u) {
        // (it goes, the rim first; the tile at the middle stays)
        if (g.x != 0 || g.y != 0) {
            let s = t - (t0 + dur * (1.0 - pow(min(x, 1.0), 1.4)) + 0.7 * (h2 - 0.5));
            if (s >= 0.0) {
                fall = s;
                if (s > 1.7) {
                    there = 0.0;
                }
            }
            if (kind == 2u && t >= UL_RELOAD + 0.4 + (UL_RELOAD_LEN - 0.7) * x + 0.2 * h2) {
                there = select(0.0, 1.0, x < 0.8 + 0.22 * h1);
                fall = -1.0;
            }
        }
    } else if (kind == 3u) {
        if (t < t0 + 0.5 * dur * x + 0.3 * h2) {
            there = 0.0;
        }
    }
    return vec4<f32>(there, fall, h2, x);
}
// The land of one world along the ray: `o` the camera from the middle of its top, `rr` its radius, `tl` a tile's side.
// rgb its colour, w how far along the ray (under 0: the ray misses it).
fn ulv_isle_land(o: vec3<f32>, rd: vec3<f32>, rr: f32, tl: f32, id: u32, kind: u32, t0: f32, dur: f32, t: f32, climate: f32, voidc: vec3<f32>, small: f32) -> vec4<f32> {
    let deep = 0.42 * rr;
    let hstep = 0.2 * tl;
    let hbox = 1.06 * rr;
    let iy = 1.0 / select(rd.y, 1.0e-5, abs(rd.y) < 1.0e-5);
    let ih = vec2<f32>(1.0) / select(rd.xz, vec2<f32>(1.0e-5), abs(rd.xz) < vec2<f32>(1.0e-5));
    // (the slab its tiles can be in, falling ones too, and the square round it)
    let ya = (3.0 * hstep - o.y) * iy;
    let yb = (-deep - 0.55 * rr - o.y) * iy;
    let xa = (-hbox - o.xz) * ih;
    let xb = (hbox - o.xz) * ih;
    let lo = min(xa, xb);
    let hi = max(xa, xb);
    let ta = max(max(min(ya, yb), max(lo.x, lo.y)), 0.0);
    let tb = min(max(ya, yb), min(hi.x, hi.y));
    if (ta >= tb) {
        return vec4<f32>(0.0, 0.0, 0.0, -1.0);
    }
    let p = o + rd * (ta + 0.002 * tl);
    var g = vec2<i32>(floor(p.xz / tl));
    let st = vec2<i32>(sign(rd.xz));
    var tm = ((vec2<f32>(g) + step(vec2<f32>(0.0), rd.xz)) * tl - o.xz) * ih;
    let td = abs(tl * ih);
    var tc = ta;
    var ax = 2;
    let off = vec2<f32>(f32(id & 1023u), f32((id >> 10u) & 1023u)) * 0.37;
    let n = 26 + i32(frame.resolution.x < 0.0);
    for (var j = 0; j < n; j = j + 1) {
        let te = min(min(tm.x, tm.y), tb);
        let s = ulv_isle_tile(g, id, kind, t0, dur, tl / rr, t);
        if (s.x > 0.5) {
            // (its land: sea, plain, forest, and the world's own high ground; in steps of height)
            let gf = vec2<f32>(g);
            let biome = fvnoise(gf * 0.23 + off);
            let lift = fvnoise(gf * 0.41 + off.yx + 31.0);
            var top = floor(saturate(lift * 1.7 - 0.35) * 3.99) * hstep;
            var surf = vec3<f32>(0.33, 0.47, 0.19);
            if (biome < 0.3) {
                surf = vec3<f32>(0.12, 0.23, 0.50);
                top = 0.0;
            } else if (biome > 0.62) {
                surf = vec3<f32>(0.16, 0.31, 0.12);
            }
            if (top > 2.5 * hstep) {
                surf = mix(vec3<f32>(0.46, 0.45, 0.44), vec3<f32>(0.84, 0.87, 0.92), step(0.5, climate));
            } else if (biome > 0.45 && biome < 0.62 && climate < 0.3) {
                surf = vec3<f32>(0.68, 0.62, 0.41);
            }
            surf = mix(surf * (0.9 + 0.2 * s.z), vec3<f32>(0.25, 0.37, 0.24), small);
            // (a tile that has let go drops and darkens into the void)
            var gone = 0.0;
            var drop = 0.0;
            if (s.y >= 0.0) {
                let u = s.y / 1.7;
                drop = 0.55 * rr * u * u;
                gone = smoothstep(0.25, 1.0, u);
            }
            top = top - drop;
            let bot = -deep - drop;
            let y0 = o.y + rd.y * tc;
            let y1 = o.y + rd.y * te;
            var th = -1.0;
            var c = vec3<f32>(0.0);
            if (y0 <= top && y0 >= bot) {
                // (its side: grass or water at the lip, earth, stone, the dark stone at the bottom)
                th = tc;
                let dy = (top - y0) / deep;
                c = vec3<f32>(0.20, 0.20, 0.23);
                if (dy < 0.05) {
                    c = surf * 0.85;
                } else if (dy < 0.17) {
                    c = vec3<f32>(0.42, 0.29, 0.18);
                } else if (dy < 0.6) {
                    c = vec3<f32>(0.40, 0.40, 0.42);
                }
                c = c * select(select(0.62, 0.8, ax == 1), 0.7, ax == 2);
            } else if (y0 > top && y1 < top) {
                th = (top - o.y) * iy;
                c = surf;
            } else if (y0 < bot && y1 > bot) {
                // (its underside: the dark stone, tile by tile)
                th = (bot - o.y) * iy;
                c = vec3<f32>(0.15, 0.155, 0.19) * (0.7 + 0.6 * s.z);
            }
            if (th >= 0.0) {
                return vec4<f32>(mix(c, voidc, gone), th);
            }
        }
        if (te >= tb) {
            break;
        }
        if (tm.x < tm.y) {
            g.x = g.x + st.x;
            tm.x = tm.x + td.x;
            ax = 0;
        } else {
            g.y = g.y + st.y;
            tm.y = tm.y + td.y;
            ax = 1;
        }
        tc = te;
    }
    return vec4<f32>(0.0, 0.0, 0.0, -1.0);
}
// The other worlds along the ray from `ro` (the camera from the last chunk's middle), over `base`: rgb what shows, w
// how far off the nearest solid thing is (1e9: nothing).
fn ulv_isles(ro: vec3<f32>, rd: vec3<f32>, t: f32, base: vec3<f32>) -> vec4<f32> {
    let sd = ulv_seed() * 0x9E3779B9u + 0x55u;
    // (the cells' layers lie half a cell up and down from ours: the layer ours is in is the one level with it)
    let lift = vec3<f32>(0.0, 0.5 * ULV_CELL.y, 0.0);
    let pc = (ro + lift) / ULV_CELL;
    var ci = vec3<i32>(floor(pc));
    let st = vec3<i32>(sign(rd));
    let rdi = ULV_CELL / select(rd, vec3<f32>(1.0e-5), abs(rd) < vec3<f32>(1.0e-5));
    var tm = (vec3<f32>(ci) + step(vec3<f32>(0.0), rd) - pc) * rdi;
    let td = abs(rdi);
    var col = base;
    var glow = vec3<f32>(0.0);
    var dist = 1.0e9;
    var tin = 0.0;
    let n = 16 + i32(frame.resolution.x < 0.0);
    for (var i = 0; i < n; i = i + 1) {
        let h = pcg((bitcast<u32>(ci.x) * 73856093u) ^ (bitcast<u32>(ci.y) * 19349663u) ^ (bitcast<u32>(ci.z) * 83492791u) ^ sd);
        // (ours has four neighbours, one in each of the four cells round it, a little over its own level: some 5,600
        // to 8,200 blocks off, near enough to make out their chunks)
        let next = ci.y == 0 && (ci.x == 0 || ci.x == -1) && (ci.z == 0 || ci.z == -1);
        // (more of the others in the layer level with ours, where they are seen from the side)
        if (next || (h & 255u) < select(select(60u, 90u, abs(ci.y) == 1), 150u, ci.y == 0)) {
            let jit = vec3<f32>(f32((h >> 8u) & 255u), f32((h >> 16u) & 255u), f32(h >> 24u)) / 255.0;
            var at = 0.2 + 0.6 * jit;
            if (next) {
                at = vec3<f32>(0.44, 0.57, 0.44) + vec3<f32>(0.2, 0.13, 0.2) * jit;
                at = select(at, vec3<f32>(1.0 - at.x, at.y, 1.0 - at.z), vec3<bool>(ci.x < 0, false, ci.z < 0));
            }
            let c = (vec3<f32>(ci) + at) * ULV_CELL - lift;
            let h2 = pcg(h ^ 0x68E31DA4u);
            let k0 = f32(h2 & 255u) / 255.0;
            let k1 = f32((h2 >> 8u) & 255u) / 255.0;
            let k2 = f32((h2 >> 16u) & 255u) / 255.0;
            var k3 = f32(h2 >> 24u) / 255.0;
            var rr = 380.0 + 720.0 * k0 * k0;
            if (next) {
                rr = 760.0 + 280.0 * k0;
            }
            let oc = c - ro;
            let along = dot(oc, rd);
            let away = dot(oc, oc) - along * along;
            // (none near ours: the nearest is some 5,000 blocks off)
            if (along > 0.0 && away < 2.4 * rr * rr && dot(c, c) > 2.2e7 && along < ULV_ISLE_FAR + rr) {
                // (what it does through the strike: most stay; some unload, some of those load back; a few load in)
                var kind = 0u;
                if (k1 > 0.86) {
                    kind = 3u;
                } else if (k1 > 0.72) {
                    kind = 2u;
                } else if (k1 > 0.5) {
                    kind = 1u;
                }
                var t0 = 1.0 + 19.0 * k2;
                var dur = 6.0 + 5.0 * k3;
                if (next) {
                    // (the neighbours unload one after the other through the strike, the last down to its one tile as
                    // ours is down to its one chunk; they load back as ours does; it is day on all four)
                    kind = 2u;
                    t0 = 7.5 + 3.4 * f32((u32(ci.x + 1 + 2 * (ci.z + 1)) + (sd >> 7u)) & 3u);
                    dur = 6.8;
                    k3 = 0.5 * k3;
                }
                // (how much of it stands: its sky's dome shrinks with it)
                var stands = 1.0;
                if (kind == 1u || kind == 2u) {
                    stands = pow(saturate(1.0 - (t - t0) / dur), 1.0 / 1.4);
                    if (kind == 2u) {
                        stands = max(stands, saturate((t - UL_RELOAD - 0.4) / (UL_RELOAD_LEN - 0.7)));
                    }
                } else if (kind == 3u) {
                    stands = saturate((t - t0) / (0.5 * dur));
                }
                // (its hour: day for most, a few at dusk, some at night)
                var light = vec3<f32>(1.0);
                var sky = vec3<f32>(0.42, 0.62, 1.0);
                if (k3 > 0.8) {
                    light = vec3<f32>(0.2, 0.24, 0.38);
                    sky = vec3<f32>(0.08, 0.11, 0.3);
                } else if (k3 > 0.66) {
                    light = vec3<f32>(0.85, 0.62, 0.48);
                    sky = vec3<f32>(0.95, 0.5, 0.3);
                }
                // (further off it sinks into the dark)
                let dd = length(oc);
                let seen = exp(-dd / 34000.0) * (1.0 - smoothstep(0.72 * ULV_ISLE_FAR, ULV_ISLE_FAR, dd));
                let o = -oc;
                let tiles = select(8.0 + floor(7.0 * k2), 14.0, next);
                let land = ulv_isle_land(o, rd, rr, 2.0 * rr / tiles, h2, kind, t0, dur, t, k0 * 0.6 + k3 * 0.4, base, smoothstep(0.3, 0.75, dd * ulv_pa() * tiles / (2.0 * rr)));
                // (its sky's glow: the length of the ray inside a low ball round what stands, most of it over the land)
                let rdome = (0.3 + 0.98 * stands) * rr;
                let q = vec3<f32>(o.x, (o.y - 0.1 * rdome) * 1.5, o.z);
                let qd = vec3<f32>(rd.x, rd.y * 1.5, rd.z);
                let qa = dot(qd, qd);
                let qb = dot(q, qd);
                let disc = qb * qb - qa * (dot(q, q) - rdome * rdome);
                if (disc > 0.0 && stands > 0.0) {
                    let sq = sqrt(disc);
                    let e0 = max((-qb - sq) / qa, 0.0);
                    var e1 = (-qb + sq) / qa;
                    if (land.w >= 0.0) {
                        e1 = min(e1, land.w);
                    }
                    let thick = max(e1 - e0, 0.0) / rdome;
                    glow = glow + sky * (1.0 - exp(-0.45 * thick * thick)) * 0.62 * seen * smoothstep(0.0, 0.25, stands);
                }
                if (land.w >= 0.0) {
                    col = mix(base, land.rgb * light, seen);
                    dist = land.w;
                    break;
                }
            }
        }
        if (tm.x < tm.y && tm.x < tm.z) {
            tin = tm.x;
            tm.x = tm.x + td.x;
            ci.x = ci.x + st.x;
        } else if (tm.y < tm.z) {
            tin = tm.y;
            tm.y = tm.y + td.y;
            ci.y = ci.y + st.y;
        } else {
            tin = tm.z;
            tm.z = tm.z + td.z;
            ci.z = ci.z + st.z;
        }
        if (tin > ULV_ISLE_FAR) {
            break;
        }
    }
    return vec4<f32>(col + glow, dist);
}

// The worlds too far off to make out: a light each, a low lens of its sky's glow, most of them near level with ours
// (in three sizes of cell round the bearing and up the height, one light at most a cell). Through the strike two in
// three go dark, each at its own second, and come back on as ours loads back.
fn ulv_lights(rd: vec3<f32>, pa: f32, t: f32) -> vec3<f32> {
    let el = asin(clamp(rd.y, -1.0, 1.0));
    if (abs(el) > 1.1) {
        return vec3<f32>(0.0);
    }
    let az = atan2(rd.z, rd.x);
    let ce = cos(el);
    let sd = ulv_seed() ^ 0x3C6EF372u;
    var acc = vec3<f32>(0.0);
    let n = 3 + i32(frame.resolution.x < 0.0);
    for (var l = 0; l < n; l = l + 1) {
        let round_n = 168 >> u32(l);
        let cell = TAU / f32(round_n);
        let u = vec2<f32>(az, el) / cell;
        let g = floor(u);
        let gi = vec2<i32>(g);
        let h = pcg((bitcast<u32>((gi.x + round_n) % round_n) * 73856093u) ^ (bitcast<u32>(gi.y) * 19349663u) ^ (sd + u32(l) * 83492791u));
        let ge = (g.y + 0.5) * cell;
        if (f32(h & 1023u) / 1023.0 < 0.035 + 0.6 * exp(-ge * ge / 0.009)) {
            let h2 = pcg(h);
            let k0 = f32(h2 & 255u) / 255.0;
            let k1 = f32((h2 >> 8u) & 255u) / 255.0;
            let k2 = f32((h2 >> 16u) & 255u) / 255.0;
            let jit = vec2<f32>(f32((h >> 10u) & 255u), f32((h >> 18u) & 255u)) / 255.0;
            let dv = (u - g - 0.22 - 0.56 * jit) * cell;
            let r = pa * (1.3 + 0.25 * f32(l) + 0.5 * k0 * k0);
            let q = vec2<f32>(dv.x * ce / (1.5 * r), dv.y / r);
            let lit = 1.0 - smoothstep(0.1, 1.0, dot(q, q));
            if (lit > 0.0) {
                var on = 1.0;
                if (k1 < 0.66) {
                    let off = 1.5 + 23.0 * k2;
                    let back = UL_RELOAD + 0.5 + (UL_RELOAD_LEN - 0.2) * k0;
                    on = 1.0 - smoothstep(off, off + 0.6, t) + smoothstep(back, back + 0.5, t);
                }
                let tone = mix(vec3<f32>(0.45, 0.66, 1.0), vec3<f32>(1.0, 0.66, 0.42), step(0.93, fract(k2 * 7.0 + k1 * 3.0)));
                acc = acc + tone * lit * on * (0.2 + 0.4 * k0 * k0 + 0.06 * f32(l));
            }
        }
    }
    return acc;
}

// ---- the sign ---------------------------------------------------------------------------------------------------------
// What the void is doing is written in it: "Unloading terrain" and under it a bar, how much of the world is left, in
// the pixel font, every font pixel a cell of the chunk grid lit (a block ULV_SIGN_CELL across, a little smaller than
// its cell). Four of them hang round the world, one on each of the grid's bearings, ULV_SIGN_D from the middle of the
// last chunk and ULV_SIGN_Y over its ground, facing in; each is thrown up from a projector far below and behind it,
// the fan of its rays showing in the dark. They print in from the left as the void opens behind the horizon; as the
// world loads back the "Un" goes, cell by cell, and the bar fills. The sky comes back in front of them; as the finale
// opens (UL_FIN) they show once more through it (`ulv_sign_over`), turn to "Terrain loaded", flare as the wave leaves
// the horizon and print out.
const ULV_SIGN_D: f32 = 1280.0;
const ULV_SIGN_CELL: f32 = 16.0;
const ULV_SIGN_Y: f32 = 128.0;
const ULV_SIGN_NX: i32 = 100;
const ULV_SIGN_NY: i32 = 14;
const ULV_SIGN_ON: f32 = UL_SWEEP0 + 0.1;
const ULV_SIGN_PRINT: f32 = 1.3;
const ULV_SIGN_OFF: f32 = UL_FIN + 0.6;
const ULV_SIGN_TEXT: vec3<f32> = vec3<f32>(0.80, 0.92, 1.0);
const ULV_SIGN_BAR: vec3<f32> = vec3<f32>(0.42, 1.0, 0.60);
// (the projector: this far under the sign's foot and behind its face)
const ULV_SIGN_PY: f32 = 1300.0;
const ULV_SIGN_PW: f32 = 700.0;
// When column `i` of the sign prints in.
fn ulv_sign_col(i: f32) -> f32 {
    return ULV_SIGN_ON + ULV_SIGN_PRINT * i / f32(ULV_SIGN_NX);
}
// Cell (i, j) of the sign (from its left, and up from its foot) at strike second `t`: x how bright it is (0: nothing
// there), y what it is: 0 the text's, 1 the bar's, z how full a cell of the bar is.
fn ulv_sign_cell(i: i32, j: i32, t: f32) -> vec3<f32> {
    if (i < 0 || i >= ULV_SIGN_NX || j < 0 || j >= ULV_SIGN_NY || (j > 1 && j < 6)) {
        return vec3<f32>(0.0);
    }
    let h = pcg(bitcast<u32>(i) * 0x9E3779B9u ^ pcg(bitcast<u32>(j) + 0x51u));
    let h0 = f32(h & 1023u) / 1023.0;
    let h1 = f32((h >> 10u) & 1023u) / 1023.0;
    let on = t - ulv_sign_col(f32(i)) - 0.45 * h0;
    let off = ULV_SIGN_OFF + 0.5 * h1 - t;
    if (on <= 0.0 || off <= 0.0) {
        return vec3<f32>(0.0);
    }
    var lit = 0.0;
    var kind = 0.0;
    var fill = 0.0;
    var flash = 0.0;
    if (j >= 6) {
        // (the text: "Unloading terrain", and "Loading terrain" under the same last letters as the world loads back,
        // each cell turning at its own moment)
        let g = vec2<i32>(i - 7, 13 - j);
        let m = t - UL_RELOAD - 0.6 * h0;
        if (m < 0.25) {
            lit = select(0.0, 1.0, ul_text(g, 0));
        }
        if (m > 0.0) {
            let now_lit = select(0.0, 1.0, ul_text(g - vec2<i32>(9, 0), 1));
            flash = abs(now_lit - lit) * exp(-m / 0.12);
            lit = mix(lit, now_lit, smoothstep(0.0, 0.25, m));
        }
        // (and once it is all back: "Terrain loaded")
        let m2 = t - UL_FIN - 0.05 - 0.18 * h0;
        if (m2 > 0.0) {
            let end_lit = select(0.0, 1.0, ul_text(g - vec2<i32>(6, 0), 2));
            flash = max(flash, abs(end_lit - lit) * exp(-m2 / 0.12));
            lit = mix(lit, end_lit, smoothstep(0.0, 0.1, m2));
        }
    } else {
        // (the bar: what is left of the world, then what is back of it; its empty cells stay faintly there)
        var left = 1.0 - saturate((t - UL_SWEEP0) / (UL_T1 - UL_SWEEP0));
        if (t >= UL_RELOAD) {
            // (full as the far sky locks back in front of it)
            left = saturate((t - UL_RELOAD) / (UL_RELOAD_LEN - 1.0));
        }
        let x = left * f32(ULV_SIGN_NX) - f32(i);
        fill = saturate(x);
        lit = 1.0;
        // (the cell the bar's end is in burns brighter)
        flash = 0.6 * saturate(1.0 - abs(x - 0.5) * 0.5);
        kind = 1.0;
    }
    if (lit <= 0.0) {
        return vec3<f32>(0.0);
    }
    // (it flares as it prints and settles; now and then a cell dims for a moment)
    var born = smoothstep(0.0, 0.1, on) * (1.0 + 1.5 * exp(-on / 0.14)) * smoothstep(0.0, 0.25, off);
    // (its last beat: all of it flares as the finale's wave leaves the horizon)
    born = born * (1.0 + 1.3 * smoothstep(UL_FIN, UL_FIN_GO, t) * exp(-max(t - UL_FIN_GO, 0.0) / 0.3));
    let ph = fract(t * 0.7 + h1 * 23.0);
    let dip = smoothstep(0.90, 0.94, ph) * (1.0 - smoothstep(0.96, 1.0, ph));
    return vec3<f32>(lit * born * (1.0 - 0.5 * dip) * (1.0 + 1.4 * flash), kind, fill);
}
// The signs along the ray: `o` the camera from the middle of the last chunk on its ground, `far` how far the ray
// goes before something solid. `col` and `a`: the lit cell it meets, to lay over what is behind; `d` how far off that
// is (1e9: none); `glow`: light to add (the haze round the text and the projector's rays).
struct UlvSign {
    col: vec3<f32>,
    a: f32,
    d: f32,
    glow: vec3<f32>,
    haze: f32,
}
fn ulv_sign(o: vec3<f32>, rd: vec3<f32>, far: f32, pa: f32, frag: vec2<f32>, t: f32) -> UlvSign {
    var out = UlvSign(vec3<f32>(0.0), 0.0, 1.0e9, vec3<f32>(0.0), 0.0);
    if (t < ULV_SIGN_ON - 0.4 || t > ULV_SIGN_OFF + 0.6) {
        return out;
    }
    let half = 0.5 * f32(ULV_SIGN_NX) * ULV_SIGN_CELL;
    let lo = vec3<f32>(-half, ULV_SIGN_Y, ULV_SIGN_D);
    let hi = vec3<f32>(half, ULV_SIGN_Y + f32(ULV_SIGN_NY) * ULV_SIGN_CELL, ULV_SIGN_D + ULV_SIGN_CELL);
    // (all of it comes up as the void opens and goes as the world is back)
    let there = smoothstep(ULV_SIGN_ON - 0.4, ULV_SIGN_ON + 0.5, t) * (1.0 - smoothstep(ULV_SIGN_OFF, ULV_SIGN_OFF + 0.6, t));
    // (the two signs the ray runs towards: the one east or west, the one south or north; each in its own axes, x to
    // its right as it is read, y up, z through it from its face)
    let nk = 2 + i32(frame.resolution.x < 0.0);
    for (var k = 0; k < nk; k = k + 1) {
        var q = vec3<f32>(0.0);
        var d = vec3<f32>(0.0);
        if (k == 0) {
            let s = select(-1.0, 1.0, rd.x > 0.0);
            q = vec3<f32>(s * o.z, o.y, s * o.x);
            d = vec3<f32>(s * rd.z, rd.y, s * rd.x);
        } else {
            let s = select(-1.0, 1.0, rd.z > 0.0);
            q = vec3<f32>(-s * o.x, o.y, s * o.z);
            d = vec3<f32>(-s * rd.x, rd.y, s * rd.z);
        }
        if (d.z < 1.0e-4) {
            continue;
        }
        let inv = vec3<f32>(1.0) / select(d, vec3<f32>(1.0e-6), abs(d) < vec3<f32>(1.0e-6));
        // the projector's rays: the stretch of the ray inside the pyramid from the projector up to the sign, lit the
        // more the nearer the projector, in streaks, one to a column of the sign
        let ap = vec3<f32>(0.0, lo.y - ULV_SIGN_PY, lo.z + ULV_SIGN_PW);
        let zb = -ULV_SIGN_PW;
        let x0 = q - ap;
        // (inside: x * zb >= half * z and x * zb <= -half * z, the same up and down, and z between zb and 0)
        var s0 = 0.0;
        var s1 = far;
        let hy0 = lo.y - ap.y;
        let hy1 = hi.y - ap.y;
        let fa = vec4<f32>(x0.x * zb + half * x0.z, -x0.x * zb + half * x0.z, x0.y * zb - hy0 * x0.z, -x0.y * zb + hy1 * x0.z);
        let fb = vec4<f32>(d.x * zb + half * d.z, -d.x * zb + half * d.z, d.y * zb - hy0 * d.z, -d.y * zb + hy1 * d.z);
        // (each side: fa + fb * s <= 0 inside)
        for (var e = 0; e < 4; e = e + 1) {
            if (abs(fb[e]) < 1.0e-6) {
                if (fa[e] > 0.0) {
                    s1 = -1.0;
                }
            } else {
                let sx = -fa[e] / fb[e];
                if (fb[e] > 0.0) {
                    s1 = min(s1, sx);
                } else {
                    s0 = max(s0, sx);
                }
            }
        }
        s0 = max(s0, (zb - x0.z) * inv.z);
        s1 = min(s1, -x0.z * inv.z);
        var rays = 0.0;
        if (s1 > s0) {
            let n = 4 + i32(frame.resolution.x < 0.0);
            let ds = (s1 - s0) / f32(n);
            let jit = ign(frag);
            for (var m = 0; m < n; m = m + 1) {
                let x = x0 + d * (s0 + (f32(m) + jit) * ds);
                // (how far from the projector towards the sign, and the column of the sign its ray ends on)
                let u = x.z / zb;
                let ci = (x.x / max(u, 1.0e-3) + half) / ULV_SIGN_CELL;
                let hc = fh21(vec2<f32>(floor(ci), 7.0 + floor(t * 1.5 + fh21(vec2<f32>(floor(ci), 3.0)) * 9.0)));
                let on = smoothstep(0.0, 0.5, t - ulv_sign_col(ci) + 0.3);
                // (a streak a column, soft at its edges; brighter towards the projector, where the rays crowd)
                let streak = (0.35 + 0.65 * hc) * (0.6 + 0.4 * sin(fract(ci) * 3.14159));
                rays = rays + on * streak * min(1.0 / (u * u + 0.004), 60.0) * ds;
            }
        }
        // (and the projector itself: a point of light)
        let near = dot(x0, x0) - dot(x0, d) * dot(x0, d);
        let size = 9.0 + 2.0 * pa * length(x0);
        var lamp = 0.0;
        if (dot(x0, d) < 0.0 && length(x0) < far) {
            lamp = exp(-near / (size * size)) + 0.25 * exp(-sqrt(near) / (6.0 * size));
        }
        out.glow = out.glow + (ULV_LINE * (1.0 - exp(-rays * 0.00026)) * 1.5 + vec3<f32>(0.62, 0.82, 1.0) * lamp) * there;

        // the sign itself: the slab its cells lie in, walked a cell at a time
        let ta = (lo - q) * inv;
        let tb = (hi - q) * inv;
        let tn = min(ta, tb);
        let tf = max(ta, tb);
        let t0 = max(max(tn.x, tn.y), max(tn.z, 0.0));
        let t1 = min(min(tf.x, tf.y), min(tf.z, far));
        if (t0 >= t1) {
            continue;
        }
        // (the haze of light the text hangs in: thicker where the ray crosses it at a slant, scan lines running up it)
        let pm = q + d * (0.5 * (t0 + t1));
        let row = (pm.y - lo.y) / ULV_SIGN_CELL;
        let band = 0.75 + 0.25 * sin(row * 6.2832 - t * 2.4) + 0.5 * smoothstep(0.8, 1.0, sin(row * 0.45 - t * 1.1));
        let printed = smoothstep(0.0, 0.5, t - ulv_sign_col((pm.x + half) / ULV_SIGN_CELL));
        let edge = smoothstep(0.0, 3.0 * ULV_SIGN_CELL, half - abs(pm.x)) * smoothstep(0.0, 2.0, min(row, f32(ULV_SIGN_NY) - row));
        let haze = band * printed * edge * there * min((t1 - t0) / ULV_SIGN_CELL, 3.0);
        out.glow = out.glow + ULV_LINE * 0.085 * haze;
        out.haze = out.haze + haze;
        let p0 = q + d * (t0 + 0.01);
        var ci = vec2<i32>(floor((p0.xy - lo.xy) / ULV_SIGN_CELL));
        let st = vec2<i32>(sign(d.xy));
        var tm = ((vec2<f32>(ci) + step(vec2<f32>(0.0), d.xy)) * ULV_SIGN_CELL + lo.xy - q.xy) * inv.xy;
        let td = abs(ULV_SIGN_CELL * inv.xy);
        let nc = 6 + i32(frame.resolution.x < 0.0);
        for (var n = 0; n < nc; n = n + 1) {
            let te = min(min(tm.x, tm.y), t1);
            let cell = ulv_sign_cell(ci.x, ci.y, t);
            if (cell.x > 0.0) {
                // (its block: a little smaller than the cell across and up, as deep as the slab)
                let gap = 0.125 * ULV_SIGN_CELL;
                let bl = vec3<f32>(lo.xy + vec2<f32>(ci) * ULV_SIGN_CELL + gap, lo.z);
                let bh = vec3<f32>(bl.xy + ULV_SIGN_CELL - 2.0 * gap, hi.z);
                let ba = (bl - q) * inv;
                let bb = (bh - q) * inv;
                let bn = min(ba, bb);
                let bf = max(ba, bb);
                let th = max(max(bn.x, bn.y), bn.z);
                if (th < min(min(bf.x, bf.y), bf.z) && th > 0.0 && th < far) {
                    let foot = th * pa;
                    var tone = mix(ULV_SIGN_TEXT, ULV_SIGN_BAR, cell.y);
                    var shade = 1.0;
                    if (bn.z >= bn.x && bn.z >= bn.y) {
                        // (its face: brighter round its rim where it is big enough to show, soft at its edge)
                        let pl = q.xy + d.xy * th - 0.5 * (bl.xy + bh.xy);
                        let e = 0.5 * (bh.x - bl.x) - max(abs(pl.x), abs(pl.y));
                        shade = (0.82 + 0.45 * (1.0 - smoothstep(0.0, 1.6, e)) * (1.0 - smoothstep(0.25, 0.9, foot))) * saturate(e / foot + 0.6);
                    } else if (bn.x > bn.y) {
                        shade = 0.5;
                    } else {
                        shade = select(0.34, 0.66, d.y < 0.0);
                    }
                    var cover = 0.94;
                    if (cell.y > 0.5) {
                        // (an empty cell of the bar is only the lattice's own colour, and seen through)
                        tone = mix(ULV_LINE * 0.8, ULV_SIGN_BAR, cell.z);
                        cover = 0.5 + 0.44 * cell.z;
                    }
                    out.col = tone * min(cell.x, 2.4) * shade;
                    out.a = saturate(cell.x * 1.2) * cover;
                    out.d = th;
                    return out;
                }
            }
            if (te >= t1) {
                break;
            }
            if (tm.x < tm.y) {
                ci.x = ci.x + st.x;
                tm.x = tm.x + td.x;
            } else {
                ci.y = ci.y + st.y;
                tm.y = tm.y + td.y;
            }
        }
    }
    return out;
}

// The finale's last beat on the sign: the sky is back in front of it, and it shows once more through it, over what the
// pixel shows (`col`, `reach` blocks off): the sky behind it dark as the void was, its cells and its light over that.
fn ulv_sign_over(col: vec3<f32>, rd: vec3<f32>, reach: f32, frag: vec2<f32>, t: f32) -> vec3<f32> {
    if (t < UL_FIN - 0.45 || t > ULV_SIGN_OFF + 0.6) {
        return col;
    }
    let cam = ul_lcam();
    let mid = ul_mid();
    let o = cam.xz;
    let sign = ulv_sign(vec3<f32>(o.x - 8.0, cam.y - mid.y + 1.0, o.y - 8.0), rd, reach, ulv_pa(), frag, t);
    let show = smoothstep(UL_FIN - 0.45, UL_FIN + 0.15, t);
    var c = mix(col, vec3<f32>(0.016, 0.036, 0.095), 0.7 * saturate(sign.haze * 0.9) * show);
    c = mix(c, sign.col, sign.a * show);
    return c + sign.glow * show;
}

// What is behind the world along the unit ray `rd` from the camera (`ul_lcam()`), at pixel `frag`, strike second `t`:
// rgb its colour, w how far off the sign's lit cell is where the pixel shows one (1e9: none; what falls further off
// than that is behind it). Called outside uniform control flow: sample with textureSampleLevel only.
fn ulv_void(rd: vec3<f32>, frag: vec2<f32>, t: f32) -> vec4<f32> {
    let cam = ul_lcam();
    let mid = ul_mid();
    let pa = ulv_pa();
    let base = ulv_base(rd);
    let isles = ulv_isles(vec3<f32>(cam.x - 8.0, cam.y - mid.y, cam.z - 8.0), rd, t, base);
    var c = isles.rgb;
    if (isles.w > 1.0e8) {
        c = c + ulv_lights(rd, pa, t);
    }
    let o = cam.xz;
    let cy = cam.y - mid.y;
    // (the sign hangs in front of the other worlds; the lattice's lines nearer than a lit cell of it cross it, those
    // behind it are hidden)
    let sign = ulv_sign(vec3<f32>(o.x - 8.0, cy + 1.0, o.y - 8.0), rd, isles.w, pa, frag, t);
    c = mix(c, sign.col, sign.a) + sign.glow;
    let far = min(isles.w, select(1.0e9, sign.d, sign.a > 0.5));
    // (the lattice stands where the world has gone: behind the front as it comes in, and gone again as it loads back)
    let rf = 16.0 * ulv_ring(select(t - 0.35, t, t >= UL_RELOAD));
    let lines = ulv_levels(o, cy, rd, pa, far) * 0.22 + ulv_posts(o, cy, rd, pa, rf, far, t) * 0.7;
    c = c + ULV_LINE * (1.0 - exp(-lines));
    return vec4<f32>(max(c + (ign(frag) - 0.5) * (1.5 / 255.0), vec3<f32>(0.0)), select(1.0e9, sign.d, sign.a > 0.5));
}

// ---- the sky's plates -----------------------------------------------------------------------------------------------
// A tile of the sky that has let go is a slab the size of its tile and a few blocks thick, its underside on the sky's
// plane as it leaves. Most swing down from one edge that holds a moment longer, then come free turning as they were
// (the rest turn about a diagonal from the start); each falls under its own weight against the air, slower than the
// land, turning about one level axis so it stays inside its own tile's column: a ray tries only the tile it is under.
// (it starts down at four fifths of the land's pull and settles to a steady fall; drawn this long, by when it is some
// 500 blocks under where it hung)
const ULV_TAU: f32 = 5.5;
const ULV_VT: f32 = 0.8 * UL_G * ULV_TAU;
const ULV_LIFE: f32 = 12.0;
// (as the world loads back a plate does nothing until the wave is all but on it: its way up into its place takes
// ULV_RISE near the middle and up to ULV_RISE_FAR longer for the furthest (`ulv_rise_len`), and ULV_RISE_MID longer
// for the first of all, the ones over the middle, which are seen all the way up and lock before the next set off.
// So what is on its way up at any moment is a ring, lowest at its outer edge, and the ring runs outward. Each plate's
// own way is up to ULV_RISE_VAR of that shorter or longer (`ulv_rise_of`), none setting off before the reload. One
// long gone comes up from ULV_UP seconds of fall down (and up to ULV_UP_MORE more, by its own number), some 460 to
// 500 blocks under the sky's plane: well under the land, out of the dark it went into; it leaves at ULV_UP_V times
// an even pace (`ulv_up`))
const ULV_RISE: f32 = 0.66;
const ULV_RISE_FAR: f32 = 0.5;
const ULV_RISE_MID: f32 = 0.22;
const ULV_RISE_VAR: f32 = 0.1;
const ULV_UP: f32 = 11.0;
const ULV_UP_MORE: f32 = 0.6;
const ULV_UP_V: f32 = -2.6;
// (the sky's tiles further out than this, in chunks, all let go together: they come down as one sheet)
const ULV_SHEET: f32 = UL_DF + 100.0;
const ULV_SHEET_T: f32 = UL_SWEEP0 + 0.35 - 0.075;
fn ulv_fall(u: f32) -> f32 {
    return ULV_VT * (u - ULV_TAU * (1.0 - exp(-u / ULV_TAU)));
}
// How long the way up of a plate `d` chunks out takes, and how far out the plates are whose way up has begun by `tt`
// (their own lateness aside).
fn ulv_rise_len(d: f32) -> f32 {
    return ULV_RISE + ULV_RISE_FAR * d / (d + UL_BACK_D) + select(0.0, ULV_RISE_MID, d <= UL_BACK_MID);
}
fn ulv_rise_of(hb: u32, d: f32, w: UlWhen) -> f32 {
    return min(ulv_rise_len(d) * (1.0 + ULV_RISE_VAR * (f32((hb >> 4u) & 255u) / 127.5 - 1.0)), w.back - UL_RELOAD - 0.05);
}
// (the longest of them counted)
fn ulv_rise_d(tt: f32) -> f32 {
    let k = 1.0 + ULV_RISE_VAR;
    let d = ul_wave_d(tt - UL_RELOAD - UL_BACK0 + k * ULV_RISE + 0.06, UL_BACK_RUN - k * ULV_RISE_FAR);
    return max(d, select(0.0, UL_BACK_MID, tt > UL_RELOAD));
}
// The second of its fall something on its way back up shows, `u` of the way (0 to 1) from `s0` seconds of fall to its
// seat: `v0` how fast that second was changing as it set off (over the whole way). One long gone leaves fast and has
// most of its way behind it early; all of them come into their seats still moving (as the second's 0.8th power: the
// last blocks in a few hundredths of a second, an edge-held plate swinging shut at an even turn) and stop there.
fn ulv_up(s0: f32, v0: f32, u: f32) -> f32 {
    let k = 1.0 - u;
    return pow(k, 0.8) * (s0 + (v0 + 0.8 * s0) * u * k * k);
}
// The sky's missing texture at `p` on its plane (blocks), where a pixel covers `foot` blocks: its squares of four
// blocks, and their even mix where they would be smaller than a pixel.
fn ulv_checker(p: vec2<f32>, foot: f32) -> vec3<f32> {
    let k = vec2<i32>(floor(p / 4.0));
    let c = select(vec3<f32>(0.0), vec3<f32>(0.97, 0.0, 0.86), ((k.x + k.y) & 1) == 0);
    return mix(c, vec3<f32>(0.485, 0.0, 0.43), smoothstep(1.0, 3.6, foot));
}
// The sky's own colour where the point `p0` (from the camera) of its plane hung: the game's sky there (its clouds
// too), read off the picture. A point off the picture takes the sky at the picture's nearest edge, shifted as the
// plain sky (the fog's colour running into the sky's by height) shifts from there to the point's own bearing, so a
// plate keeps its colour as the camera turns away from where it hung; with no sky on the picture there, the plain sky.
fn ulv_plain_sky(dy: f32) -> vec3<f32> {
    return mix(frame.fog_color.rgb, frame.sky_color.rgb, saturate(dy * 3.0));
}
fn ulv_sky_at(p0: vec3<f32>) -> vec3<f32> {
    let plain = ulv_plain_sky(normalize(p0).y);
    let clip = frame.projection * frame.view * vec4<f32>(p0, 1.0);
    if (clip.w <= 0.0) {
        return plain;
    }
    let at = vec2<f32>(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5);
    let uv = clamp(at, vec2<f32>(0.002), vec2<f32>(0.998));
    // (the game's clouds are in the depth: what lies in their layer went with the sky's tile too)
    let depth = depth_at(uv);
    var sky_px = is_sky(depth);
    if (!sky_px) {
        sky_px = abs(ul_lcam().y + world_offset(uv, depth).y - UL_CLOUD_Y) < 6.0;
    }
    if (!sky_px) {
        return plain;
    }
    let seen = textureSampleLevel(scene_color, nearest_sampler, uv, 0.0).rgb;
    let edge = ulv_plain_sky(normalize(world_offset(uv, 0.5)).y);
    return seen * clamp(plain / max(edge, vec3<f32>(0.004)), vec3<f32>(0.5), vec3<f32>(2.0));
}
// Where a plate is `s` seconds after it let go: how far its middle is from where it hung (y down is negative), the
// angle it has turned and the level axis it turns about.
struct UlvPose {
    off: vec3<f32>,
    ang: f32,
    ax: vec2<f32>,
}
fn ulv_pose(hb: u32, side: f32, s: f32) -> UlvPose {
    let u = max(s - UL_GIVE, 0.0);
    let r0 = f32(hb & 255u) / 255.0;
    let r1 = f32((hb >> 8u) & 255u) / 255.0;
    var o: UlvPose;
    if (((hb >> 24u) & 3u) != 0u) {
        // (one edge holds: it swings down about it, lets go at `at`, and falls on turning as fast as it was)
        let e = (hb >> 26u) & 3u;
        let nrm = select(select(vec2<f32>(0.0, -1.0), vec2<f32>(0.0, 1.0), e == 2u), select(vec2<f32>(-1.0, 0.0), vec2<f32>(1.0, 0.0), e == 0u), e < 2u);
        let acc = 1.2 * UL_G / side * (0.45 + 0.4 * r0);
        let at = 0.12 + 0.24 * r1;
        let ur = sqrt(2.0 * at / acc);
        let wr = acc * ur;
        let hold = min(u, ur);
        let ah = 0.5 * acc * hold * hold;
        let free = u - hold;
        let ex = 1.0 - exp(-free / ULV_TAU);
        o.ang = ah + wr * free;
        o.ax = vec2<f32>(-nrm.y, nrm.x);
        let down = 0.5 * side * sin(ah) + 0.5 * side * wr * cos(at) * ULV_TAU * ex + ULV_VT * (free - ULV_TAU * ex);
        let inw = 0.5 * side * (1.0 - cos(ah)) * exp(-free / 1.5);
        o.off = vec3<f32>(nrm.x * inw, -down, nrm.y * inw);
    } else {
        let w = (10.0 / side + 0.12) * (0.6 + 0.8 * r0) * select(-1.0, 1.0, (hb & 0x10000000u) != 0u);
        o.ang = w * (u - 1.2 * (1.0 - exp(-u / 1.2)));
        o.ax = vec2<f32>(0.70710678, select(-0.70710678, 0.70710678, (hb & 0x4000000u) != 0u));
        o.off = vec3<f32>(0.0, -ulv_fall(u), 0.0);
    }
    return o;
}
// The second of its fall a plate shows at strike second `t` (`w` when its tile goes and is back, `rl` how long its way
// up takes: `ulv_rise_len`; `ulv_pose` of that second is where the plate is). As it falls, the seconds since it let
// go. As the world loads back, over the `rl` seconds before its tile is back, its fall played backwards into its
// seat, tumble and all, some ten times as fast as it fell (`ulv_up`): a plate long gone comes up out of the dark
// from ULV_UP seconds of fall down, quickest deep down, and is still coming fast as it reaches its place; one still
// falling as it is called back (the last few round the middle) falls on a moment, is slowed, turned and brought up
// from where it was, with no jump in its speed. It is in its seat, exactly, as its tile is back.
fn ulv_long_gone(w: UlWhen, rl: f32) -> bool {
    return w.back - rl - w.out >= ULV_LIFE;
}
fn ulv_sp(hb: u32, w: UlWhen, rl: f32, t: f32) -> f32 {
    let x = (t - w.back + rl) / rl;
    if (x <= 0.0) {
        return t - w.out;
    }
    var s0 = w.back - rl - w.out;
    var v0 = rl;
    if (s0 >= ULV_LIFE) {
        s0 = ULV_UP + ULV_UP_MORE * f32((hb >> 12u) & 255u) / 255.0;
        v0 = ULV_UP_V * s0;
    }
    return ulv_up(s0, v0, min(x, 1.0));
}
// The anchor: where the player is, as the mod gives it every tick (strike/unloading.rs's `UlAnchor`, words ULA_WORD to
// 15 of the table): eased after them, never jumping, no faster than a walk; where they will be three seconds on at
// the speed they are going; its height; how much of the dodge is on (none while the anchor is put somewhere else);
// and the places it was kept at every ULA_EVERY seconds (the last eight). Without the mod's words (the preview) the
// camera stands in for all of it. Places are x and z from the tiles' origin, heights from the sky's plane.
const ULA_MAGIC: u32 = 0x554C4100u;
const ULA_WORD: u32 = 3u;
const ULA_EVERY: f32 = 2.0;
struct UlvAnchor {
    at: vec2<f32>,
    ahead: vec2<f32>,
    y: f32,
    on: f32,
    kept: i32,
}
fn ulv_place(w: u32) -> vec2<f32> {
    return vec2<f32>(f32(bitcast<i32>(w << 16u) >> 16u), f32(bitcast<i32>(w) >> 16u)) / 16.0;
}
fn ulv_anchor(eye: vec3<f32>, ys: f32) -> UlvAnchor {
    var a = UlvAnchor(eye.xz, eye.xz, eye.y, 1.0, -1);
    if (arrayLength(&mod_data) > 15u && (mod_data[ULA_WORD] & 0xFFFFFF00u) == ULA_MAGIC) {
        a.on = f32(mod_data[ULA_WORD] & 255u) / 255.0;
        a.kept = i32(mod_data[ULA_WORD + 1u] & 0xFFFFFFu);
        a.y = bitcast<f32>(mod_data[ULA_WORD + 2u]) - ys;
        a.at = ulv_place(mod_data[ULA_WORD + 3u]);
        a.ahead = ulv_place(mod_data[ULA_WORD + 4u]);
    }
    return a;
}
// (the place kept as the `k`th: the oldest still kept if that one is older)
fn ulv_kept(a: UlvAnchor, k: i32) -> vec2<f32> {
    if (a.kept < 0) {
        return a.at;
    }
    return ulv_place(mod_data[ULA_WORD + 5u + (u32(clamp(k, max(a.kept - 7, 0), a.kept)) & 7u)]);
}
// A plate never touches the player, and is never seen to get out of their way. The player is a body ULV_BODY blocks
// round the line from their eye to their feet, taken to be anywhere within ULV_ROAM of the anchor or of the way from
// it to where they are heading (the anchor is the mod's, eased: a plate is moved by where that is, never by the live
// camera, so it drifts at most at the anchor's pace whatever the player does). A plate whose fall would bring any of
// its slab into that is moved aside, level, by just what it takes to pass by: across its turning axis (by how wide it
// will lie when it comes level with them: its slab's whole footprint, as it will be turned then and while it
// passes), or past its end where that is nearer. Which side of them it goes is settled once, from the place the
// anchor was kept at just after the plate let go (or as it started back up), and kept to: one who then walks across
// under it pushes it further the same way, at their pace, never from one side of them to the other; past its middle
// by more than a few blocks it stops giving way (and comes back once they are out the far side). The move comes in
// early, while the plate is still high (from 210 blocks off up or down, all of it by 45), never in the plate's first
// moments, and goes again as it leaves; a plate that would miss is not moved at all. What is left (one who runs under
// a plate at the last moment) is not drawn close to the body (`ulv_plates`: it thins away round them). `lo` the
// tile's low corner; the plate's move, in blocks (x, z).
const ULV_BODY: f32 = 4.0;
const ULV_ROAM: f32 = 4.0;
fn ulv_dodge(hb: u32, side: f32, lo: vec2<f32>, w: UlWhen, rl: f32, an: UlvAnchor, t: f32) -> vec2<f32> {
    let thick = 3.0 + side / 24.0;
    let sp = ulv_sp(hb, w, rl, t);
    let first = smoothstep(0.0, 1.0 + side / 48.0, sp) * an.on;
    if (first <= 0.0) {
        return vec2<f32>(0.0);
    }
    let p0 = ulv_pose(hb, side, sp);
    // (its middle from the body's, up, and how far apart the two are up and down: under 0, level with each other)
    let yb = an.y - 0.81 - (0.5 * thick + p0.off.y);
    let sc = abs(vec2<f32>(sin(p0.ang), cos(p0.ang)));
    let hbd = ULV_BODY + 0.81;
    let gap = abs(yb) - 0.5 * (side * sc.x + thick * sc.y) - hbd;
    let rise0 = w.back - rl;
    let near = 1.0 - smoothstep(45.0, 210.0, gap);
    if (near <= 0.0) {
        return vec2<f32>(0.0);
    }
    // (the place kept it takes its side from: the first after it let go, or, long gone and on its way back up, the
    // last before it started; nothing of the move before that place has come)
    var kt = floor(w.out / ULA_EVERY) + 1.0;
    if (t >= rise0 && ulv_long_gone(w, rl)) {
        kt = floor(rise0 / ULA_EVERY);
    }
    let have = smoothstep(0.0, 0.8, t - kt * ULA_EVERY) * select(1.0, 0.0, an.kept >= 0 && i32(kt) > an.kept);
    if (have <= 0.0) {
        return vec2<f32>(0.0);
    }
    // (how it is moving, and so how it will be turned when it comes level with them, and how far it turns as it passes)
    let p1 = ulv_pose(hb, side, ulv_sp(hb, w, rl, t + 0.1));
    let vy = (p1.off.y - p0.off.y) * 10.0;
    let om = (p1.ang - p0.ang) * 10.0;
    var tr = 0.0;
    if (yb * vy > 0.0) {
        tr = min(yb / vy, 3.0) * smoothstep(2.0, 12.0, abs(vy));
    }
    let da = abs(om) * (min((0.5 * sqrt(side * side + thick * thick) + hbd) / max(abs(vy), 12.0), 1.2) + 0.25 * tr);
    let ang = p0.ang + om * tr;
    // (the anchor and where they are heading, from its middle, along its axis and across it)
    let nrm = vec2<f32>(-p0.ax.y, p0.ax.x);
    let mid = lo + 0.5 * side;
    let pa = an.at - mid - p0.off.xz;
    let pq = an.ahead - mid - p0.off.xz;
    let par = vec2<f32>(dot(pa, p0.ax), dot(pq, p0.ax));
    let perp = vec2<f32>(dot(pa, nrm), dot(pq, nrm));
    let rb = ULV_BODY + ULV_ROAM;
    // (how far it reaches along its axis, and how wide it is across it where the player is: one that turns about a
    // diagonal is a diamond along it, widest at its middle and a point at each end)
    var reach = 0.5 * side;
    var across_w = side;
    if (((hb >> 24u) & 3u) == 0u) {
        reach = 0.70710678 * side;
        let par_near = select(min(abs(par.x), abs(par.y)), 0.0, par.x * par.y <= 0.0);
        across_w = 2.0 * clamp(reach - par_near + 0.42 * rb, 0.0, reach);
    }
    // (its footprint across its axis: the widest over that turn)
    let diag = sqrt(across_w * across_w + thick * thick);
    let a0 = atan2(thick, across_w);
    let u1 = abs(fract((ang - a0) / 3.14159265 + 0.5) - 0.5) * 3.14159265;
    let u2 = abs(fract((ang + a0) / 3.14159265 + 0.5) - 0.5) * 3.14159265;
    // (on its way back up it turns too fast to tell: its widest)
    let hw = 0.5 * diag * mix(max(cos(max(u1 - da, 0.0)), cos(max(u2 - da, 0.0))), 1.0, smoothstep(rise0, rise0 + 0.4, t));
    // (how far they reach in over its ends, and across it)
    let over = min(reach + rb - min(par.x, par.y), max(par.x, par.y) + rb + reach);
    let need = hw + rb - select(min(abs(perp.x), abs(perp.y)), 0.0, perp.x * perp.y <= 0.0);
    if (over <= 0.0 || need <= 0.0) {
        return vec2<f32>(0.0);
    }
    // (across: away from the side they were on, by what clears the nearest of their way; no further than a little
    // past its own middle, and back again once all of their way is out the far side)
    let sd = select(-1.0, 1.0, dot(ulv_kept(an, i32(kt)) - mid, nrm) >= 0.0);
    let dn = min(sd * perp.x, sd * perp.y);
    let df = max(sd * perp.x, sd * perp.y);
    let m = clamp(hw + rb - dn, 0.0, hw + rb + 4.0) * (1.0 - smoothstep(4.0, hw + rb, -df));
    let across = -sd * m * smoothstep(0.0, 2.0 * rb, over);
    // (past its end, where they reach in over it by no more than their own width)
    var along = over;
    if (over > rb) {
        along = rb * (1.0 - smoothstep(rb, 2.0 * rb, over));
    }
    along = -sign(par.x + par.y) * along * smoothstep(0.0, rb, need);
    return (nrm * across + p0.ax * along) * (near * first * have);
}
// `v` turned by `ang` about the level axis `ax` (its x and z).
fn ulv_turn(v: vec3<f32>, ax: vec2<f32>, cs: vec2<f32>) -> vec3<f32> {
    let cr = vec3<f32>(-ax.y * v.y, ax.y * v.x - ax.x * v.z, ax.x * v.y);
    let al = ax.x * v.x + ax.y * v.z;
    return v * cs.x + cr * cs.y + vec3<f32>(ax.x, 0.0, ax.y) * (al * (1.0 - cs.x));
}
// What a plate shows at a point of it: `p0` where that point hung (from the camera), `pw` the point's own place on the
// sky's plane (blocks, the world's), `face` 0 its underside (the sky's), 1 its back, 2 an edge (`up`: how far up the
// edge, 0 at the sky's side to 1), `nw` the face's normal now, `s` the seconds since it let go, `checks` how much of
// the missing texture it still shows, `foot` a pixel's size on it.
fn ulv_face(p0: vec3<f32>, pw: vec2<f32>, face: i32, up: f32, nw: vec3<f32>, s: f32, checks: f32, foot: f32) -> vec3<f32> {
    let sky = ulv_sky_at(p0);
    let sun = normalize(frame.sun.xyz + vec3<f32>(0.0, 1.0e-4, 0.0));
    // (lit from the sun and a little from below, where the void's light is)
    let lit = 0.5 + 0.5 * saturate(dot(nw, sun)) + 0.12 * saturate(-nw.y);
    var c = vec3<f32>(0.0);
    if (face == 0) {
        // (the sky's own side: as it hung at first, then lit as a thing)
        c = mix(sky, mix(ulv_checker(pw, foot), sky, 0.12), checks);
        c = c * mix(1.0, 0.62 + 0.38 * lit, smoothstep(0.1, 1.6, s));
    } else if (face == 1) {
        // (its back: dark, the chunk grid ruled on it)
        let f = abs(fract(pw / 16.0 + 0.5) - 0.5) * 16.0;
        let ln = 1.0 - smoothstep(0.3, 0.3 + max(foot, 0.2), min(f.x, f.y));
        // (and each chunk's square a shade of its own, in quarters where it is near enough to tell)
        let cell = floor(pw / 16.0);
        let quarter = floor(pw / 4.0);
        let shade = 0.82 + 0.3 * fh21(cell) + 0.12 * (fh21(quarter + 91.0) - 0.5) * (1.0 - smoothstep(0.4, 1.6, foot));
        c = (vec3<f32>(0.085, 0.105, 0.175) * shade + ULV_LINE * 0.3 * ln) * (0.4 + 0.8 * lit);
    } else {
        // (its edge: the sky's colour run to white where it was cut (less so by night), darker towards the back)
        let rim = mix(sky, vec3<f32>(1.0), 0.18 + 0.27 * saturate(sun.y * 3.0 + 0.5)) * mix(1.0, 0.42, smoothstep(0.25, 0.9, up));
        c = rim * (0.55 + 0.6 * lit);
    }
    return c;
}
// The plates of the sky that have let go and are falling: the nearest the ray `rd` meets nearer than `tmax` blocks.
fn ulv_plates(rd: vec3<f32>, tmax: f32, t: f32) -> UlHit {
    var miss = UlHit(vec3<f32>(0.0), 1.0e9, 0.0);
    if (t < ULV_SHEET_T) {
        return miss;
    }
    let cam = ul_lcam();
    let cc = ul_cc();
    let mid = ul_mid();
    let ys = mid.y - 1.0 + UL_SKY_H;
    let pa = ulv_pa();
    // (everything here is from the last chunk's low corner: exact however far out the world is)
    let ro2 = cam.xz;
    let cy = cam.y - ys;
    var far = tmax;
    // (a tile of the sky still standing hides what is over it)
    if (cy < 0.0 && rd.y > 0.012) {
        let tp = -cy / rd.y;
        if (tp < far) {
            let w = ul_sky_when(vec2<i32>(floor((ro2 + rd.xz * tp) / 16.0)));
            if (t < w.out || t >= w.back) {
                far = tp;
            }
        }
    }
    // the stretch of the ray that can meet a plate: between the sky's plane and as deep as any has fallen, and over
    // the ring of tiles that let go within a plate's life (inside it they still hang; outside they are long gone)
    let iy = 1.0 / select(rd.y, 1.0e-5, abs(rd.y) < 1.0e-5);
    let m2 = dot(rd.xz, rd.xz);
    let rel = ro2 - vec2<f32>(8.0);
    let rb = dot(rel, rd.xz);
    let rc = dot(rel, rel);
    var deep = min(ulv_fall(t - ULV_SHEET_T) + 100.0, 760.0);
    var rin = 16.0 * ulv_sky_ring(t + 0.45);
    rin = rin - select(select(92.0, 46.0, rin < 800.0), 23.5, rin < 416.0);
    var rout = min(16.0 * ulv_sky_ring(t - ULV_LIFE - 0.45), 16.0 * ULV_SHEET) + 92.0;
    var back_in = false;
    if (t > UL_RELOAD) {
        // (as the world loads back: the tiles whose plates are on their way up into place, between those already
        // seated (`ul_back`, turned round) and those not yet set off (`ulv_rise_d`), and whatever near the middle
        // still falls; none is deeper than the long gone come up from, its own reach as it turns counted)
        if (t > UL_RELOAD + UL_RELOAD_LEN + 0.02) {
            return miss;
        }
        rin = 16.0 * ul_back_d(t - 0.12);
        rin = rin - select(select(92.0, 46.0, rin < 800.0), 23.5, rin < 416.0);
        rout = max(16.0 * min(ulv_rise_d(t + 0.12), ULV_SHEET) + 92.0, 224.0);
        deep = ulv_fall(ULV_UP + ULV_UP_MORE) + 96.0;
        back_in = true;
    }
    let ya = (12.0 - cy) * iy;
    let yb = (-deep - cy) * iy;
    var t0 = max(min(ya, yb), 0.0);
    var t1 = min(max(ya, yb), far);
    var ti0 = 1.0e9;
    var ti1 = -1.0e9;
    if (m2 > 1.0e-8) {
        let dout = rb * rb - m2 * (rc - rout * rout);
        if (dout <= 0.0) {
            t1 = -1.0;
        } else {
            let sq = sqrt(dout);
            t0 = max(t0, (-rb - sq) / m2);
            t1 = min(t1, (-rb + sq) / m2);
        }
        let din = rb * rb - m2 * (rc - rin * rin);
        if (rin > 0.0 && din > 0.0) {
            let sq = sqrt(din);
            ti0 = (-rb - sq) / m2;
            ti1 = (-rb + sq) / m2;
        }
    } else if (rc > rout * rout || rc < rin * abs(rin)) {
        t1 = -1.0;
    }
    // the nearest plate: where the ray meets it, in its own axes, and what is needed to colour it afterwards
    var best = far;
    var b_lp = vec3<f32>(0.0);
    var b_n = vec3<f32>(0.0);
    var b_c = vec2<f32>(0.0);
    var b_half = vec3<f32>(0.0);
    var b_s = 0.0;
    var b_ax = vec2<f32>(0.0);
    var b_cs = vec2<f32>(1.0, 0.0);
    var b_hb = 0u;
    var b_a = 0.0;
    var b_left = 1.0e9;
    var b_new = 0.0;
    var b_clear = 1.0;
    let ih = vec2<f32>(1.0) / select(rd.xz, vec2<f32>(1.0e-6), abs(rd.xz) < vec2<f32>(1.0e-6));
    let sd = ulv_seed();
    // the plates the player moves aside (`ulv_dodge`): those of the tiles within the body's reach of the anchor and
    // of where they are heading, six at most, that are falling near their height and would touch them. Moved, a plate may stand out of its own
    // tile's column, so every ray tries these first, and the walk leaves them out. (No tile over the camera in play,
    // nothing is looked up.)
    let eye = vec3<f32>(ro2.x, cy, ro2.y);
    let an = ulv_anchor(eye, ys);
    let rb2 = ULV_BODY + ULV_ROAM;
    var near_id: array<vec3<i32>, 6>;
    var near_c: array<vec2<i32>, 6>;
    var near_by: array<vec2<f32>, 6>;
    var seen: array<vec3<f32>, 8>;
    var nn = 0;
    var ns = 0;
    let ranc = length(an.at - vec2<f32>(8.0));
    if (an.on > 0.0 && ranc > rin - 4.0 * rb2 && ranc < rout + 4.0 * rb2) {
        for (var k = 0; k < 8 && nn < 6; k = k + 1) {
            let pc = select(an.at, an.ahead, k >= 4) + rb2 * vec2<f32>(f32(2 * (k & 1) - 1), f32((k & 2) - 1));
            var known = false;
            for (var j = 0; j < ns; j = j + 1) {
                known = known || (all(pc >= seen[j].xy) && all(pc < seen[j].xy + seen[j].z));
            }
            if (known) {
                continue;
            }
            let c = vec2<i32>(floor(pc / 16.0));
            let tl = ul_tile(c, 1);
            let side = f32(16 << u32(tl.lvl));
            let lo = vec2<f32>(tl.q) * side;
            seen[ns] = vec3<f32>(lo, side);
            ns = ns + 1;
            if (tl.d > ULV_SHEET) {
                continue;
            }
            let w = ul_sky_tile_when(tl);
            let hb = pcg(bitcast<u32>(tl.q.x) ^ pcg(bitcast<u32>(tl.q.y) ^ pcg(sd ^ (u32(tl.lvl) * 0x51ED27u + 0xB5u))));
            let rl = ulv_rise_of(hb, tl.d, w);
            let s = t - w.out;
            let rise = (t - w.back + rl) / rl;
            if (s >= 0.0 && rise < 1.0 && (s < ULV_LIFE || rise > 0.0)) {
                let by = ulv_dodge(hb, side, lo, w, rl, an, t);
                if (dot(by, by) > 1.0e-6) {
                    near_id[nn] = vec3<i32>(tl.lvl, tl.q.x, tl.q.y);
                    near_c[nn] = c;
                    near_by[nn] = by;
                    nn = nn + 1;
                }
            }
        }
    }
    var tc = t0;
    let n = 56 + i32(frame.resolution.x < 0.0);
    for (var i = -nn; i < n; i = i + 1) {
        var c = vec2<i32>(0);
        var by = vec2<f32>(0.0);
        if (i < 0) {
            c = near_c[i + nn];
            by = near_by[i + nn];
        } else {
            if (tc > ti0 && tc < ti1) {
                tc = ti1;
            }
            if (tc >= t1 || tc >= best) {
                break;
            }
            // (the tile the ray is under here)
            c = vec2<i32>(floor((ro2 + rd.xz * (tc + 0.02)) / 16.0));
        }
        let tl = ul_tile(c, 1);
        let side = f32(16 << u32(tl.lvl));
        let lo = vec2<f32>(tl.q) * side;
        var fresh = tl.d <= ULV_SHEET;
        if (i >= 0) {
            // (where the ray leaves the tile's square)
            let ex = (select(lo, lo + side, rd.xz > vec2<f32>(0.0)) - ro2) * ih;
            let tin = tc;
            tc = max(min(ex.x, ex.y), tc + 0.05);
            // (as the world loads back every plate's height is all but known from how far out its tile is: the long
            // gone come up as a ring, a funnel of them, the inner ones ahead. A ray that crosses the tile's square over or
            // under where its plate can be (the least and the most far along it can be, its reach as it turns and
            // the swing of one that an edge held counted) meets nothing of it: most of the walk is passed by here)
            if (back_in && tl.d >= 5.0) {
                let rl = ulv_rise_len(tl.d);
                let left = ul_back(tl.d) - t;
                let s_most = ULV_UP + ULV_UP_MORE;
                let low = ulv_fall(ulv_up(s_most, ULV_UP_V * s_most, saturate(1.0 - (left + 0.1) / (rl * (1.0 - ULV_RISE_VAR))))) + 10.0 * sqrt(side) + 0.7 * side;
                let high = ulv_fall(max(ulv_up(ULV_UP, ULV_UP_V * ULV_UP, saturate(1.0 - (left - 0.1) / (rl * (1.0 + ULV_RISE_VAR)))) - UL_GIVE, 0.0)) - 40.0 - 0.52 * side;
                let ya = cy + rd.y * tin;
                let yb = cy + rd.y * tc;
                if (max(ya, yb) < -low || min(ya, yb) > -high) {
                    fresh = false;
                }
            }
            let id = vec3<i32>(tl.lvl, tl.q.x, tl.q.y);
            for (var j = 0; j < nn; j = j + 1) {
                fresh = fresh && !all(near_id[j] == id);
            }
        }
        if (fresh) {
            let w = ul_sky_tile_when(tl);
            let hb = pcg(bitcast<u32>(tl.q.x) ^ pcg(bitcast<u32>(tl.q.y) ^ pcg(sd ^ (u32(tl.lvl) * 0x51ED27u + 0xB5u))));
            let rl = ulv_rise_of(hb, tl.d, w);
            let s = t - w.out;
            let rise = (t - w.back + rl) / rl;
            if (s >= 0.0 && rise < 1.0 && (s < ULV_LIFE || rise > 0.0)) {
                let sp = ulv_sp(hb, w, rl, t);
                let po = ulv_pose(hb, side, sp);
                let thick = 3.0 + side / 24.0;
                let hbox = vec3<f32>(0.5 * side, 0.5 * thick, 0.5 * side);
                let ctr = vec3<f32>(lo.x + hbox.x + po.off.x + by.x, 0.5 * thick + po.off.y, lo.y + hbox.z + po.off.z + by.y);
                let q = vec3<f32>(ro2.x, cy, ro2.y) - ctr;
                // (near enough to its middle to meet it at all?)
                let al = dot(q, rd);
                if (dot(q, q) - al * al < 0.5 * side * side + thick * thick) {
                    let cs = vec2<f32>(cos(po.ang), -sin(po.ang));
                    let ql = ulv_turn(q, po.ax, cs);
                    let dl = ulv_turn(rd, po.ax, cs);
                    let idl = vec3<f32>(1.0) / select(dl, vec3<f32>(1.0e-6), abs(dl) < vec3<f32>(1.0e-6));
                    let ta = (-hbox - ql) * idl;
                    let tb = (hbox - ql) * idl;
                    let tn = min(ta, tb);
                    let tf = max(ta, tb);
                    let nearest = max(max(tn.x, tn.y), tn.z);
                    // (nothing of a plate is ever drawn within the player's body: a plate that comes at them thins
                    // away round them, from some nine blocks off to nothing at their body, never a hole with an edge)
                    let hp = rd * nearest;
                    let cl = smoothstep(ULV_BODY - 1.6, ULV_BODY + 5.5, length(hp - vec3<f32>(0.0, clamp(hp.y, -1.62, 0.0), 0.0)));
                    let clear = cl * cl;
                    if (nearest < min(min(tf.x, tf.y), tf.z) && nearest > 0.0 && nearest < best && clear > 0.0) {
                        b_clear = clear;
                        best = nearest;
                        b_lp = ql + dl * nearest;
                        b_n = -sign(dl) * step(vec3<f32>(nearest), tn);
                        b_c = lo + hbox.xz;
                        b_half = hbox;
                        b_s = sp;
                        b_ax = po.ax;
                        b_cs = vec2<f32>(cs.x, -cs.y);
                        b_hb = hb;
                        b_left = select(1.0e9, (1.0 - rise) * rl, rise > 0.0);
                        // (it fades at the end of its fall, deep down, and comes back the same way; one long gone
                        // comes up out of the dark down there, far under the land)
                        b_a = 1.0 - smoothstep(ULV_LIFE - 1.7, ULV_LIFE - 0.1, sp);
                        b_new = 0.0;
                        if (rise > 0.0 && ulv_long_gone(w, rl)) {
                            b_new = 1.0 - smoothstep(0.0, 0.16, rise);
                            b_a = b_a * smoothstep(0.0, 0.1, rise);
                        }
                    }
                }
            }
        }
    }
    // the sheet: the far sky past the last tiles that fall one by one, coming down flat and together, its tiles going
    // out one by one as it falls, the furthest first (where they are too small to tell apart, all of it thinning at
    // their pace). As the world loads back it comes up again the way the plates do, the last of the ripple: every
    // point of it by when its own tile is back (`ul_sky_back`), so the wave runs on out through it to the horizon
    var sheet = false;
    var sh_s = t - ULV_SHEET_T;
    let sh_up = t > ul_sky_back(ULV_SHEET, 0.0) - ulv_rise_len(ULV_SHEET) && t < UL_RELOAD + UL_RELOAD_LEN + 0.02;
    if (sh_s < 6.0 || sh_up) {
        var down = ulv_fall(max(sh_s - UL_GIVE, 0.0));
        var tk = (-down - cy) * iy;
        if (sh_up) {
            // (how far down it is depends on how far out the ray meets it: four times round is enough, it is all
            // but level)
            let s0 = ULV_UP + 0.5 * ULV_UP_MORE;
            tk = 3000.0;
            let nk = 4 + i32(frame.resolution.x < 0.0);
            for (var k = 0; k < nk; k = k + 1) {
                let dd = max(length((ro2 + rd.xz * clamp(tk, 0.0, 30000.0)) / 16.0 - 0.5), ULV_SHEET);
                let rl = ulv_rise_len(dd);
                sh_s = ulv_up(s0, ULV_UP_V * s0, saturate((t - ul_sky_back(dd, 0.5) + rl) / rl));
                down = ulv_fall(max(sh_s - UL_GIVE, 0.0));
                tk = (-down - cy) * iy;
            }
        }
        if (tk > 0.0 && tk < best) {
            let p = ro2 + rd.xz * tk;
            let q = vec2<i32>(floor(p / 128.0));
            let dq = length((vec2<f32>(q) + 0.5) * 8.0 - 0.5);
            if (dq > ULV_SHEET) {
                let hq = f32(pcg((bitcast<u32>(q.x) * 73856093u) ^ (bitcast<u32>(q.y) * 19349663u) ^ sd) & 1023u) / 1023.0;
                let small = smoothstep(3200.0, 7000.0, tk);
                // (the furthest first: the void opens along the horizon and upward from it)
                let goes = sh_s - 0.2 - 3.4 * (1.0 - smoothstep(ULV_SHEET, 4.5 * ULV_SHEET, dq));
                var a = mix(1.0 - smoothstep(0.0, 0.6, goes - 0.9 * hq), 1.0 - smoothstep(0.0, 1.5, goes), small);
                var rise = 0.0;
                var left = 1.0e9;
                if (sh_up) {
                    // (each tile of it comes out of the dark as its own way up begins, and is not drawn once it is back)
                    let rl = ulv_rise_len(dq);
                    rise = (t - ul_sky_tile_when(UlTile(3, q, dq)).back + rl) / rl;
                    left = (1.0 - rise) * rl;
                    a = smoothstep(0.0, 0.1, rise) * step(rise, 1.0);
                }
                if (a > 0.0) {
                    sheet = true;
                    b_clear = 1.0;
                    best = tk;
                    b_lp = vec3<f32>(p.x, 0.0, p.y);
                    b_s = sh_s;
                    b_left = left;
                    b_new = select(0.0, 1.0 - smoothstep(0.0, 0.16, rise), sh_up);
                    b_a = a;
                }
            }
        }
    }
    if (best >= far || b_a <= 0.0) {
        return miss;
    }
    // its colour: what its face shows there, then the dark it sinks into
    let voidc = ulv_base(rd);
    var p0 = vec3<f32>(0.0);
    var pw = vec2<f32>(0.0);
    var face = 2;
    var up = 0.0;
    var nw = vec3<f32>(0.0);
    var checks = 1.0;
    var foot = 0.0;
    var dark = 0.0;
    if (sheet) {
        let under = rd.y > 0.0;
        p0 = vec3<f32>(b_lp.x - ro2.x, -cy, b_lp.z - ro2.y);
        pw = b_lp.xz;
        face = select(1, 0, under);
        nw = vec3<f32>(0.0, select(1.0, -1.0, under), 0.0);
        foot = best * pa / max(abs(rd.y), 0.03);
        checks = max(1.0 - smoothstep(0.1, 0.9, b_s), 0.0) * step(1.0e8, b_left) + (1.0 - smoothstep(0.02, 0.09, b_left));
        // (it sinks into the dark as it goes, the further the sooner)
        dark = smoothstep(0.6, 5.0, b_s) * (0.3 + 0.5 * smoothstep(2500.0, 9000.0, best));
    } else {
        nw = ulv_turn(b_n, b_ax, b_cs);
        // (where the point hung: the plate's own axes are the world's as it hangs)
        let rest = vec3<f32>(b_c.x + b_lp.x, b_half.y + b_lp.y, b_c.y + b_lp.z);
        p0 = rest - vec3<f32>(ro2.x, cy, ro2.y);
        pw = rest.xz;
        foot = best * pa / max(abs(dot(nw, rd)), 0.05);
        up = (b_lp.y + b_half.y) / (2.0 * b_half.y);
        if (b_n.y < -0.5) {
            face = 0;
        } else if (b_n.y > 0.5) {
            face = 1;
        }
        // (the missing texture: one plate in eight keeps it all the way down; on the others the sky's own colour
        // comes back square by square as it tears loose. On its way back up every one takes it on again square by
        // square, only in the instant before it seats (`b_left` seconds to go): the seating shows as a thin ring of
        // it running out across the sky, not a band)
        let hq = pcg(bitcast<u32>(i32(floor(pw.x / 4.0))) ^ pcg(bitcast<u32>(i32(floor(pw.y / 4.0))) ^ b_hb));
        let fine = 1.0 - smoothstep(0.8, 2.4, foot);
        if (((b_hb >> 20u) & 7u) != 0u) {
            // (each square at its own moment, where a square is big enough to tell; further off all together)
            let at = 0.06 + 0.5 * f32(hq & 255u) / 255.0;
            checks = mix(1.0 - smoothstep(0.06, 0.68, b_s), 1.0 - smoothstep(at, at + 0.12, b_s), fine);
            if (b_left < 1.0e8) {
                checks = 1.0 - smoothstep(0.02, 0.09, b_left - 0.03 * f32(hq >> 24u) / 255.0 * fine);
            }
        }
        // (deep down it darkens into the void; far off too)
        let drop = (ys + rest.y) - (cam.y + rd.y * best);
        dark = max(smoothstep(200.0, 540.0, drop) * 0.85, smoothstep(1400.0, 6000.0, best) * 0.6 * smoothstep(0.3, 2.5, b_s));
    }
    // (one long gone comes up out of the dark it went into)
    let col = mix(ulv_face(p0, pw, face, up, nw, b_s, checks, foot), voidc, max(dark, 0.85 * b_new));
    // (seen from over the sky's plane, where the game shows no sky, it comes into being as it lets go)
    if (cy > 0.0) {
        b_a = b_a * smoothstep(0.0, 0.7, b_s);
    }
    return UlHit(col, best, b_a * b_clear);
}
// The Unloading's falling land: the chunks and far tiles that have let go, dropping into the void, and the land rising
// back as the world reloads. Joined into the pass at unloading.wgsl's `[ul stages]` line; it reads only that file's
// `[ul shared]` head and its own table (mod_data from UL_LAND, strike/ul_land.rs), and is reached only through
// `ulf_fall`.
//
// Every tile that goes (a chunk near the last one; a square of 2, 4 or 8 chunks further out) is a prism on its own
// footprint from the world's bottom to its top. `s` seconds after it lets go it has dropped `ul_drop(s)` and tipped
// about its own middle, its top outward into the room the land before it left (`ulf_tile`); at s = 0 it stands exactly
// where it stood, in the missing texture the pass has just shown it in, which it sheds a block at a time as it starts
// to move (`ULF_SKIN`). The chunks that go one by one (the real ones, which the mod deletes, and the far land's single
// chunks round them) carry their own columns, read from the world as the strike starts: each column's top, its
// ground under a tree's crown or a pond, and what both are made of. The far squares are never read and never deleted,
// so their tops are taken from the game's own picture: a point on a falling tile's top, put back where it stood, is
// looked up there. A tile's sides are the bare side of a chunk: grass, soil, stone, deepslate under 0, bedrock at the
// foot, a block at a time (`ulf_strata`).
//
// The ray finds its tiles by walking the grid a slab at a time along its longer axis (`ulf_fall`), a level of tiles at
// a time, only through the ring of land that can be falling or rising now (`ulf_band`); when each tile goes and comes
// back is read from the table's directories (strike/unloading.rs's `ul_when`, worked out once as the strike fires).
//
// The table (absolute words; keep in step with strike/ul_land.rs, `ul_land_in_step`):
//   16 ULF_MAGIC once it is in; 17 the land's middling top colour (0xBBGGRR, 0xFF in the top byte once known)
//   ULF_MAT   64 materials, four words each: its colours (strike/sh_land.rs's mat_words), then its top's and its
//             side's texture in the game's block sprites (0 none; else 1, cut out << 1, the layer << 2)
//   ULF_D0    the chunks within ULF_R0 of the last, a row of 33 a z, three words each: when it goes and when it is
//             back (f32 bits; the first 0xFFFFFFFF: not a tile of this level), and where its columns are (0 not in yet:
//             a plain prism; 1 a far chunk, from the picture; else the index of its ULF_CHUNK words)
//   ULF_DN    the tiles of levels 1 to 3, 32 by 32 each (-16 to 15 either way), two words each (goes, back)
//   ULF_COLS  the chunks' columns as they come in: a chunk's first word its highest top (+64) in 9 bits, its second its
//             grass and foliage tints (5-6-5 each), then 256 columns (x then z): top (+64) in 9 bits, how far under
//             it its ground is in 5, the top's material and the ground's in 6 each, how thick a crown of leaves is in
//             3, a trunk under it in 1, which wood in 2.
const UL_LAND: u32 = 16u;
const ULF_MAGIC: u32 = 0x554C4631u;
const ULF_MAT: u32 = 32u;
const ULF_D0: u32 = 288u;
const ULF_R0: i32 = 16;
const ULF_DN: u32 = 3568u;
const ULF_QN: i32 = 16;
const ULF_COLS: u32 = 9728u;
const ULF_CHUNK: u32 = 258u;
// How far past its own footprint a tipped tile may reach (the walk looks that far to each side), how long the land
// takes to rise back into place, how long a tile keeps the missing texture after it lets go, and the world's bottom.
const ULF_REACH: f32 = 16.0;
const ULF_RISE: f32 = 1.0;
const ULF_SKIN: f32 = 0.32;
const ULF_YLO: f32 = -64.0;

fn ulf_ready() -> bool {
    return arrayLength(&mod_data) > ULF_COLS && mod_data[UL_LAND] == ULF_MAGIC;
}
// The far land's schedule turned round (`ul_far`): how far out (chunks) the tiles are that go at `x`, and that are
// back at `x`; and the real chunks' (`ul_when`).
fn ulf_far_out(x: f32) -> f32 {
    if (x >= UL_FAR0) {
        return UL_RC * exp(saturate((UL_T0 - x) / (UL_T0 - UL_FAR0)) * log(UL_DF / UL_RC));
    }
    return UL_DF + 100.0 * (UL_FAR0 - x) / (UL_FAR0 - UL_SWEEP0);
}
fn ulf_far_back(x: f32) -> f32 {
    // (the far land begins at the real zone's rim: nothing nearer than that is far land)
    return max(ul_back_d(x - UL_BACK_LAND), UL_RC - 1.0);
}
fn ulf_real_out(x: f32) -> f32 {
    return UL_RC * pow(saturate(1.0 - (x - UL_T0) / (UL_T1 - UL_T0)), UL_P);
}
// How far out (chunks, a tile's middle from the last chunk's) the tiles of level `lvl` can be falling or rising at
// `t`: from x to y; none if y < x. Each tile's own lateness is allowed for.
fn ulf_band(lvl: i32, t: f32, real_back: bool) -> vec2<f32> {
    var lo = 1.0e9;
    var hi = -1.0;
    if (t > UL_SWEEP0 - 0.3 && t < UL_T0 + 0.6 + UL_FALL) {
        lo = ulf_far_out(t + 0.3);
        hi = ulf_far_out(t - UL_FALL - 0.3);
    }
    if (t > ul_back(UL_RC - 1.0) + UL_BACK_LAND - ULF_RISE - 0.3 && t < UL_RELOAD + UL_RELOAD_LEN + 0.5) {
        lo = min(lo, ulf_far_back(t - 0.2));
        hi = max(hi, ulf_far_back(t + ULF_RISE + 0.2));
    }
    if (lvl == 0) {
        if (t > UL_T0 - 0.7 && t < UL_T1 + UL_FALL) {
            var a = 0.0;
            if (t + 0.7 < UL_T1 - 2.8) {
                a = ulf_real_out(t + 0.7) - 1.0;
            }
            lo = min(lo, a);
            hi = max(hi, ulf_real_out(t - UL_FALL - 4.7) + 1.0);
        }
        if (real_back && t > UL_RELOAD + UL_BACK0 - ULF_RISE - 0.1 && t < ul_back(UL_RC + 1.0) + UL_BACK_LAND + 0.1) {
            lo = 0.0;
            hi = max(hi, UL_RC + 1.0);
        }
        hi = min(hi, 17.0);
    } else {
        // (the level's own ring: its tiles' middles from 14, 26 and 50 chunks out, to where the next level's begin)
        let side = f32(1 << u32(lvl));
        lo = max(lo, select(select(50.0, 26.0, lvl == 2), 14.0, lvl == 1));
        hi = min(hi, select(select(1.0e9, 50.0, lvl == 2), 26.0, lvl == 1) + side);
    }
    return vec2<f32>(lo, hi);
}

// What the game's picture holds where a point `p` (from the camera) of the land as it stood would be drawn: the point
// seen there (from the camera), where on the picture, and `k`: 1 something stands there, 0 it is off the picture, -1
// only the sky is there.
struct UlfSeen {
    p: vec3<f32>,
    uv: vec2<f32>,
    k: f32,
}
fn ulf_seen(p: vec3<f32>) -> UlfSeen {
    var o: UlfSeen;
    o.k = 0.0;
    let c = frame.projection * frame.view * vec4<f32>(p, 1.0);
    if (c.w <= 0.05) {
        return o;
    }
    o.uv = vec2<f32>(c.x / c.w * 0.5 + 0.5, 0.5 - c.y / c.w * 0.5);
    if (any(o.uv < vec2<f32>(0.0)) || any(o.uv > vec2<f32>(1.0))) {
        return o;
    }
    let d = depth_at(o.uv);
    if (is_sky(d)) {
        o.k = -1.0;
        return o;
    }
    o.p = world_offset(o.uv, d);
    o.k = 1.0;
    return o;
}
// Whether a point `g` the picture shows (`k`: `ulf_seen`'s) is land of the tile round `ctr`, within `pad` of it.
fn ulf_own(g: vec3<f32>, k: f32, ctr: vec2<f32>, S: f32, pad: f32) -> bool {
    return k > 0.5 && all(abs(g.xz - ctr) <= vec2<f32>(0.5 * S + pad)) && abs(g.y - UL_CLOUD_Y) >= 6.0;
}
// How high the land of a far tile (its middle `ctr`, `S` a side, from the last chunk's low corner) stands, by the game's
// picture alone (its columns are never read). It is one column's own height (the middle's; failing it, one of four
// fixed ones round it), so it is the same from wherever it is looked at: a tile whose height changed as the eye moved
// was seen to change shape. A point of the column is hidden (land is drawn in front of it) or seen through (the sky
// or further land shows where it would be drawn, or land right at it); the column's top is where the one turns into
// the other, bisected between the world's bottom and its top until it is known to within what `hidden` itself can
// tell (a block or two: the depth is a pixel's, and a pixel is wide far off). Four looks, as it was first written,
// left it known to 25 blocks: a tile seen at a low angle then stood at its own height in one frame and at the
// target's in the next. The first look is at the target's height; where a look shows land the next is just over that
// land's height, or just under it if the point was seen through with that land right behind it, so on land that is
// nearly level three or four looks settle it. The height found is taken only where the tile's own land is seen
// there, about as high: just behind the lowest point seen through, or just in front of the highest one hidden (a
// column behind a ridge has neither), and is that land's own height. A column off to a side of the picture, behind
// the eye or wholly over its top is not read (where it leaves the picture is not where its land is). No column to be
// read: the land at the picture's edge nearest where the tile stood, or the sight line over what hides it if that is
// lower. A column with only the sky on it, top to bottom: under -1e8, the tile was never drawn.
fn ulf_far_top(ctr: vec2<f32>, S: f32, ro: vec3<f32>) -> f32 {
    let zero = i32(frame.resolution.x < 0.0);
    let gy = ul_mid().y;
    var fall = gy;
    var tried = 0;
    var known = false;
    for (var ci = 0; ci < 6 + zero; ci = ci + 1) {
        if (tried >= 1) {
            break;
        }
        let on = f32(i32(ci > 0));
        var c = ctr + 0.3 * S * on * vec2<f32>(select(-1.0, 1.0, (ci & 1) == 1), select(-1.0, 1.0, ci > 2));
        if (ci == 5) {
            // (all five off the picture, a tile at the picture's edge: the column of it nearest the line the eye looks along)
            let fw = (frame.inverse_view * vec4<f32>(0.0, 0.0, -1.0, 0.0)).xz;
            let f = fw / max(length(fw), 1.0e-4);
            c = clamp(ro.xz + f * max(dot(ctr - ro.xz, f), 0.0), ctr - 0.5 * S + 0.5, ctr + 0.5 * S - 0.5);
        }
        var lo = ULF_YLO;
        var hi = 330.0;
        var bad = false;
        var hidden = false;
        // (what the lowest point seen through showed behind it, and what hid the highest point hidden: the land, and
        // `ulf_seen`'s word on it)
        var land_hi = vec3<f32>(0.0);
        var k_hi = 0.0;
        var land_lo = vec3<f32>(0.0);
        var k_lo = 0.0;
        // (how far under a surface a point must be to count as hidden, in height: `tol` along the line of sight)
        var slop = 0.0;
        var guide = 4;
        var pointed = false;
        var h = gy;
        for (var i = 0; i < 10 + zero; i = i + 1) {
            let q = ulf_seen(vec3<f32>(c.x, h, c.y) - ro);
            let dp = length(vec3<f32>(c.x, h, c.y) - ro);
            let tol = 1.5 + 0.004 * dp;
            var hid = false;
            if (q.k > 0.5) {
                hid = length(q.p) < dp - tol && abs(q.p.y + ro.y - UL_CLOUD_Y) >= 6.0;
            } else if (q.k == 0.0) {
                // (off the picture: under its foot the point is under what is seen, over its top over it; to a side,
                // or behind the eye: not this column)
                if (q.uv.y > 1.0) {
                    hid = true;
                } else if (q.uv.y >= 0.0) {
                    bad = true;
                    break;
                }
            }
            let g = q.p + ro;
            slop = tol * abs(ro.y - h) / max(dp, 1.0);
            if (hid) {
                lo = h;
                hidden = true;
                land_lo = g;
                k_lo = q.k;
            } else {
                hi = h;
                land_hi = g;
                k_hi = q.k;
            }
            if (hi - lo < 1.1 + slop || (!hid && h < ULF_YLO + 1.0)) {
                break;
            }
            // (where to look next: half way, or where the look just made points. Land seen, behind the point or in
            // front of it: just over that land's height; or, the point seen through with land behind it as high as
            // itself, or with the sky behind it after such a pointer, just under it. The sky behind the first: the
            // world's bottom, and the sky there too is a column never drawn)
            let was = h;
            h = 0.5 * (lo + hi);
            if (i == 0 && q.k < -0.5) {
                h = ULF_YLO + 0.5;
            } else if (guide > 0) {
                var want = was - slop - 1.0;
                if (q.k > 0.5 && abs(g.y - UL_CLOUD_Y) >= 6.0) {
                    want = g.y + 0.5;
                    if (!hid && abs(g.y - was) < 2.5) {
                        want = min(g.y, was) - slop - 1.0;
                    }
                } else if (hid || !pointed) {
                    want = lo;
                }
                if (want > lo && want < hi) {
                    h = want;
                    guide = guide - 1;
                    pointed = true;
                } else {
                    pointed = false;
                }
            }
        }
        if (bad) {
            continue;
        }
        if (!hidden) {
            if (k_hi != 0.0) {
                return -1.0e9;
            }
            // (all of it over the picture's top: not known)
            continue;
        }
        // (one column on the picture is read; if what hides it is not the tile's own, the others are hidden too)
        tried = tried + 1;
        if (hi - lo < 1.1 + slop) {
            if (ulf_own(land_hi, k_hi, ctr, S, 8.0) && abs(land_hi.y - hi) < 3.0) {
                return clamp(land_hi.y, lo, hi + 1.0);
            }
            if (ulf_own(land_lo, k_lo, ctr, S, 8.0) && abs(land_lo.y - lo) < 3.0 + slop) {
                // (the sky or other land behind its top: the tile's own land just in front of the point under it)
                return clamp(land_lo.y, lo, hi + 1.0);
            }
        }
        // (seen through from there up, on the picture: the sight line over what hides it. A point over the picture's
        // top says nothing: where the column leaves the picture is not where its land is)
        if (k_hi != 0.0) {
            fall = min(fall, hi);
            known = true;
        }
    }
    if (!known) {
        // (none of its columns on the picture, a tile that stood over its top or off to a side and has fallen into it:
        // as high as the land at the picture's edge nearest where it stood, which is the nearest land to it that is seen)
        let cl = frame.projection * frame.view * vec4<f32>(vec3<f32>(ctr.x, gy, ctr.y) - ro, 1.0);
        if (cl.w > 0.05) {
            let uv = clamp(vec2<f32>(cl.x / cl.w * 0.5 + 0.5, 0.5 - cl.y / cl.w * 0.5), vec2<f32>(0.002), vec2<f32>(0.998));
            let d = depth_at(uv);
            if (!is_sky(d)) {
                let y = world_offset(uv, d).y + ro.y;
                if (abs(y - UL_CLOUD_Y) >= 6.0) {
                    fall = y;
                }
            }
        }
    }
    return fall;
}
// A colour of the table's (0xBBGGRR), as the game's picture holds colours.
fn ulf_rgb(w: u32) -> vec3<f32> {
    return vec3<f32>(vec3<u32>(w, w >> 8u, w >> 16u) & vec3<u32>(255u)) / 255.0;
}
fn ulf_565(c: u32) -> vec3<f32> {
    return vec3<f32>(f32((c >> 11u) & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32(c & 31u) / 31.0);
}
// What the game tints material `m`'s face by (a grassy block's top by the chunk's grass tint, leaves by its foliage
// tint: `tints`, 5-6-5 each, 0 the plain ones).
fn ulf_tint(m: u32, top: bool, tints: u32) -> vec3<f32> {
    let a = mod_data[ULF_MAT + 4u * m];
    let tint = (a >> 27u) & 3u;
    if (tint == 1u && (top || ((a >> 24u) & 7u) != 4u)) {
        if ((tints & 0xFFFFu) == 0u) {
            return vec3<f32>(0.569, 0.741, 0.349);
        }
        return ulf_565(tints & 0xFFFFu);
    }
    if (tint == 2u) {
        if ((tints >> 16u) == 0u) {
            return vec3<f32>(0.467, 0.671, 0.184);
        }
        return ulf_565(tints >> 16u);
    }
    return vec3<f32>(1.0);
}
// The tint the game gives material `m`'s texture whatever the biome: spruce leaves' (34) and birch leaves' (35), whose
// textures are grey (their middling colours have it in already: sh_land.rs's MATS).
fn ulf_fixed(m: u32) -> vec3<f32> {
    if (m == 34u) {
        return vec3<f32>(0.380, 0.600, 0.380);
    }
    if (m == 35u) {
        return vec3<f32>(0.502, 0.655, 0.333);
    }
    return vec3<f32>(1.0);
}
// Material `m`'s middling colour on a block's top (`top`) or its side (leaves: one colour all round).
fn ulf_mat(m: u32, top: bool, tints: u32) -> vec3<f32> {
    let a = mod_data[ULF_MAT + 4u * m];
    var w = a;
    if (!top && ((a >> 24u) & 7u) != 1u) {
        w = mod_data[ULF_MAT + 4u * m + 1u];
    }
    return ulf_rgb(w) * ulf_tint(m, top, tints);
}
// Material `m`'s face at `st` on it: the game's own texture close to (`lod`: the mip level its texels are seen at),
// its middling colour far off and where the game gave none. w: how much of it is the middling colour.
fn ulf_face(m: u32, top: bool, tints: u32, st: vec2<f32>, lod: f32) -> vec4<f32> {
    let avg = ulf_mat(m, top, tints);
    let w = mod_data[ULF_MAT + 4u * m + select(3u, 2u, top)];
    if (w == 0u || lod > 3.5) {
        return vec4<f32>(avg, 1.0);
    }
    let lv = clamp(lod, 0.0, f32(textureNumLevels(block_sprites) - 1));
    let t = textureSampleLevel(block_sprites, block_sampler, st, i32(w >> 2u), lv);
    var c = t.rgb * ulf_tint(m, top, tints) * ulf_fixed(m);
    // (a cut-out texture's clear texels, leaves': what is behind them, dark)
    if ((w & 2u) != 0u && t.a < 0.5) {
        c = avg * 0.38;
    }
    let k = smoothstep(2.4, 3.5, lod);
    return vec4<f32>(mix(c, avg, k), k);
}
// The bare side of the land at block `b` (the world's; `bs` blocks a side far off): `dep` blocks under its column's
// ground, whose top block is material `m`; `st` where on the block's face, `lod` as `ulf_face`'s.
fn ulf_strata(b: vec3<f32>, dep: f32, m: u32, tints: u32, st: vec2<f32>, lod: f32, bs: f32) -> vec3<f32> {
    let h = fh31(b);
    let h2 = fh31(b.zxy + 91.0);
    let kind = (mod_data[ULF_MAT + 4u * m] >> 24u) & 7u;
    // (12 stone; 2 earth, 14 andesite, 15 diorite, 16 granite, 17 tuff, 18 deepslate, 20 gravel, 44 bedrock, 49 and
    // 50 sandstone: strike/sh_land.rs's MATS)
    var sm = 12u;
    var mul = vec3<f32>(1.0);
    var top = false;
    if (b.y < -63.5 + 4.0 * h2 * h2) {
        // (bedrock: the bottom layer, and fewer of it each layer up)
        sm = 44u;
    } else if (dep < bs - 0.5) {
        // (its top block: far off, where a block stands for several, a grass block's side is the grass over it)
        sm = m;
        if (kind == 4u && bs > 1.5) {
            top = true;
            mul = vec3<f32>(0.92);
        }
    } else if (dep < 3.5 + 1.5 * fh21(b.xz)) {
        // (the soil under it: earth under grass and snow, its own stuff under sand, gravel and stone)
        sm = m;
        if (kind == 4u || m == 2u || m == 3u || m == 5u || m == 10u || m == 27u || kind == 3u) {
            sm = 2u;
        }
    } else {
        // (the rock: stone with beds and pockets of other stone, deepslate from a ragged line a little over 0, tuff in it)
        let n = fvnoise3(b * vec3<f32>(0.09, 0.17, 0.09) + 13.0);
        let n2 = fvnoise3(b * 0.045 + 57.0);
        if (b.y < 8.0 * h2 - 0.5) {
            sm = select(18u, 17u, n > 0.7);
        } else if ((m == 21u || m == 22u) && dep < 8.0) {
            sm = select(50u, 49u, m == 21u);
        } else if (n > 0.69) {
            sm = select(select(16u, 15u, n2 > 0.5), 14u, n2 > 0.62);
            if (n2 < 0.36) {
                sm = select(20u, 2u, n2 < 0.27);
            }
        }
        // (ores: a block here and there, darker or warmer)
        if (bs < 1.5 && h < 0.035) {
            mul = select(vec3<f32>(1.12, 0.98, 0.84), vec3<f32>(0.62), h < 0.02);
        }
        // (caves cut through: dark mouths, lava lying in the deepest)
        if (dep > 7.0 && fvnoise3(b * vec3<f32>(0.06, 0.11, 0.06) + 211.0) > 0.78) {
            if (b.y < -54.0 && bs < 3.0) {
                return vec3<f32>(1.0, 0.45, 0.1) * (0.85 + 0.3 * h);
            }
            mul = mul * 0.3;
        }
    }
    let f = ulf_face(sm, top, tints, st, lod);
    var c = f.rgb * mul;
    // (without its texture, a grass block's side is earth with the grass hanging over it)
    if (!top && kind == 4u && sm == m && dep < 0.5 && st.y < 0.2 + 0.14 * h2) {
        c = mix(c, ulf_mat(m, true, tints) * 0.92, f.w);
    }
    return c * (1.0 + 2.0 * f.w * (f32(mod_data[ULF_MAT + 4u * sm + 1u] >> 24u) / 255.0) * (h - 0.5) / sqrt(bs));
}

// One tile (`cell` of level `lvl`, `S` blocks a side, from the last chunk's low corner) `s` seconds into its fall
// (`rising`: that far from being back in place, the fall played backwards), met by the ray `ro` + `rd` (from that
// corner) nearer than `tmax`. `data`: where its columns are (0 none: a plain prism; 1: a far tile, its top from the
// game's picture). `pix`: how many blocks a pixel is across, a block off.
fn ulf_tile(cell: vec2<i32>, lvl: i32, S: f32, s: f32, rising: bool, data: u32, ro: vec3<f32>, rd: vec3<f32>, tmax: f32, pix: f32) -> UlHit {
    let miss = UlHit(vec3<f32>(0.0), 1.0e9, 0.0);
    let zero = i32(frame.resolution.x < 0.0);
    let lo = vec2<f32>(cell) * S;
    let ctr = lo + 0.5 * S;
    let gy = ul_mid().y;
    let has = data >= ULF_COLS;
    let far = data == 1u;
    var top = gy;
    var tints = 0u;
    // (a far tile's top: the land on the picture its colour is taken from, and where on the picture: the last look
    // that found the tile's own land; x under 0: none did)
    var seen_p = vec3<f32>(0.0);
    var at = vec2<f32>(-1.0);
    // (the box a hair over its highest top, so a ray coming in by the top is over every column)
    var slack = 0.02;
    if (has) {
        top = f32(mod_data[data] & 511u) - 64.0;
        tints = mod_data[data + 1u];
    } else if (far) {
        // (how high it stood, by the picture; none of it there: it was never drawn)
        top = ulf_far_top(ctr, S, ro);
        if (top < -1.0e8) {
            return miss;
        }
        // (its box as high as the world: whatever stands on it is inside)
        slack = 330.0 - top;
    }
    // how it has moved: down, and tipped about its middle, its top outward (each its own way and rate), from rest
    // (a far tile turns about a point set by the target's height, not by its own as read off the picture: how it
    // moves never depends on that reading)
    let mtop = select(top, gy, far);
    let half = 0.5 * (mtop - ULF_YLO);
    let pv = vec3<f32>(ctr.x, mtop - half, ctr.y);
    let salt = u32(lvl) * 16u;
    let h1 = ul_h(cell.x, cell.y, salt + 9u);
    let h2 = ul_h(cell.x, cell.y, salt + 10u);
    let h3 = ul_h(cell.x, cell.y, salt + 11u);
    var phi = (h2 - 0.5) * 2.4;
    if (h3 < 0.15) {
        phi = h2 * 6.2832;
    }
    let n0 = normalize(ctr - 8.0 + vec2<f32>(1.0e-3, 0.0));
    let nn = vec2<f32>(n0.x * cos(phi) - n0.y * sin(phi), n0.x * sin(phi) + n0.y * cos(phi));
    let ax = vec3<f32>(nn.y, 0.0, -nn.x);
    let th_end = min(0.12 + 0.14 * h1, (ULF_REACH - 2.0) / max(max(half, top - pv.y), 8.0));
    let tk = 0.7;
    let th = th_end * (s - tk * (1.0 - exp(-s / tk))) / (UL_FALL - tk * (1.0 - exp(-UL_FALL / tk)));
    let drop = ul_drop(s);
    // (the ray in the tile's own frame, as it stood)
    let cs = cos(th);
    let sn = sin(th);
    let o1 = ro + vec3<f32>(0.0, drop, 0.0) - pv;
    let ol = pv + o1 * cs - cross(ax, o1) * sn + ax * dot(ax, o1) * (1.0 - cs);
    var dl = rd * cs - cross(ax, rd) * sn + ax * dot(ax, rd) * (1.0 - cs);
    dl = vec3<f32>(select(dl.x, 1.0e-6, abs(dl.x) < 1.0e-6), select(dl.y, 1.0e-6, abs(dl.y) < 1.0e-6), select(dl.z, 1.0e-6, abs(dl.z) < 1.0e-6));
    let inv = 1.0 / dl;
    let t0 = (vec3<f32>(lo.x, ULF_YLO, lo.y) - ol) * inv;
    let t1 = (vec3<f32>(lo.x + S, top + slack, lo.y + S) - ol) * inv;
    let tn = min(t0, t1);
    let tf = max(t0, t1);
    let te = max(max(tn.x, tn.y), tn.z);
    let tx = min(min(tf.x, tf.y), tf.z);
    if (tx <= max(te, 0.0) || te >= tmax) {
        return miss;
    }
    // (the face it comes in by: 0 a side across x, 2 across z, 1 the top, 3 the foot)
    var face = 1;
    if (tn.x >= tn.y && tn.x >= tn.z) {
        face = 0;
    } else if (tn.z >= tn.y) {
        face = 2;
    } else if (dl.y > 0.0) {
        face = 3;
    }
    var tc = max(te, 0.0);
    // what it meets: `part` 0 the ground's side, 1 the ground's top, 2 the side of what stands on it, 3 its top, 4
    // the underside of a crown; `yg` the ground's top there; `mt`, `mg` the two materials
    var part = 0;
    var yg = top;
    var yt = top;
    var mt = 1u;
    var mg = 1u;
    var wood = 0u;
    var crown = 0.0;
    var trunk = false;
    var lit = vec3<f32>(-1.0);
    if (has) {
        let pe = ol + dl * tc;
        var cx = clamp(i32(floor(pe.x - lo.x)), 0, 15);
        var cz = clamp(i32(floor(pe.z - lo.y)), 0, 15);
        let sx = select(-1, 1, dl.x > 0.0);
        let sz = select(-1, 1, dl.z > 0.0);
        var tmx = (lo.x + f32(cx + select(0, 1, dl.x > 0.0)) - ol.x) * inv.x;
        var tmz = (lo.y + f32(cz + select(0, 1, dl.z > 0.0)) - ol.z) * inv.z;
        var yin = pe.y;
        var found = false;
        for (var it = 0; it < 34 + zero; it = it + 1) {
            let w = mod_data[data + 2u + u32(cz * 16 + cx)];
            yt = f32(w & 511u) - 64.0;
            yg = yt - f32((w >> 9u) & 31u);
            crown = f32((w >> 26u) & 7u);
            trunk = ((w >> 29u) & 1u) == 1u;
            let yb = select(yg, yt - crown, crown > 0.0 && !trunk);
            let tout = min(min(tmx, tmz), tx);
            let yout = ol.y + dl.y * tout;
            if (yin <= yg || (yt > yg && yin <= yt && yin >= yb)) {
                part = select(2, 0, yin <= yg);
                found = true;
            } else if (yin > yt) {
                if (yout < yt) {
                    tc = (yt - ol.y) * inv.y;
                    part = select(3, 1, yt <= yg);
                    face = 1;
                    found = true;
                }
            } else if (yout <= yg) {
                tc = (yg - ol.y) * inv.y;
                part = 1;
                face = 1;
                found = true;
            } else if (yout >= yb) {
                tc = (yb - ol.y) * inv.y;
                part = 4;
                face = 3;
                found = true;
            }
            if (found) {
                mt = (w >> 14u) & 63u;
                mg = (w >> 20u) & 63u;
                wood = w >> 30u;
                break;
            }
            if (tout >= tx) {
                break;
            }
            if (tmx < tmz) {
                cx = cx + sx;
                tc = tmx;
                tmx = tmx + abs(inv.x);
                face = 0;
            } else {
                cz = cz + sz;
                tc = tmz;
                tmz = tmz + abs(inv.z);
                face = 2;
            }
            if (cx < 0 || cx > 15 || cz < 0 || cz > 15) {
                break;
            }
            yin = ol.y + dl.y * tc;
        }
        // (the eye inside it, as the player's is who falls with their own chunk: seen through)
        if (!found || tc <= 0.0) {
            return miss;
        }
    } else {
        // its top by the picture (a far tile: the land seen where a point of its top stood, twice over, is how high it
        // is there), or flat
        var h = top;
        if (far) {
            for (var i = 0; i < 3 + zero; i = i + 1) {
                var tp = tc;
                if (dl.y < -1.0e-4) {
                    tp = clamp((h - ol.y) * inv.y, tc, tx);
                }
                let pp = ol + dl * tp;
                let q = ulf_seen(vec3<f32>(pp.x, h, pp.z) - ro);
                let g = q.p + ro;
                if (q.k < 0.5 || any(abs(g.xz - ctr) > vec2<f32>(0.5 * S + 1.5)) || abs(g.y - UL_CLOUD_Y) < 6.0) {
                    break;
                }
                at = q.uv;
                seen_p = g;
                if (i < 2) {
                    h = min(g.y, top + slack);
                }
            }
        }
        let pe = ol + dl * tc;
        var side = pe.y <= h + 0.01;
        // (how far along the ray it meets land that does not lie under it: under 0, none such)
        var rise = -1.0;
        if (far && side && te > 0.0 && (face == 0 || face == 2)) {
            // (a far tile's bare side stands only where the picture has land: a point of it that is seen through on the
            // picture, where it stood (the sky, or land further off, shows there), is in the air at the tile's edge, and
            // what was found higher than it stands further in, a tree or a rise. No wall is drawn up to that; the ray
            // goes on to the land under it: as high as what is seen behind that point if that is the tile's own)
            let qe = ulf_seen(pe - ro);
            let de = length(pe - ro);
            let ge = qe.p + ro;
            if (qe.k < -0.5 || (qe.k > 0.5 && (length(qe.p) >= de - (1.5 + 0.004 * de) || abs(ge.y - UL_CLOUD_Y) < 6.0))) {
                side = false;
                var under = top < pe.y - 0.02;
                h = min(top, pe.y - 0.02);
                if (ulf_own(ge, qe.k, ctr, S, 1.5)) {
                    h = min(ge.y, pe.y - 0.02);
                    at = qe.uv;
                    seen_p = ge;
                    under = true;
                    // (that land no lower than the point: a slope rising behind the tile's edge, seen from below. The
                    // ray meets it where it passes nearest it)
                    if (ge.y > pe.y - 0.02) {
                        rise = dot(ge - ol, dl);
                    }
                }
                if (dl.y < -1.0e-4 && rise < 0.0) {
                    let pp = ol + dl * clamp((h - ol.y) * inv.y, tc, tx);
                    let q = ulf_seen(vec3<f32>(pp.x, h, pp.z) - ro);
                    let g = q.p + ro;
                    if (ulf_own(g, q.k, ctr, S, 1.5)) {
                        at = q.uv;
                        seen_p = g;
                        h = min(g.y, pe.y - 0.02);
                        under = true;
                    }
                }
                // (nothing of the tile's own found under it, and the tile's height is no lower: no telling where its
                // land is under this ray, and nothing is drawn for one right here at its edge)
                if (!under) {
                    return miss;
                }
            }
        }
        yg = h;
        yt = h;
        // (a far tile's land that stands higher than its box, met from above: its top there, not a cut through it)
        let lid = far && side && face == 1 && at.x >= 0.0;
        if (side && !lid) {
            if (te <= 0.0) {
                return miss;
            }
            part = 0;
        } else if (lid || (rise > tc && rise <= tx) || (dl.y < -1.0e-4 && (h - ol.y) * inv.y <= tx)) {
            if (lid) {
                if (te <= 0.0) {
                    return miss;
                }
            } else if (rise > tc && rise <= tx) {
                tc = rise;
            } else {
                tc = (h - ol.y) * inv.y;
            }
            part = 1;
            face = 1;
            if (at.x >= 0.0) {
                lit = textureSampleLevel(scene_color, nearest_sampler, at, 0.0).rgb;
            }
        } else {
            return miss;
        }
    }
    if (tc >= tmax) {
        return miss;
    }
    // ---- its colour there ----
    let p = ol + dl * tc;
    let dist = tc;
    // (a little into the block it lies on, as the pass names a pixel's block: from the last chunk's low corner, a
    // multiple of 16 blocks, so every block and every cell of blocks is where it is in the world, and exact however
    // far out the world is; the world's own numbers have no fractions left five million blocks out)
    let pin = p + dl * (0.02 + dist * 0.0004);
    // (blocks stand for more of themselves far off, so nothing shimmers: `cell` blocks a side)
    let bs = exp2(clamp(ceil(log2(max(pix * dist * 1.6, 1.0))), 0.0, 6.0));
    let b = floor(pin / bs) * bs;
    let hb = fh31(b + 7.0);
    var c = vec3<f32>(0.0);
    let fall_back = mod_data[UL_LAND + 1u];
    // (where on its block's face: across it, and down it)
    var st = fract(pin.xz);
    if (face == 0) {
        st = vec2<f32>(fract(pin.z), 1.0 - fract(pin.y));
    } else if (face == 2) {
        st = vec2<f32>(fract(pin.x), 1.0 - fract(pin.y));
    }
    let lod = log2(max(16.0 * pix * dist, 1.0e-3));
    // (how much of it is a middling colour, not the game's texture: that much it varies by the block, and has a grain)
    var plain = 1.0;
    var vary = 0.15;
    if (lit.x >= 0.0) {
        c = lit;
        plain = 0.0;
    } else if (part == 0) {
        c = ulf_strata(b, yg - 1.0 - b.y, mg, tints, st, lod, bs);
        vary = 0.0;
    } else if (!has) {
        c = select(vec3<f32>(0.33, 0.43, 0.2), ulf_rgb(fall_back), (fall_back >> 24u) != 0u);
    } else {
        // (a top: the ground's, or what stands on it; or that thing's side: a crown's leaves, the trunk under them
        // in its own wood, water, snow)
        var m = select(mt, mg, part == 1);
        if ((part == 2 || part == 4) && trunk && p.y < yt - crown) {
            m = select(select(select(32u, 30u, wood == 2u), 29u, wood == 1u), 28u, wood == 0u);
        }
        let f = ulf_face(m, part == 1 || part == 3, tints, st, lod);
        c = f.rgb;
        plain = f.w;
        vary = f32(mod_data[ULF_MAT + 4u * m + 1u] >> 24u) / 255.0;
    }
    c = c * (1.0 + 2.0 * vary * plain * (hb - 0.5) / sqrt(bs));
    // (a block's own grain, close to)
    let grain = saturate(1.6 - pix * dist * 20.0) * plain;
    if (grain > 0.0) {
        c = c * (1.0 + 0.13 * grain * (fh31(floor(pin * 16.0)) - 0.5));
    }
    var nrm = vec3<f32>(0.0, 1.0, 0.0);
    if (lit.x < 0.0) {
        // (lit as the game lights a block's faces, by the day)
        let shade = select(select(select(0.5, 0.8, face == 2), 0.6, face == 0), 1.0, face == 1);
        let day = smoothstep(-0.12, 0.2, frame.sun.y);
        c = c * shade * mix(vec3<f32>(0.2, 0.21, 0.34), vec3<f32>(1.0), day);
    }
    if (face == 0) {
        nrm = vec3<f32>(1.0, 0.0, 0.0);
    } else if (face == 2) {
        nrm = vec3<f32>(0.0, 0.0, 1.0);
    }
    // (the look the pass gave it before it let go: the missing texture and its border's line, shed a block at a time
    // as it starts to move; put back on as it rises into place)
    let k = 1.0 - smoothstep(0.0, select(ULF_SKIN, 1.1, rising), s);
    if (k > 0.0) {
        let mc = 0.5 * exp2(ceil(log2(max(dist / 56.0, 1.0))));
        // (on a far tile's top the missing texture lies as it lay on that land before it let go: at the land the
        // picture showed (the face in front of it, where that was seen through a hole in leaves: `ul_hole`), on the
        // face of it the point lies on)
        var spin = pin;
        var snrm = nrm;
        if (lit.x >= 0.0) {
            // (that land as the pixel there has it: the depth at the pixel's own middle)
            let mid_uv = (floor(at * frame.resolution.xy) + 0.5) * frame.resolution.zw;
            let mid_d = depth_at(mid_uv);
            var gd = seen_p - ro;
            if (!is_sky(mid_d)) {
                gd = world_offset(mid_uv, mid_d);
            }
            var g_far = length(gd);
            let fk = ul_hole(mid_uv, mid_d, g_far);
            if (fk < 1.0 && all(abs(ro.xz + gd.xz * fk - ctr) <= vec2<f32>(0.5 * S + 1.5))) {
                gd = gd * fk;
                g_far = g_far * fk;
            }
            spin = ro + gd + gd / max(g_far, 1.0e-3) * (0.02 + g_far * 0.0004);
            snrm = ul_face_of(ro + gd, g_far, nrm);
        }
        if (fh31(floor(spin / max(2.0 * mc, 1.0)) + 3.0) < k * 1.001) {
            c = ul_missing(spin, snrm, mc) * clamp(luminance(c) * 2.2, 0.45, 1.25);
        }
        let f = fract(pin.xz / 16.0) * 16.0;
        var e = min(min(f.x, 16.0 - f.x), min(f.y, 16.0 - f.y));
        if (face == 0) {
            e = min(f.y, 16.0 - f.y);
        } else if (face == 2) {
            e = min(f.x, 16.0 - f.x);
        }
        if (e < max(0.1, dist * 0.0022)) {
            c = mix(c, vec3<f32>(1.0, 0.92, 0.2), 0.9 * k);
        }
    }
    // (into the abyss: out of the light as it sinks under the brink, darker the further down, its foot first, and
    // gone only at the last, so the eye can follow it down)
    let e = drop * (1.0 + 0.3 * saturate((top - p.y) / 128.0));
    c = c * mix(1.0, 0.82, smoothstep(1.0, 14.0, drop)) * mix(1.0, 0.36, smoothstep(10.0, 185.0, e));
    return UlHit(c, tc, 1.0 - smoothstep(125.0, 208.0, e));
}

// The falling land the unit ray `rd` from the camera (`ul_lcam()`) meets nearer than `tmax` blocks, at strike second `t`.
// `seen`: how far along the ray the game's own picture has something (1e9: the sky).
// Called outside uniform control flow: sample with textureSampleLevel only.
fn ulf_fall(rd: vec3<f32>, tmax: f32, seen: f32, t: f32) -> UlHit {
    var hit = UlHit(vec3<f32>(0.0), 1.0e9, 0.0);
    if (!ulf_ready() || t < UL_SWEEP0 - 0.3 || t > UL_RELOAD + UL_RELOAD_LEN + 0.5) {
        return hit;
    }
    let zero = i32(frame.resolution.x < 0.0);
    let cc = ul_cc();
    // (from the last chunk's low corner: small numbers)
    let ro = ul_lcam();
    let real_back = mod_data[2] == 0u;
    let pix = 2.0 / (frame.projection[1][1] * frame.resolution.y);
    // the ray's stretch between the heights anything falling can be at
    let ylo = ULF_YLO - ul_drop(UL_FALL) - 24.0;
    let yhi = 330.0;
    var ya = 0.0;
    var yb = tmax;
    if (abs(rd.y) > 1.0e-5) {
        let a = (ylo - ro.y) / rd.y;
        let b = (yhi - ro.y) / rd.y;
        ya = max(min(a, b), 0.0);
        yb = min(max(a, b), tmax);
    } else if (ro.y < ylo || ro.y > yhi) {
        return hit;
    }
    if (ya >= yb) {
        return hit;
    }
    // (over the land: from the last chunk's middle; along the ray's longer axis `m` and across it `n`)
    let p0 = ro.xz - 8.0;
    let aa = dot(rd.xz, rd.xz);
    let bb = dot(p0, rd.xz);
    let c0 = dot(p0, p0);
    let mx = abs(rd.x) >= abs(rd.z);
    let rom = select(ro.z, ro.x, mx);
    let ron = select(ro.x, ro.z, mx);
    let rdn = select(rd.x, rd.z, mx);
    var rdm = select(rd.z, rd.x, mx);
    if (abs(rdm) < 1.0e-5) {
        rdm = select(-1.0e-5, 1.0e-5, rdm >= 0.0);
    }
    let sg = select(-1.0, 1.0, rdm > 0.0);
    let ixz = 1.0 / vec2<f32>(select(rd.x, 1.0e-6, abs(rd.x) < 1.0e-6), select(rd.z, 1.0e-6, abs(rd.z) < 1.0e-6));
    // (the nearest levels first: from inside the land the chunks, from far outside the big tiles)
    let inside = c0 < 480.0 * 480.0;
    var col = vec3<f32>(0.0);
    var trans = 1.0;
    for (var li = 0; li < 4 + zero; li = li + 1) {
        let lvl = select(3 - li, li, inside);
        let band = ulf_band(lvl, t, real_back);
        if (band.y < band.x) {
            continue;
        }
        let S = 16.0 * f32(1 << u32(lvl));
        let pad = 0.71 * S + ULF_REACH;
        let rhi = band.y * 16.0 + pad;
        let rlo = max(band.x * 16.0 - pad, 0.0);
        // (the ray's stretch within the ring: in to its outer edge, and the hole in its middle)
        var ta = ya;
        var tb = yb;
        var h0 = 1.0;
        var h1 = 0.0;
        if (aa > 1.0e-8) {
            let disc = bb * bb - aa * (c0 - rhi * rhi);
            if (disc <= 0.0) {
                continue;
            }
            let sq = sqrt(disc);
            ta = max(ta, (-bb - sq) / aa);
            tb = min(tb, (-bb + sq) / aa);
            let dh = bb * bb - aa * (c0 - rlo * rlo);
            if (dh > 0.0) {
                h0 = (-bb - sqrt(dh)) / aa;
                h1 = (-bb + sqrt(dh)) / aa;
            }
        } else if (c0 > rhi * rhi || c0 < rlo * rlo) {
            continue;
        }
        // (nothing of this level nearer than what a ray has already met, solid: the walk stops only at what lies
        // wholly behind that, never at the first slab or level with a hit: a tipped tile reaches over its neighbour's
        // ground, and a slab or a level further along the walk can hold the nearer of two)
        if (ta >= tb || (trans < 0.02 && ta >= hit.d)) {
            continue;
        }
        // slab by slab along the longer axis, each widened by a tipped tile's reach; in each the tiles the ray passes
        // within that reach of
        let ka = i32(floor((rom + rdm * ta - sg * ULF_REACH) / S));
        let kb = i32(floor((rom + rdm * tb + sg * ULF_REACH) / S));
        let n = min(abs(kb - ka) + 1, 48 + zero);
        for (var q = 0; q < n; q = q + 1) {
            let k = ka + q * i32(sg);
            let e0 = (f32(k) * S - ULF_REACH - rom) / rdm;
            let e1 = (f32(k + 1) * S + ULF_REACH - rom) / rdm;
            let s0 = max(min(e0, e1), ta);
            let s1 = min(max(e0, e1), tb);
            if (trans < 0.02 && s0 >= hit.d) {
                break;
            }
            if (s0 >= s1 || (s0 > h0 && s1 < h1)) {
                continue;
            }
            let n0 = ron + rdn * s0;
            let n1 = ron + rdn * s1;
            let ja = i32(floor((min(n0, n1) - ULF_REACH) / S));
            let jb = i32(floor((max(n0, n1) + ULF_REACH) / S));
            let m = min(jb - ja + 1, 7 + zero);
            for (var r = 0; r < m; r = r + 1) {
                let j = select(jb - r, ja + r, rdn >= 0.0);
                let cell = select(vec2<i32>(j, k), vec2<i32>(k, j), mx);
                let dc = length((vec2<f32>(cell) + 0.5) * S - 8.0) / 16.0;
                if (dc < band.x || dc > band.y) {
                    continue;
                }
                var o = 0u;
                if (lvl == 0) {
                    if (max(abs(cell.x), abs(cell.y)) > ULF_R0) {
                        continue;
                    }
                    o = ULF_D0 + u32((cell.y + ULF_R0) * (2 * ULF_R0 + 1) + cell.x + ULF_R0) * 3u;
                } else {
                    if (min(cell.x, cell.y) < -ULF_QN || max(cell.x, cell.y) >= ULF_QN) {
                        continue;
                    }
                    o = ULF_DN + u32(lvl - 1) * u32(8 * ULF_QN * ULF_QN) + u32((cell.y + ULF_QN) * 2 * ULF_QN + cell.x + ULF_QN) * 2u;
                }
                let wo = mod_data[o];
                if (wo == 0xFFFFFFFFu) {
                    continue;
                }
                // (the table's seconds are the mod's and the land under the pixel goes by the pass's own, `ul_when` worked
                // out again: the two can differ by a hair, and in a frame between them neither the land nor its tile
                // would be drawn. A tile is drawn that hair before it goes and after it is back, standing where it stood)
                var s = t - bitcast<f32>(wo);
                if (s < 0.0 && s > -0.002) {
                    s = 0.0;
                }
                var rising = false;
                if (s < 0.0 || s >= UL_FALL) {
                    var left = bitcast<f32>(mod_data[o + 1u]) - t;
                    if (left <= 0.0 && left > -0.002) {
                        left = 1.0e-6;
                    }
                    if (left <= 0.0 || left >= ULF_RISE) {
                        continue;
                    }
                    s = left * (UL_FALL / ULF_RISE);
                    rising = true;
                }
                // (the room it can be in now, by how long it has been falling: its footprint and the little it has
                // tipped past it, between the heights it has dropped to; most of a slab's tiles are passed by here)
                let rs = 1.5 + (ULF_REACH - 2.0) * s / UL_FALL;
                let a0 = (vec2<f32>(cell) * S - rs - ro.xz) * ixz;
                let a1 = (vec2<f32>(cell) * S + S + rs - ro.xz) * ixz;
                let en = max(max(min(a0.x, a1.x), min(a0.y, a1.y)), ta);
                let ex = min(min(max(a0.x, a1.x), max(a0.y, a1.y)), tb);
                let down = ul_drop(s);
                if (en >= ex || (trans < 0.02 && en >= hit.d) || max(ro.y + rd.y * en, ro.y + rd.y * ex) < ULF_YLO - down - rs || min(ro.y + rd.y * en, ro.y + rd.y * ex) > yhi - down) {
                    continue;
                }
                var data = 1u;
                if (lvl == 0) {
                    data = mod_data[o + 2u];
                }
                // (a tile drawn from the picture is never taken out of the world: the game still draws its land where it
                // stood. A ray whose own pixel shows something beyond the room the tile can be in went through that
                // room over the land as it stood, and goes over it still as it falls, lower: nothing of it to meet.
                // Most rays that cross a far tile's room cross it so, over its top, and none of those has its height
                // found off the picture)
                if (data == 1u && seen > ex + 2.0) {
                    continue;
                }
                let h = ulf_tile(cell, lvl, S, s, rising, data, ro, rd, select(tmax, min(tmax, hit.d), trans < 0.02), pix);
                if (h.a > 0.0) {
                    if (h.d < hit.d) {
                        col = h.col * h.a + col * (1.0 - h.a);
                        hit.d = h.d;
                    } else {
                        col = col + trans * h.a * h.col;
                    }
                    trans = trans * (1.0 - h.a);
                }
            }
        }
    }
    hit.a = 1.0 - trans;
    hit.col = col / max(hit.a, 1.0e-4);
    return hit;
}
// ==== [ul stages] ====================================================================================================
// How much of a pixel a line covers: the pixel's middle `e` blocks from the line's, the line `hw` blocks to each side,
// the pixel `fw` blocks across.
fn ul_cov(e: f32, hw: f32, fw: f32) -> f32 {
    return saturate((hw - e) / fw + 0.5);
}
// The finale's wall: between the wave's front on the land and its front on the sky stands a round wall of the lattice
// (a post where it crosses a chunk's border, a rule every sixteen blocks up), faint far out and gathering as it closes;
// over the hole it hangs, thinning downward. As it closes on the aimed block it is a column, then a post of light from
// the ground to the sky's plane, which goes out from its foot upward. `lcam` the camera and `aim` the aimed block from
// the last chunk's low corner; how much of the pixel it lights.
fn ul_fin_wall(lcam: vec3<f32>, aim: vec2<f32>, dir: vec3<f32>, reach: f32, pa: f32, t: f32) -> f32 {
    let te = t - UL_FIN_SEAT;
    if (t < UL_FIN_GO - 0.25 || te > 0.7) {
        return 0.0;
    }
    let rr = ul_fin_r(t);
    let gy = block_y() + 1.0;
    let o = lcam.xz - aim;
    let m2 = max(dot(dir.xz, dir.xz), 1.0e-6);
    let b = dot(o, dir.xz);
    let s0 = -b / m2;
    let e2 = max(dot(o, o) - b * b / m2, 0.0);
    // (never thinner than a pixel and a half: thinner than that it is as bright as it is wide)
    let fw0 = max(s0, 1.0) * pa;
    let rw = max(rr, max(0.3, 1.1 * fw0));
    let disc = rw * rw - e2;
    let gather = clamp(0.1 * pow(150.0 / max(rr, 1.0), 0.6), 0.1, 0.55) * smoothstep(UL_FIN_GO - 0.25, UL_FIN_GO + 0.1, t);
    var a = 0.0;
    // (the light it gathers shows round it as it closes: a soft glow about the post, widest and brightest as it seats)
    if (rr < 60.0 && s0 > 0.0 && s0 < reach) {
        let y = (lcam.y + dir.y * s0 - gy) / UL_SKY_H;
        if (y > -0.05 && y < 1.0) {
            let wide = 3.5 + 0.02 * s0 + 0.5 * rr;
            let k = (1.0 - smoothstep(12.0, 60.0, rr)) * (1.0 - smoothstep(0.1, 0.55, te - 0.25 * saturate(y)));
            a = (0.45 + 0.25 * exp(-abs(te) / 0.15)) * k * exp(-sqrt(e2) / wide) * smoothstep(-0.05, 0.02, y) * (1.0 - smoothstep(0.75, 1.0, y));
        }
    }
    if (disc <= 0.0) {
        return a;
    }
    let h = sqrt(disc / m2);
    for (var k = 0; k < 2; k = k + 1) {
        let s = s0 + select(h, -h, k == 0);
        if (s <= 0.05 || s >= reach) {
            continue;
        }
        let p = lcam + dir * s;
        let up = (p.y - gy) / UL_SKY_H;
        let under = 1.0 - smoothstep(0.0, 56.0, gy - p.y);
        if (up > 1.0 || under <= 0.0) {
            continue;
        }
        // (once it has closed, the post goes out from its foot upward, as the boot leaves it)
        let post = 1.0 - smoothstep(0.0, 0.3, te - 0.1 - 0.25 * saturate(up));
        let fw = s * pa;
        let n = (o + dir.xz * s) / rw;
        let limb = 1.0 / max(abs(dot(dir.xz, n)), 0.3);
        let fwl = fw * limb;
        let gx = abs(p.x - 16.0 * round(p.x / 16.0)) / max(abs(n.y), 0.05);
        let gz = abs(p.z - 16.0 * round(p.z / 16.0)) / max(abs(n.x), 0.05);
        let posts = ul_cov(min(gx, gz), max(0.3, 0.8 * fwl), fwl) * (1.0 - smoothstep(3.0, 8.0, fwl));
        let gv = abs(p.y - 16.0 * round(p.y / 16.0));
        let rules = ul_cov(gv, max(0.25, 0.8 * fw), fw) * (1.0 - smoothstep(3.0, 8.0, fw));
        // (its lines stand out of it while it is wide; as it gathers it is all light)
        let pat = mix(0.34 + 0.66 * max(posts, 0.7 * rules), 1.0, 0.6 * smoothstep(0.2, 0.55, gather));
        a = a + (1.0 - a) * saturate(gather * min(limb, 2.2) * pat) * under * post;
    }
    return a;
}
// The boot's curtain: where its front is, a wall of light stands from the land to the sky's plane, all the way round:
// brightest at its foot, where it hugs the land's every rise and fall (a band `ul_wall_h` high, higher the further
// out: how high over the land a point of it is, is read off the picture, stepping down from the point to where the
// land's own depth is met), thinning upward and gathering again where it meets the sky; a post in it where it crosses
// a chunk's border and a rule every sixteen blocks up, as the void's lattice has. `lcam` the camera and `aim` the
// aimed block from the last chunk's low corner; x how much of the pixel it lights, y how white.
fn ul_wall_h(rr: f32) -> f32 {
    return 5.0 + 0.03 * rr;
}
fn ul_swp_wall(lcam: vec3<f32>, aim: vec2<f32>, dir: vec3<f32>, reach: f32, pa: f32, sw: f32) -> vec2<f32> {
    if (sw <= 0.0 || sw >= UL_SWP_RUN) {
        return vec2<f32>(0.0);
    }
    let rr = ul_swp_r(sw);
    let hh = ul_wall_h(rr);
    let o = lcam.xz - aim;
    let m2 = max(dot(dir.xz, dir.xz), 1.0e-6);
    let b = dot(o, dir.xz);
    let disc = rr * rr - max(dot(o, o) - b * b / m2, 0.0);
    if (disc <= 0.0) {
        return vec2<f32>(0.0);
    }
    let h = sqrt(disc / m2);
    let gy = block_y() + 1.0;
    let holes = mod_data[2] == 1u;
    // (it is there from the first frame, bolder the further out it has run (it is smaller in the picture then), and
    // thins away as it runs out past where the land is drawn)
    let there = smoothstep(0.0, 0.04, sw) * (1.0 - smoothstep(900.0, UL_SWP_FAR, rr)) * (0.55 + 0.45 * smoothstep(60.0, 500.0, rr));
    var a = 0.0;
    var wh = 0.0;
    let zero = i32(frame.resolution.x < 0.0);
    for (var k = 0; k < 2 + zero; k = k + 1) {
        let s = -b / m2 + select(h, -h, k == 0);
        if (s <= 0.3 || s >= reach) {
            continue;
        }
        let p = dir * s;
        let pw = lcam + p;
        let hb = pw.y - gy;
        if (hb < -60.0 || hb > UL_SKY_H) {
            continue;
        }
        let fw = s * pa;
        let n = (o + dir.xz * s) / rr;
        let limb = min(1.0 / max(abs(dot(dir.xz, n)), 0.3), 2.2);
        // (a post where it crosses a chunk's border, a rule every sixteen blocks up)
        let gx = abs(pw.x - 16.0 * round(pw.x / 16.0)) / max(abs(n.y), 0.05);
        let gz = abs(pw.z - 16.0 * round(pw.z / 16.0)) / max(abs(n.x), 0.05);
        let fwl = fw * limb;
        let post = ul_cov(min(gx, gz), max(0.22, 0.8 * fwl), fwl) * (1.0 - smoothstep(2.5, 7.0, fwl));
        let gv = abs(pw.y - 16.0 * round(pw.y / 16.0));
        let rules = ul_cov(gv, max(0.2, 0.8 * fw), fw) * (1.0 - smoothstep(2.5, 7.0, fw));
        // how far down from the point the land is: in fifths of the foot's height, then twice halved. Over the hole
        // (the terrain on: the real chunks are gone) it stands in the air where the land was, at the target's ground
        var lo = 0.0;
        var hi = -1.0;
        var steps = 5 + zero;
        var body = 1.0;
        if (holes && ul_real(vec2<i32>(floor(pw.xz / 16.0)))) {
            steps = 0;
            lo = hb;
            hi = select(-1.0, lo, lo >= 0.0 && lo < hh);
            if (lo < 0.0) {
                // (and under it there a veil of its light hangs down into the hole, thinning, its posts with it)
                let g = saturate(0.3 * limb * exp(lo / 14.0) + 0.5 * post * exp(lo / 22.0)) * there * smoothstep(-60.0, -44.0, lo);
                a = a + (1.0 - a) * g;
                body = 0.0;
            }
        }
        for (var j = 1; j <= steps; j = j + 1) {
            let aj = hh * f32(j) * 0.2;
            let clip = frame.projection * frame.view * vec4<f32>(p.x, p.y - aj, p.z, 1.0);
            let uv = vec2<f32>(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5);
            if (clip.w <= 0.0 || any(uv < vec2<f32>(0.0)) || any(uv > vec2<f32>(1.0))) {
                break;
            }
            if (linear_depth(depth_at(uv)) <= clip.w + 0.25 + 0.002 * clip.w) {
                hi = aj;
                break;
            }
            lo = aj;
        }
        // (the curtain itself: its light thick near the land and thinning upward, gathering again under the sky; its
        // posts and rules standing out of it)
        let prof = 0.17 + 0.6 * exp(-max(hb, 0.0) / 36.0) + 0.45 * exp(-(UL_SKY_H - hb) / 9.0);
        var g = saturate(limb * prof * (0.42 + 0.58 * max(post, 0.8 * rules))) * body;
        if (hi >= 0.0) {
            for (var j = 0; j < min(steps, 2 + zero); j = j + 1) {
                let aj = 0.5 * (lo + hi);
                let clip = frame.projection * frame.view * vec4<f32>(p.x, p.y - aj, p.z, 1.0);
                let uv = clamp(vec2<f32>(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5), vec2<f32>(0.0), vec2<f32>(1.0));
                if (linear_depth(depth_at(uv)) <= clip.w + 0.25 + 0.002 * clip.w) {
                    hi = aj;
                } else {
                    lo = aj;
                }
            }
            // (its foot: white-hot on the land, a line along its top)
            let over = 0.5 * (lo + hi) / hh;
            let cap = ul_cov(abs(over - 0.94) * hh, max(0.06 * hh, 0.9 * fw), fw);
            let foot = exp(-over / 0.35);
            g = max(g, saturate(max(max(0.5 * limb * (0.3 + foot), 0.85 * cap), 0.7 * post * (1.0 - 0.6 * over))));
            wh = max(wh, max(cap, foot * foot));
        }
        a = a + (1.0 - a) * g * there;
    }
    return vec2<f32>(a, wh);
}
// The boot's pillars: on every chunk the front has reached a pillar of light stands from the land to the sky's plane.
// It shoots up as the front gets there, stands UL_SWP_HOLD, then lets go of the land and is drawn up into the sky,
// gone UL_SWP_LIFT later: at any moment they are a ring of hundreds round the middle, a forest whose floor lifts
// away behind it. One at the middle of every chunk near the eye; further off only every second chunk's is drawn,
// then every fourth's and every eighth's (counted from the last chunk), heavier, so that they always stand some
// pixels apart (UL_SWP_SEEN grid lines of each kind, one kind fading into the next); kind by kind the ray's line
// over the ground is walked a grid line at a time across the ring, and at each the one nearest pillar is tried.
// With them the column on the aimed block itself, the first and the thickest. What is under the land they stand on
// hides them: only a point nearer than `reach` shows. x how much of the pixel they light, y how white.
const UL_SWP_SEEN: f32 = 18.0;
fn ul_swp_pillars(lcam: vec3<f32>, aim: vec2<f32>, dir: vec3<f32>, reach: f32, pa: f32, sw: f32) -> vec2<f32> {
    let m = length(dir.xz);
    if (sw <= 0.0 || sw >= UL_SWP_END || m < 0.02) {
        return vec2<f32>(0.0);
    }
    let gy = block_y() + 1.0;
    let life = UL_SWP_HOLD + UL_SWP_LIFT;
    let m2 = m * m;
    let o = lcam.xz - aim;
    let b = dot(o, dir.xz);
    var acc = 0.0;
    var core = 0.0;
    // the column on the aimed block: it swells with the seat's flash and goes out from its foot upward
    let sc = -b / m2;
    if (sc > 0.0 && sc < reach && sw < 1.1) {
        let e = length(o + dir.xz * sc);
        let hgt = lcam.y + dir.y * sc - gy;
        let lift = saturate((sw - 0.4) / 0.65);
        let bot = UL_SKY_H * lift * lift;
        if (hgt > -1.0 && hgt < UL_SKY_H && e < 60.0) {
            let w = max(sc * pa, 0.02);
            let cov = saturate((1.0 + 2.4 * exp(-sw / 0.12) - e) / w + 0.5);
            let halo = 0.6 * exp(-e / (4.0 + 12.0 * exp(-sw / 0.2)));
            let env = select(1.0, smoothstep(bot, bot + 24.0, hgt), sw > 0.4) * (0.45 + 0.55 * exp(-sw / 0.3)) * smoothstep(1.0, 8.0, sc * m);
            acc = (1.6 * cov + halo) * env;
            core = cov * env;
        }
    }
    // the ring they stand in: out to the front, in to where the first of them have gone; and the ray's stretch across
    // it, between the heights they reach
    let r1 = min(ul_swp_r(sw), UL_SWP_FAR) + 8.0;
    let r0 = ul_swp_r(sw - life) - 8.0;
    let c = dot(o, o);
    let disc = b * b - m2 * (c - r1 * r1);
    var ta = 0.05;
    var tb = -1.0;
    if (disc > 0.0) {
        let sq = sqrt(disc);
        ta = max((-b - sq) / m2, 0.05);
        tb = min((-b + sq) / m2, reach);
    }
    if (abs(dir.y) > 1.0e-5) {
        let ya = (ULF_YLO - lcam.y) / dir.y;
        let yb = (gy + UL_SKY_H - lcam.y) / dir.y;
        ta = max(ta, min(ya, yb));
        tb = min(tb, max(ya, yb));
    }
    var h0 = 1.0;
    var h1 = 0.0;
    if (r0 > 0.0) {
        let dh = b * b - m2 * (c - r0 * r0);
        if (dh > 0.0) {
            h0 = (-b - sqrt(dh)) / m2;
            h1 = (-b + sqrt(dh)) / m2;
        }
    }
    let swap = abs(dir.z) > abs(dir.x);
    var d = dir.xz;
    var ol = lcam.xz - vec2<f32>(8.0);
    if (swap) {
        d = d.yx;
        ol = ol.yx;
    }
    let inv = 1.0 / d.x;
    let sa = sign(d.x);
    let across = abs(d.x) / m;
    let holes = mod_data[2] == 1u;
    let zero = i32(frame.resolution.x < 0.0);
    // (the counts read as the pass runs, so the levels stay a loop)
    let levels = select(4 + zero, 0, ta >= tb);
    let kmax = i32(UL_SWP_SEEN) + zero;
    for (var l = 0; l < levels; l = l + 1) {
        let side = 16.0 * f32(1 << u32(l));
        let whole = side * UL_SWP_SEEN;
        // (a kind is drawn from where the finer one begins to fade, 0.35 of its own reach, to its reach)
        let near = select(0.35 * whole, 0.0, l == 0);
        let far = min(tb, whole);
        let lo = max(ta, near);
        if (lo >= far) {
            continue;
        }
        let hw = 0.2 * pow(1.6, f32(l));
        let gain = pow(0.9, f32(l));
        var at = (floor((ol.x + d.x * lo) / side) + step(0.0, sa)) * side;
        for (var k = 0; k < kmax; k = k + 1) {
            var tk = (at - ol.x) * inv;
            if (tk > h0 && tk < h1) {
                // (over the middle, where they have gone: on to its far side)
                at = (floor((ol.x + d.x * h1) / side) + step(0.0, sa)) * side;
                tk = (at - ol.x) * inv;
            }
            if (tk > far) {
                break;
            }
            let a = at;
            at = at + sa * side;
            let bq = ol.y + d.y * tk;
            let bc = round(bq / side) * side;
            let e = abs(bq - bc) * across;
            let w = tk * pa;
            let wide = 2.2 * hw + w;
            if (e > 2.6 * wide) {
                continue;
            }
            var cp = vec2<f32>(a, bc);
            if (swap) {
                cp = cp.yx;
            }
            let r = length(cp + vec2<f32>(8.0) - aim);
            let age = sw - ul_swp_at(r);
            if (age <= 0.0 || age >= life || r < 12.0 || r > UL_SWP_FAR) {
                continue;
            }
            // (where its foot stands, from the target's ground: over the hole (the terrain on: the real chunks are
            // gone), on the hole's floor)
            var base = -70.0;
            if (holes && r < 16.0 * (UL_RC + UL_RAG) && ul_real(vec2<i32>(round(cp / 16.0)))) {
                base = ULF_YLO + 1.0 - gy;
            }
            let hgt = lcam.y + dir.y * tk - gy;
            let lift = saturate((age - UL_SWP_HOLD) / UL_SWP_LIFT);
            let bot = mix(base, UL_SKY_H, lift * lift);
            if (hgt > mix(base, UL_SKY_H, saturate(age / 0.07)) || hgt < bot) {
                continue;
            }
            // (one kind fading into the next, and none at arm's length; brightest at its foot, under the sky and
            // as it comes up; its foot soft once it has let go)
            var lod = (1.0 - smoothstep(0.7 * whole, whole, tk)) * smoothstep(2.0, 14.0, tk * m) * (1.0 - smoothstep(900.0, UL_SWP_FAR, r)) * gain;
            if (l > 0) {
                lod = lod * smoothstep(0.35 * whole, 0.5 * whole, tk);
            }
            let cov = saturate((max(hw, 0.75 * w) - e) / w + 0.5) * min(hw / (0.75 * w), 1.0);
            let halo = 0.2 * exp(-e / wide);
            let shape = 0.42 + 0.85 * exp(-max(hgt - max(bot, 0.0), 0.0) / 26.0) + 0.55 * saturate(1.0 - (UL_SKY_H - hgt) / 14.0);
            let env = (1.0 + 2.0 * exp(-age / 0.07)) * select(1.0, smoothstep(bot, bot + 16.0, hgt), age > UL_SWP_HOLD);
            acc = acc + (cov + halo) * shape * env * lod;
            core = core + cov * shape * env * lod;
        }
    }
    return vec2<f32>(0.85 * (1.0 - exp(-1.1 * acc)), saturate(core / max(acc, 1.0e-3)));
}
@fragment fn fs_main(in: StageIn) -> @location(0) vec4<f32> {
    let uv = in.uv;
    let depth = depth_at(uv);
    let col = textureSampleLevel(scene_color, nearest_sampler, uv, 0.0);
    let sky = is_sky(depth);
    let rel = world_offset(uv, select(depth, 0.5, sky));
    // (the face under the pixel and how far the pixel reaches across it, from its neighbours: taken here, where every
    // pixel takes them)
    let dpx = dpdx(rel);
    let dpy = dpdy(rel);
    let nrm = normalize(cross(dpx, dpy) + vec3<f32>(0.0, 1.0e-6, 0.0));
    let t = now();
    if (!ul_ready() || t <= 0.0 || t >= UL_LEN) {
        return col;
    }
    let cc = ul_cc();
    // (the land's points are taken from the last chunk's low corner, the difference first, so they are exact far from
    // the world's origin: `lcam` the camera from it, its height the world's)
    let lcam = (frame.camera_position.xyz - vec3<f32>(f32(cc.x) * 16.0, 0.0, f32(cc.y) * 16.0)) + camera_rest();
    let dist = length(rel);
    let dir = rel / max(dist, 1.0e-4);
    let pa = ulv_pa();
    // what stands under the pixel: its colour `o`, how far off it is (`reach`), or nothing (`gone`: the void shows)
    var o = col.rgb;
    var gone = false;
    var reach = dist;
    // (the scan's front, and how hard it flares as it nears the horizon; in the finale the wave's, coming back in:
    // `fin_k` takes everything of the finale out together at its end)
    let aim = ul_aim();
    let fin = t >= UL_FIN;
    let fin_k = select(1.0, 1.0 - smoothstep(UL_FIN_SEAT + 0.7, UL_FIN_OUT, t), fin);
    let scanning = t < UL_SCAN + 2.9 || (fin && t < UL_FIN_OUT);
    var rt = ul_scan_r(t);
    var flare = smoothstep(300.0, UL_SCAN_R, rt) * (1.0 - smoothstep(UL_SCAN + 0.15, UL_SCAN + 0.6, t));
    if (fin) {
        rt = ul_fin_r(t);
        flare = smoothstep(300.0, UL_FIN_R, rt);
    }

    // the sky's tile this pixel looks through, on its plane (level and low rays: past the horizon, the first to go)
    var sky_stage = 4;
    var sky_p = vec2<f32>(0.0);
    var sky_age = -1.0;
    var sky_seat = -1.0;
    var level_k = 0.0;
    let up = block_y() + UL_SKY_H - lcam.y;
    let on_plane = dir.y * up > 0.0 && abs(dir.y) > 0.012;
    if (t < UL_SWEEP0) {
        sky_stage = 0;
    }
    if (on_plane) {
        sky_p = lcam.xz + dir.xz * (up / dir.y);
        let sky_w = ul_sky_when(vec2<i32>(floor(sky_p / 16.0)));
        sky_stage = ul_stage(sky_w, t);
        sky_seat = t - sky_w.back;
        // (nothing of it goes wrong before the scan has passed it)
        if (fin) {
            sky_age = t - ul_fin_at(length(sky_p - aim));
        } else {
            sky_age = t - ul_scan_at(length(sky_p - aim));
            if (sky_age < 0.0 && sky_stage < 4) {
                sky_stage = 0;
            }
        }
    } else if (t >= UL_RELOAD + UL_RELOAD_LEN - 0.45) {
        // (level rays never meet the plane: the furthest sky, back with the last of the ripple, over a moment)
        sky_stage = 0;
        level_k = 1.0 - smoothstep(UL_RELOAD + UL_RELOAD_LEN - 0.45, UL_RELOAD + UL_RELOAD_LEN - 0.02, t);
    }
    // the boot: how long ago it left (under 0: not yet), and whether anything of it is still to be seen
    let sw = t - UL_SWP;
    let sweeping = sw > 0.0 && sw < UL_SWP_END;
    let ok_hi = mix(UL_OK_COL, vec3<f32>(1.0), 0.72);
    let sky_px = sky || abs(lcam.y + rel.y - UL_CLOUD_Y) < 6.0;
    if (fin && sw < UL_SWP_RUN + 0.5) {
        // (the finale's standby: what the wave coming in has passed is left dim and cold, the land and the sky over
        // it, from the horizon inward, until the boot going out switches it on; the furthest of it as the boot's
        // front runs out of sight)
        var rs = 1.0e6;
        if (!sky_px) {
            rs = length(lcam.xz + rel.xz - aim);
        } else if (on_plane) {
            rs = length(sky_p - aim);
        }
        let k = smoothstep(0.0, 0.45, t - ul_fin_at(rs)) * (1.0 - smoothstep(-0.03, 0.06 + 0.34 * smoothstep(700.0, UL_SWP_FAR, rs), sw - ul_swp_at(rs)));
        o = mix(o, vec3<f32>(0.50, 0.58, 0.74) * (0.62 * luminance(o)), UL_STANDBY * k);
    }

    if (sky_px) {
        reach = 1.0e9;
        if (sky_stage == 4) {
            gone = true;
        } else {
            let foot = up / dir.y * pa / abs(dir.y);
            if (sky_stage >= 2) {
                // (the sky's own missing texture, in squares of four blocks up there)
                // (filtered to its even mix where its squares are under a pixel: unloading_void.wgsl's ulv_checker, the
                // same the plates wear as they let go)
                // (seated again, it is the missing texture for a moment and then the sky: the plate wore it as it came in)
                var k = 0.88;
                if (sky_seat >= 0.0) {
                    k = 0.88 * (1.0 - smoothstep(0.0, 0.07, sky_seat));
                }
                o = mix(col.rgb, ulv_checker(sky_p, foot), k);
            }
            if (sky_seat >= 0.0 && sky_seat < 0.4 && t < UL_FIN) {
                // (and it locks: the tile flashes pale as it stops, its outline lit a moment longer; far off, a line
                // of light running out across the sky behind the missing texture's)
                let tl = ul_tile(vec2<i32>(floor(sky_p / 16.0)), 1);
                let side = f32(16 << u32(tl.lvl));
                let f = sky_p - floor(sky_p / side) * side;
                let ed = min(f, vec2<f32>(side) - f);
                let grid = ul_cov(min(ed.x, ed.y), max(0.3, 0.9 * foot), foot) * (1.0 - smoothstep(side / 8.0, side / 3.0, foot));
                o = mix(o, vec3<f32>(0.92, 0.98, 1.0), max(0.6 * exp(-sky_seat / 0.06), 0.85 * grid * (1.0 - smoothstep(0.06, 0.4, sky_seat))));
            }
            if (scanning && on_plane && sky_age < 2.2) {
                // (the scan crosses the sky too, on its plane: the front's line, and behind it the sky's own tiles
                // shown for a moment, the squares it will come down in)
                // (how far behind the front the point is: the scan's runs out, the finale's wave comes in)
                let d = select(rt - length(sky_p - aim), length(sky_p - aim) - rt, fin);
                let lw = max(0.7, (1.6 + 2.4 * flare) * foot);
                var a = ul_cov(abs(d - 0.5 * lw), 0.5 * lw, foot) * (0.75 + 0.25 * flare) * (1.0 - smoothstep(UL_SCAN + 0.05, UL_SWEEP0 - 0.05, t));
                if (fin) {
                    a = ul_cov(abs(d - 0.5 * lw), 0.5 * lw, foot);
                }
                if (sky_age >= 0.0) {
                    let tl = ul_tile(vec2<i32>(floor(sky_p / 16.0)), 1);
                    let side = f32(16 << u32(tl.lvl));
                    let f = sky_p - floor(sky_p / side) * side;
                    let ed = min(f, vec2<f32>(side) - f);
                    let grid = ul_cov(min(ed.x, ed.y), max(0.2, 0.8 * foot), foot) * (1.0 - smoothstep(side / 8.0, side / 3.0, foot));
                    var gk = 0.42;
                    if (fin) {
                        // (the answer is plainer than the question: behind the wave every tile of the sky is the void's
                        // own dark for a moment, a shade of its own, and comes back as the sky)
                        let sh = 0.55 + 0.9 * ul_h(tl.q.x, tl.q.y, 40u + u32(tl.lvl));
                        o = mix(o, vec3<f32>(0.020, 0.046, 0.115) * sh, 0.78 * smoothstep(0.0, 0.04, sky_age) * exp(-sky_age / 0.5) * fin_k);
                        gk = 0.8;
                    }
                    a = max(a, grid * gk * exp(-sky_age / 0.45) * (1.0 - smoothstep(1.1, 2.2, sky_age)));
                    o = o + UL_SCAN_COL * 0.16 * exp(-sky_age / 0.25) * fin_k * (vec3<f32>(1.0) - o);
                }
                o = mix(o, vec3<f32>(0.90, 0.97, 1.0), a * fin_k);
            }
            if (sweeping && on_plane) {
                // (the boot overhead: its front crosses the sky's plane over where it is on the land, the sky behind
                // it a sheet of light for a moment, and each tile of the sky it passes shows its outline)
                let rs = length(sky_p - aim);
                if (rs < UL_SWP_FAR) {
                    let tl = ul_tile(vec2<i32>(floor(sky_p / 16.0)), 1);
                    let side = f32(16 << u32(tl.lvl));
                    let av = sw - ul_swp_at(length((vec2<f32>(tl.q) + 0.5) * side - aim));
                    let f = sky_p - floor(sky_p / side) * side;
                    let ed = min(f, vec2<f32>(side) - f);
                    let grid = ul_cov(min(ed.x, ed.y), max(0.3, 0.9 * foot), foot) * (1.0 - smoothstep(side / 8.0, side / 3.0, foot));
                    let fark = 1.0 - smoothstep(900.0, UL_SWP_FAR, rs);
                    let ag = sw - ul_swp_at(rs);
                    if (av > 0.0) {
                        // (a tile the front has reached is the void's dark behind its own outline, as the land
                        // under it is a drawing of itself; then the sky is back in it, with a flash)
                        let back = av - UL_SWP_HOLD - 0.25 * ul_h(tl.q.x, tl.q.y, 60u + u32(tl.lvl));
                        if (back < 0.0) {
                            let sh = 0.7 + 0.6 * ul_h(tl.q.x, tl.q.y, 40u + u32(tl.lvl));
                            o = mix(o, vec3<f32>(0.012, 0.05, 0.055) * sh, 0.86 * smoothstep(0.0, 0.03, av) * fark);
                            o = mix(o, mix(UL_OK_COL, vec3<f32>(1.0), 0.3), 0.75 * grid * fark);
                        } else if (back < 0.5) {
                            o = o + ok_hi * 0.45 * exp(-back / 0.07) * fark * (vec3<f32>(1.0) - o);
                            o = mix(o, UL_OK_COL, 0.6 * grid * (1.0 - smoothstep(0.0, 0.45, back)) * fark);
                        }
                    }
                    var front = 0.0;
                    var glow = 0.45 * exp(ag / 0.03);
                    if (ag >= 0.0) {
                        let lw = max(3.0, 2.4 * foot) * (1.0 + rs / 160.0);
                        front = ul_cov(abs(ag * ul_swp_v(rs) - 0.5 * lw), 0.5 * lw, foot);
                        glow = 0.6 * exp(-ag / 0.07) + 0.15 * exp(-ag / 0.3);
                    }
                    o = o + UL_OK_COL * glow * fark * (vec3<f32>(1.0) - o);
                    o = mix(o, ok_hi, 0.9 * front * fark);
                }
            }
        }
    } else {
        // the land: the chunk the pixel's point is in (a little into the block it lies on, so a face on a chunk's
        // border is its own chunk's)
        let lp = lcam + rel;
        let pin = lp + dir * (0.02 + dist * 0.0004);
        let c = vec2<i32>(floor(pin.xz / 16.0));
        let w = ul_when(c);
        var stage = ul_stage(w, t);
        // (how far a pixel reaches across the face along each of the world's axes; at an outline, where its neighbours
        // lie on something else, no further than a pixel seen edge on)
        let fmin = pa * dist;
        let f3 = clamp(abs(dpx) + abs(dpy), vec3<f32>(fmin), vec3<f32>(12.0 * fmin));
        // (the scan: how far the point is from the middle of the last chunk, block by block where a block is big
        // enough to tell, and how long ago the front passed it; nothing of a chunk goes wrong before that)
        let off = pin.xz - aim;
        let rc = length(off);
        let gr = off / max(rc, 1.0e-3);
        let fr = clamp(abs(dot(dpx.xz, gr)) + abs(dot(dpy.xz, gr)), fmin, 12.0 * fmin);
        let rq = mix(length(floor(pin.xz) + 0.5 - aim), rc, smoothstep(0.25, 0.6, fr));
        let an = abs(nrm);
        let xface = an.x > an.y && an.x > an.z;
        let zface = !xface && an.z > an.y;
        // (`age`: how long ago the front passed the point; `d`: how far behind the front it is, in blocks; `dg`: the
        // same for the glow ahead of the front; `fl`: a pixel's reach across the front; `vf`: the finale's wave's
        // speed over the face)
        var age = t - ul_scan_at(rq);
        var d = rt - rq;
        var dg = d;
        var fl = fr;
        var vf = 0.0;
        if (fin) {
            // (the wave comes in, and what lies under the target's ground it runs down: the hole's sides top to
            // bottom, its floor after the land round it)
            let dep = clamp(block_y() + 1.0 - lp.y, 0.0, 200.0);
            vf = ul_fin_v(rq);
            if ((xface || zface) && dep > 0.5) {
                let gh = select(gr.x, gr.y, xface) / vf;
                vf = inverseSqrt(1.0 / (UL_FIN_DOWN * UL_FIN_DOWN) + gh * gh);
                fl = clamp(f3.y, fmin, 12.0 * fmin);
            }
            age = t - ul_fin_at(rq) - dep / UL_FIN_DOWN;
            d = age * vf;
            dg = min(d, rq - rt);
        } else if (age < 0.0 && stage < 4) {
            stage = 0;
        }
        if (stage == 4) {
            // (gone: the void behind it, or the sky's tile if that still stands there)
            reach = 1.0e9;
            if (sky_stage < 4 && dir.y > 0.012) {
                o = mix(frame.fog_color.rgb, frame.sky_color.rgb, saturate(dir.y * 3.0));
            } else {
                gone = true;
            }
        } else {
            // (lines are drawn on a block's own faces only: at an outline, where the pixel's neighbours lie on
            // something else, the face found is askew and a line there would sparkle)
            let square = smoothstep(0.93, 0.985, max(an.x, max(an.y, an.z)));
            // (the point and the face the flat colour and the missing texture are drawn by: a pixel seen through a
            // hole in a cut-out block takes the place of the face in front of it (`ul_hole`), if that is in its own
            // chunk; and the face is the one the point itself lies on (`ul_face_of`), not the one found from its
            // neighbours, which is askew wherever they lie on something else)
            var fpin = pin;
            var flp = lp;
            var fnrm = nrm;
            if (stage == 2 || stage == 3) {
                let fk = ul_hole(uv, depth, dist);
                if (fk < 1.0) {
                    let p2 = lcam + rel * fk;
                    let pin2 = p2 + dir * (0.02 + dist * 0.0004);
                    if (all(vec2<i32>(floor(pin2.xz / 16.0)) == c)) {
                        flp = p2;
                        fpin = pin2;
                    }
                }
                // (the face found from the neighbours where it is one of a block's own; else, and in a hole, by the point)
                if (fk < 1.0 || square < 0.5) {
                    fnrm = ul_face_of(flp, dist, nrm);
                }
            }
            if (stage == 2) {
                // (its textures gone flat: every block's face in the one colour at its middle)
                let fa = abs(fnrm);
                var mid = floor(fpin) + 0.5;
                if (fa.x > fa.y && fa.x > fa.z) {
                    mid.x = flp.x;
                } else if (fa.z > fa.y) {
                    mid.z = flp.z;
                } else {
                    mid.y = flp.y;
                }
                let m = mid - lcam;
                let clip = frame.projection * frame.view * vec4<f32>(m, 1.0);
                let muv = vec2<f32>(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5);
                if (clip.w > 0.0 && all(muv > vec2<f32>(0.0)) && all(muv < vec2<f32>(1.0))) {
                    let md = linear_depth(depth_at(muv));
                    if (abs(md - clip.w) < 0.6 + 0.01 * clip.w) {
                        o = textureSampleLevel(scene_color, nearest_sampler, muv, 0.0).rgb;
                    }
                }
            } else if (stage == 3) {
                // (the missing texture, lit as the land was; its cells bigger far off, so they never shimmer)
                let cell = 0.5 * exp2(ceil(log2(max(dist / 56.0, 1.0))));
                let shade = clamp(luminance(col.rgb) * 2.2, 0.45, 1.25);
                o = ul_missing(fpin, fnrm, cell) * shade;
            }
            let last = c.x == 0 && c.y == 0;
            let tl = ul_tile(c, 0);
            // (how long ago the boot reached the middle of the square the chunk goes in: under 0, not yet)
            let swp_av = sw - ul_swp_at(length((vec2<f32>(tl.q) + 0.5) * f32(16 << u32(tl.lvl)) - aim));

            // the scan (and in the finale the wave that answers it: the same look, coming in)
            let ahead = 1.5 + 0.03 * max(rt, 0.0);
            if (scanning && dg > -6.0 * ahead && age < 2.4) {
                var lines = 0.0;
                if (age >= 0.0) {
                    let fade = 1.0 - smoothstep(1.3, 2.4, age);
                    // (the two axes across the face, and a pixel's reach along each)
                    var q = lp.xz;
                    var fq = f3.xz;
                    if (xface) {
                        q = lp.zy;
                        fq = f3.zy;
                    } else if (zface) {
                        q = lp.xy;
                        fq = f3.xy;
                    }
                    if (stage < 2) {
                        // (behind the front the land is data for a moment: its own shading in the scan's colour, in
                        // bands four blocks high, a shade apart)
                        let band = floor((lp.y - 0.5 * nrm.y) * 0.25);
                        let shade = saturate(luminance(o) * 1.6) * select(0.82, 1.12, fract(band * 0.5) > 0.25);
                        let data = mix(vec3<f32>(0.015, 0.045, 0.12), vec3<f32>(0.30, 0.58, 0.98), shade);
                        o = mix(o, data, 0.72 * exp(-age / 0.42) * fade * fin_k);
                        // (a tag on each chunk's top, four blocks by four near one corner: its bits, read as the
                        // front passes and held a moment)
                        let fc = vec2<i32>(floor(pin.xz)) - c * 16 - vec2<i32>(2);
                        if (tl.lvl == 0 && !xface && !zface && square > 0.5 && all(fc >= vec2<i32>(0)) && all(fc < vec2<i32>(4))) {
                            let flick = u32(max(0.4 - age, 0.0) * 30.0);
                            let bits = pcg(bitcast<u32>(c.x) ^ pcg(bitcast<u32>(c.y) ^ pcg(flick + 0x7A6u)));
                            if (((bits >> u32(fc.x + 4 * fc.y)) & 1u) == 1u) {
                                let near = 1.0 - smoothstep(0.12, 0.35, max(fq.x, fq.y));
                                o = mix(o, vec3<f32>(0.74, 0.90, 1.0), 0.55 * near * smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.8, 1.9, age)) * fin_k);
                            }
                        }
                    }
                    // (every block's outline on the face, where blocks are big enough to draw them)
                    let e2 = vec2<f32>(0.5) - abs(fract(q) - 0.5);
                    let hw = max(vec2<f32>(0.04), 0.75 * fq);
                    let grid = max(ul_cov(e2.x, hw.x, fq.x), ul_cov(e2.y, hw.y, fq.y)) * (1.0 - smoothstep(0.1, 0.28, max(fq.x, fq.y)));
                    lines = grid * 0.5 * exp(-age / 0.5) * fade;
                    // (and on its sides the height's contours, every fourth block)
                    if (xface || zface) {
                        let ey = abs(lp.y - 4.0 * round(lp.y * 0.25));
                        lines = max(lines, ul_cov(ey, max(0.07, 0.8 * f3.y), f3.y) * (1.0 - smoothstep(0.5, 1.3, f3.y)) * 0.8 * exp(-age / 0.8) * fade);
                    }
                }
                // (the front itself: a line of whole blocks, never under a pixel and a half; two fainter behind it,
                // where it was a moment ago; a glow on the land just ahead of it, and one dying off behind)
                let lw = max(1.0, (1.6 + 2.4 * flare) * fl);
                let l1 = max(1.0, 1.5 * fl);
                var front = ul_cov(abs(d - 0.5 * lw), 0.5 * lw, fl);
                var d1 = d - 0.16 * vf;
                var d2 = d - 0.42 * vf;
                if (!fin) {
                    d1 = ul_scan_r(t - 0.16) - rq;
                    d2 = ul_scan_r(t - 0.42) - rq;
                }
                front = max(front, 0.5 * ul_cov(abs(d1 - 0.5 * l1), 0.5 * l1, fl));
                front = max(front, 0.28 * ul_cov(abs(d2 - 0.5 * l1), 0.5 * l1, fl));
                // (before it leaves, that glow is the charge coming up at the target)
                var glow = exp(min(dg, 0.0) / ahead) * (0.32 + 0.4 * flare) * smoothstep(0.0, UL_SCAN_T0, t);
                if (age >= 0.0) {
                    glow = 0.42 * exp(-age / 0.2);
                }
                o = o + UL_SCAN_COL * glow * fin_k * (vec3<f32>(1.0) - o);
                o = mix(o, UL_SCAN_COL, lines * square * fin_k);
                o = mix(o, vec3<f32>(0.92, 0.98, 1.0), 0.86 * front * fin_k);
            }
            // (the charge at the target before the front leaves: the rings of blocks round the aimed block light one
            // after the other, from eight out in to it, faster and faster; the block flashes as the front leaves it)
            let ring = max(abs(floor(pin.x) + 0.5 - aim.x), abs(floor(pin.z) + 0.5 - aim.y));
            if (ring < 7.5 && t < UL_SCAN_T0 + 0.9) {
                let x = t / UL_SCAN_T0;
                let at = 8.0 * (1.0 - x * x);
                var a = 0.0;
                if (x < 1.0) {
                    a = (0.35 + 0.5 * x) * saturate(1.0 - abs(ring + 0.5 - at)) + 0.25 * saturate(1.0 - abs(ring + 0.5 - at - 3.0));
                }
                a = a + select(0.0, smoothstep(0.75, 1.0, x) * exp(-max(t - UL_SCAN_T0, 0.0) / 0.22), ring < 1.5);
                o = mix(o, vec3<f32>(0.92, 0.98, 1.0), saturate(a) * smoothstep(0.0, 0.1, t));
            }

            // (the finale's seat: as the wave closes on the aimed block it flashes, and the blocks round it with it)
            if (fin && ring < 24.5) {
                let te = t - UL_FIN_SEAT;
                let a = smoothstep(-0.3, 0.0, te) * exp(-max(te, 0.0) / 0.25) * exp(-ring * select(0.2, 0.5, te < 0.0)) * (1.0 - smoothstep(0.5, 1.0, te));
                o = mix(o, vec3<f32>(0.92, 0.98, 1.0), 0.9 * a);
            }

            // its border: a line along the edge of the square it goes in (far off the chunks go in bigger squares),
            // never under a pixel and a half wide; across a bare side only its corners: the side itself lies on the
            // border. It lights as the scan's front passes and stays lit, faintly, until the chunk's last moments
            // bring it up again
            let side = f32(16 << u32(tl.lvl));
            let f = pin.xz - floor(pin.xz / side) * side;
            let ed = min(f, vec2<f32>(side) - f);
            let lod = vec2<f32>(1.0) - smoothstep(vec2<f32>(side / 8.0), vec2<f32>(side / 3.0), f3.xz);
            let bx = ul_cov(ed.x, max(0.1, 0.8 * f3.x), f3.x) * lod.x;
            let bz = ul_cov(ed.y, max(0.1, 0.8 * f3.z), f3.z) * lod.y;
            var edge = max(bx, bz);
            if (xface) {
                edge = bz;
            } else if (zface) {
                edge = bx;
            }
            edge = edge * square;
            if (edge > 0.0) {
                var bs = 0.0;
                var white = 0.0;
                if (last) {
                    // (the last chunk's is the first to light, with the charge, and the last to go, as the world is back)
                    bs = (0.26 + 0.54 * exp(-max(t - UL_SCAN_T0, 0.0) / 0.5)) * smoothstep(0.0, UL_SCAN_T0, t) * (1.0 - smoothstep(UL_RELOAD + UL_BACK0 - 0.5, UL_RELOAD + UL_BACK0 + 0.7, t));
                } else if (t >= w.back) {
                    bs = 0.9 * (1.0 - smoothstep(0.1, 0.7, t - w.back));
                } else if (age >= 0.0) {
                    let lit = exp(-age / 0.35);
                    let stay = mix(0.2, 0.07, smoothstep(100.0, 700.0, rc));
                    bs = mix(stay, 0.9, max(lit, smoothstep(-UL_PRE_LINES - 0.4, -UL_PRE_LINES + 0.2, t - w.out)));
                    white = 0.75 * lit;
                }
                if (fin && age >= 0.0) {
                    // (the finale: it lights again as the wave passes; near the middle it stays lit, faintly, and the
                    // hole's own outline and the last chunk's border brightly, until the wave has closed on the aimed
                    // block and the boot, leaving it, has passed them: that takes them, and leaves nothing lit)
                    let lit = exp(-age / 0.3);
                    var hold = 0.24 * (1.0 - smoothstep(200.0, 330.0, rc));
                    if (tl.lvl == 0 && rc < 330.0) {
                        let own = ul_real(c);
                        let nx = ul_real(c + vec2<i32>(select(1, -1, f.x < 8.0), 0)) != own;
                        let nz = ul_real(c + vec2<i32>(0, select(1, -1, f.y < 8.0))) != own;
                        if (last || (nx && (zface || (!xface && bx >= bz))) || (nz && (xface || (!zface && bz > bx)))) {
                            hold = 0.88;
                        }
                    }
                    bs = max(bs, max(0.9 * lit, hold * (1.0 - smoothstep(-0.03, 0.02, swp_av))) * fin_k);
                    white = 0.75 * lit;
                }
                o = mix(o, mix(UL_GRID_COL, vec3<f32>(0.92, 0.98, 1.0), white), bs * edge);
            }
            if (sweeping && rq < UL_SWP_FAR) {
                // the boot: its front, a band of white light racing out over the land wherever the land lies, light
                // running ahead of it and dying behind; what is under the target's ground round the middle (the
                // hole's sides and floor) it pours down, a layer of four blocks at a time down a side. As it reaches
                // the middle of the square a chunk goes in, the chunk is a drawing of itself in light: its own
                // shading in the green, every block's outline, its heights along its sides, its border bright, and a
                // pool of light on it where its pillar stands; then its textures slam back, with a flash
                let dep = clamp(block_y() + 1.0 - lp.y, 0.0, 400.0);
                let wallf = xface || zface;
                let hole = 1.0 - smoothstep(210.0, 270.0, rq);
                var pour = dep;
                if (wallf) {
                    pour = 4.0 * floor(dep * 0.25 + 0.01);
                }
                pour = min(pour / mix(900.0, UL_SWP_DOWN, hole), UL_SWP_POUR);
                let poured = wallf && dep > 0.5 && hole > 0.5;
                let fark = 1.0 - smoothstep(900.0, UL_SWP_FAR, rq);
                let ag = sw - ul_swp_at(rq) - pour;
                let av = swp_av - pour;
                let back = av - UL_SWP_HOLD - 0.25 * ul_h(tl.q.x, tl.q.y, 50u + u32(tl.lvl));
                if (av >= 0.0 && back < 0.6) {
                    if (back < 0.0) {
                        var q = lp.xz;
                        var fq = f3.xz;
                        if (xface) {
                            q = lp.zy;
                            fq = f3.zy;
                        } else if (zface) {
                            q = lp.xy;
                            fq = f3.xy;
                        }
                        let e2 = vec2<f32>(0.5) - abs(fract(q) - 0.5);
                        let hw = max(vec2<f32>(0.05), 0.75 * fq);
                        var lines = max(ul_cov(e2.x, hw.x, fq.x), ul_cov(e2.y, hw.y, fq.y)) * (1.0 - smoothstep(0.1, 0.28, max(fq.x, fq.y)));
                        if (wallf) {
                            let ey = abs(lp.y - 4.0 * round(lp.y * 0.25));
                            lines = max(lines, ul_cov(ey, max(0.08, 0.8 * f3.y), f3.y) * (1.0 - smoothstep(0.5, 1.3, f3.y)));
                        }
                        let lum = saturate(luminance(col.rgb) * 1.8);
                        var holo = mix(vec3<f32>(0.010, 0.055, 0.045), vec3<f32>(0.30, 0.84, 0.54), lum * (0.35 + 0.65 * lum));
                        holo = mix(holo, ok_hi, max(0.6 * lines * square, 0.95 * edge));
                        if (!wallf) {
                            // (the pool of light under its pillar, at the chunk's middle)
                            let mid = floor(pin.xz / 16.0) * 16.0 + 8.0;
                            let ap = sw - ul_swp_at(length(mid - aim));
                            let pool = exp(-length(pin.xz - mid) / 3.2) * smoothstep(0.0, 0.03, ap) * (1.0 - smoothstep(UL_SWP_HOLD - 0.1, UL_SWP_HOLD + 0.12, ap));
                            holo = mix(holo, vec3<f32>(1.0), 0.85 * pool * (1.0 - smoothstep(0.4, 1.4, max(f3.x, f3.z))));
                        }
                        o = mix(o, holo, 0.92 * smoothstep(0.0, 0.03, av) * fark);
                    } else {
                        o = o + ok_hi * 0.5 * exp(-back / 0.07) * fark * (vec3<f32>(1.0) - o);
                        o = mix(o, UL_OK_COL, 0.8 * edge * (1.0 - smoothstep(0.0, 0.5, back)) * fark);
                    }
                }
                var front = 0.0;
                var glow = 0.5 * exp(ag / 0.03);
                if (ag >= 0.0) {
                    if (poured) {
                        // (down a side: the layer it has just reached, white)
                        front = exp(-ag / 0.04);
                    } else {
                        let lw = max(1.5, 2.5 * fr) * (1.0 + rq / 200.0);
                        front = ul_cov(abs(ag * ul_swp_v(rq) - 0.5 * lw), 0.5 * lw, fr);
                    }
                    glow = 0.6 * exp(-ag / 0.06) + 0.12 * exp(-ag / 0.3);
                }
                // (and the beat it leaves on: the land round the aimed block lit for an instant)
                glow = glow + 0.55 * exp(-rq / 26.0) * exp(-sw / 0.18);
                o = o + mix(UL_OK_COL, vec3<f32>(1.0), 0.35) * min(glow, 0.9) * fark * (vec3<f32>(1.0) - o);
                o = mix(o, ok_hi, 0.95 * front * fark);
            }
        }
    }
    // the void where nothing stands (and how far off its sign is, where the pixel shows a lit cell of it)
    var behind = 1.0e9;
    if (gone) {
        let v = ulv_void(dir, in.position.xy, t);
        o = v.rgb;
        behind = v.w;
    } else if (level_k > 0.0 && reach > 1.0e8) {
        o = mix(o, ulv_void(dir, in.position.xy, t).rgb, level_k);
    }
    // (the scan's marker: a thin post of light standing on the target through the charge, gone soon after the front has
    // left; and the glow along the horizon as the front gets there, dying as the first of the world lets go)
    if (t < 1.5) {
        let m2 = max(dot(dir.xz, dir.xz), 1.0e-6);
        let s = dot(aim - lcam.xz, dir.xz) / m2;
        if (s > 0.0 && s < reach) {
            let y = lcam.y + dir.y * s - block_y() - 1.0;
            let top = 60.0 * smoothstep(0.0, UL_SCAN_T0, t);
            if (y > 0.0 && y < top) {
                let fw = s * pa;
                let e = length(lcam.xz + dir.xz * s - aim) * sqrt(m2);
                let k = 1.0 - y / top;
                let a = ul_cov(e, max(0.14, 0.8 * fw), fw) * k * sqrt(k) * (1.0 - smoothstep(0.55, 1.5, t));
                o = mix(o, vec3<f32>(0.92, 0.98, 1.0), 0.9 * a);
            }
        }
    }
    var hz = 0.0;
    if (t > 2.6 && t < UL_SWEEP0 + 0.7) {
        // (it builds as the front runs out the last of the way, holds until the first of the world lets go at
        // UL_SWEEP0, the void opening in the middle of it, and dies on either side of that)
        let e = smoothstep(2.6, UL_SCAN, t);
        hz = e * e * e * exp(-max(t - UL_SWEEP0, 0.0) / 0.18) * (1.0 - smoothstep(UL_SWEEP0 + 0.2, UL_SWEEP0 + 0.7, t));
    } else if (fin && t < UL_FIN_GO + 0.8) {
        // (and again as the finale opens: it builds as the last far land seats and dies as the wave leaves it)
        let e = smoothstep(UL_FIN, UL_FIN_GO, t);
        hz = e * e * exp(-max(t - UL_FIN_GO, 0.0) / 0.22) * (1.0 - smoothstep(UL_FIN_GO + 0.3, UL_FIN_GO + 0.8, t));
    }
    if (hz > 0.0) {
        let k = hz;
        let y = dir.y / (0.007 + 0.006 * k);
        // (on what is far off only: the sky, the void, the land out there)
        let a = k * smoothstep(150.0, 700.0, reach) * (0.9 * exp(-y * y) + 0.3 * exp(-abs(dir.y) / 0.06));
        o = mix(o, vec3<f32>(0.95, 0.985, 1.0), saturate(a));
    }
    if (sweeping && sw > UL_SWP_RUN - 0.5) {
        // (and the horizon shows sound as the boot gets there: a thin line of the green along it, gone at once)
        let k = smoothstep(UL_SWP_RUN - 0.5, UL_SWP_RUN, sw) * (1.0 - smoothstep(UL_SWP_RUN + 0.1, UL_SWP_RUN + 0.9, sw));
        let y = dir.y / 0.008;
        o = mix(o, mix(UL_OK_COL, vec3<f32>(1.0), 0.5), saturate(0.75 * k * smoothstep(300.0, 1200.0, reach) * exp(-y * y)));
    }
    if (fin && t < UL_FIN_OUT) {
        // (the finale: the sign once more, through the sky that is back in front of it, and the wave's wall)
        if (!gone) {
            o = ulv_sign_over(o, dir, reach, in.position.xy, t);
        }
        let wall = ul_fin_wall(lcam, aim, dir, reach, pa, t);
        o = mix(o, vec3<f32>(0.92, 0.98, 1.0), wall);
    }
    if (sweeping) {
        let wall = ul_swp_wall(lcam, aim, dir, reach, pa, sw);
        o = mix(o, mix(UL_OK_COL, vec3<f32>(1.0), 0.25 + 0.6 * wall.y), wall.x);
        let pil = ul_swp_pillars(lcam, aim, dir, reach, pa, sw);
        o = mix(o, mix(UL_OK_COL, vec3<f32>(1.0), 0.12 + 0.85 * pil.y), pil.x);
    }
    // in front of whatever the pixel shows, the land that has let go and is falling and the sky's plates coming down
    let land = ulf_fall(dir, reach, select(dist, 1.0e9, sky), t);
    if (land.a > 0.0) {
        o = mix(o, land.col, land.a);
    }
    let plate = ulv_plates(dir, min(min(reach, land.d), behind), t);
    if (plate.a > 0.0) {
        o = mix(o, plate.col, plate.a);
    }
    return vec4<f32>(o, 1.0);
}

