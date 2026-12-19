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
fn plasma_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.0), vec3<f32>(0.35, 0.08, 0.6), smoothstep(0.05, 0.3, h));
    c = mix(c, vec3<f32>(0.3, 0.6, 2.2), smoothstep(0.25, 0.55, h));
    c = mix(c, vec3<f32>(1.2, 2.0, 3.0), smoothstep(0.5, 0.8, h));
    c = mix(c, vec3<f32>(4.0, 4.0, 4.2), smoothstep(0.8, 1.0, h));
    return c;
}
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
    let a = wing_a();
    let c = cos(a);
    let s = sin(a);
    return vec4<f32>(c, s, -s, c);
}
fn now() -> f32 {
    return frame.mod_params[0].w + frame.time.w * 0.05;
}
fn camera_rest() -> vec3<f32> {
    return frame.camera_rest.xyz;
}
fn phase_time() -> f32 {
    return now();
}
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
fn seg_soft(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, w: f32) -> vec2<f32> {
    let ab = b - a;
    let l2 = max(dot(ab, ab), 1.0e-8);
    let u = clamp(dot(p - a, ab) / l2, 0.0, 1.0);
    let d = length(p - (a + ab * u));
    let ww = w * (1.0 - 0.65 * u);
    return vec2<f32>(exp(-pow(d / ww, 2.0)), 1.0 / (1.0 + pow(d / (ww * 4.0), 2.0)));
}
fn tri_line(r: f32, ang: f32, R: f32, w: f32) -> f32 {
    let sector = TAU / 3.0;
    let a = ang - floor(ang / sector + 0.5) * sector;
    let d = r * cos(a) - R * 0.5;
    return exp(-pow(d / w, 2.0)) * (1.0 - smoothstep(R * 0.98, R * 1.04, r));
}
fn axis_hit(c: vec2<f32>, v2: vec2<f32>, vv: f32, cam_y: f32, rdy: f32) -> vec3<f32> {
    var t = length(c);
    var d = length(c);
    if (vv > 1.0e-5) {
        t = dot(c, v2) / vv;
        d = length(c - v2 * t);
    }
    return vec3<f32>(t, d, cam_y + rdy * t);
}
const HOLE_H: f32 = 28.0;         // keep in step with strike.rs: HOLE_H, BH_END
const BH_END: f32 = 10.0;
const BH_RS: f32 = 3.6;           // the horizon's radius, in blocks
const DISK_IN: f32 = 2.6;         // the accretion disk, in horizon radii
const DISK_OUT: f32 = 9.0;
const LENS_R: f32 = 12.0;         // how far out light is bent, in horizon radii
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
fn disk_ramp(x: f32) -> vec3<f32> {
    let h = saturate(x);
    var c = mix(vec3<f32>(0.0), vec3<f32>(0.7, 0.07, 0.02), smoothstep(0.0, 0.25, h));
    c = mix(c, vec3<f32>(2.4, 0.75, 0.12), smoothstep(0.2, 0.5, h));
    c = mix(c, vec3<f32>(3.4, 2.5, 1.35), smoothstep(0.45, 0.75, h));
    c = mix(c, vec3<f32>(3.2, 3.6, 5.0), smoothstep(0.75, 1.0, h));
    return c;
}
fn bh_scene(uvs: vec2<f32>, dir: vec3<f32>, seed: f32, sky_env: f32, dim: f32) -> vec3<f32> {
    let c = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uvs, 0.0).rgb) * dim;
    if (is_sky(depth_at(uvs))) {
        return mix(c, bh_sky(dir, seed), sky_env * 0.94);
    }
    return c;
}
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
fn bh_fall(r0: f32, u: f32) -> f32 {
    return r0 * pow(max(1.0 - u * u, 0.0), 0.6667);
}
fn bh_tide(r0: f32, l0: f32, r: f32, u: f32, lag: f32) -> f32 {
    return clamp((bh_fall(r0 + l0, u / lag) - r) / l0, 1.0, 6.0);
}
fn bh_tide_max(r0: f32, l0: f32, r: f32, u: f32, lag: f32) -> f32 {
    let rt = (r0 + l0) / r0 * r * (1.0 + 1.3333 * u * u * (1.0 - 1.0 / lag) / max(1.0 - u * u, 1.0e-4));
    return select(clamp((rt - r) / l0, 1.0, 6.0), 6.0, u > 0.97);
}
fn bh_redshift(r: f32, rs: f32) -> vec3<f32> {
    let z = sqrt(saturate(1.0 - rs / max(r, 1.0e-3)));
    return vec3<f32>(pow(z, 0.7), pow(z, 1.6), pow(z, 2.6));
}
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
    if (tf < tn || tn < 0.0 || length(rd * tn - H) < rs) {
        return vec4<f32>(-1.0);
    }
    return vec4<f32>(tn, ro_l + rd_l * tn);
}
fn bh_chunk_n(lp: vec3<f32>, u: vec3<f32>, k: f32, ax: vec3<f32>, ang: f32) -> vec3<f32> {
    let al = abs(lp);
    var nl = vec3<f32>(0.0, sign(lp.y), 0.0);
    if (al.x >= al.y && al.x >= al.z) {
        nl = vec3<f32>(sign(lp.x), 0.0, 0.0);
    } else if (al.z >= al.y) {
        nl = vec3<f32>(0.0, 0.0, sign(lp.z));
    }
    let ns = rot_axis(nl, ax, ang);
    return normalize((ns - u * dot(u, ns)) * sqrt(k) + u * dot(u, ns) / k);
}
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
    let E1 = normalize(vec3<f32>(1.0, 0.0, 0.0) - n * n.x);
    let E2 = normalize(vec3<f32>(0.0, 0.0, 1.0) - n * n.z - E1 * dot(vec3<f32>(0.0, 0.0, 1.0), E1));
    let rsn = max(rs, 0.6);
    let r = bh_fall(R0, u);
    let th = a0 - (3.0 + 3.0 * h1) * u * u;                    // the same way round as the disk turns
    let lift = smoothstep(0.0, 0.45, u);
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
        let dt = (ub - u_f) * T_in;
        let tdir = E1 * sin(th) - E2 * cos(th);
        c = c + (tdir * 65.0 + n * 16.0) * dt;
        alive = alive * (1.0 - smoothstep(2.5, 4.0, dt));
        stretch = 1.0;
    } else if (!flung) {
        alive = alive * (1.0 - step(lag, ub));
    }
    if (ft > BH_END) {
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
            let s0 = dot(prev, n);
            let s1 = dot(pp, n);
            if (disk_env > 0.001 && s0 * s1 < 0.0) {
                let x = mix(prev, pp, s0 / (s0 - s1));
                let dr = length(x);
                if (dr > DISK_IN * 0.9 && dr < DISK_OUT) {
                    let dx = vec2<f32>(dot(x, e1), dot(x, e2));
                    let rot = -time * 5.5 / pow(dr, 1.5);
                    let q = vec2<f32>(dx.x * cos(rot) - dx.y * sin(rot), dx.x * sin(rot) + dx.y * cos(rot));
                    let nz = fbm(q * 0.9 + vec2<f32>(seed, 3.0));
                    let bands = 0.55 + 0.45 * sin(dr * 7.0 + nz * 7.0);
                    let dens = saturate(bands * (0.35 + 1.1 * nz));
                    let edge = smoothstep(DISK_IN * 0.9, DISK_IN * 1.15, dr) * (1.0 - smoothstep(DISK_OUT * 0.55, DISK_OUT, dr));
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
fn ign(px: vec2<f32>) -> f32 {
    return fract(52.9829189 * fract(dot(px, vec2<f32>(0.06711056, 0.00583715))));
}
const MET_N: i32 = 72;             // keep in step with strike.rs: MET_N, MET_SPAN, BIG_T
const MET_SPAN: f32 = 120.0;
const BIG_T: f32 = 13.5;           // the big one lands this long after the fire, on the target
const BIG_R: f32 = 16.0;           // its radius, in blocks
const MET_V: f32 = 150.0;          // how fast the small ones are going when they land, blocks a second
const MET_A: f32 = 45.0;           // how hard the air slows them (they come in four times faster)
const MET_ENTRY: f32 = 5.0;        // seconds from the top of their path to the ground
const BIG_V: f32 = 260.0;
const MET_END: f32 = 34.0;         // when everything has faded (the strike runs 38 s)
fn mh(i: u32, seed: u32, k: u32) -> f32 { return f32(pcg(i ^ pcg(seed ^ pcg(k)))) * (1.0 / 4294967296.0); }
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
fn met_path(tau: f32) -> f32 { return MET_V * tau + MET_A * tau * tau; }
fn met_when(l: f32) -> f32 { return (sqrt(MET_V * MET_V + 4.0 * MET_A * l) - MET_V) / (2.0 * MET_A); }
fn met_off(fi: f32, seed: f32) -> vec2<f32> { return met_where(fi, seed).xy; }
fn met_class(fi: f32, seed: f32) -> i32 {
    let h = mh(u32(fi), u32(seed), 4u);
    return select(select(2, 1, h < 0.87), 0, h < 0.6);
}
fn met_dir(fi: f32, seed: f32, elev: f32, spread: f32) -> vec3<f32> {
    let phi = fract(seed * 0.0911) * TAU + (fh21(vec2<f32>(fi, 31.0)) - 0.5) * 0.45 * spread;
    let e = elev + (fh21(vec2<f32>(fi, 37.0)) - 0.5) * 0.3 * spread;
    return vec3<f32>(cos(e) * cos(phi), sin(e), cos(e) * sin(phi));
}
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
const CV_OMEN: f32 = 0.0;          // the ground trembles, cracks glow, a seam of light opens high over the target
const CV_BREAK: f32 = 5.0;         // both break in
const CV_RED0: f32 = 6.0;          // a fountain of fire starts out of the ground (to CV_RED_STUB high)
const CV_GOLD0: f32 = 7.5;         // a stub of light starts down out of the rift (CV_GOLD_STUB long)
const CV_CROUCH: f32 = 12.33;      // both gather their light, a moment before they fire
const CV_FIRE: f32 = 12.45;        // both fire: the two columns race at each other
const CV_MEET: f32 = 13.0;         // they strike each other in the air: the impact, then the clash
const CV_DRAW: f32 = 23.0;         // the meeting point tightens and drops
const CV_HIT: f32 = 26.0;          // THE BLAST
const CV_CLOSE: f32 = 31.0;        // the aftermath: the rift closing, gone by CV_END
const CV_END: f32 = 40.0;
const CV_LEN: f32 = 60.0;          // the strike's length (lasers.rs): everything fades out over its last CV_FADE
const CV_FADE: f32 = 8.0;
const CV_RING_V: f32 = 160.0;
const CV_MEET_Y: f32 = 130.0;
const CV_RIFT_Y: f32 = 260.0;
const CV_RIFT_R: f32 = 80.0;
const CV_BURST: f32 = 14.0;
const CV_BEAM_R: f32 = 9.0;
const CV_RED_STUB: f32 = 30.0;
const CV_RED_LOW: f32 = 30.0;
const CV_GOLD_STUB: f32 = 36.0;
const CV_GOLD_LOW: f32 = 36.0;
const CV_IMPACT_V: f32 = 240.0;
const CV_V: f32 = 343.0;          // the blast's front, blocks a second (the knockback and the blast's sound key off it)
const CV_MAGIC: f32 = 7171.0;
fn cv_surge(i: i32) -> f32 {
    var s = array<f32, 6>(14.4, 16.2, 17.6, 19.4, 20.9, 22.2);
    return s[clamp(i, 0, 5)];
}
fn cv_surge_sign(i: i32) -> f32 {
    return select(-1.0, 1.0, (i & 1) == 0);
}
fn cv_surge_amp(i: i32) -> f32 {
    var a = array<f32, 6>(22.0, 34.0, 18.0, 40.0, 28.0, 26.0);
    return a[clamp(i, 0, 5)];
}
fn cv_surge_atk(i: i32) -> f32 {
    var a = array<f32, 6>(0.16, 0.12, 0.28, 0.11, 0.22, 0.14);
    return a[clamp(i, 0, 5)];
}
fn cv_shove(u: f32, atk: f32) -> f32 {
    if (u <= 0.0) {
        return 0.0;
    }
    let x = u / atk;
    return 1.0 - (1.0 + x) * exp(-x);
}
fn cv_push(u: f32, atk: f32) -> f32 {
    if (u <= 0.0) {
        return 0.0;
    }
    let x = u / atk;
    return 2.7182818 * x * exp(-x);
}
fn cv_kick(t: f32) -> f32 {
    var f = 0.0;
    for (var i = 0; i < 6; i = i + 1) {
        f = f + cv_surge_sign(i) * cv_surge_amp(i) / 40.0 * cv_push(t - cv_surge(i), cv_surge_atk(i));
    }
    return f * step(CV_MEET, t);
}
fn cv_wander(t: f32) -> f32 {
    let e = smoothstep(CV_MEET + 0.2, CV_MEET + 1.6, t);
    return e * (2.0 * sin(0.9 * t + 1.3) + 1.2 * sin(2.3 * t + 4.1) + 0.6 * sin(5.1 * t + 0.7));
}
fn cv_recoil(t: f32) -> f32 {
    let u = t - CV_MEET;
    if (u <= 0.0) {
        return 0.0;
    }
    let x = u / 0.09;
    return -9.0 * (1.0 - (1.0 + x) * exp(-x)) * exp(-u / 0.9);
}
fn cv_w(i: u32) -> f32 {
    if (i >= arrayLength(&mod_data)) {
        return 0.0;
    }
    return bitcast<f32>(mod_data[i]);
}
fn cv_ready() -> bool {
    return abs(cv_w(0u) - CV_MAGIC) < 0.5;
}
fn cv_seam() -> f32 {
    return cv_w(1u);
}
fn cv_clock() -> f32 {
    return now();
}
fn cv_beat(t: f32, t0: f32, t1: f32) -> f32 {
    return smoothstep(t0, t1, t);
}
fn cv_ground() -> vec3<f32> {
    let anc = anchor_xz();
    return vec3<f32>(anc.x, block_y() + 1.0, anc.y) - frame.camera_position.xyz;
}
fn cv_me() -> vec3<f32> {
    return vec3<f32>(frame.mod_params[3].x, frame.mod_params[3].y, frame.mod_params[3].z) - frame.camera_position.xyz;
}
fn cv_clash_y(t: f32) -> f32 {
    var y = CV_MEET_Y + cv_wander(t) + cv_recoil(t);
    for (var i = 0; i < 6; i = i + 2) {
        y = y + 0.75 * cv_surge_amp(i) * cv_shove(t - cv_surge(i), 2.5 * cv_surge_atk(i));
    }
    return y;
}
fn cv_meet_y(t: f32) -> f32 {
    if (t < CV_DRAW) {
        return cv_clash_y(t);
    }
    if (t < CV_HIT) {
        let u = (t - CV_DRAW) / (CV_HIT - CV_DRAW);
        let y0 = cv_clash_y(CV_DRAW);
        return y0 + (CV_BURST - y0) * u * u * u;
    }
    return CV_BURST;
}
const CV_SNAP: f32 = 0.6;
fn cv_snap(u: f32) -> f32 {
    return CV_SNAP * u + (1.0 - CV_SNAP) * pow(u, 2.4);
}
fn cv_reach(t: f32, t0: f32, stub: f32, low: f32, full: f32) -> f32 {
    if (t >= CV_FIRE) {
        let u = clamp((t - CV_FIRE) / (CV_MEET - CV_FIRE), 0.0, 1.0);
        return low + (full - low) * cv_snap(u);
    }
    if (t >= CV_CROUCH) {
        let u = (t - CV_CROUCH) / (CV_FIRE - CV_CROUCH);
        return stub + (low - stub) * u * u * (3.0 - 2.0 * u);
    }
    let u = clamp((t - t0) / (CV_CROUCH - t0), 0.0, 1.0);
    return stub * (1.0 - pow(1.0 - u, 3.0));
}
fn cv_launch(t: f32) -> f32 {
    return cv_snap(clamp((t - CV_FIRE) / (CV_MEET - CV_FIRE), 0.0, 1.0));
}
fn cv_since_meet(t: f32) -> f32 {
    return t - CV_MEET;
}
fn cv_red_top(t: f32) -> f32 {
    if (t >= CV_MEET) {
        return cv_meet_y(t);
    }
    return cv_reach(t, CV_RED0, CV_RED_STUB, CV_RED_LOW, CV_MEET_Y);
}
fn cv_gold_foot(t: f32) -> f32 {
    if (t >= CV_MEET) {
        return cv_meet_y(t);
    }
    return CV_RIFT_Y - cv_reach(t, CV_GOLD0, CV_GOLD_STUB, CV_GOLD_LOW, CV_RIFT_Y - CV_MEET_Y);
}
fn cv_rift_size(t: f32) -> vec2<f32> {
    let open = cv_beat(t, CV_BREAK, CV_MEET);
    let close = 1.0 - cv_beat(t, CV_CLOSE, CV_END);
    let len = CV_RIFT_R * (0.85 * cv_beat(t, CV_OMEN + 0.3, CV_BREAK) + 0.15 * open) * close;
    let wid = (0.6 + 1.4 * cv_beat(t, CV_OMEN + 0.3, CV_BREAK) + (0.75 * CV_RIFT_R - 2.0) * open * open) * close;
    return vec2<f32>(len, wid);
}
fn cv_flare(t: f32) -> f32 {
    var f = 0.0;
    for (var i = 0; i < 6; i = i + 1) {
        f = f + cv_surge_amp(i) / 28.0 * cv_push(t - cv_surge(i), cv_surge_atk(i));
    }
    return f * step(CV_MEET, t);
}
fn cv_since_hit(t: f32) -> f32 {
    return t - CV_HIT;
}
struct CvView {
    t: f32,
    rd: vec3<f32>,            // the ray's direction (unit, world axes)
    C: vec3<f32>,             // the target's ground, camera-relative
    rel: vec3<f32>,           // the scene point under the pixel, camera-relative
    len: f32,                 // how far the ray goes before the world (1e9 for the sky)
    sky: bool,
    fade: f32,                // everything fading out over the strike's last seconds
    day: f32,
    veil: f32,                // how much shows through the ground side's smoke and fire along this ray (1 clear, 0
}
fn cv_pt(rd: vec3<f32>, P: vec3<f32>) -> vec2<f32> {
    let t = max(dot(P, rd), 0.0);
    return vec2<f32>(length(P - rd * t), t);
}
fn cv_vseg(rd: vec3<f32>, C: vec3<f32>, ya: f32, yb: f32) -> vec2<f32> {
    let h = rd.xz;
    let hh = max(dot(h, h), 1.0e-6);
    let th = max(dot(C.xz, h) / hh, 0.0);
    let y = clamp(rd.y * th, min(ya, yb), max(ya, yb));
    return cv_pt(rd, vec3<f32>(C.x, y, C.z));
}
fn cv_vis(v: CvView, t: f32) -> f32 {
    return select(1.0 - smoothstep(v.len - 4.0, v.len + 4.0, t), 1.0, v.sky);
}
const CVS_SKY_HI: vec3<f32> = vec3<f32>(0.16, 0.50, 1.15);
const CVS_SKY_LO: vec3<f32> = vec3<f32>(0.70, 0.92, 1.12);
const CVS_SUN: vec3<f32> = vec3<f32>(0.42, 0.82, 0.38);
const CVS_MINT: vec3<f32> = vec3<f32>(0.66, 0.97, 0.80);
const CVS_LEAF_MINT: vec3<f32> = vec3<f32>(0.50, 0.86, 0.62);
const CVS_LEAF_GOLD: vec3<f32> = vec3<f32>(1.0, 0.76, 0.22);
const CVS_BODY: vec3<f32> = vec3<f32>(1.0, 0.86, 0.60);
const CVS_DEEP: vec3<f32> = vec3<f32>(1.0, 0.80, 0.52);
const CVS_HOT: vec3<f32> = vec3<f32>(1.0, 0.98, 0.95);
const CVS_SHADE: vec3<f32> = vec3<f32>(0.42, 0.60, 1.0);
const CVS_GLOW: vec3<f32> = vec3<f32>(1.0, 0.84, 0.58);
const CVS_WINDOW_EXPOSURE: f32 = 1.0;
const CVS_SPILL: f32 = 1.0;
const CVS_LAND_LIGHT: f32 = 0.75;
const CVS_LIP: f32 = 10.0;
const CVS_TEX: u32 = 48u;
const CVS_ISLANDS: i32 = 11;
const CVS_ISL: u32 = 64u;
@group(0) @binding(8) var block_sprites: texture_2d_array<f32>;
@group(0) @binding(9) var block_sampler: sampler;
fn cvs_axis() -> vec2<f32> {
    let s = cv_seam();
    return vec2<f32>(cos(s), sin(s));
}
fn cvs_pxa() -> f32 {
    return 2.0 / (frame.projection[1][1] * frame.resolution.y);
}
fn cvs_rift_q(v: CvView) -> vec3<f32> {
    return cvs_rift_q_at(v, 0.0);
}
fn cvs_rift_q_at(v: CvView, dy: f32) -> vec3<f32> {
    let h = v.C.y + CV_RIFT_Y + dy;
    let tr = h / select(v.rd.y, 1.0e-6, abs(v.rd.y) < 1.0e-6);
    if (tr <= 0.0) {
        return vec3<f32>(1.0e9, 1.0e9, 1.0e9);
    }
    let p = v.rd * tr - v.C;
    let ax = cvs_axis();
    return vec3<f32>(dot(p.xz, ax), dot(p.xz, vec2<f32>(-ax.y, ax.x)), tr);
}
fn cvs_gather(t: f32) -> f32 {
    return smoothstep(CV_CROUCH, CV_FIRE, t) * (1.0 - smoothstep(CV_FIRE, CV_FIRE + 0.05, t));
}
fn cvs_kick(t: f32) -> f32 {
    let u = t - CV_FIRE;
    return select(0.0, exp(-u / 0.3) * smoothstep(0.0, 0.03, u), u > 0.0);
}
const CVS_RECOIL_V: f32 = 480.0;
fn cvs_recoil(t: f32) -> f32 {
    let u = t - CV_MEET - (CV_RIFT_Y - CV_MEET_Y) / CVS_RECOIL_V;
    return select(0.0, exp(-u / 0.35) * smoothstep(0.0, 0.04, u), u > 0.0);
}
fn cvs_ease(t: f32, e0: f32, e1: f32) -> f32 {
    let x = saturate((t - e0) / (e1 - e0));
    return x * x * x * (x * (6.0 * x - 15.0) + 10.0);
}
const CVS_HAIR: f32 = 68.0;
const CVS_FA: f32 = 70.0;
const CVS_FB: f32 = 49.0;
const CVS_GIVE: f32 = 36.0;
const CVS_SRC: f32 = 520.0;
fn cvs_hair_len(t: f32) -> f32 {
    return CVS_HAIR * cvs_ease(t, CV_OMEN + 0.3, CV_BREAK - 1.0);
}
fn cvs_o() -> vec2<f32> {
    return vec2<f32>(fract(seed_v() * 0.0731) * 211.0, 5.1);
}
fn cvs_resist(q: vec2<f32>) -> vec2<f32> {
    let o = cvs_o();
    let wp = vec2<f32>(fvnoise(q * 0.05 + o + vec2<f32>(7.7)), fvnoise(q * 0.05 + o + vec2<f32>(1.3))) - vec2<f32>(0.5);
    let qw = q + 12.0 * wp;
    let big = 14.0 * (fvnoise(q / 30.0 + o) - 0.5);
    let r = 1.0 - abs(2.0 * fvnoise(qw * vec2<f32>(1.0 / 9.0, 1.0 / 17.0) + o * 1.7 + vec2<f32>(3.3)) - 1.0);
    let r2 = r * r;
    let r4 = r2 * r2;
    let shred = 16.0 * r4 * r4 * smoothstep(0.4, 0.7, fvnoise(q / 26.0 + o + vec2<f32>(9.1)));
    let mid = 8.0 * (fvnoise(qw / 11.0 + o * 1.3) - 0.5);
    let fine = 4.0 * (fvnoise(q * 0.25 + o * 2.3) - 0.5);
    let hv = fvnoise(vec2<f32>(q.x / 11.0, 0.5) + o.yx);
    let hair = -(8.0 + 6.0 * hv) * exp(-(q.y / 3.0) * (q.y / 3.0)) * smoothstep(CVS_HAIR + 4.0, CVS_HAIR - 8.0, abs(q.x));
    let cen = -4.0 * exp(-dot(q, q) / 784.0);
    var wl = 0.0;
    for (var i = 0; i < 3; i = i + 1) {
        let px = select(select(-47.0, 31.0, i == 1), -12.0, i == 0);
        let ux = (q.x - px) / 14.0;
        let uy = q.y / 5.0;
        wl = wl + (CVS_GIVE - 1.5 - 1.5 * f32(i)) * exp(-ux * ux - uy * uy);
    }
    let m = saturate(wl / 30.0);
    let sm = (big + shred - 1.0 + hair + cen) * (1.0 - m) + mid - wl;
    return vec2<f32>(sm + fine * (1.0 - 0.7 * m), sm);
}
fn cvs_tear(t: f32) -> vec3<f32> {
    if (t >= CV_MEET) {
        let s = cv_rift_size(t);
        let shut = 1.3 * CVS_GIVE * cv_beat(t, CV_CLOSE + 1.0, CV_END);
        return vec3<f32>(max(s.x * CVS_FA / CV_RIFT_R, 0.3), max(s.y * CVS_FB / (0.75 * CV_RIFT_R), 0.3), shut);
    }
    let L = CVS_HAIR + (CVS_FA - CVS_HAIR) * cvs_ease(t, CV_BREAK + 0.5, CV_CROUCH);
    let W = 0.3 + (CVS_FB - 0.3) * (0.12 * cvs_ease(t, CV_BREAK, CV_BREAK + 2.0) + 0.88 * cvs_ease(t, CV_BREAK + 0.8, CV_CROUCH));
    let x = saturate((t - CV_BREAK) / 2.2);
    return vec3<f32>(L, W, CVS_GIVE * (1.0 - x) * (1.0 - x));
}
fn cvs_dbase(q: vec2<f32>, L: f32, W: f32) -> f32 {
    let x = abs(q.x);
    let y = abs(q.y);
    var dv = length(vec2<f32>(max(x - L, 0.0), y));
    if (x < L) {
        dv = y - W * sqrt(max(1.0 - (x / L) * (x / L), 0.0));
    }
    let g = length(vec2<f32>(x / L, y / W));
    let gr = length(vec2<f32>(x / (L * L), y / (W * W))) / max(g, 1.0e-4);
    let dg = (g - 1.0) / max(gr, 1.0e-6);
    return select(min(dv, dg), max(dv, dg), dv < 0.0);
}
fn cvs_e(q: vec2<f32>, T: vec3<f32>) -> vec2<f32> {
    let d = cvs_dbase(q, T.x, T.y) + T.z;
    let w = 1.0 - smoothstep(25.0, 40.0, d - T.z);
    if (w <= 0.0) {
        return vec2<f32>(d + 6.0, d + 6.0);
    }
    let n = cvs_resist(q);
    return vec2<f32>(d + n.x * w + 6.0 * (1.0 - w), d + n.y * w + 6.0 * (1.0 - w));
}
fn cvs_part(t: f32) -> f32 {
    if (t < CV_BREAK) {
        return 0.0;
    }
    if (t >= CV_MEET) {
        return 1.0;
    }
    let T = cvs_tear(t);
    return 0.35 * (1.0 - T.z / CVS_GIVE) + 0.65 * (T.y - 0.3) / (CVS_FB - 0.3);
}
fn cvs_strain(t: f32) -> f32 {
    return cvs_ease(t, CV_BREAK - 1.8, CV_BREAK) * (1.0 - 0.7 * cvs_ease(t, CV_BREAK + 0.5, CV_BREAK + 4.0));
}
fn cvs_size(t: f32) -> vec2<f32> {
    if (t < CV_BREAK) {
        return vec2<f32>(cvs_hair_len(t), 0.3);
    }
    return cvs_tear(t).xy;
}
fn cvs_shoulder(c: vec3<f32>) -> vec3<f32> {
    let k = max(c - vec3<f32>(0.6), vec3<f32>(0.0));
    return min(c, vec3<f32>(0.6)) + 0.4 * (vec3<f32>(1.0) - exp(-k / 0.4));
}
fn cvs_head_v(t: f32) -> f32 {
    let u = clamp((t - CV_FIRE) / (CV_MEET - CV_FIRE), 0.0, 1.0);
    return (CV_RIFT_Y - CV_MEET_Y - CV_GOLD_LOW) * (CV_SNAP + (1.0 - CV_SNAP) * 2.4 * pow(u, 1.4)) / (CV_MEET - CV_FIRE);
}
fn cvs_speed(t: f32) -> f32 {
    if (t < CV_GOLD0) {
        return max((cvs_colfoot(t - 0.02) - cvs_colfoot(t + 0.02)) / 0.04, 0.0);
    }
    if (t < CV_MEET) {
        return cvs_head_v(t);
    }
    return max(cvs_head_v(CV_MEET) * exp(-(t - CV_MEET) / 0.12), cvs_f.vd);
}
fn cvs_charge(t: f32) -> f32 {
    if (t < CV_FIRE) {
        return smoothstep(CV_CROUCH, CV_FIRE, t);
    }
    return exp(-(t - CV_FIRE) / 0.35);
}
fn cvs_ramp_int(t: f32, a: f32, b: f32) -> f32 {
    if (t <= a) {
        return 0.0;
    }
    if (t >= b) {
        return t - b + 0.5 * (b - a);
    }
    let x = (t - a) / (b - a);
    return (b - a) * (x * x * x - 0.5 * x * x * x * x);
}
struct CvsFight {
    on: f32,       // the clash under way (0..1)
    dn: f32,       // how hard it is driving the meeting point down (0..~1)
    up: f32,       // how hard it is being driven back up (0..~1)
    tb: f32,       // how turbulent its skin is (0..1)
    drive: f32,    // its stream's phase carried on by the meeting point's travel down (back as it is driven up)
    ph: f32,       // the phase of the light streaming down it (cvs_stream)
    vd: f32,       // how fast it is driving the meeting point down over the draw, blocks a second
}
var<private> cvs_f: CvsFight;
const CVS_DRIVE_K: f32 = 0.045;
const CVS_FRONT_V: f32 = 700.0;
fn cvs_fight(t: f32) -> CvsFight {
    var f = CvsFight(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    if (t >= CV_MEET) {
        f.on = smoothstep(CV_MEET, CV_MEET + 0.6, t) * (1.0 - cv_beat(t, CV_HIT - 0.3, CV_HIT));
        let k = cv_kick(t);
        let dn = max(-k, 0.0);
        let up = max(k, 0.0);
        let fl = cv_flare(t);
        f.dn = 1.3 * dn * dn / (dn + 0.3) * f.on;
        f.up = 1.3 * up * up / (up + 0.3) * f.on;
        f.tb = saturate(0.35 * f.on + 0.6 * fl * fl / (fl + 0.3) * f.on);
        let ym = cv_meet_y(t);
        f.drive = CVS_DRIVE_K * (CV_MEET_Y - ym);
        if (t > CV_DRAW) {
            f.vd = max((ym - cv_meet_y(t + 0.04)) / 0.04, 0.0);
            let w = saturate(f.vd / 90.0) * (1.0 - cv_beat(t, CV_HIT - 0.3, CV_HIT));
            f.dn = max(f.dn, 1.15 * w);
            f.tb = max(f.tb, 0.5 + 0.5 * w);
        }
    }
    f.ph = cvs_stream(t, f.drive);
    return f;
}
fn cvs_front(t: f32, y: f32, foot: f32) -> f32 {
    var l = 0.0;
    let ui = t - CV_MEET;
    if (ui > 0.0 && ui < 1.0) {
        let yr = CV_MEET_Y + CVS_RECOIL_V * ui;
        l = l + 1.1 * exp(-pow((y - yr) / 12.0, 2.0)) * exp(-ui / 0.8) * smoothstep(CV_RIFT_Y + 90.0, CV_RIFT_Y + 20.0, yr);
    }
    let n = 3 + i32(frame.resolution.x < 0.0);
    for (var j = 0; j < n; j = j + 1) {
        let i = 2 * j + 1;
        let u = t - cv_surge(i);
        if (u < 0.0 || u > 1.0) {
            continue;
        }
        let a = cv_surge_amp(i) / 40.0;
        let ys = CV_RIFT_Y + 120.0 - CVS_FRONT_V * u;
        let dy = y - ys;
        let shape = select(exp(-dy / (30.0 + 60.0 * u)), exp(-(dy / 9.0) * (dy / 9.0)), dy < 0.0);
        l = l + 1.2 * a * shape * smoothstep(0.0, 0.07, u) * smoothstep(foot - 8.0, foot + 25.0, ys);
    }
    return l;
}
fn cvs_beam_r_at(t: f32, s: f32, sz: vec2<f32>, y: f32) -> f32 {
    let drift = 1.0 + 0.05 * cvs_f.on * (fvnoise(vec2<f32>(s * 0.015 - t * 0.3, t * 0.2 + 4.0)) - 0.5);
    let h = max(y - CV_RIFT_Y, 0.0);
    let lim = 0.55 * sz.y + 0.3 + 40.0 * smoothstep(0.0, 60.0, h);
    return min(CV_BEAM_R * drift * (1.0 - 0.6 * smoothstep(0.0, CVS_SRC, h)), lim);
}
const CVS_PULSE_V: f32 = 300.0;
fn cvs_fight_at(t: f32, s: f32) -> vec2<f32> {
    let F = cvs_f;
    if (F.on <= 0.0) {
        return vec2<f32>(F.dn, F.up);
    }
    let d = max(s, 0.0) / CVS_PULSE_V;
    let kd = max(-cv_kick(t + d), 0.0);
    let ku = max(cv_kick(t - d), 0.0);
    let w = saturate(F.vd / 90.0) * (1.0 - cv_beat(t, CV_HIT - 0.3, CV_HIT));
    return vec2<f32>(max(1.3 * kd * kd / (kd + 0.3) * F.on, 1.15 * w), 1.3 * ku * ku / (ku + 0.3) * F.on);
}
fn cvs_beam_i(t: f32, s: f32, L: f32, lb: f32, R: f32, y: f32) -> f32 {
    let F = cvs_f;
    let fa = cvs_fight_at(t, s);
    let vs = cvs_speed(t);
    let lead = 1.4 * saturate(vs / 600.0) * exp(-max(s, 0.0) / (1.4 * R + 0.075 * vs));
    let pile = exp(-max(s, 0.0) / 22.0);
    let fight = 1.0 + 0.55 * fa.x + fa.y * (0.9 * pile - 0.3) + 0.25 * fa.x * pile;
    let heat = 1.0 + F.on * 0.32 * (fvnoise(vec2<f32>(y * 0.018 + F.ph * 0.5, t * 0.3 + 2.0)) - 0.5);
    return (1.0 + 0.5 * cvs_charge(t)) * (fight + lb + lead) * heat;
}
fn cvs_foot(t: f32) -> f32 {
    let alive = 1.0 - smoothstep(CV_CROUCH, CV_FIRE, t);
    return cv_gold_foot(t) - 3.0 * (fvnoise(vec2<f32>(t * 1.7, 5.3)) - 0.5) * alive * cv_beat(t, CV_GOLD0, CV_GOLD0 + 1.5);
}
fn cvs_axis_d(v: CvView, ya: f32, yb: f32) -> vec3<f32> {
    let h = v.rd.xz;
    let hh = max(dot(h, h), 1.0e-6);
    let th = max(dot(v.C.xz, h) / hh, 0.0);
    var y = clamp(v.rd.y * th - v.C.y, ya, yb);
    var P = vec3<f32>(v.C.x, v.C.y + y, v.C.z);
    var tr = max(dot(P, v.rd), 0.0);
    y = clamp(v.rd.y * tr - v.C.y, ya, yb);
    P = vec3<f32>(v.C.x, v.C.y + y, v.C.z);
    tr = max(dot(P, v.rd), 0.0);
    return vec3<f32>(length(v.rd * tr - P), tr, y);
}
fn cvs_veiled(v: CvView) -> f32 {
    return mix(1.0, v.veil, smoothstep(-0.05, 0.05, v.rd.y));
}
struct CvsTearAt {
    e: f32,
    es: f32,
    pf: f32,
    z: f32,
    q: vec2<f32>,
    v: f32,
}
fn cvs_tear_at(v: CvView, dy: f32, px: f32) -> CvsTearAt {
    let q = cvs_rift_q_at(v, dy);
    if (q.z > 1.0e8) {
        return CvsTearAt(1.0e9, 1.0e9, 1.0, 1.0e9, vec2<f32>(0.0), 0.0);
    }
    let T = cvs_tear(v.t);
    let T0 = cvs_tear(v.t - 0.2);
    let e = cvs_e(q.xy, T);
    let sp = (cvs_dbase(q.xy, T0.x, T0.y) + T0.z - cvs_dbase(q.xy, T.x, T.y) - T.z) / 0.2;
    let pf = q.z * cvs_pxa() * px / max(abs(v.rd.y), 0.05);
    return CvsTearAt(e.x, e.y, pf, q.z, q.xy, sp);
}
var<private> cvs_vh: f32 = 0.0;
var<private> cvs_upl: f32 = 0.0;
fn cvs_aether_sky(rd: vec3<f32>) -> vec3<f32> {
    let up = saturate(rd.y);
    var c = mix(CVS_SKY_LO, CVS_SKY_HI, pow(up, 0.7));
    let s = max(dot(rd, normalize(CVS_SUN)), 0.0);
    c = c + vec3<f32>(1.0, 0.9, 0.6) * (0.25 * pow(s, 6.0) + 0.9 * pow(s, 200.0));
    return c * CVS_WINDOW_EXPOSURE;
}
fn cvs_island(i: i32) -> vec4<f32> {
    let fi = f32(i);
    var h = 0.0;
    var R = 0.0;
    var out = 0.0;
    if (i < 3) {
        h = 42.0 + 14.0 * fi;
        R = 12.0 + 8.0 * fract(fi * 0.618 + 0.3);
        out = 18.0 + 30.0 * fract(fi * 0.618);
    } else if (i < 7) {
        h = 120.0 + 25.0 * (fi - 3.0);
        R = 22.0 + 10.0 * fract(fi * 0.618);
        out = h * (0.55 + 0.5 * fract(fi * 0.381));
    } else {
        h = 280.0 + 45.0 * (fi - 7.0);
        R = 40.0 + 18.0 * fract(fi * 0.618);
        out = h * (0.5 + 0.55 * fract(fi * 0.381 + 0.2));
    }
    out = max(out, R + 30.0);
    let a = fi * 2.39996 + seed_v() * 0.61;
    return vec4<f32>(cos(a) * out, h, sin(a) * out, R);
}
fn cvs_layer(i: i32, k: i32, R: f32, D: f32) -> vec4<f32> {
    let jit = vec2<f32>(fract(f32(i) * 0.731) - 0.5, fract(f32(i) * 0.413) - 0.5);
    let fk = f32(k);
    let off = floor(jit * R * 0.14 * fk);
    if (k == 0) {
        return vec4<f32>(0.0, 0.0, 3.0, 0.0);
    }
    let a = 3.0 + floor(D * 0.34 * (fk - 1.0));
    let b = 3.0 + floor(D * 0.34 * fk);
    return vec4<f32>(off, b - a, a);
}
fn cvs_box(ird: vec3<f32>, c: vec3<f32>, b: vec3<f32>) -> vec2<f32> {
    let t1 = (c - b) * ird;
    let t2 = (c + b) * ird;
    let lo = min(t1, t2);
    let hi = max(t1, t2);
    return vec2<f32>(max(max(lo.x, lo.y), lo.z), min(min(hi.x, hi.y), hi.z));
}
struct CvsHit {
    t: f32,
    c: vec3<f32>,
    b: vec3<f32>,
    part: i32,
    isl: i32,
}
fn cvs_trace(v: CvView, tmin: f32) -> CvsHit {
    var best = CvsHit(1.0e9, vec3<f32>(0.0), vec3<f32>(1.0), 0, -1);
    let ird = 1.0 / select(v.rd, sign(v.rd) * 1.0e-6 + vec3<f32>(1.0e-7), abs(v.rd) < vec3<f32>(1.0e-6));
    let base = v.C + vec3<f32>(0.0, CV_RIFT_Y, 0.0);
    for (var i = 0; i < CVS_ISLANDS; i = i + 1) {
        let I = cvs_island(i);
        let R = floor(I.w);
        let D = floor(0.9 * R);
        let top = base.y + floor(I.y + 1.5 * sin(v.t * 0.25 + f32(i) * 1.7));
        let mid = vec3<f32>(v.C.x + floor(I.x), 0.0, v.C.z + floor(I.z));
        let bb = cvs_box(ird, vec3<f32>(mid.x, top - 0.5 * D, mid.z), vec3<f32>(R + 5.0, 0.5 * D + 9.0, R + 5.0));
        if (bb.x > bb.y || bb.y < tmin || bb.x > best.t) {
            continue;
        }
        for (var k = 0; k < 4; k = k + 1) {
            let lay = cvs_layer(i, k, R, D);
            let cc = vec3<f32>(mid.x + lay.x, top - lay.w - 0.5 * lay.z, mid.z + lay.y);
            let hy = 0.5 * lay.z;
            let r = floor(R * select(0.86 - 0.22 * f32(k), 1.0, k == 0));
            for (var m = 0; m < 2; m = m + 1) {
                let hb = select(vec3<f32>(floor(0.62 * r), hy, r), vec3<f32>(r, hy, floor(0.62 * r)), m == 0);
                let h = cvs_box(ird, cc, hb);
                if (h.x <= h.y && h.x > tmin && h.x < best.t) {
                    best = CvsHit(h.x, cc, hb, k, i);
                }
            }
        }
        let ca = f32(i) * 1.3 + 0.4;
        let cc = vec3<f32>(mid.x + floor(cos(ca) * (R - 2.0)), top + 4.5, mid.z + floor(sin(ca) * (R - 2.0)));
        let h = cvs_box(ird, cc, vec3<f32>(3.0, 2.5, 3.0));
        if (h.x <= h.y && h.x > tmin && h.x < best.t) {
            best = CvsHit(h.x, cc, vec3<f32>(3.0, 2.5, 3.0), 4, i);
        }
    }
    return best;
}
fn cvs_tex(k: u32, uv: vec2<f32>, cell: vec3<f32>, lod: f32) -> vec4<f32> {
    if (abs(cv_w(CVS_TEX) - 1.0) < 1.0e-3) {
        let layer = i32(bitcast<u32>(cv_w(CVS_TEX + 1u + k)));
        let lv = clamp(lod, 0.0, f32(textureNumLevels(block_sprites) - 1));
        let s = textureSampleLevel(block_sprites, block_sampler, fract(uv), layer, lv);
        return vec4<f32>(srgb_to_linear(s.rgb), s.a);
    }
    var avg = vec3<f32>(0.62, 0.62, 0.62);
    if (k == 1u) {
        avg = vec3<f32>(0.86, 0.87, 0.84);
    } else if (k == 2u) {
        avg = vec3<f32>(0.86, 0.80, 0.60);
    } else if (k == 3u) {
        avg = vec3<f32>(0.55, 0.55, 0.55);
    } else if (k == 4u) {
        avg = vec3<f32>(0.74, 0.74, 0.75);
    }
    let g = fh31(vec3<f32>(floor(fract(uv) * 16.0), cell.x * 7.0 + cell.y * 13.0 + cell.z));
    let grain = select(0.10, 0.22, k == 4u || k == 3u);
    return vec4<f32>(srgb_to_linear(avg * (1.0 - grain + 2.0 * grain * g)), select(1.0, step(0.25, g), k == 3u));
}
fn cvs_island_col(v: CvView, h: CvsHit, tplane: f32) -> vec3<f32> {
    let P = v.rd * h.t;
    let lp = (P - h.c) / h.b;
    let a = abs(lp);
    var n = vec3<f32>(0.0, sign(lp.y), 0.0);
    if (a.x >= a.y && a.x >= a.z) {
        n = vec3<f32>(sign(lp.x), 0.0, 0.0);
    } else if (a.z >= a.y) {
        n = vec3<f32>(0.0, 0.0, sign(lp.z));
    }
    let L = P - v.C - n * 0.01;
    let cell = floor(L);
    let uvw = fract(L);
    var uv = vec2<f32>(uvw.x, uvw.z);
    if (abs(n.x) > 0.5) {
        uv = vec2<f32>(uvw.z, 1.0 - uvw.y);
    } else if (abs(n.z) > 0.5) {
        uv = vec2<f32>(uvw.x, 1.0 - uvw.y);
    }
    let lod = log2(max(h.t * cvs_pxa() * 2.0 * 16.0 / max(abs(dot(n, v.rd)), 0.25), 1.0));
    let hb = fh31(cell + vec3<f32>(f32(h.isl) * 31.0));
    var alb = vec3<f32>(0.0);
    var glow = 0.0;
    let top_band = h.part == 0 && abs(n.y) < 0.5 && (h.c.y + h.b.y - P.y) < 1.0 && uv.y < 0.3;
    if (h.part == 4) {
        let lt = cvs_tex(3u, uv, cell, lod);
        let tint = select(CVS_LEAF_MINT, CVS_LEAF_GOLD, (h.isl & 1) == 1);
        alb = lt.rgb * tint * select(0.45, 1.0, lt.a > 0.5);
    } else if ((h.part == 0 && n.y > 0.5) || top_band) {
        alb = cvs_tex(0u, select(uv, uvw.xz, n.y > 0.5), cell, lod).rgb * CVS_MINT;
    } else {
        let deep = f32(h.part) / 3.0;
        let quick = hb > 1.0 - (0.18 + 0.5 * deep) || (n.y < -0.5 && h.part == 3 && hb > 0.25);
        let k = select(select(1u, 4u, hb < 0.3), 2u, quick);
        alb = cvs_tex(k, uv, cell, lod).rgb;
        if (k != 2u && fh31(cell * 1.7 + vec3<f32>(5.0)) < 0.03) {
            glow = select(0.0, 1.0, fh21(floor(uv * 16.0) + cell.xz * 3.0) > 0.72);
        }
    }
    let face = select(select(0.8, 0.6, abs(n.x) > 0.5), select(0.5, 1.0, n.y > 0.5), abs(n.y) > 0.5);
    let sun = max(dot(n, normalize(CVS_SUN)), 0.0);
    let amb = vec3<f32>(0.55, 0.68, 0.85) * face + vec3<f32>(0.32, 0.33, 0.35) * select(0.0, 1.0, n.y < -0.5);
    var ao = 1.0;
    let I = cvs_island(h.isl);
    let R = floor(I.w);
    let D = floor(0.9 * R);
    let mid = vec2<f32>(v.C.x + floor(I.x), v.C.z + floor(I.z));
    if (n.y < -0.5 && h.part < 3) {
        let nl = cvs_layer(h.isl, h.part + 1, R, D);
        let r = floor(R * (0.86 - 0.22 * f32(h.part + 1)));
        let d2 = abs(P.xz - (mid + nl.xy));
        let da = max(d2 - vec2<f32>(floor(0.62 * r), r), vec2<f32>(0.0));
        let db = max(d2 - vec2<f32>(r, floor(0.62 * r)), vec2<f32>(0.0));
        let d = min(length(da), length(db));
        ao = 1.0 - 0.5 * exp(-d / 3.0);
    } else if (abs(n.y) < 0.5 && h.part > 0) {
        ao = 1.0 - 0.35 * exp(-(h.c.y + h.b.y - P.y) / 2.0);
    }
    var c = alb * (amb + vec3<f32>(1.0, 0.94, 0.82) * sun * 0.75) * ao + vec3<f32>(1.0, 0.85, 0.35) * glow * 1.4;
    let tc = v.C.xz - P.xz;
    let dc = max(length(tc), 1.0);
    let lc = max(dot(n, vec3<f32>(tc.x / dc, 0.0, tc.y / dc)), 0.0);
    c = c + alb * CVS_GLOW * (lc * 1.8 + 0.15) * cvs_upl / (1.0 + (dc / 55.0) * (dc / 55.0));
    c = c * CVS_WINDOW_EXPOSURE;
    let far = 1.0 - exp(-max(h.t - tplane, 0.0) / 650.0);
    return mix(c, cvs_aether_sky(v.rd), far * 0.85);
}
fn cvs_cloud_h(k: i32) -> f32 {
    return select(select(330.0, 175.0, k == 1), 55.0, k == 0);
}
fn cvs_skycloud(v: CvView, k: i32, tk: f32) -> vec4<f32> {
    let fk = f32(k);
    let T = select(9.0, 5.0, k == 0);
    let drift = vec2<f32>(v.t * (1.2 + 0.5 * fk), v.t * (0.4 - 0.3 * fk)) + vec2<f32>(fk * 300.0);
    let tk2 = tk + T / max(v.rd.y, 1.0e-3);
    let cb = floor(((v.rd * tk - v.C).xz + drift) / 12.0);
    let ct = floor(((v.rd * tk2 - v.C).xz + drift) / 12.0);
    let th = select(0.6, 0.74, k == 0);
    let off = vec2<f32>(fk * 17.0, seed_v());
    let mb = fvnoise(cb * 0.33 + off) >= th;
    let mt = fvnoise(ct * 0.33 + off) >= th;
    let tint = select(select(vec3<f32>(1.0, 0.93, 0.80), vec3<f32>(0.78, 0.88, 1.05), k == 1), vec3<f32>(1.0, 1.0, 1.02), k == 0);
    var c = vec3<f32>(0.0);
    if (mb) {
        c = mix(tint, CVS_SHADE, 0.25) * (0.58 + 0.08 * fh21(cb));
    } else if (mt) {
        let dc = abs(ct - cb);
        let n = select(vec3<f32>(0.0, 0.0, -sign(v.rd.z)), vec3<f32>(-sign(v.rd.x), 0.0, 0.0), dc.x > 0.5);
        c = tint * (0.74 + 0.36 * max(dot(n, normalize(CVS_SUN)), 0.0));
    }
    let rr = length((v.rd * tk - v.C).xz);
    let clear = smoothstep(22.0 + 0.04 * cvs_cloud_h(k), 36.0 + 0.04 * cvs_cloud_h(k), rr);
    c = c + CVS_GLOW * 0.6 * exp(-rr / 45.0) * cvs_upl;
    let m = select(0.0, 1.0, mb || mt) * clear;
    return vec4<f32>(c * CVS_WINDOW_EXPOSURE, m * select(0.88, 0.7, k == 0));
}
fn cvs_aether(v: CvView, tplane: f32) -> vec3<f32> {
    let hit = cvs_trace(v, tplane);
    let sky = cvs_aether_sky(v.rd);
    var c = sky;
    var done = hit.isl < 0;
    for (var k = 2; k >= 0; k = k - 1) {
        let tk = (v.C.y + CV_RIFT_Y + cvs_cloud_h(k)) / max(v.rd.y, 1.0e-3);
        if (!done && hit.t > tk) {
            c = cvs_island_col(v, hit, tplane);
            done = true;
        }
        let a = cvs_skycloud(v, k, tk);
        let haze = exp(-max(tk - tplane, 0.0) / 900.0);
        c = mix(c, mix(sky, a.rgb, haze), a.a);
    }
    if (!done) {
        c = cvs_island_col(v, hit, tplane);
    }
    return c;
}
fn cvs_pour(t: f32) -> f32 {
    let g = select(cvs_part(t), 1.0, t >= CV_MEET) / 0.3;
    let rise = 1.0 - exp(-g * g);
    return rise * (1.0 - 0.3 * cvs_gather(t) + 0.5 * cvs_kick(t)) * (1.0 - 0.55 * cv_beat(t, CV_HIT, CV_HIT + 3.0)) * (1.0 - cv_beat(t, CV_CLOSE, CV_END));
}
fn cvs_fall(t: f32) -> f32 {
    let a = max(t - CV_BREAK, 0.0);
    let u = max(t - CV_FIRE, 0.0) / 0.35;
    return 40.0 + 130.0 * (1.0 - exp(-a / 3.2)) * (1.0 - exp(-a * 2.0)) + 18.0 * (1.0 - exp(-u));
}
fn cvs_pour_ph(t: f32) -> f32 {
    return t + 1.6 * fvnoise(vec2<f32>(t * 0.3, 1.7)) + 1.5 * max(t - CV_FIRE, 0.0);
}
fn cvs_stream(t: f32, drive: f32) -> f32 {
    let race = CV_RIFT_Y - CV_GOLD_LOW - cv_gold_foot(clamp(t, CV_FIRE, CV_MEET));
    return 0.8 * t + 3.2 * cvs_ramp_int(t, CV_FIRE - 0.1, CV_FIRE + 0.4) + 0.016 * race + 1.5 * fvnoise(vec2<f32>(t * 0.8, 8.1)) + drive;
}
const CVS_FALL_N: u32 = 8u;
fn cvs_curtain(v: CvView, spread: f32) -> vec4<f32> {
    let sz = cvs_size(v.t);
    let A = max(sz.x * 0.95, 1.0);
    let B = max(sz.y * 0.95, 1.0);
    let fall = cvs_fall(v.t);
    let ax = cvs_axis();
    let ac = vec2<f32>(-ax.y, ax.x);
    let o = -v.C;
    let Aw = A + spread;
    let Bw = B + spread;
    let ox = dot(o.xz, ax) / Aw;
    let oz = dot(o.xz, ac) / Bw;
    let dx = dot(v.rd.xz, ax) / Aw;
    let dz = dot(v.rd.xz, ac) / Bw;
    let qa = dx * dx + dz * dz;
    let qb = 2.0 * (ox * dx + oz * dz);
    let qc = ox * ox + oz * oz - 1.0;
    let disc = qb * qb - 4.0 * qa * qc;
    if (disc <= 0.0 || qa < 1.0e-12) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let sq = sqrt(disc);
    var t0 = max((-qb - sq) / (2.0 * qa), 0.0);
    var t1 = (-qb + sq) / (2.0 * qa);
    let ya = CV_RIFT_Y - fall - o.y;
    let yb = CV_RIFT_Y - o.y;
    if (abs(v.rd.y) > 1.0e-5) {
        let s0 = ya / v.rd.y;
        let s1 = yb / v.rd.y;
        t0 = max(t0, min(s0, s1));
        t1 = min(t1, max(s0, s1));
    } else if (ya > 0.0 || yb < 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    t1 = min(t1, select(v.len + 4.0, 1.0e7, v.sky));
    if (t1 <= t0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let n = CVS_FALL_N + u32(frame.resolution.x < 0.0);
    let dt = (t1 - t0) / f32(n);
    let px = floor(v_uv * frame.resolution.xy);
    let jit = fh21(px + vec2<f32>(17.0, 59.0));
    let ph = cvs_pour_ph(v.t);
    let rot = v.t * 0.025;
    let T = cvs_tear(v.t);
    let o2 = cvs_o();
    var add = vec3<f32>(0.0);
    var keep = 1.0;
    for (var i = 0u; i < n; i = i + 1u) {
        let tt = t0 + (f32(i) + jit) * dt;
        let P = o + v.rd * tt;
        let u = (CV_RIFT_Y - P.y) / fall;
        let X = dot(P.xz, ax) / (A + spread * u);
        let Z = dot(P.xz, ac) / (B + spread * u);
        let r = length(vec2<f32>(X, Z));
        let shell = exp(-((r - 0.88) / 0.26) * ((r - 0.88) / 0.26)) + 0.12 * (1.0 - smoothstep(0.4, 1.1, r));
        if (shell < 0.02) {
            continue;
        }
        let qp = vec2<f32>(X * A, Z * B);
        let opn = smoothstep(6.0, -6.0, cvs_dbase(qp, T.x, T.y) + T.z + 14.0 * (fvnoise(qp / 30.0 + o2) - 0.5));
        let ang = atan2(Z, X) + rot;
        let n1 = fvnoise(vec2<f32>(ang * 7.0, P.y * 0.03 + ph * 0.9));
        let n2 = fvnoise(vec2<f32>(ang * 19.0 + r * 5.0, P.y * 0.075 + ph * 1.7 + r * 1.3));
        let dens = smoothstep(0.38, 0.85, 0.6 * n1 + 0.4 * n2) * shell * pow(saturate(1.0 - u), 1.2) * smoothstep(0.0, 0.08, u) * (0.2 + 0.8 * opn);
        let lit = exp(-1.7 * u) * (0.45 + 0.55 * (1.0 - smoothstep(0.5, 1.2, r)));
        let col = mix(CVS_SHADE * 0.22, mix(CVS_GLOW, CVS_HOT, 0.45) * 1.15, lit) * (0.75 + 0.25 * v.day);
        let a = saturate(dens * dt * 0.02 * CVS_SPILL);
        add = add + col * a * keep;
        keep = keep * (1.0 - a);
    }
    return vec4<f32>(add, keep);
}
fn cvs_shafts(v: CvView, I: f32) -> vec3<f32> {
    let sz = cvs_size(v.t);
    let ax = cvs_axis();
    let ac = vec2<f32>(-ax.y, ax.x);
    var add = vec3<f32>(0.0);
    for (var i = 0; i < 7; i = i + 1) {
        let fi = f32(i);
        let a = fi * 0.8976 + 0.3 + seed_v() * 0.2;
        let ca = vec2<f32>(cos(a), sin(a));
        let top2 = (ax * ca.x * sz.x + ac * ca.y * sz.y) * 0.55;
        let reach = 70.0 + 70.0 * fract(fi * 0.618 + 0.2);
        let foot2 = (ax * ca.x + ac * ca.y) * reach;
        let S = v.C + vec3<f32>(top2.x, CV_RIFT_Y - 4.0, top2.y);
        let E = v.C + vec3<f32>(foot2.x, 0.0, foot2.y);
        let u = normalize(E - S);
        let L = length(E - S);
        let b = dot(v.rd, u);
        let dd = dot(v.rd, S);
        let e = dot(u, S);
        let den = max(1.0 - b * b, 1.0e-4);
        let tr = (dd - b * e) / den;
        let sb = clamp((b * dd - e) / den, 0.0, L);
        let d = length(v.rd * tr - (S + u * sb));
        let w = 7.0 + 9.0 * sb / L;
        let chord = 2.0 * sqrt(max(w * w - d * d, 0.0)) / sqrt(den) * (1.0 - smoothstep(0.6 * w, w, d) * 0.5);
        let flick = 0.55 + 0.45 * fvnoise(vec2<f32>(v.t * (0.3 + 0.1 * fract(fi * 0.37)), fi * 3.1));
        let pt = cvs_part(v.t);
        let k0 = 0.12 + 0.07 * fract(fi * 0.618 + 0.4) + 0.06 * fi;
        let on = smoothstep(k0, k0 + 0.35, pt);
        let pulse = 0.7 + 0.6 * fvnoise(vec2<f32>(sb * 0.035 - v.t * (0.9 + 0.2 * fract(fi * 0.37)), fi * 5.3));
        let along = smoothstep(0.0, 0.08, sb / L) * (1.0 - 0.7 * sb / L) * pulse;
        add = add + CVS_GLOW * min(chord, 60.0) * 0.0055 * flick * on * along * cv_vis(v, max(tr, 0.0));
    }
    return add * I;
}
fn cvs_sheath(v: CvView, y0: f32, R: f32, ph: f32, vs: f32) -> vec3<f32> {
    let h = v.rd.xz;
    let hh = max(dot(h, h), 1.0e-6);
    let cxz = v.C.xz;
    let b = dot(cxz, h) / hh;
    let disc = b * b - (dot(cxz, cxz) - R * R) / hh;
    if (disc <= 0.0) {
        return vec3<f32>(0.0);
    }
    let sq = sqrt(disc);
    var add = vec3<f32>(0.0);
    let ya = v.C.y + y0;
    let yb = v.C.y + CV_RIFT_Y + 160.0;
    for (var j = 0; j < 2; j = j + 1) {
        let tt = b + select(sq, -sq, j == 0);
        if (tt <= 0.0) {
            continue;
        }
        let y = v.rd.y * tt;
        if (y < ya || y > yb) {
            continue;
        }
        let p = v.rd.xz * tt - cxz;
        let ang = atan2(p.y, p.x);
        let yy = (y - v.C.y) / (1.0 + vs / 900.0);
        let s = fvnoise(vec2<f32>(ang * 2.0 + v.t * 0.35, yy * 0.025 + ph));
        let s2 = fvnoise(vec2<f32>(ang * 5.0 - v.t * 0.2, yy * 0.06 + ph * 1.9));
        let streak = smoothstep(0.45, 0.95, 0.6 * s + 0.4 * s2);
        let ends = smoothstep(ya, ya + 10.0, y) * smoothstep(yb, yb - 80.0, y) * cvs_seen_at(y - v.C.y);
        add = add + CVS_BODY * streak * ends * cv_vis(v, tt);
    }
    let chord = min(sq * sqrt(hh), R) / R;
    let ymid = v.rd.y * b;
    let inr = smoothstep(ya, ya + 8.0, ymid) * smoothstep(yb, yb - 80.0, ymid) * cvs_seen_at(ymid - v.C.y);
    return add * 0.6 + CVS_DEEP * chord * chord * 0.26 * inr * cv_vis(v, b);
}
fn cvs_threads(v: CvView) -> vec3<f32> {
    var add = vec3<f32>(0.0);
    let n = min(u32(max(cv_w(CVS_ISL), 0.0)), 16u);
    for (var k = 0u; k < n; k = k + 1u) {
        let o = CVS_ISL + 1u + 5u * k;
        let t0 = cv_w(o + 4u);
        let a = v.t - t0;
        if (a < -0.8 || a > 10.0) {
            continue;
        }
        let env = smoothstep(-0.8, 0.2, a) * (1.0 - smoothstep(5.5, 10.0, a)) * (1.0 - cv_beat(v.t, CV_CLOSE + 2.0, CV_END));
        let P = v.C + vec3<f32>(cv_w(o), 0.0, cv_w(o + 1u));
        let top = cv_w(o + 2u);
        let R = cv_w(o + 3u);
        let s = cv_vseg(v.rd, P, top + 1.0, CV_RIFT_Y);
        let y = v.rd.y * s.y - P.y;
        let dn = smoothstep(CV_RIFT_Y, top, y);
        let up = (0.25 + 0.75 * dn) * smoothstep(CV_RIFT_Y + 0.5, CV_RIFT_Y - 10.0, y);
        let w = max(R * (0.25 + 0.55 * dn), s.y * cvs_pxa() * 6.0);
        let th = CVS_GLOW * exp(-s.x * s.x / (w * w)) * 0.16 * up * cv_vis(v, s.y);
        let g = cv_pt(v.rd, P + vec3<f32>(0.0, top - 0.3 * R, 0.0));
        add = add + (th + CVS_GLOW * exp(-g.x * g.x / (R * R * 1.6)) * 0.22 * cv_vis(v, g.y - R)) * env;
    }
    return add;
}
fn cvs_rift_lit(t: f32) -> f32 {
    let F = cvs_f;
    return max(1.0 + 0.9 * min(F.dn, 0.6) - 0.35 * F.up, 0.3);
}
fn cvs_col_i(t: f32) -> f32 {
    return cv_beat(t, CV_GOLD0 - 0.3, CV_GOLD0 + 0.6) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.3));
}
fn cvs_up_i(t: f32) -> f32 {
    return cv_beat(t, CV_GOLD0 - 1.9, CV_GOLD0 - 1.3) * (1.0 - cv_beat(t, CV_HIT + 1.4, CV_HIT + 2.4));
}
fn cvs_ci_at(t: f32, y: f32) -> f32 {
    return mix(cvs_col_i(t), cvs_up_i(t), smoothstep(CV_RIFT_Y - 3.0, CV_RIFT_Y + 3.0, y));
}
fn cvs_colfoot(t: f32) -> f32 {
    if (t < CV_GOLD0) {
        return CV_RIFT_Y + CVS_SRC * (1.0 - cvs_ease(t, CV_GOLD0 - 1.7, CV_GOLD0));
    }
    return mix(cvs_foot(t), CV_RIFT_Y + CVS_SRC, cvs_ease(t, CV_HIT + 0.1, CV_HIT + 2.4));
}
fn cvs_seen_at(y: f32) -> f32 {
    return mix(1.0, cvs_vh, smoothstep(CV_RIFT_Y - 1.0, CV_RIFT_Y + 2.0, y));
}
fn cvs_top_at(y: f32) -> f32 {
    return smoothstep(CV_RIFT_Y + CVS_SRC, CV_RIFT_Y + CVS_SRC - 220.0, y);
}
fn cv_sky_soft(v: CvView) -> vec4<f32> {
    var add = vec3<f32>(0.0);
    var keep = 1.0;
    let t = v.t;
    cvs_f = cvs_fight(t);
    let rl = cvs_rift_lit(t);
    let pour = cvs_pour(t);
    let gat = cvs_gather(t);
    let kick = cvs_kick(t);
    let rc = cvs_recoil(t);
    cvs_vh = 0.0;
    cvs_upl = cvs_up_i(t) * cv_k_glow();
    let L0 = cvs_tear_at(v, 0.0, 2.0);
    if (L0.z < 1.0e8) {
        let seen = cv_vis(v, L0.z);
        if (v.rd.y > 0.0 && L0.e < L0.pf) {
            let inside = smoothstep(L0.pf, -L0.pf, L0.e) * seen;
            if (inside > 0.0) {
                let U = cvs_tear_at(v, CVS_LIP, 2.0);
                let thru = smoothstep(U.pf, -U.pf, U.e + 1.5);
                let wl = exp(min(L0.e, 0.0) / 4.0);
                let wn = fvnoise(vec2<f32>(L0.q.x * 0.35 + L0.q.y * 0.2, L0.q.y * 0.35 - t * 0.8));
                let wall = mix(CVS_SHADE * 0.16, mix(CVS_GLOW, CVS_HOT, 0.5) * 0.75, wl) * (0.55 + 0.45 * wn);
                var ae = vec3<f32>(0.0);
                if (thru > 0.0) {
                    ae = cvs_aether(v, L0.z) * mix(0.62, 1.0, smoothstep(0.0, -6.0, U.e));
                }
                add = add + mix(wall * (0.5 + 0.4 * cvs_pour(t) + 0.6 * cvs_strain(t)), ae, thru) * inside;
                keep = keep * (1.0 - inside);
                cvs_vh = inside * thru;
            }
        }
        let out = max(L0.es, 0.0) * (1.0 + 1.5 * gat);
        let g = (exp(-out / 22.0) * 0.6 + exp(-out / 80.0) * 0.25) * smoothstep(-2.0, 2.0, L0.e) * seen * (0.3 + 0.7 * cvs_part(t)) * cv_beat(t, CV_OMEN + 0.3, CV_BREAK);
        add = add + CVS_GLOW * g * (0.1 + 0.25 * pour + 0.12 * cvs_strain(t)) * (1.0 - 0.5 * gat + 0.9 * kick + 0.7 * rc) * rl * (1.0 - cv_beat(t, CV_CLOSE, CV_END));
    }
    if (pour > 0.01) {
        let hz = cv_k_haze();
        let v1 = cvs_curtain(v, 55.0 + 35.0 * cv_beat(t, CV_MEET, CV_HIT));
        let vl = mix(1.0, rl, 0.5);
        let a1 = vec4<f32>(v1.rgb * pour * hz * vl, 1.0 - saturate((1.0 - v1.a) * pour * hz));
        add = add * a1.a + a1.rgb;
        keep = keep * a1.a;
        let si = hz * pour * (0.6 + 0.6 * cv_beat(t, CV_MEET, CV_HIT)) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 2.0) * 0.8);
        add = add + cvs_shafts(v, si * (1.0 - 0.6 * gat + 0.7 * kick + 0.5 * rc) * mix(1.0, rl, 0.6));
    }
    if (t > CV_HIT + 1.0 && t < CV_END) {
        add = add + cvs_threads(v) * cv_k_glow();
    }
    let ci0 = max(cvs_col_i(t), cvs_up_i(t)) * cv_k_glow();
    if (ci0 > 0.0) {
        let F = cvs_f;
        let foot = cvs_colfoot(t);
        let sz = cvs_size(t);
        let vs = cvs_speed(t);
        let L = max(CV_RIFT_Y - foot, 1.0);
        let Rs = min(1.8 * CV_BEAM_R, 0.8 * sz.y + 0.5);
        let gain = (1.0 + 0.5 * cvs_charge(t)) * (1.0 + 0.45 * F.dn - 0.2 * F.up) * (1.0 + 0.4 * rc);
        add = add + cvs_sheath(v, foot, Rs, F.ph, vs) * cvs_col_i(t) * cv_k_glow() * gain;
        let yb = CV_RIFT_Y + CVS_SRC;
        let a = cvs_axis_d(v, foot, yb);
        let ci = cvs_ci_at(t, a.z) * cv_k_glow() * cvs_seen_at(a.z) * cvs_top_at(a.z);
        if (ci > 0.0) {
            let s = a.z - foot;
            var lb = 0.0;
            if (a.x < 40.0) {
                lb = cvs_front(t, a.z, foot);
            }
            let R = cvs_beam_r_at(t, s, sz, a.z);
            let I = cvs_beam_i(t, s, L, lb, R, a.z);
            let w = min(1.5 * R, 0.8 * sz.y + 1.0 + 60.0 * smoothstep(CV_RIFT_Y, CV_RIFT_Y + 60.0, a.z));
            let tl = 0.07 * w / (a.x + w);
            let ff = mix(1.0, smoothstep(-4.0, 20.0, s), 0.7 * F.on);
            let body = (tl + 0.18 * exp(-a.x * a.x / (4.0 * w * w))) * ff;
            add = add + mix(CVS_DEEP, CVS_SHADE, saturate(0.4 * tl / max(body, 1.0e-4))) * body * ci * I * cv_vis(v, a.y);
            let lg = saturate(vs / 600.0) * exp(-max(s, 0.0) / (2.0 * R + 0.05 * vs));
            add = add + CVS_HOT * lg * 0.3 * exp(-a.x * a.x / (9.0 * R * R)) * ci * cv_vis(v, a.y);
            let dens = 0.5 * exp(-a.x * a.x / (0.8 * w * w)) * min(ci, 1.0) * cv_vis(v, a.y);
            add = add * (1.0 - dens);
            keep = keep * (1.0 - dens);
        }
        let si = cvs_up_i(t) * cv_k_glow() * cvs_vh;
        if (si > 0.0) {
            let g = cv_pt(v.rd, v.C + vec3<f32>(0.0, yb, 0.0));
            let r = g.x / 22.0;
            add = add + (CVS_HOT * exp(-r * r * 0.6) * 1.2 + CVS_GLOW * 0.35 / (1.0 + r)) * si * (1.0 + 0.5 * cvs_charge(t));
        }
    }
    return vec4<f32>(add * v.fade, mix(1.0, keep, v.fade));
}
fn cvs_motes(v: CvView, I: f32) -> vec3<f32> {
    var add = vec3<f32>(0.0);
    let h = v.rd.xz;
    let hh = max(dot(h, h), 1.0e-6);
    let cxz = v.C.xz;
    let b = dot(cxz, h) / hh;
    let cc = dot(cxz, cxz);
    let pxa = cvs_pxa();
    for (var k = 0; k < 3; k = k + 1) {
        let R = select(select(125.0, 75.0, k == 1), 38.0, k == 0);
        let disc = b * b - (cc - R * R) / hh;
        if (disc <= 0.0) {
            continue;
        }
        let sq = sqrt(disc);
        for (var j = 0; j < 2; j = j + 1) {
            let tt = b + select(sq, -sq, j == 0);
            if (tt <= 0.0) {
                continue;
            }
            let y = v.rd.y * tt - v.C.y;
            if (y < 5.0 || y > CV_RIFT_Y) {
                continue;
            }
            let p = v.rd.xz * tt - cxz;
            let arc = (atan2(p.y, p.x) + v.t * (0.02 + 0.01 * f32(k))) * R;
            let q = vec2<f32>(arc, y + v.t * (4.0 + 1.5 * f32(k)));
            let cell = floor(q / 7.0);
            let hsh = fh21(cell + vec2<f32>(f32(k) * 91.0, 3.0));
            if (hsh < 0.72) {
                continue;
            }
            let at = (cell + 0.2 + 0.6 * vec2<f32>(fract(hsh * 13.7), fract(hsh * 71.3))) * 7.0;
            let d = length(q - at);
            let rr = max(0.22, tt * pxa * 1.3);
            let tw = 0.6 + 0.4 * sin(v.t * 3.0 + hsh * 40.0);
            let ends = smoothstep(5.0, 15.0, y) * smoothstep(CV_RIFT_Y, CV_RIFT_Y - 15.0, y);
            add = add + mix(CVS_HOT, CVS_GLOW, hsh) * exp(-d * d / (rr * rr)) * tw * ends * (0.14 / rr + 0.32) * cv_vis(v, tt);
        }
    }
    return add * I;
}
fn cvs_flakes(v: CvView, t: f32) -> vec3<f32> {
    var add = vec3<f32>(0.0);
    let T = cvs_tear(t);
    let T0 = cvs_tear(t - 0.2);
    let n = 4 + i32(frame.resolution.x < 0.0);
    for (var k = 0; k < n; k = k + 1) {
        let dy = select(select(-13.0, -5.0, k == 2), select(11.0, 4.0, k == 0), k < 2);
        let Q = cvs_rift_q_at(v, dy);
        if (Q.z > 1.0e8) {
            continue;
        }
        let cell = floor(Q.xy / 3.0);
        let h = fh21(cell + vec2<f32>(f32(k) * 57.0 + 3.0, 11.0));
        if (h < 0.74) {
            continue;
        }
        let p0 = (cell + vec2<f32>(0.2) + 0.6 * vec2<f32>(fract(h * 13.7), fract(h * 71.3))) * 3.0;
        let d0 = cvs_dbase(p0, T.x, T.y) + T.z;
        if (d0 > 22.0 || d0 < -30.0) {
            continue;
        }
        let age = -cvs_e(p0, T).x / 7.0;
        let ph = select(0.0, 0.5, k == 1 || k == 3);
        let on = smoothstep(ph - 0.15, ph + 0.05, age) * (1.0 - smoothstep(ph + 0.35, ph + 0.55, age));
        if (on <= 0.0) {
            continue;
        }
        let sp = abs(cvs_dbase(p0, T0.x, T0.y) + T0.z - d0) / 0.2;
        let hot = saturate(sp / 5.0);
        let an = h * 40.0;
        let dq = Q.xy - p0;
        let r = vec2<f32>(dot(dq, vec2<f32>(cos(an), sin(an))), dot(dq, vec2<f32>(-sin(an), cos(an))));
        let pf = Q.z * cvs_pxa() / max(abs(v.rd.y), 0.05);
        let sz = vec2<f32>(max(1.7, pf), max(0.7, pf));
        let f = exp(-dot(r / sz, r / sz) * 2.0) * min(1.0, 1.4 / pf);
        let cool = saturate(age);
        add = add + mix(CVS_HOT, select(CVS_SHADE * 0.6, CVS_GLOW, k < 2), cool) * f * on * hot * (1.3 - 0.8 * cool) * cv_vis(v, Q.z);
    }
    return add;
}
fn cv_sky_sharp(v: CvView, col: vec3<f32>) -> vec3<f32> {
    var c = col;
    let t = v.t;
    cvs_f = cvs_fight(t);
    let vf = cvs_veiled(v);
    let hid = 1.0 - vf;
    let gat = cvs_gather(t);
    let kick = cvs_kick(t);
    let rc = cvs_recoil(t);
    if (!v.sky) {
        let P = v.rel - v.C;
        let ax = cvs_axis();
        let r = length(P.xz);
        let aside = smoothstep(-12.0, 12.0, -(ax.x * P.z - ax.y * P.x));
        let grow = 0.35 * cv_beat(t, CV_BREAK, CV_MEET) + 0.65 * cv_beat(t, CV_MEET, CV_HIT - 0.3);
        let lit = grow * (1.0 - 0.8 * cv_beat(t, CV_HIT, CV_HIT + 2.0)) * (1.0 - cv_beat(t, CV_CLOSE, CV_END)) * v.fade * v.veil;
        if (lit > 0.0) {
            let near = 1.0 / (1.0 + (r / 70.0) * (r / 70.0));
            let wide = 1.0 / (1.0 + (r / 220.0) * (r / 220.0));
            let tint = vec3<f32>(1.0, 0.86, 0.64) * near * (0.3 + 0.7 * aside) + vec3<f32>(0.45, 0.62, 1.0) * wide * (0.25 + 0.5 * aside) * 0.6;
            c = c * (1.0 + tint * lit * CVS_LAND_LIGHT * 2.0) + CVS_GLOW * near * aside * lit * 0.03;
        }
    }
    let open = cv_beat(t, CV_OMEN + 0.3, CV_OMEN + 1.5) * (1.0 - cv_beat(t, CV_END - 2.0, CV_END));
    let st = cvs_strain(t);
    let rimg = (1.0 - 0.45 * gat + 1.6 * kick + 1.2 * rc + 1.4 * st) * cvs_rift_lit(t);
    let L0 = cvs_tear_at(v, 0.0, 1.0);
    if (vf > 0.003 && L0.z < 1.0e8 && L0.e < 30.0 && L0.e > -20.0) {
        let e = L0.e;
        let heat = saturate(abs(L0.v) / 5.0) * cvs_part(t + 0.6);
        let crawl = 0.7 + 0.6 * fvnoise(L0.q * 0.22 + vec2<f32>(t * 0.35, -t * 0.25));
        let w = max(0.55 + 0.9 * heat, 1.2 * L0.pf);
        let ei = select(e, e * 2.5, e < 0.0);
        let core = exp(-(ei / w) * (ei / w));
        let band = exp(-max(e, 0.0) / (2.0 + 5.0 * heat)) * smoothstep(-1.5 * w, 0.0, e);
        let cell = floor(L0.q / 1.6);
        let hc = fh21(cell + vec2<f32>(17.0, 3.0));
        let fl = fvnoise(vec2<f32>(hc * 53.0, t * (2.0 + 2.0 * hc)));
        let emb = step(0.74, hc) * smoothstep(0.35, 0.9, fl) * exp(-max(e, 0.0) / (2.5 + 3.0 * heat)) * smoothstep(-0.4, 0.6, e) * min(1.0, 1.6 / L0.pf);
        let ch = smoothstep(0.5, 3.0, e) * exp(-max(e - 3.0, 0.0) / 9.0) * saturate(cvs_part(t) * 4.0);
        let lit = open * cv_vis(v, L0.z) * vf * v.fade;
        let I = lit * rimg * crawl;
        let add = (CVS_HOT * core * (0.9 + 1.4 * heat) + CVS_BODY * band * (0.25 + 0.65 * heat) + mix(CVS_GLOW, CVS_HOT, fl) * emb * (0.6 + 1.2 * heat)) * I;
        c = c * (1.0 - 0.55 * ch * lit) + CVS_SHADE * 0.02 * ch * lit;
        c = mix(c + add, cvs_shoulder(c + add), saturate(band * 2.0));
        if (heat > 0.02 && e > -12.0 && e < 6.0) {
            c = c + cvs_flakes(v, t) * lit;
        }
    }
    let hw = open * (1.0 - 0.9 * cvs_ease(t, CV_BREAK + 3.0, CV_MEET)) * vf * v.fade;
    if (hw > 0.003 && L0.z < 1.0e8) {
        let hl = cvs_hair_len(t);
        let dh = length(vec2<f32>(max(abs(L0.q.x) - hl, 0.0), L0.q.y));
        if (dh < 40.0) {
            let tp = sqrt(saturate(1.0 - (L0.q.x / max(hl, 1.0)) * (L0.q.x / max(hl, 1.0))));
            let wh = max((0.25 + 0.6 * st) * (0.3 + 0.7 * tp), 1.2 * L0.pf);
            let ck = 0.6 + 0.6 * fvnoise(vec2<f32>(L0.q.x * 0.45, t * 3.0)) * (0.5 + st);
            let cs = 0.8 + 0.4 * fvnoise(vec2<f32>(L0.q.x * 0.06, t * 0.7));
            let add = (CVS_HOT * exp(-(dh / wh) * (dh / wh)) * 1.4 * ck + CVS_BODY * exp(-dh / (2.0 + 5.0 * st)) * 0.35 * cs) * (0.45 + 1.1 * st) * (0.25 + 0.75 * tp) * smoothstep(-L0.pf, L0.pf, L0.e) * cv_vis(v, L0.z) * hw;
            c = mix(c + add, cvs_shoulder(c + add), saturate(exp(-dh / 3.0)));
        }
    }
    if (st > 0.003 && vf > 0.003) {
        let q = cvs_rift_q(v);
        if (q.z < 1.0e8) {
            let sz = cvs_size(t);
            let e = vec2<f32>(q.x / (sz.x + 30.0), q.y / (sz.y + 9.0));
            let r2 = dot(e, e);
            let gl = exp(-r2 * 2.5) * 0.45 + exp(-sqrt(r2) * 2.4) * 0.16;
            let add = (CVS_GLOW * gl + CVS_HOT * exp(-r2 * 9.0) * 0.35) * st * open * cv_vis(v, q.z) * vf * v.fade;
            c = mix(c + add, cvs_shoulder(c + add), saturate(gl * 2.0));
        }
    }
    if (hid > 0.003) {
        let q = cvs_rift_q(v);
        if (q.z < 1.0e8) {
            let sz = cvs_size(t);
            let e = vec2<f32>(q.x / (sz.x + 50.0), q.y / (sz.y + 50.0));
            let gl = exp(-dot(e, e) * 2.0) * saturate(sz.x / 40.0) * (0.35 + 0.4 * cvs_pour(t)) * rimg;
            c = c + CVS_GLOW * gl * hid * 0.45 * open * v.fade;
        }
    }
    let ci0 = max(cvs_col_i(t), cvs_up_i(t)) * cv_k_glow();
    if (ci0 > 0.0) {
        let foot = cvs_colfoot(t);
        let a = cvs_axis_d(v, foot, CV_RIFT_Y + CVS_SRC);
        cvs_vh = 0.0;
        if (a.z > CV_RIFT_Y - 1.0 && L0.z < 1.0e8 && v.rd.y > 0.0 && L0.e < L0.pf && a.x < 50.0 + a.y * cvs_pxa() * 3.0) {
            let U = cvs_tear_at(v, CVS_LIP, 1.0);
            cvs_vh = smoothstep(L0.pf, -L0.pf, L0.e) * smoothstep(U.pf, -U.pf, U.e + 1.5);
        }
        let ci = cvs_ci_at(t, a.z) * cv_k_glow();
        if (a.x < 50.0 + a.y * cvs_pxa() * 3.0) {
            let F = cvs_f;
            let sz = cvs_size(t);
            let L = max(CV_RIFT_Y - foot, 1.0);
            let lb = cvs_front(t, a.z, foot);
            let s = a.z - foot;
            let R = cvs_beam_r_at(t, s, sz, a.z);
            let Rp = max(R, a.y * cvs_pxa() * 1.5);
            let q = a.x / Rp;
            let side = normalize(vec3<f32>(-v.rd.z, 0.0, v.rd.x) + vec3<f32>(1.0e-5, 0.0, 0.0));
            let P = vec3<f32>(v.C.x, v.C.y + a.z, v.C.z);
            let lat = dot(v.rd * a.y - P, side) / Rp;
            let vs = cvs_speed(t);
            let ph = F.ph;
            let yy = a.z / (1.0 + vs / 700.0);
            let n1 = fvnoise(vec2<f32>(lat * 1.7 + 3.1, yy * 0.04 + ph * 1.2));
            let n2 = fvnoise(vec2<f32>(lat * 4.3 + 8.7, yy * 0.11 + ph * 2.3));
            let wf = 0.38 + 0.22 * F.tb;
            let tex = 0.62 + 0.62 * smoothstep(0.3 - 0.06 * F.tb, 0.88, (1.0 - wf) * n1 + wf * n2);
            let nfr = fvnoise(vec2<f32>(lat * 2.2 + 5.0, s * 0.07 + ph * 1.5));
            let nbr = fvnoise(vec2<f32>(lat * 5.1 + 1.7, s * 0.16 + ph * 2.6));
            let kb = max(cv_kick(t - max(s, 0.0) / 150.0), 0.0) * F.on;
            let fry = mix(1.0, smoothstep(0.0, 24.0, s + 26.0 * (nfr - 0.5)) * (1.0 - min(kb, 1.0) * 0.85 * smoothstep(0.55, 0.3, nbr) * exp(-max(s, 0.0) / 40.0)), F.on);
            let top = cvs_top_at(a.z) * cvs_seen_at(a.z) * fry;
            let I = ci * cvs_beam_i(t, s, L, lb, R, a.z) * cv_vis(v, a.y) * v.fade * top;
            let body = exp(-q * q * q * q);
            let heart = exp(-q * q * 5.0);
            let sheath = exp(-q * q * 0.35);
            let core = CVS_BODY * body * (0.75 + 0.55 * tex) * 1.3 + CVS_HOT * heart * (0.55 + 0.45 * tex) * 1.5 + CVS_DEEP * sheath * 0.22 + CVS_SHADE * max(sheath - body, 0.0) * 0.1;
            let op = 0.85 * body * min(ci, 1.0) * cv_vis(v, a.y) * v.fade * top * vf;
            c = c * (1.0 - op) + core * I * vf;
            c = c + CVS_BODY * 0.3 * exp(-a.x / (2.3 * R)) * I * hid;
            c = mix(c, cvs_shoulder(c), saturate(2.0 * sheath * min(ci, 1.0)));
        }
    }
    let mi = 0.35 * cv_beat(t, CV_BREAK, CV_MEET) + 0.65 * cv_beat(t, CV_HIT, CV_HIT + 2.0) * (1.0 - cv_beat(t, CV_END - 3.0, CV_END + 4.0));
    if (mi > 0.0 && vf > 0.003) {
        c = c + cvs_motes(v, mi * v.fade * vf);
    }
    return c;
}
const CVG_WHITE: vec3<f32> = vec3<f32>(1.0, 0.95, 0.86);
const CVG_CORE: vec3<f32> = vec3<f32>(1.0, 0.8, 0.5);
const CVG_FLAME: vec3<f32> = vec3<f32>(1.0, 0.38, 0.06);
const CVG_EMBER: vec3<f32> = vec3<f32>(1.0, 0.2, 0.03);
const CVG_BLOOD: vec3<f32> = vec3<f32>(0.5, 0.03, 0.015);
const CVG_ASH: vec3<f32> = vec3<f32>(0.3, 0.28, 0.27);
const CVG_GOLD: vec3<f32> = vec3<f32>(1.0, 0.88, 0.66);
const CVG_PEARL: vec3<f32> = vec3<f32>(0.97, 0.96, 0.93);
const CVG_SKYB: vec3<f32> = vec3<f32>(0.55, 0.72, 1.0);
const CVG_CRATER_R: f32 = 84.0;
fn cvg_k_glow() -> f32 {
    return cv_k_glow();
}
fn cvg_k_burst() -> f32 {
    return cv_k_burst();
}
fn cvg_k_flash() -> f32 {
    return cv_k_flash();
}
fn cvg_k_smoke() -> f32 {
    return cv_k_haze();
}
fn cvg_k_haze() -> f32 {
    return cv_k_haze();
}
fn cvg_over(f: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(f.rgb + f.a * b.rgb, f.a * b.a);
}
fn cvg_side(d: vec2<f32>, w: f32) -> f32 {
    let s = cv_seam();
    return smoothstep(-w, w, dot(d, vec2<f32>(-sin(s), cos(s))));
}
fn cvg_px(t: f32) -> f32 {
    return t * frame.view_params.w * frame.resolution.w;
}
fn cvg_cyl(rd: vec3<f32>, C: vec3<f32>, R: f32, y0: f32, y1: f32, lim: f32) -> vec2<f32> {
    let h = rd.xz;
    let a = max(dot(h, h), 1.0e-6);
    let b = dot(C.xz, h);
    let c = dot(C.xz, C.xz) - R * R;
    let disc = b * b - a * c;
    if (disc <= 0.0) {
        return vec2<f32>(1.0, 0.0);
    }
    let sq = sqrt(disc);
    var tn = (b - sq) / a;
    var tf = (b + sq) / a;
    if (abs(rd.y) > 1.0e-5) {
        let ta = (C.y + y0) / rd.y;
        let tb = (C.y + y1) / rd.y;
        tn = max(tn, min(ta, tb));
        tf = min(tf, max(ta, tb));
    } else if (C.y + y0 > 0.0 || C.y + y1 < 0.0) {
        return vec2<f32>(1.0, 0.0);
    }
    return vec2<f32>(max(tn, 0.0), min(tf, lim));
}
fn cvg_col_on(t: f32) -> f32 {
    return cv_beat(t, CV_RED0 - 0.03, CV_RED0 + 0.12) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.25)) * (1.0 - 0.75 * cvg_collapse(t));
}
fn cvg_strain(t: f32) -> f32 {
    let u = saturate((t - (CV_RED0 - 1.5)) / 1.5);
    return pow(u, 2.2) * (1.0 - smoothstep(CV_RED0, CV_RED0 + 0.6, t));
}
fn cvg_burst(a: f32) -> f32 {
    if (a <= 0.0) {
        return 0.0;
    }
    return smoothstep(0.0, 0.1, a) * exp(-a / 0.9);
}
fn cvg_gout(a: f32) -> vec4<f32> {
    let aa = max(a, 0.0);
    let hj = 96.0 * (1.0 - exp(-aa / 0.34));
    let hf = mix(hj, cv_red_top(CV_RED0 + aa), smoothstep(0.45, 2.4, aa));
    let rh = 12.0 + 12.0 * (1.0 - exp(-aa / 0.7)) + 4.0 * aa;
    let hs = hj + 5.0 * aa + 0.45 * rh;
    return vec4<f32>(hj, hf, hs, rh);
}
fn cvg_gout_on(t: f32) -> bool {
    return t > CV_RED0 - 1.6 && t < CV_RED0 + 7.0;
}
fn cvg_draw(t: f32) -> f32 {
    let u = saturate((t - CV_DRAW) / (CV_HIT - CV_DRAW));
    return u * u;
}
fn cvg_pull(t: f32) -> f32 {
    let u = saturate((t - CV_DRAW) / (CV_HIT - CV_DRAW));
    return pow(u, 2.3);
}
fn cvg_clash(t: f32) -> f32 {
    return smoothstep(CV_MEET, CV_MEET + 0.5, t) * (1.0 - smoothstep(CV_HIT - 0.6, CV_HIT - 0.1, t));
}
var<private> cvg_f_t: f32 = -1.0;
var<private> cvg_f_v: vec4<f32> = vec4<f32>(0.0);
fn cvg_force(t: f32) -> vec4<f32> {
    if (t == cvg_f_t) {
        return cvg_f_v;
    }
    cvg_f_t = t;
    if (t <= CV_MEET) {
        cvg_f_v = vec4<f32>(0.0);
        return cvg_f_v;
    }
    let kick = cv_kick(t);
    let cl = cvg_clash(t);
    let held = 1.0 - saturate(cvg_pull(t));
    let vel = (cv_meet_y(t + 0.02) - cv_meet_y(t - 0.02)) / 0.04 * cl * held;
    let press = abs(kick) + 0.3 * tanh(abs(vel) / 25.0);
    let g = fvnoise(vec2<f32>(t * 1.7, 6.3)) - 0.5;
    let win = clamp(kick + 0.35 * tanh(vel / 15.0) + 0.3 * g * cl, -1.0, 1.0) * held;
    cvg_f_v = vec4<f32>(kick, press, vel, win);
    return cvg_f_v;
}
var<private> cvg_d_t: f32 = -1.0;
var<private> cvg_d_v: f32 = 0.0;
fn cvg_descent(t: f32) -> f32 {
    if (t == cvg_d_t) {
        return cvg_d_v;
    }
    cvg_d_t = t;
    cvg_d_v = 0.0;
    if (t > CV_DRAW && t < CV_HIT) {
        cvg_d_v = clamp((cv_meet_y(t - 0.02) - cv_meet_y(t + 0.02)) / 0.04 / 90.0, 0.0, 1.3);
    }
    return cvg_d_v;
}
fn cvg_kick(t: f32) -> f32 {
    return cvg_force(t).x;
}
fn cvg_pushed(t: f32, up: f32, down: f32) -> f32 {
    var f = 0.0;
    for (var i = 0; i < 6; i = i + 1) {
        let u = t - cv_surge(i);
        if (u > 0.0) {
            let a = cv_surge_atk(i);
            let x = u / a;
            f = f + select(down, up, cv_surge_sign(i) > 0.0) * cv_surge_amp(i) / 40.0 * 2.7182818 * a * (1.0 - (1.0 + x) * exp(-x));
        }
    }
    return f;
}
fn cvg_red_spd(t: f32) -> f32 {
    if (t <= CV_FIRE) {
        return 0.0;
    }
    if (t < CV_MEET) {
        return (CV_SNAP + (1.0 - CV_SNAP) * 2.4 * pow((t - CV_FIRE) / (CV_MEET - CV_FIRE), 1.4)) / (CV_SNAP + (1.0 - CV_SNAP) * 2.4);
    }
    return exp(-(t - CV_MEET) / 0.14);
}
fn cvg_flow(t: f32) -> f32 {
    var f = 34.0 * t + 20.0 * fvnoise(vec2<f32>(t * 0.9, 3.7)) + 45.0 * cv_launch(t);
    if (t > CV_MEET) {
        f = f + 49.0 * (1.0 - exp(-(t - CV_MEET) / 0.25)) + cvg_pushed(t, 100.0, -22.0) + 0.3 * cv_wander(t);
    }
    if (t > CV_DRAW) {
        f = f - 0.9 * (cv_clash_y(CV_DRAW) - cv_meet_y(min(t, CV_HIT)));
    }
    return f;
}
fn cvg_fire(t: f32) -> f32 {
    return (0.25 * cv_beat(t, CV_OMEN + 0.8, CV_BREAK) + 0.75 * cv_beat(t, CV_BREAK, CV_BREAK + 2.5) + 0.4 * cv_flare(t) + 0.8 * cvg_draw(t)) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.3)) * (1.0 - 0.6 * cvg_collapse(t));
}
var<private> cvg_back: vec4<f32>;
fn cvg_smoke(v: CvView, tc: f32) -> vec4<f32> {
    cvg_back = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    let t = v.t;
    let rise = 0.12 * cv_beat(t, CV_BREAK + 0.3, CV_RED0) + 0.88 * cv_beat(t, CV_RED0 + 0.3, CV_RED0 + 2.2);
    let on = rise * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.6)) * cvg_k_smoke();
    if (on <= 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let draw = saturate(cvg_pull(t));
    let blow = cv_beat(t, CV_HIT, CV_HIT + 0.6);
    let top = min(4.0 + 13.0 * (t - CV_BREAK) + 34.0 * smoothstep(CV_RED0, CV_RED0 + 2.2, t), 105.0);
    let bst = cvg_burst(t - CV_RED0);
    let Rb = 104.0 * (1.0 + 2.0 * blow);
    let span = cvg_cyl(v.rd, v.C, Rb, 0.0, top, v.len);
    if (span.x >= span.y) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let N = 8;
    let dt = (span.y - span.x) / f32(N);
    let j = ign(floor(v_uv * frame.resolution.xy * 0.5) + vec2<f32>(fract(t * 7.0) * 41.0, 0.0));
    var front = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var back = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    let sun = max(frame.sun.y, 0.0);
    let fire = cvg_fire(t);
    let fc = cvg_force(t);
    let km = vec3<f32>(0.0, cv_meet_y(t), 0.0);
    let kl = mix(CVG_GOLD, CVG_FLAME, 0.5 + 0.5 * fc.w) * (0.25 + 0.75 * min(1.2 * max(cvg_feed(t).x - 0.6, 0.0), 1.5)) * cvg_clash(t) * cvg_k_glow() * 0.25;
    let con = cvg_col_on(t);
    let ctop = cv_red_top(t);
    let Rc = 2.0 * CV_BEAM_R;
    let dax = cv_vseg(v.rd, v.C, 0.0, ctop).x;
    let thin = 1.0 - 0.6 * con * (1.0 - smoothstep(0.9 * Rc, 2.6 * Rc, dax));
    let cl_c = mix(CVG_EMBER, CVG_FLAME, 0.55) * 1.5 * con * cvg_k_glow();
    for (var i = 0; i < N; i = i + 1) {
        let tt = span.x + (f32(i) + j) * dt;
        let P = v.rd * tt - v.C;
        let y = P.y;
        var q = P.xz - vec2<f32>(0.22, 0.1) * y * (1.0 - draw);
        let pk = cvg_punch * exp(-max(y, 0.0) / 30.0);
        q = q / ((1.0 - 0.45 * draw + 2.0 * blow) * (1.0 + 0.3 * pk));
        let r = length(q);
        let Rp = 16.0 + 0.5 * y;
        let w = fvnoise3(vec3<f32>(q.x, y - t * 4.0, q.y) * 0.022);
        let n = ffbm3(vec3<f32>(q.x * 0.05 + w * 1.6, y * 0.045 - t * 0.28, q.y * 0.05 - w * 1.2));
        let bound = 1.0 - smoothstep(0.62 * Rb, 0.94 * Rb, length(P.xz));
        let rc = length(P.xz);
        let sleeve = 1.0 - con * (1.0 - smoothstep(0.7 * Rc, 1.5 * Rc, rc));
        let dens = saturate((1.0 - r / Rp) * 1.1 + (n - 0.52) * 2.4) * smoothstep(1.0, 10.0, y) * (1.0 - smoothstep(top - 30.0, top - 2.0, y)) * on * bound * (1.0 - 0.55 * pk * exp(-r / 26.0)) * sleeve * select(1.0, thin, tt < tc);
        if (dens <= 0.002) {
            continue;
        }
        let a = 1.0 - exp(-dens * 0.055 * dt);
        let lit = (0.06 + 0.5 * sun * saturate(0.3 + y / 90.0 + (n - 0.5))) * v.day + 0.015;
        let under = CVG_EMBER * (exp(-y / 16.0) * 2.2 + exp(-r / 12.0) * 0.8) * (0.4 + fire) + CVG_FLAME * 2.5 * bst * exp(-r / 30.0);
        let dk = P - km;
        let inner = exp(-max(rc - Rc, 0.0) / 11.0) * (1.0 - smoothstep(ctop - 4.0, ctop + 12.0, y)) * (0.55 + 0.9 * (n - 0.3));
        let ce = vec3<f32>(0.05, 0.022, 0.017) * lit * 3.0 + under * 0.35 + kl / (1.0 + dot(dk, dk) / 1600.0) + cl_c * max(inner, 0.0);
        if (tt < tc) {
            front = vec4<f32>(front.rgb + front.a * ce * a, front.a * (1.0 - a));
        } else {
            back = vec4<f32>(back.rgb + back.a * ce * a, back.a * (1.0 - a));
        }
    }
    cvg_back = back;
    return front;
}
const CVG_SOOT: vec3<f32> = vec3<f32>(0.022, 0.013, 0.012);
const CVG_DEEP: vec3<f32> = vec3<f32>(0.32, 0.025, 0.008);
const CVG_ORANGE: vec3<f32> = vec3<f32>(1.05, 0.24, 0.03);
const CVG_MOLTEN: vec3<f32> = vec3<f32>(1.85, 0.6, 0.11);
const CVG_HOTCORE: vec3<f32> = vec3<f32>(2.6, 1.45, 0.55);
fn cvg_q4(q: vec4<f32>, x: f32) -> f32 {
    let u = clamp(x, 0.0, 3.0);
    return dot(q, max(vec4<f32>(0.0), vec4<f32>(1.0) - abs(vec4<f32>(u) - vec4<f32>(0.0, 1.0, 2.0, 3.0))));
}
var<private> cvg_col_t: f32;
var<private> cvg_punch: f32 = 0.0;
fn cvg_column(v: CvView) -> vec4<f32> {
    let t = v.t;
    let on = cvg_col_on(t);
    let top = max(cv_red_top(t), 1.0);
    let ax = cv_vseg(v.rd, v.C, 0.0, top);
    cvg_col_t = ax.y;
    cvg_punch = 0.0;
    let ea = t - CV_RED0;
    let stn = cvg_strain(t);
    var go = vec4<f32>(0.0);
    var glife = 0.0;
    var hlife = 0.0;
    if (cvg_gout_on(t) && ea > 0.0) {
        go = cvg_gout(ea);
        glife = 1.0 - smoothstep(1.4, 3.8, ea);
        hlife = smoothstep(0.0, 0.25, ea) * (1.0 - smoothstep(2.2, 5.5, ea));
    }
    if (on <= 0.0 && stn <= 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let pull = cvg_pull(t);
    let cl = cvg_clash(t);
    let fc = cvg_force(t);
    let driven = max(-fc.x, 0.0) * cl;
    let dsc = cvg_descent(t);
    cvg_punch = max(driven, dsc * (1.0 - smoothstep(25.0, 100.0, top)));
    let fount = 1.0 - cv_beat(t, CV_CROUCH, CV_FIRE);
    let spd = cvg_red_spd(t);
    let gather = cv_beat(t, CV_CROUCH, CV_FIRE) * (1.0 - cv_beat(t, CV_FIRE, CV_FIRE + 0.25));
    let topv = top * (1.0 + fount * 0.3 * (fvnoise(vec2<f32>(t * 1.5, 8.1)) - 0.42));
    let drift = 1.0 + 0.04 * (fvnoise(vec2<f32>(t * 0.35, 5.1)) - 0.5) * cl;
    let R0 = 2.0 * CV_BEAM_R * drift * (1.0 - 0.5 * pull);
    let Rb = max(R0 * 3.2 + 6.0, (go.w / 0.85 + 8.0) / 0.72 * step(0.0, hlife - 1.0e-4));
    let span = cvg_cyl(v.rd, v.C, Rb, -2.0, max(topv + R0 * mix(1.0, 2.4, fount), (go.z + 1.15 * go.w) * step(0.0, glife + hlife - 1.0e-4)), v.len);
    if (span.x >= span.y) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let N = 14 + i32(frame.resolution.x < 0.0);
    let dt = (span.y - span.x) / f32(N);
    let j = ign(floor(v_uv * frame.resolution.xy * 0.5) + vec2<f32>(0.0, fract(t * 5.0) * 29.0));
    let flow = cvg_flow(t);
    let spin = t * 1.6;
    var acc = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    let bst = cvg_burst(ea);
    let bright0 = (0.85 + 0.45 * pull + 0.25 * gather + 0.35 * dsc + 0.5 * bst) * on * cvg_k_glow();
    var kup = vec4<f32>(0.0);
    var kdn = vec4<f32>(0.0);
    if (cl > 0.0) {
        kup = vec4<f32>(cv_kick(t), cv_kick(t + 0.2), cv_kick(t + 0.4), cv_kick(t + 0.6));
        kdn = vec4<f32>(kup.x, cv_kick(t - 0.12), cv_kick(t - 0.24), cv_kick(t - 0.36));
    }
    let soot = CVG_SOOT * (0.35 + 0.65 * v.day);
    let lead_l = 10.0 + 30.0 * spd;
    let cin = select(1.0, 0.0, ea <= 0.0);
    let th_r = 2.4 * (1.0 - exp(-max(ea, 0.0) / 1.1));
    let rcs = vec2<f32>(cos(th_r), sin(th_r));
    for (var i = 0; i < N; i = i + 1) {
        let tt = span.x + (f32(i) + j) * dt;
        let P = v.rd * tt - v.C;
        let y = P.y;
        let h = saturate(y / topv);
        let rp = length(P.xz);
        let bound = 1.0 - smoothstep(0.72 * Rb, 0.95 * Rb, rp);
        if (bound <= 0.0) {
            continue;
        }
        let dtop = max(topv - y, 0.0);
        let drv = max(cvg_q4(kup, dtop / 52.0), 0.0) * cl;
        let dvn = max(-cvg_q4(kdn, dtop / 20.4), 0.0) * cl;
        let turb = 0.9 + 0.6 * min(drv + dvn, 1.5) + 0.5 * dsc;
        let bright = bright0 + (0.35 * drv - 0.1 * dvn) * on * cvg_k_glow();
        let yy = y - flow;
        let tw = y * 0.05 - spin;
        let cs = vec2<f32>(cos(tw), sin(tw));
        let q = vec2<f32>(P.x * cs.x - P.z * cs.y, P.x * cs.y + P.z * cs.x) / R0;
        let n = ffbm3(vec3<f32>(q.x * 1.7, yy * 0.05, q.y * 1.7));
        let n2 = fvnoise3(vec3<f32>(q.x * 4.6 + n * 1.5, yy * 0.17, q.y * 4.6));
        let lead = spd * exp(-max(topv - y, 0.0) / lead_l);
        let foot = 1.0 + 0.7 * exp(-max(y, 0.0) / 7.0);
        let bill = mix(1.0, 0.75 + 0.5 * h, fount);
        let R = R0 * foot * bill * (1.0 + 0.12 * lead);
        let rr = rp / R;
        let ke = cl * (1.0 - fount);
        let lick = (n - 0.5) * R0 * mix(mix(0.6, 2.2, fount), 1.2, ke);
        let endf = 1.0 - smoothstep(topv - R0 * mix(0.5, 0.9, ke), topv + R0 * mix(mix(0.3, 1.0, fount), 0.1, ke), y + lick);
        let solid = smoothstep(0.62, 0.3, rr);
        var dens = saturate((1.0 - rr) * 1.8 + (n - 0.5) * mix(2.1, 0.8, solid) + (n2 - 0.5) * turb * mix(1.0, 0.35, solid) + 1.2 * solid) * endf * smoothstep(-2.0, 1.5, y) * bound * cin;
        if (ea < 1.0) {
            dens = dens * smoothstep(go.x + 2.0, go.x - 6.0, y);
        }
        let vein = smoothstep(0.42, 0.26, n2) * smoothstep(0.45, 0.8, rr);
        let pile = (dvn + 0.9 * dsc) * exp(-dtop / 24.0);
        var heat = saturate(1.55 - rr * 1.3 + (n - 0.5) * 1.0 + (n2 - 0.5) * 0.4 - 0.45 * h * fount + 0.3 * gather + 0.18 * pull + 0.15 * drv - 0.08 * dvn + 0.45 * lead + 0.4 * pile - 0.65 * vein);
        if (stn > 0.0) {
            let sw = stn * exp(-pow(rp / (6.0 + 8.0 * stn), 2.0) - pow(max(y, 0.0) / (3.0 + 12.0 * stn), 2.0)) * (0.6 + 0.8 * n2) * bound;
            acc = vec4<f32>(acc.rgb + acc.a * mix(CVG_ORANGE, CVG_MOLTEN, stn) * sw * 0.08 * min(dt, 8.0), acc.a);
        }
        var under = 0.0;
        if (glife + hlife > 0.0) {
            let rs = R0 * (0.75 + 0.6 * saturate(y / max(go.x, 1.0))) * (1.0 + 0.3 * ea);
            let ls = (n - 0.5) * R0 * 1.4;
            let gs = saturate((1.0 - rp / rs) * 1.7 + (n - 0.5) * 1.6 + (n2 - 0.5) * 0.8) * smoothstep(go.x + 3.0, go.x - 8.0, y + ls) * glife * smoothstep(-2.0, 1.0, y);
            var gh = 0.0;
            var gd = gs;
            let yc = go.z - 0.55 * go.w;
            let cy = y - yc;
            if (hlife > 0.0 && abs(cy) < 1.4 * go.w && rp < 1.35 * go.w) {
                let cx = rp - 0.5 * go.w;
                let rx = cx * rcs.x + cy * rcs.y;
                let ry = -cx * rcs.y + cy * rcs.x;
                let dir = P.xz / max(rp, 1.0e-3);
                let Q = vec3<f32>(dir.x * (rx + 0.5 * go.w), ry - ea * 4.0, dir.y * (rx + 0.5 * go.w));
                let nh = ffbm3(Q * 0.075 + vec3<f32>(3.1, 0.0, 1.7));
                let hd = length(vec2<f32>(rp * 0.85, cy * 1.05)) / go.w;
                let dh = saturate((1.0 - hd) * 2.2 + (nh - 0.5) * 2.6) * hlife * mix(1.0, 0.3, smoothstep(1.2, 4.5, ea)) * bound;
                let hh = 0.95 * exp(-ea / 0.45) * saturate(1.3 - hd + (nh - 0.5));
                gh = select(gh, hh, dh > gd);
                gd = max(gd, dh);
            }
            let sh = saturate(1.45 - rp / rs * 1.1 + (n - 0.5) * 0.9) * smoothstep(go.y + 6.0, go.y - 10.0, y) * (0.6 + 0.4 * exp(-ea / 1.2));
            gh = select(gh, sh, gs >= gd);
            under = gd * (0.3 + 1.6 * bst) * exp(-max(y - go.y, 0.0) / 24.0) * (1.0 - smoothstep(0.3, 0.6, gh));
            heat = (heat * dens + gh * gd) / max(dens + gd, 1.0e-4);
            dens = max(dens, gd);
        }
        if (dens <= 0.002) {
            continue;
        }
        var ce = mix(soot, CVG_DEEP, smoothstep(0.08, 0.3, heat));
        ce = mix(ce, CVG_ORANGE, smoothstep(0.3, 0.58, heat));
        ce = mix(ce, CVG_MOLTEN, smoothstep(0.62, 0.9, heat));
        ce = mix(ce, CVG_HOTCORE, smoothstep(0.9, 1.0, heat) * smoothstep(0.42, 0.15, rr) * (1.0 - 0.6 * fount * h));
        ce = ce * mix(1.0, bright, smoothstep(0.1, 0.4, heat)) + CVG_EMBER * under * 0.5 * cvg_k_glow();
        let a = 1.0 - exp(-dens * mix(0.55, 0.36, heat) * dt);
        acc = vec4<f32>(acc.rgb + acc.a * ce * a, acc.a * (1.0 - a));
    }
    return acc;
}
const CVG_EJ_REACH: f32 = 80.0;
const CVG_EJ_TAU: f32 = 0.8;
const CVG_JET_REACH: f32 = 130.0;
const CVG_JET_TAU: f32 = 0.9;
const CVG_SPRAY_RB: f32 = 88.0;
const CVG_COL_V: f32 = 150.0;
const CVG_TONGUE: f32 = 20.0;
const CVG_BLADE: f32 = 24.0;
fn cvg_ej_age(r: f32) -> f32 {
    return -CVG_EJ_TAU * log(1.0 - min(r / CVG_EJ_REACH, 0.985));
}
fn cvg_feed(tr: f32) -> vec2<f32> {
    let s = tr - CV_MEET;
    if (s <= 0.0) {
        return vec2<f32>(0.0);
    }
    var p = 0.0;
    var k = 0.0;
    for (var i = 0; i < 6; i = i + 1) {
        let u = tr - cv_surge(i);
        if (u > 0.0 && u < 2.5) {
            let q = cv_surge_amp(i) / 40.0 * cv_push(u, cv_surge_atk(i));
            p = p + q;
            k = k + cv_surge_sign(i) * q;
        }
    }
    let on = smoothstep(0.0, 0.3, s) * (1.0 - smoothstep(CV_HIT - 0.45, CV_HIT - 0.05, tr));
    let ud = saturate((tr - CV_DRAW) / (CV_HIT - CV_DRAW));
    let dr = ud * ud;
    let wan = 0.1 * sin(1.37 * tr + 0.4) + 0.07 * sin(2.83 * tr + 2.1);
    let f = on * (0.62 + wan + 0.6 * min(p, 1.2) + 0.55 * dr) + 1.7 * exp(-s / 0.28) * smoothstep(0.0, 0.015, s);
    return vec2<f32>(f, clamp(k - 0.9 * dr, -1.0, 1.0) * on);
}
fn cvg_knot_r(t: f32) -> f32 {
    let s = cv_since_meet(t);
    if (s <= 0.0) {
        return 0.5;
    }
    return max(17.0 * (1.0 - 0.3 * cvg_pull(t)) * (1.0 - exp(-s / 0.05)) * (1.0 - 0.94 * cvg_collapse(t)), 0.5);
}
fn cvg_wk(t: f32) -> f32 {
    return clamp(cvg_force(t).w - 0.9 * cvg_descent(t), -1.0, 1.0);
}
const CVG_KGOLD: vec3<f32> = vec3<f32>(1.0, 0.9, 0.72);
const CVG_KFIRE: vec3<f32> = vec3<f32>(1.05, 0.19, 0.02);
fn cvg_overlap(v: CvView, M: vec3<f32>, Ro: f32, fnow: f32, pull: f32) -> vec4<f32> {
    let t = v.t;
    let Lu = CVG_TONGUE;
    let Ld = CVG_BLADE;
    let span = cvg_cyl(v.rd, M, 1.6 * Ro, -(Ld + 16.0), Lu + 16.0, v.len);
    var acc = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    if (span.x >= span.y) {
        return acc;
    }
    let N = 7 + i32(frame.resolution.x < 0.0);
    let dt = (span.y - span.x) / f32(N);
    let j = ign(floor(v_uv * frame.resolution.xy * 0.5) + vec2<f32>(fract(t * 3.0) * 17.0, 5.0));
    let flf = 0.08 * cvg_flow(t);
    let fll = 2.4 * t + cvg_pushed(t, -0.6, 2.0) + 3.0 * pull;
    for (var i = 0; i < N; i = i + 1) {
        let tt = span.x + (f32(i) + j) * dt;
        let p = v.rd * tt - M;
        let r = length(p.xz);
        let rr = r / Ro;
        if (rr > 1.3) {
            continue;
        }
        let nA = fvnoise3(vec3<f32>(p.x * 0.1, p.y * 0.06 - flf, p.z * 0.1));
        let nB = fvnoise3(vec3<f32>(p.x * 0.21 + 5.3, p.y * 0.13 - 1.7 * flf, p.z * 0.21 + 7.1));
        let nf = 0.62 * nA + 0.38 * nB;
        let n2 = fvnoise3(vec3<f32>(p.x * 0.22, p.y * 0.035 + fll, p.z * 0.22));
        let fe = cvg_feed(t - abs(p.y) / CVG_COL_V);
        let lf = max(-fe.y, 0.0);
        let ll = max(fe.y, 0.0);
        let topF = Lu * (1.9 * nf - 0.45);
        var fF = smoothstep(topF + 2.0, topF - 5.0, p.y) * smoothstep(-(Ld + 16.0), -6.0, p.y) * smoothstep(1.25, 0.45 + 0.25 * nf, rr);
        fF = fF * saturate(1.0 - lf * 1.6 * smoothstep(0.55, 0.3, nf) - 0.3 * lf);
        let botL = -Ld * (1.9 * n2 - 0.45);
        var fL = smoothstep(botL - 2.0, botL + 5.0, p.y) * smoothstep(Lu + 16.0, 5.0, p.y) * smoothstep(1.1, 0.3 + 0.3 * n2, rr);
        fL = fL * saturate(1.0 - ll * 1.6 * smoothstep(0.55, 0.3, n2) - 0.3 * ll);
        let dens = fF * 1.9 + fL * 1.4;
        if (dens <= 0.003) {
            continue;
        }
        let fr = mix(CVG_DEEP * 0.6, mix(CVG_KFIRE, CVG_MOLTEN * 0.75, smoothstep(0.55, 0.8, nf)), smoothstep(0.32, 0.55, nf)) * (1.0 + 0.5 * ll);
        let lt = mix(CVG_SKYB * 0.5, mix(CVG_KGOLD * 0.85, CVG_PEARL * 0.95, smoothstep(0.6, 0.85, n2)), smoothstep(0.2, 0.5, n2)) * 0.8 * (1.0 + 0.5 * lf);
        var ce = (fr * fF * 1.9 + lt * fL * 1.4) / dens;
        let hot = saturate(fF * fL * 2.2) * (0.45 + 0.3 * fe.x + 0.5 * pull);
        ce = (ce + mix(CVG_MOLTEN * 0.6, CVG_KGOLD * 0.8, 0.5 + 0.4 * (n2 - nf)) * hot) * (0.7 + 0.35 * fe.x);
        let a = 1.0 - exp(-dens * 0.13 * dt);
        acc = vec4<f32>(acc.rgb + acc.a * ce * a, acc.a * (1.0 - a));
    }
    return acc;
}
var<private> cvg_spray_back: vec4<f32>;
fn cvg_layer(y: f32, hy: f32, w: f32) -> f32 {
    let k = 1.2 / w;
    return 0.886 * w * (tanh(k * (y + hy)) - tanh(k * (y - hy))) / (2.0 * hy);
}
fn cvg_spray_soft(v: CvView, M: vec3<f32>, Ro: f32, tc: f32) -> vec4<f32> {
    let t = v.t;
    let H = 20.0;
    let span = cvg_cyl(v.rd, M, CVG_SPRAY_RB, -H, H, v.len);
    var acc = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var bk = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    cvg_spray_back = bk;
    if (span.x >= span.y) {
        return acc;
    }
    let N = 7 + i32(frame.resolution.x < 0.0);
    let dt = (span.y - span.x) / f32(N);
    let j = ign(floor(v_uv * frame.resolution.xy * 0.5) + vec2<f32>(5.0, fract(t * 3.0) * 23.0));
    let hy = max(0.5 * dt * abs(v.rd.y), 1.0e-3);
    for (var i = 0; i < N; i = i + 1) {
        let tt = span.x + (f32(i) + j) * dt;
        let p = v.rd * tt - M;
        let r = length(p.xz);
        let d = p.xz / max(r, 1.0e-3);
        let a = cvg_ej_age(r);
        let tr = t - a;
        let fd = cvg_feed(tr);
        let aj = -CVG_JET_TAU * log(1.0 - min(r / CVG_JET_REACH, 0.985));
        let trj = t - aj;
        let sl = floor(trj / 1.2);
        var jet = 0.0;
        let hj = fh21(vec2<f32>(sl, 41.0));
        if (hj < 0.65) {
            let t0 = (sl + 0.1 + 0.5 * fh21(vec2<f32>(sl, 43.0))) * 1.2;
            let du = 0.22 + 0.3 * fh21(vec2<f32>(sl, 47.0));
            let ang = TAU * fh21(vec2<f32>(sl, 53.0));
            let wj = smoothstep(t0, t0 + 0.05, trj) * (1.0 - smoothstep(t0 + du - 0.08, t0 + du, trj));
            jet = wj * exp(-(1.0 - dot(d, vec2<f32>(cos(ang), sin(ang)))) / 0.0035) * (1.0 - smoothstep(0.45, 0.85, aj)) * min(cvg_feed(trj).x, 1.0);
        }
        if (fd.x <= 0.002 && jet <= 0.002) {
            continue;
        }
        let wn = fvnoise(d * 2.3 + vec2<f32>(tr * 1.1 + 7.0, -tr * 0.9));
        let th = 1.8 + 0.1 * r;
        let dy = p.y - (wn - 0.5) * th * 1.3;
        let wa = 0.9 * (wn - 0.5);
        let dw = d * cos(wa) + vec2<f32>(-d.y, d.x) * sin(wa);
        let g = fvnoise(d * 0.75 + vec2<f32>(tr * 0.6 + 11.0, tr * 0.45));
        let gust = 0.2 + 2.1 * smoothstep(0.3, 0.85, g);
        let thr = fvnoise3(vec3<f32>(dw * 22.0, tr * 1.6));
        let tear = fvnoise3(vec3<f32>(dw * 4.5 + vec2<f32>(31.0, 7.0), tr * 3.2));
        let brk = 0.3 + 0.25 * smoothstep(0.2, 1.15, a);
        let tr_k = saturate((tear - brk) * 2.6);
        let stF = smoothstep(0.42, 0.75, thr);
        let stL = smoothstep(0.58, 0.25, thr);
        let lift = 4.0 * a * a;
        let w = 0.75 * th;
        let yF = dy + 0.45 * th - lift;
        let yL = dy - 0.45 * th + lift;
        let oF = cvg_layer(yF, hy, w);
        let oL = cvg_layer(yL, hy, w);
        let oJ = cvg_layer(dy, hy, w);
        let amt = 2.4 * (0.55 + 0.45 * min(fd.x, 1.8)) * gust * tr_k * (1.0 - smoothstep(0.65, 1.2, a)) * smoothstep(0.3 * Ro, 1.1 * Ro, r);
        let dF = amt * oF * stF * (1.0 + 0.6 * max(fd.y, 0.0) - 0.3 * max(-fd.y, 0.0));
        let dL = amt * oL * stL * (1.0 + 0.6 * max(-fd.y, 0.0) - 0.3 * max(fd.y, 0.0));
        let dJ = jet * oJ * (0.4 + 0.8 * tear) * 1.6;
        let dens = dF + dL + dJ;
        if (dens <= 0.003) {
            continue;
        }
        let hc = 1.0 + 0.3 * exp(-r / (0.7 * Ro));
        let cF = mix(CVG_KFIRE, CVG_MOLTEN * 0.8, tear) * hc * 1.3;
        let cL = mix(CVG_KGOLD, CVG_PEARL, tear) * hc * 1.15;
        let cJ = select(cL, cF, fh21(vec2<f32>(sl, 59.0)) < 0.5) * 1.3;
        let ce = (cF * dF + cL * dL + cJ * dJ) / dens * (0.35 + 0.65 * fd.x + 0.5 * jet) * (0.5 + 0.5 * exp(-a / 0.8));
        let em = 1.0 - exp(-dens * 0.3 * dt);
        let al = 1.0 - exp(-dens * 0.1 * dt);
        if (tt < tc) {
            acc = vec4<f32>(acc.rgb + acc.a * ce * em, acc.a * (1.0 - al));
        } else {
            bk = vec4<f32>(bk.rgb + bk.a * ce * em, bk.a * (1.0 - al));
        }
    }
    cvg_spray_back = bk;
    return acc;
}
fn cvg_knot(v: CvView) -> vec4<f32> {
    let t = v.t;
    let s = cv_since_meet(t);
    let on = smoothstep(0.0, 0.04, s) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.12));
    if (on <= 0.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let pull = cvg_pull(t);
    let M = v.C + vec3<f32>(0.0, cv_meet_y(t), 0.0);
    let Ro = 1.45 * CV_BEAM_R * (1.0 - 0.25 * pull);
    let fnow = cvg_feed(t).x;
    let bright = (0.9 + 0.7 * pull) * on * cvg_k_glow();
    let o = cvg_overlap(v, M, Ro, fnow, pull);
    let f = cvg_spray_soft(v, M, Ro, cv_pt(v.rd, M).y);
    let b = cvg_spray_back;
    let out = cvg_over(f, cvg_over(o, b));
    return vec4<f32>(out.rgb * bright, out.a);
}
fn cvg_seam_dir() -> vec2<f32> {
    let s = cv_seam();
    return vec2<f32>(cos(s), sin(s));
}
fn cvg_seam_n() -> vec2<f32> {
    let s = cv_seam();
    return vec2<f32>(-sin(s), cos(s));
}
fn cvg_collapse(t: f32) -> f32 {
    if (t >= CV_HIT) {
        return 0.0;
    }
    let u = saturate((t - (CV_HIT - 0.34)) / 0.33);
    return u * u * (3.0 - 2.0 * u);
}
fn cvg_front(a: f32) -> f32 {
    let x = CV_V * max(a, 0.0);
    if (x < 230.0) {
        return x;
    }
    return 230.0 + 70.0 * (1.0 - exp(-(x - 230.0) / 70.0));
}
fn cvg_spring(a: f32, tau: f32, w: f32) -> f32 {
    if (a <= 0.0) {
        return 0.0;
    }
    return 1.0 - exp(-a / tau) * cos(w * a);
}
const CVG_SHEET_L: f32 = 250.0;
fn cvg_tear(a: f32) -> f32 {
    return smoothstep(1.4, 5.2, a);
}
fn cvg_sheet(a: f32) -> vec4<f32> {
    if (a <= 0.0) {
        return vec4<f32>(0.0);
    }
    let t = CV_HIT + a;
    let race = 1.0 - exp(-a / 0.14);
    let curt = cvg_tear(a);
    let close = 1.0 - cv_beat(t, CV_CLOSE, CV_END);
    let L = mix(CVG_SHEET_L * race, cv_rift_size(t).x * 1.6 + 30.0 * close, curt * curt);
    let top = CV_RIFT_Y * (1.0 - exp(-a / 0.06));
    let I = smoothstep(0.0, 0.02, a) * (1.0 + 0.8 * exp(-a / 0.15)) * (1.0 - 0.12 * smoothstep(0.2, 1.4, a)) * mix(1.0, 0.16, curt) * (1.0 - 0.5 * smoothstep(5.0, 9.0, a)) * close;
    let w = 3.0 + 7.0 * smoothstep(0.0, 0.3, a) * (1.0 - curt);
    return vec4<f32>(L, top, I, w);
}
fn cvg_sheet_light(P: vec3<f32>, sh: vec4<f32>) -> f32 {
    if (sh.z <= 0.0) {
        return 0.0;
    }
    let sd = abs(dot(P.xz, cvg_seam_n()));
    let u = abs(dot(P.xz, cvg_seam_dir())) / max(sh.x, 1.0);
    return sh.z * (1.0 - smoothstep(0.75, 1.3, u)) * (1.0 - smoothstep(0.8 * sh.y, sh.y + 30.0, P.y)) / (1.0 + pow(sd / (30.0 + 0.15 * length(P.xz)), 2.0));
}
fn cvg_sunder(v: CvView) -> vec4<f32> {
    let a = cv_since_hit(v.t);
    if (a <= 0.0 || a > 26.0) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let kb = cvg_k_burst();
    let Rf = cvg_front(a);
    let Rb = min(Rf + 50.0, 320.0);
    let up = smoothstep(0.8, 3.0, a) * (1.0 - smoothstep(15.0, 20.0, a));
    let Hb = max(mix(135.0 * kb, CV_RIFT_Y + 12.0, up), (kb * min(25.0 + 15.0 * max(a - 1.2, 0.0), 165.0) + 10.0) * step(1.2, a) * step(a, 25.0));
    let span = cvg_cyl(v.rd, v.C, Rb, -3.0, Hb, v.len);
    if (span.x >= span.y) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let Ls = span.y - span.x;
    let N = 62 + i32(frame.resolution.x < 0.0);
    let dB = clamp(Ls / 20.0, 5.0, 30.0);
    let dIn = clamp(Ls / 54.0, 3.5, 7.5);
    let Nn = cvg_seam_n();
    let sh = cvg_sheet(a);
    let t = v.t;
    let wall_n = 1.0 - smoothstep(3.0, 8.5, a);
    let wall_a = 1.0 - smoothstep(2.5, 7.5, a);
    let pall = smoothstep(0.1, 1.0, a) * (1.0 - smoothstep(9.0, 24.0, a));
    let mist = smoothstep(0.15, 1.2, a) * (1.0 - smoothstep(10.0, 21.0, a));
    let plume = smoothstep(1.2, 4.0, a) * (1.0 - smoothstep(15.0, 25.0, a));
    let Hn = max(88.0 * kb * cvg_spring(a, 0.22, 3.6) * (1.0 - 0.3 * smoothstep(1.0, 7.0, a)), 1.0);
    let Ha = max(78.0 * kb * cvg_spring(a, 0.16, 5.5) + 9.0 * a, 1.0);
    let Hp = kb * mix(80.0, 34.0, smoothstep(1.0, 14.0, a));
    let thin = mix(1.0, 0.45, smoothstep(2.5, 14.0, a));
    let ys = CV_RIFT_Y * smoothstep(0.6, 4.5, a);
    let close = 1.0 - cv_beat(t, CV_CLOSE, CV_END);
    let conv = smoothstep(2.0, 12.0, a);
    let hot = exp(-a / 2.2);
    let warm = exp(-a / 5.0);
    let young = exp(-a / 1.4);
    let sun = normalize(frame.sun.xyz);
    let sunh = max(sun.y, 0.0);
    let dim = mix(1.0, 0.4, cv_dusk(t));
    let wind = vec2<f32>(3.2, 1.3) * a;
    let rp = min(0.97 * Rf, 290.0);
    let Hc = kb * min(25.0 + 15.0 * max(a - 1.2, 0.0), 165.0);
    let Cc = Nn * 0.74 * CVG_CRATER_R;
    let an = dot(v.rd.xz, Nn);
    var tcs = 1.0e9;
    if (abs(an) > 1.0e-4) {
        let tc = dot(v.C.xz, Nn) / an;
        if (tc > 0.0) {
            tcs = tc;
        }
    }
    let Pc = v.rd * min(tcs, 1.0e5) - v.C;
    let uc = abs(dot(Pc.xz, cvg_seam_dir())) / max(sh.x, 1.0);
    let past = min(sh.z * 1.2, 0.92) * (1.0 - 0.6 * cvg_tear(a)) * (1.0 - smoothstep(0.7, 1.0, uc)) * (1.0 - smoothstep(0.5 * sh.y, 0.9 * sh.y, Pc.y)) * step(0.0, Pc.y);
    var acc = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var tt = span.x + 0.5 * dB;
    var cap = dB;
    var last = dB;
    var backs = 0;
    for (var i = 0; i < N; i = i + 1) {
        if (acc.a < 0.02 || tt >= span.y) {
            break;
        }
        let P = v.rd * tt - v.C;
        let y = P.y;
        let r = length(P.xz);
        let sd = dot(P.xz, Nn);
        let side = smoothstep(-10.0, 10.0, sd);
        let bound = 1.0 - smoothstep(Rb - 50.0, Rb - 6.0, r);
        let xn = r - 0.96 * Rf;
        let en_s = wall_n * smoothstep(12.0, -10.0, xn) * exp(min(xn, 0.0) / (25.0 + 15.0 * min(a, 2.0))) * (1.0 - smoothstep(Hn * 0.75, Hn * 1.35 + 6.0, y));
        let clr = smoothstep(4.0, 34.0, abs(sd) - 0.45 * max(y, 0.0));
        let en_p = pall * (1.0 - smoothstep(rp - 30.0, rp + 6.0, r)) * (1.0 - smoothstep(Hp * 0.4, Hp, y)) * mix(1.0, 0.6, saturate(r / max(rp, 1.0))) * clr;
        let pq = P.xz - Cc - Nn * 0.17 * max(y, 0.0) * smoothstep(30.0, 140.0, y);
        let rc0 = 0.5 * CVG_CRATER_R * (1.0 + 0.25 * saturate(y / max(Hc, 1.0)) + 0.35 * exp(-max(y, 0.0) / 14.0));
        let pr = length(pq) / rc0;
        let en_c = plume * (1.0 - smoothstep(0.8, 1.15, pr)) * (1.0 - smoothstep(Hc * 0.45, Hc + 12.0, y)) * smoothstep(-6.0, 4.0, y);
        let en_n = side * max(max(en_s, en_p), en_c);
        let xa = r - Rf;
        let en_as = wall_a * smoothstep(12.0, -10.0, xa) * exp(min(xa, 0.0) / (25.0 + 15.0 * min(a, 2.0))) * (1.0 - smoothstep(Ha * 0.75, Ha * 1.35 + 8.0, y));
        let hy = saturate(y / CV_RIFT_Y);
        let rc = mix(min(Rf, 240.0), CV_RIFT_R * mix(0.95, 0.35, conv) * close + 14.0, pow(hy, 0.6));
        let low = (1.0 - smoothstep(22.0, 48.0, y)) * (1.0 - smoothstep(3.5, 12.0, a));
        let strm = smoothstep(4.0, 24.0, y) * (1.0 - smoothstep(ys - 60.0, ys, y)) * (1.0 - smoothstep(CV_RIFT_Y - 25.0, CV_RIFT_Y + 4.0, y));
        let en_am = mist * (1.0 - smoothstep(rc - 40.0, rc, r)) * max(low, strm) * clr;
        let en_a = (1.0 - side) * max(en_as, en_am);
        if ((en_n + en_a) * bound <= 0.003) {
            last = max(min(dB, cap), (span.y - tt) / f32(N - i));
            tt = tt + last;
            cap = min(cap * 1.7, dB);
            continue;
        }
        let dir = P.xz / max(r, 1.0);
        let cx = xn + 0.35 * Hn;
        let cy = y - 0.42 * Hn;
        let th = 1.6 * (1.0 - exp(-1.2 * a)) * exp(-(cx * cx + cy * cy) / (Hn * Hn * 1.4));
        let cs = vec2<f32>(cos(th), sin(th));
        let rx = cx * cs.x + cy * cs.y;
        let ry = -cx * cs.y + cy * cs.x;
        let Qf = vec3<f32>(P.x - dir.x * (0.8 * Rf + rx - cx) - wind.x * pall, y + (ry - cy) + 0.9 * a, P.z - dir.y * (0.8 * Rf + rx - cx) - wind.y * pall);
        let wc = smoothstep(0.0, 0.25, en_c);
        let Qn = mix(Qf, vec3<f32>(P.x - 1.5 * a, y - 7.0 * a, P.z + 40.0), wc);
        let pin = 1.0 + 1.3 * conv * smoothstep(30.0, CV_RIFT_Y, y);
        let Qa = vec3<f32>(P.x * pin - dir.x * 0.9 * Rf, y - 18.0 * a, P.z * pin - dir.y * 0.9 * Rf);
        let Q = mix(Qa, Qn, side);
        let fq = mix(0.034, mix(0.03, 0.038, wc), side);
        let p1 = Q * fq + vec3<f32>(0.0, -mix(0.1, 0.05, side) * a, 0.0);
        let o1 = fvnoise3(p1);
        let ds = min(last, dIn);
        let lod1 = saturate(2.2 - ds * fq * 2.07 * 2.2);
        let n1 = 0.62 * o1 + 0.38 * mix(0.5, fvnoise3(p1 * 2.07 + vec3<f32>(5.1, 1.3, 7.7)), lod1);
        let lod = saturate(2.2 - ds * fq * 3.1 * 2.2);
        let n2 = mix(0.5, fvnoise3(Q * (fq * 3.1) + vec3<f32>(n1 * 1.7, -mix(0.45, 0.2, side) * a, 0.6 * n1)), lod);
        let o1u = fvnoise3(p1 + vec3<f32>(0.2, 0.42, -0.1));
        let n = 0.7 * n1 + 0.3 * n2;
        let bite = 0.3 * (1.0 - n2);
        let braw = fvnoise3(Q * 0.012 + vec3<f32>(0.0, -0.03 * a, 0.02 * a));
        let bank = smoothstep(0.45, 0.66, braw + 0.25 * (n1 - 0.5));
        var dn = en_s * side * saturate((n1 - 0.15 - 0.34 * saturate(y / Hn) - bite) * 3.0 + 0.3 * exp(-max(y, 0.0) / 14.0));
        dn = max(dn, en_p * side * (0.02 + 0.98 * bank) * saturate((n1 - 0.21 - bite) * 3.0) * 0.55 * thin);
        dn = max(dn, en_c * side * saturate((n1 + 0.62 - 0.85 * pr - 0.45 * saturate(y / max(Hc, 1.0)) - bite) * 3.0) * 0.75);
        var da = en_as * saturate((n1 - 0.26 - 0.25 * saturate(y / Ha) - 0.6 * bite) * 2.4);
        if (en_am * (1.0 - side) > 0.0) {
            let tw = 0.0042 * y * (0.4 + conv) + 0.05 * a;
            let cw = vec2<f32>(cos(tw), sin(tw));
            let qx = Qa.x * cw.x - Qa.z * cw.y;
            let qz = Qa.x * cw.y + Qa.z * cw.x;
            let sn = fvnoise3(vec3<f32>(qx * 0.026, Qa.y * 0.011 - 0.1 * a, qz * 0.026) + vec3<f32>(n1 * 1.4, 0.0, n2 * 0.9));
            let st = smoothstep(0.42, 0.85, sn) * (0.55 + 0.45 * n2) * strm + low * (0.1 + 0.9 * bank) * saturate((n1 - 0.36 - 0.6 * bite) * 2.6);
            da = max(da, en_am * st * 0.6);
        }
        let near = smoothstep(0.5, 9.0, tt);
        let sig = (dn * 0.32 + da * 0.085 * (1.0 - side)) * bound * near * (1.0 - past * smoothstep(tcs - 6.0, tcs + 6.0, tt));
        let want = max(clamp(0.55 / max(sig, 1.0e-4), max(1.5, 0.006 * tt), min(dIn, cap)), (span.y - tt) / f32(N - i));
        if (backs < 3 && i > 0 && last > 1.8 * want && sig * last > 0.6) {
            backs = backs + 1;
            tt = tt - last + want;
            last = want;
            cap = want;
            continue;
        }
        let dt = want;
        last = dt;
        tt = tt + dt;
        cap = min(cap * 1.7, dB);
        let gf = en_s * side * hot * exp(-max(y, 0.0) / (0.35 * Hn + 5.0)) * (1.0 - saturate(dn * 2.5)) * smoothstep(0.4, 0.75, n2) * smoothstep(6.0, 40.0, tt) * bound;
        acc = vec4<f32>(acc.rgb + acc.a * mix(CVG_ORANGE, CVG_MOLTEN, smoothstep(0.6, 0.9, n2)) * gf * 0.03 * min(dt, 12.0), acc.a);
        if (sig <= 0.0004) {
            continue;
        }
        let under_m = saturate((o1u - o1) * 6.0 + 0.25);
        let lit = (0.2 + 0.85 * sunh * saturate(0.25 + y / mix(Ha * 1.3 + 40.0, Hn * 1.3 + 20.0, side) + (n1 - 0.5) * 1.3)) * v.day * dim * (1.0 - mix(0.4, 0.75, side) * under_m) + 0.02;
        let sl = cvg_sheet_light(P, sh) * (1.25 - 0.6 * n) * (1.0 - 0.65 * under_m * side);
        let heat = hot * smoothstep(0.42, 0.85, n2) * exp(-max(y, 0.0) / (0.45 * Hn + 6.0)) * smoothstep(-60.0, 0.0, xn) * smoothstep(6.0, 40.0, tt) * en_s + 0.5 * warm * smoothstep(0.55, 0.9, n2) * exp(-max(y, 0.0) / 18.0) * max(en_p, en_c);
        let ash = vec3<f32>(0.04, 0.02, 0.015) * (0.6 + 0.7 * n1);
        let fire = mix(CVG_DEEP, mix(CVG_ORANGE, CVG_MOLTEN, smoothstep(0.5, 1.0, heat)), smoothstep(0.05, 0.4, heat));
        let deep = saturate((1.0 - under_m) * 0.6 + 0.4 * n2);
        let pocket = 0.06 + 0.94 * smoothstep(0.55, 0.8, n);
        let inner = mix(CVG_BLOOD, CVG_ORANGE, deep * deep * pocket) * pocket * (0.3 * warm * exp(-max(y, 0.0) / (0.25 * max(Hn, Hp) + 8.0)) * max(en_s, en_p) + 0.7 * exp(-max(y, 0.0) / 45.0) * en_c * exp(-max(a - 3.0, 0.0) / 14.0) * (0.35 + 0.65 * deep));
        let under = CVG_EMBER * (0.2 * hot * exp(-max(y, 0.0) / (0.25 * Hn + 6.0)) * smoothstep(6.0, 40.0, tt) + 0.07 * warm * exp(-max(y, 0.0) / 12.0));
        let cn = ash * lit + fire * heat * 3.0 + inner * smoothstep(4.0, 30.0, tt) + under + (ash * 3.0 + CVG_EMBER * 0.07) * sl;
        let gold = mix(vec3<f32>(1.0, 0.86, 0.62), CVG_PEARL, n2);
        let cool = vec3<f32>(0.42, 0.58, 0.95);
        let gc = mix(gold, CVG_WHITE, 0.85 * exp(-a / 0.35));
        let glow = 0.05 + 0.8 * young * smoothstep(0.4, 0.8, n) * smoothstep(4.0, 30.0, tt) + 0.5 * mist * (0.4 + 0.6 * n2) + 0.6 * smoothstep(110.0, CV_RIFT_Y, y) * close * mist;
        let ca = mix(gc, cool, 0.6 * under_m) * lit * 0.4 + gc * glow * (1.0 - 0.45 * under_m) + mix(CVG_GOLD, CVG_WHITE, 0.3) * sl * 0.5;
        let ce = mix(ca, cn, side);
        let al = 1.0 - exp(-sig * dt);
        acc = vec4<f32>(acc.rgb + acc.a * al * ce, acc.a * (1.0 - al));
    }
    return acc;
}
fn cv_ground_soft(v: CvView) -> vec4<f32> {
    let t = v.t;
    var out = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    if (t < CV_HIT + 0.7) {
        let col = cvg_column(v);
        let sm = cvg_smoke(v, cvg_col_t);
        let fl = cv_cracks_soft(v);
        let on = cvg_col_on(t);
        var halo = vec3<f32>(0.0);
        if (on > 0.0) {
            let s = cv_vseg(v.rd, v.C, 0.0, cv_red_top(t));
            let w = 18.0 + 0.02 * s.y;
            halo = mix(CVG_EMBER, CVG_FLAME, 0.45) * 0.6 * w / (s.x + w) * on * (1.0 + 0.6 * max(cvg_kick(t), 0.0) + 1.5 * cvg_pull(t)) * cv_vis(v, s.y) * cvg_k_glow() * smoothstep(90.0, 330.0, s.y);
        }
        out = cvg_over(sm, cvg_over(col, cvg_over(vec4<f32>(halo, 1.0), cvg_back)));
        out = cvg_over(fl, out);
        out = cvg_over(cvg_knot(v), out);
    }
    if (t > CV_HIT) {
        out = cvg_over(cvg_sunder(v), out);
    }
    return vec4<f32>(out.rgb * v.fade, mix(1.0, out.a, v.fade));
}
fn cvg_sparks(v: CvView, O: vec3<f32>, off: f32, shift: vec3<f32>, scale: f32, rise: f32, cell: f32, fill: f32, rw: f32, seed: f32) -> vec4<f32> {
    let nh = normalize(O.xz + vec2<f32>(1.0e-3, 0.0));
    let n = vec3<f32>(nh.x, 0.0, nh.y);
    let dn = dot(v.rd, n);
    if (dn < 0.08) {
        return vec4<f32>(0.0);
    }
    let Q = O + n * off;
    let th = dot(Q, n) / dn;
    if (th <= 0.5 || th > v.len) {
        return vec4<f32>(0.0);
    }
    let P = v.rd * th - shift;
    let right = vec3<f32>(-nh.y, 0.0, nh.x);
    var g = vec2<f32>(dot(P, right), P.y) / scale;
    let colid = floor(g.x / cell);
    let sp = 0.55 + 0.9 * fh21(vec2<f32>(colid, seed));
    g.y = g.y - rise * sp * v.t / scale + sin(v.t * 1.3 * sp + colid) * cell * 0.07;
    let id = floor(g / cell);
    let h = fh21(id + vec2<f32>(seed * 17.0, seed));
    if (h > fill) {
        return vec4<f32>(0.0);
    }
    let h2 = fh21(id + vec2<f32>(seed * 3.0 + 9.0, 31.0));
    let c = (id + 0.2 + 0.6 * vec2<f32>(h2, fract(h2 * 13.7))) * cell;
    let d = length(g - c) * scale;
    let r = max(rw, cvg_px(th) * 0.9);
    return vec4<f32>(exp(-d * d / (r * r)) * (rw / r), h / max(fill, 1.0e-3), 0.0, th);
}
fn cvg_embers(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let t = v.t;
    var c = col;
    let a = cv_since_hit(t);
    if (a > 0.0 && a < 7.0) {
        let B = v.C + vec3<f32>(0.0, CV_BURST - 4.0 * a * a, 0.0);
        let sc = 1.0 + 26.0 * (1.0 - exp(-a / 0.8));
        for (var i = 0; i < 3; i = i + 1) {
            let fi = f32(i);
            let s = cvg_sparks(v, B, (fi - 1.0) * 9.0 * sc, B, sc, 0.0, 2.6, 0.22, 0.3, 11.0 + fi);
            if (s.x > 0.004) {
                let rr = length(v.rd * s.w - B) / sc;
                let keep = 1.0 - smoothstep(9.0, 12.0, rr);
                let side = cvg_side((v.rd * s.w - v.C).xz, 30.0);
                let tint = mix(mix(CVG_GOLD, CVG_WHITE, 0.4), mix(CVG_EMBER, CVG_CORE, s.y), side);
                c = c + tint * s.x * keep * 6.0 * exp(-a / 2.2) * smoothstep(0.08, 0.3, a) * (1.0 - smoothstep(4.5, 7.0, a));
            }
        }
    }
    let ea = t - CV_RED0;
    if (ea > 0.0 && ea < 4.5) {
        let B = v.C + vec3<f32>(0.0, 8.0 + 62.0 * (1.0 - exp(-ea / 0.45)) - 4.5 * ea * ea, 0.0);
        let sc = 1.0 + 16.0 * (1.0 - exp(-ea / 0.6));
        for (var i = 0; i < 3; i = i + 1) {
            let fi = f32(i);
            let s = cvg_sparks(v, B, (fi - 1.0) * 5.0 * sc, B, sc, 0.0, 2.2, 0.3, 0.28, 61.0 + fi);
            if (s.x > 0.004) {
                let rr = length(v.rd * s.w - B) / sc;
                let keep = 1.0 - smoothstep(3.5, 5.5, rr);
                let cool = smoothstep(0.3, 2.5, ea + 0.8 * s.y);
                let tint = mix(mix(CVG_CORE, CVG_FLAME, cool), CVG_EMBER * 0.35, step(0.7, s.y) * cool);
                c = c + tint * s.x * keep * 7.0 * exp(-ea / 1.6) * smoothstep(0.0, 0.08, ea) * (1.0 - smoothstep(3.2, 4.5, ea)) * v.veil;
            }
        }
    }
    let sm = cv_since_meet(t);
    if (sm > 0.0 && sm < 4.0) {
        let B = v.C + vec3<f32>(0.0, CV_MEET_Y - 5.0 * sm * sm, 0.0);
        let sc = 1.0 + 30.0 * (1.0 - exp(-sm / 0.45));
        for (var i = 0; i < 3; i = i + 1) {
            let fi = f32(i);
            let s = cvg_sparks(v, B, (fi - 1.0) * 7.0 * sc, B, sc, 0.0, 2.2, 0.26, 0.25, 41.0 + fi);
            if (s.x > 0.004) {
                let rr = length(v.rd * s.w - B) / sc;
                let keep = 1.0 - smoothstep(6.0, 9.0, rr);
                let tint = select(mix(CVG_GOLD, CVG_WHITE, 0.35), mix(CVG_EMBER, CVG_CORE, fract(s.y * 7.0)), s.y < 0.5);
                c = c + tint * s.x * keep * 7.0 * exp(-sm / 1.1) * smoothstep(0.0, 0.06, sm) * (1.0 - smoothstep(2.6, 4.0, sm)) * v.veil;
            }
        }
    }
    if (a > 1.5) {
        let on = cv_beat(a, 1.5, 5.0) * (1.0 - cv_beat(a, 12.0, 22.0));
        if (on > 0.0) {
            for (var i = 0; i < 2; i = i + 1) {
                let fi = f32(i);
                let s = cvg_sparks(v, v.C, (fi - 0.5) * 70.0, v.C, 1.0, -3.5 - 2.0 * fi, 4.5, 0.4, 0.28, 21.0 + fi);
                if (s.x > 0.004) {
                    let P = v.rd * s.w - v.C;
                    let r = length(P.xz);
                    let keep = (1.0 - smoothstep(110.0, 170.0, r)) * smoothstep(0.0, 4.0, P.y) * (1.0 - smoothstep(120.0, 170.0, P.y)) * cvg_side(P.xz, 25.0);
                    let glowing = step(0.85, s.y);
                    let ash = CVG_ASH * (0.25 + 0.75 * v.day) * (0.5 + 0.5 * s.y);
                    c = mix(c, ash, saturate(s.x * keep * on * (1.0 - glowing)) * 0.9) + CVG_EMBER * s.x * keep * on * glowing * 2.5;
                }
            }
        }
    }
    if (a > 0.8) {
        let on = cv_beat(a, 0.8, 3.0) * (1.0 - cv_beat(a, 9.0, 15.0));
        if (on > 0.0) {
            for (var i = 0; i < 2; i = i + 1) {
                let fi = f32(i);
                let s = cvg_sparks(v, v.C, (fi - 0.5) * 60.0, v.C, 1.0, 7.0 + 4.0 * fi, 8.0, 0.035, 0.3, 51.0 + fi);
                if (s.x > 0.004) {
                    let P = v.rd * s.w - v.C;
                    let r = length(P.xz);
                    let keep = (1.0 - smoothstep(120.0, 180.0, r)) * smoothstep(2.0, 10.0, P.y) * (1.0 - smoothstep(190.0, 250.0, P.y)) * (1.0 - cvg_side(P.xz, 25.0));
                    c = c + mix(CVG_GOLD, CVG_WHITE, 0.5 * s.y) * s.x * keep * on * 1.4;
                }
            }
        }
    }
    return c;
}
fn cvg_shell(i: i32, t: f32) -> vec4<f32> {
    if (i == 0) {
        let s = cv_since_meet(t);
        if (s <= 0.0 || s > 1.6) {
            return vec4<f32>(0.0);
        }
        let I = smoothstep(0.0, 0.025, s) * exp(-s / 0.55) * (1.0 - smoothstep(0.85, 1.55, s));
        return vec4<f32>(s, CV_MEET_Y, CV_IMPACT_V * s, I);
    }
    let k = i - 1;
    let t0 = cv_surge(k) + cv_surge_atk(k);
    let u = t - t0;
    if (u <= 0.0 || u > 1.3 || t > CV_HIT) {
        return vec4<f32>(0.0);
    }
    let I = 0.42 * cv_surge_amp(k) / 32.0 * smoothstep(0.0, 0.05, u) * exp(-u / 0.45) * (1.0 - smoothstep(0.7, 1.25, u));
    let R = (CV_RING_V * 0.55 * (1.0 - exp(-u / 0.55)) * 1.6 + 30.0 * u) * (1.0 + 0.4 * smoothstep(24.0, 38.0, cv_surge_amp(k)));
    return vec4<f32>(u, cv_meet_y(t0), R, I);
}
fn cvg_shell_tint(i: i32) -> vec3<f32> {
    if (i == 0) {
        return mix(CVG_WHITE, CVG_CORE, 0.3);
    }
    return select(mix(CVG_GOLD, CVG_WHITE, 0.3), mix(CVG_FLAME, CVG_CORE, 0.4), cv_surge_sign(i - 1) > 0.0);
}
fn cvg_shock(v: CvView, col: vec3<f32>, M: vec3<f32>, R: f32, w: f32, I: f32, tint: vec3<f32>, ring: f32, seed: f32) -> vec3<f32> {
    var c = col;
    let p = cv_pt(v.rd, M);
    if (p.x < R + 2.5 * w) {
        let x = p.x;
        let lim = R / sqrt(max(R * R - x * x, 0.0) + 0.9 * w * R) * exp(-pow(max(x - R, 0.0) / w, 2.0));
        let hh = sqrt(max(R * R - x * x, 0.0));
        let tn = p.y - hh;
        let tf = p.y + hh;
        let vn = cv_vis(v, tn) * smoothstep(2.0, 18.0, tn);
        let vf = cv_vis(v, tf) * smoothstep(2.0, 18.0, tf);
        let dn = normalize(v.rd * max(tn, 0.0) - M + vec3<f32>(0.0, 1.0e-3, 0.0));
        let pz = 0.45 + 0.9 * fvnoise(dn.xz * 6.0 + vec2<f32>(dn.y * 4.0 + seed, seed * 1.7));
        let side = cvg_side((v.rd * max(tn, 0.0) - v.C).xz, 25.0);
        let tc = mix(tint, tint * mix(vec3<f32>(1.0, 0.9, 0.7), vec3<f32>(1.0, 0.55, 0.3), side), 0.5);
        let k = I * min(lim, 6.0) * pz * 0.5 * (vn + vf) * v.veil;
        c = c + tc * k * 0.24 + c * k * 0.14;
        let bend = I * smoothstep(0.55, 1.0, x / R) * exp(-pow(max(x - R, 0.0) / w, 2.0)) * vn;
        if (bend > 0.01) {
            let pm = project_rel(M);
            let asp = frame.resolution.x / frame.resolution.y;
            let dir = normalize((v_uv - pm.xy) * vec2<f32>(asp, 1.0) + vec2<f32>(1.0e-5, 0.0));
            let o = dir * bend * 0.02 / vec2<f32>(asp, 1.0);
            let s0 = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, v_uv, 0.0).rgb);
            let s1 = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, v_uv - o, 0.0).rgb);
            c = c + (s1 - s0);
        }
    }
    if (ring > 0.0 && abs(v.rd.y) > 1.0e-4) {
        let tp = M.y / v.rd.y;
        if (tp > 0.0) {
            let Q = v.rd * tp - M;
            let rq = length(Q.xz);
            let wr = 1.5 * w + 2.0;
            let x = rq - R * 1.03;
            if (abs(x) < 3.0 * wr) {
                let torn = 0.35 + 0.9 * fvnoise(vec2<f32>(atan2(Q.z, Q.x) * 9.0 + seed, R * 0.02));
                let k = exp(-x * x / (wr * wr)) * torn * ring * I * cv_vis(v, tp) * smoothstep(2.0, 18.0, tp) * v.veil;
                c = c + tint * k * 0.5 + c * k * 0.2;
            }
        }
    }
    return c;
}
fn cvg_disc(v: CvView, col: vec3<f32>, M: vec3<f32>, sh: vec4<f32>, big: f32, tint: vec3<f32>, up: f32, seed: f32) -> vec3<f32> {
    if (big <= 0.0 || abs(v.rd.y) < 1.0e-4) {
        return col;
    }
    let tp = M.y / v.rd.y;
    if (tp <= 0.0) {
        return col;
    }
    let R = 12.0 + 0.5 * sh.z;
    let rt = max(2.2 + 0.035 * R, cvg_px(tp) * 2.0);
    let Q0 = v.rd * tp - M;
    if (length(Q0.xz) > R * 1.12 + 3.0 * rt / max(abs(v.rd.y), 0.15)) {
        return col;
    }
    let ds = min(1.6 * rt / abs(v.rd.y), 3.0 * rt) * 0.5;
    var e = 0.0;
    var lit = 0.0;
    for (var i = 0; i < 4; i = i + 1) {
        let tk = tp + (f32(i) - 1.5) * ds;
        let Q = v.rd * tk - M;
        let rq = length(Q.xz);
        let ang = atan2(Q.z, Q.x);
        let nz = fvnoise(vec2<f32>(ang * 7.0 + seed, rq * 0.06 - sh.x * 5.0));
        let Re = R * (1.0 + 0.08 * (fvnoise(vec2<f32>(ang * 5.0 + seed, sh.x * 2.0)) - 0.5));
        let rti = rt * (0.7 + 0.6 * nz);
        let d = vec2<f32>(rq - Re, Q.y);
        let dr = length(d);
        let rim = exp(-dr * dr / (rti * rti));
        let sth = rti * 0.45 * pow(saturate(rq / Re), 2.0);
        let fill = exp(-Q.y * Q.y / max(sth * sth, 0.05)) * smoothstep(8.0, 14.0, rq) * (1.0 - smoothstep(-rti, 0.2 * rti, rq - Re)) * (0.25 + 0.7 * nz) * 0.45;
        let nrm = d / max(dr, 1.0e-3);
        let l = saturate(0.5 - 0.45 * nrm.x + 0.45 * up * nrm.y);
        e = e + rim + fill;
        lit = lit + (rim * (0.35 + 0.9 * l) + fill * (0.5 + 0.5 * nz));
    }
    let k = sh.w * big * cv_vis(v, tp) * smoothstep(2.0, 18.0, tp) * v.veil * min(2.0 * ds / max(rt, 1.0e-3), 2.5) * 0.25;
    let sh_c = tint * mix(vec3<f32>(0.75, 0.3, 0.2), vec3<f32>(0.55, 0.68, 1.0), step(0.0, up));
    let cc = mix(sh_c * 0.45, mix(tint, CVG_WHITE, 0.2), saturate(lit / max(e, 1.0e-3)));
    return col + cc * min(e, 4.0) * k * 1.6 - col * min(e * k * 0.25, 0.35);
}
fn cvg_meet(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let t = v.t;
    var c = col;
    let spd = cvg_red_spd(t);
    if (spd > 0.003) {
        let top = cv_red_top(t);
        let H = v.C + vec3<f32>(0.0, top - 2.0, 0.0);
        let p = cv_pt(v.rd, H);
        let w = max(CV_BEAM_R * (0.8 + 0.3 * spd), cvg_px(p.y) * 1.5);
        let g = exp(-p.x * p.x / (w * w)) + 0.15 * w / (p.x + w);
        c = c + mix(CVG_MOLTEN, CVG_WHITE, 0.3) * g * 2.2 * spd * cv_vis(v, p.y) * v.veil * cvg_k_glow();
    }
    let s = cv_since_meet(t);
    let M0 = v.C + vec3<f32>(0.0, CV_MEET_Y, 0.0);
    if (s > 0.0 && s < 2.0) {
        let p = cv_pt(v.rd, M0);
        let I = (14.0 * exp(-s / 0.05) + 0.7 * exp(-s / 0.22)) * cvg_k_flash();
        let w = 5.0 + 16.0 * (1.0 - exp(-max(s, 0.0) / 0.1));
        let g = exp(-p.x * p.x / (w * w)) + 0.12 * w / (p.x + w);
        c = c + CVG_WHITE * g * I * cv_vis(v, p.y);
        if (s > 0.0) {
            c = mix(c, CVG_WHITE * 1.4, saturate(0.45 * exp(-s / 0.035) * cvg_k_flash()));
        }
    }
    for (var i = 0; i < 7; i = i + 1) {
        let sh = cvg_shell(i, t);
        if (sh.w <= 0.0) {
            continue;
        }
        let M = v.C + vec3<f32>(0.0, sh.y, 0.0);
        let w = select(3.0 + 6.0 * sh.x, 4.0 + 10.0 * sh.x, i == 0);
        c = cvg_shock(v, c, M, sh.z, w, sh.w, cvg_shell_tint(i), select(0.45, 1.0, i == 0), f32(i) * 3.7);
        if (i > 0) {
            c = cvg_disc(v, c, M, sh, smoothstep(24.0, 38.0, cv_surge_amp(i - 1)), cvg_shell_tint(i), -cv_surge_sign(i - 1), f32(i) * 2.3);
        }
        if (i == 0 && sh.x > 0.05) {
            c = cvg_shock(v, c, M, sh.z * 0.72, w * 1.4, sh.w * 0.45 * smoothstep(0.05, 0.2, sh.x), mix(CVG_GOLD, CVG_FLAME, 0.5), 0.0, 9.1);
        }
    }
    if (s > 0.0 && t < CV_HIT + 0.1) {
        let M = v.C + vec3<f32>(0.0, cv_meet_y(t), 0.0);
        let p = cv_pt(v.rd, M);
        let pull = cvg_pull(t);
        let Rk = cvg_knot_r(t);
        let X = v.rd * p.y - M;
        let dh = length(X.xz);
        let dd = X.xz / max(dh, 1.0e-3);
        let px = cvg_px(p.y) * 1.5;
        let wr = max(0.75 * Rk * (0.6 + 0.8 * fvnoise3(vec3<f32>(dd * 2.2, t * 0.5 + 1.3))), px);
        let wv = max(0.1 * Rk, px);
        let dv = X.y;
        let g = exp(-(dh / wr) * (dh / wr) - (dv / wv) * (dv / wv));
        if (g > 1.0e-3) {
            let fe = cvg_feed(t - cvg_ej_age(dh)).x;
            c = c + mix(CVG_MOLTEN * 0.6, CVG_KGOLD, 0.5 - 0.35 * cvg_wk(t)) * g * (0.18 + 0.2 * fe + 2.0 * pull) * cv_vis(v, p.y) * v.veil * cvg_k_glow();
        }
    }
    return c;
}
fn cvg_land(v: CvView, col: vec3<f32>) -> vec3<f32> {
    if (v.sky) {
        return col;
    }
    let t = v.t;
    let a = cv_since_hit(t);
    let P = v.rel - v.C;
    let r = length(P.xz);
    var L = vec3<f32>(0.0);
    var E = vec3<f32>(0.0);
    var shade = 0.0;
    let side = cvg_side(P.xz, 6.0);
    let on = cvg_col_on(t);
    let ea = t - CV_RED0;
    let stn = cvg_strain(t);
    if (stn > 0.0) {
        let fl = 0.75 + 0.5 * fvnoise(vec2<f32>(t * 6.0, 2.3));
        L = L + mix(CVG_EMBER, CVG_FLAME, stn) * stn * fl * (1.6 / (1.0 + pow(length(vec2<f32>(r, max(P.y, 0.0) * 1.5)) / 20.0, 2.0)) + 0.25 / (1.0 + pow(r / 60.0, 2.0))) * cvg_k_glow();
    }
    if (on > 0.0) {
        var top = cv_red_top(t);
        if (ea > 0.0 && ea < 7.0) {
            top = max(top, cvg_gout(ea).y);
        }
        let dy = max(P.y - top, 0.0) + max(-P.y, 0.0);
        let dl = length(vec2<f32>(r, dy));
        let bst = cvg_burst(ea);
        let ir = (1.0 + 0.6 * max(cvg_kick(t), 0.0) + 2.0 * cvg_pull(t) + 1.2 * cvg_descent(t) + 2.2 * bst) * on * cvg_k_glow();
        L = L + CVG_FLAME * ir * (1.8 / (1.0 + pow(dl / 46.0, 2.0)) + 0.3 / (1.0 + pow(dl / (130.0 + 90.0 * bst), 2.0))) * mix(0.55, 1.0, side);
    }
    let sm = cv_since_meet(t);
    let kon = smoothstep(0.0, 0.03, sm) * (1.0 - cv_beat(t, CV_HIT, CV_HIT + 0.2));
    if (kon > 0.0) {
        let dm = length(P - vec3<f32>(0.0, cv_meet_y(t), 0.0));
        let ig = (1.0 + min(1.2 * max(cvg_feed(t).x - 0.6, 0.0), 1.5) + 4.0 * cvg_pull(t) + 5.0 * exp(-sm / 0.12)) * kon * cvg_k_glow() * (1.0 - 0.85 * cvg_collapse(t));
        let g = ig / (1.0 + pow(dm / (130.0 * (1.0 - 0.4 * cvg_pull(t))), 2.0));
        L = L + mix(CVG_GOLD * 0.9, CVG_FLAME * 1.3, side) * g;
        let sd = abs(dot(P.xz, vec2<f32>(-sin(cv_seam()), cos(cv_seam()))));
        E = E + CVG_WHITE * exp(-sd / 1.8) * g * 0.12 * (1.0 - smoothstep(60.0, 140.0, r));
    }
    for (var i = 0; i < 7; i = i + 1) {
        let sh = cvg_shell(i, t);
        if (sh.w <= 0.0 || sh.z <= sh.y) {
            continue;
        }
        let x = r - sqrt(sh.z * sh.z - sh.y * sh.y);
        let wd = 6.0 + 0.06 * sh.z;
        L = L + cvg_shell_tint(i) * exp(-x * x / (wd * wd)) * sh.w * 0.9 * smoothstep(sh.y, sh.y + 25.0, sh.z);
    }
    if (a > 0.0) {
        let Rf = cvg_front(a);
        let fd = (1.0 - smoothstep(1.5, 4.5, a)) * (0.35 + 0.65 * exp(-a / 0.8)) * 300.0 / (300.0 + Rf);
        let x1 = r - Rf;
        let x2 = r - 0.96 * Rf;
        L = L + mix(CVG_GOLD, CVG_WHITE, 0.15) * (exp(-x1 * x1 / 70.0) * 4.0 + exp(min(x1, 0.0) / 40.0) * step(x1, 0.0) * 0.5) * fd * (1.0 - side);
        L = L + CVG_FLAME * (exp(-x2 * x2 / 110.0) * 4.5 + exp(min(x2, 0.0) / 60.0) * step(x2, 0.0) * 0.8) * fd * side;
        L = L + CVG_EMBER * 0.4 * smoothstep(0.5, 2.0, a) * exp(-a / 6.0) * (1.0 - smoothstep(Rf - 40.0, Rf, r)) * side;
        let rp = min(0.97 * Rf, 290.0);
        let under = 1.0 - smoothstep(rp - 30.0, rp + 6.0, r);
        let wd = vec2<f32>(3.2, 1.3) * a * smoothstep(0.1, 1.0, a);
        let bk = smoothstep(0.38, 0.68, fvnoise3(vec3<f32>(P.x - wd.x, 30.0 + 0.9 * a, P.z - wd.y) * 0.012 + vec3<f32>(0.0, -0.03 * a, 0.02 * a)));
        shade = 0.62 * side * under * (0.3 + 0.7 * bk) * smoothstep(0.1, 0.8, a) * (1.0 - smoothstep(7.0, 20.0, a)) * smoothstep(4.0, 34.0, abs(dot(P.xz, cvg_seam_n())));
        L = L + mix(CVG_GOLD, CVG_WHITE, 0.15) * 0.9 * (1.0 - side) * under * smoothstep(0.1, 0.6, a) * (0.4 + 0.6 * exp(-a / 2.0)) * (1.0 - smoothstep(5.0, 14.0, a));
        let sh = cvg_sheet(a);
        if (sh.z > 0.0) {
            let sd = abs(dot(P.xz, cvg_seam_n()));
            let ua = abs(dot(P.xz, cvg_seam_dir())) / max(sh.x, 1.0);
            let ea = sh.z * (1.0 - smoothstep(0.75, 1.05, ua)) * cvg_k_flash();
            let st = mix(mix(CVG_WHITE, CVG_GOLD, 0.35), mix(vec3<f32>(0.9, 0.9, 0.92), vec3<f32>(1.0, 0.3, 0.06), side), smoothstep(0.1, 0.5, a));
            L = L + CVG_WHITE * ea * 2.2 * exp(-sd / 4.0) + st * ea * (1.0 * exp(-sd / 10.0) + 1.3 / (1.0 + pow(sd / 45.0, 2.0)));
            E = E + CVG_WHITE * ea * exp(-sd / 2.5) * 0.6;
        }
        let cg = (1.0 - smoothstep(0.45 * CVG_CRATER_R, 1.05 * CVG_CRATER_R, r)) * smoothstep(0.5, 2.0, a) * exp(-a / mix(6.0, 14.0, side));
        L = L + CVG_EMBER * cg * mix(0.6, 2.0, side) * smoothstep(-1.0, -8.0, P.y);
        E = E + CVG_EMBER * cg * mix(0.02, 0.25, side) * smoothstep(-2.0, -14.0, P.y);
    }
    let cs = col * (1.0 - shade);
    return cs + cs * L / (1.0 + 0.3 * max(L.r, max(L.g, L.b))) + E;
}
fn cvg_arcs(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let t = v.t;
    let on = smoothstep(CV_MEET, CV_MEET + 0.08, t) * (1.0 - cv_beat(t, CV_HIT - 0.05, CV_HIT));
    if (on <= 0.0) {
        return col;
    }
    let M = v.C + vec3<f32>(0.0, cv_meet_y(t), 0.0);
    let pm = project_rel(M);
    if (pm.z < 0.0) {
        return col;
    }
    var c = col;
    let dM = length(M);
    let asp = frame.resolution.x / frame.resolution.y;
    let toscr = 1.0 / (dM * 2.0 * tan(frame.view_params.w * 0.5));
    let q = (v_uv - pm.xy) * vec2<f32>(asp, 1.0);
    let fl = saturate((cvg_feed(t).x - 0.6) / 0.8);
    let draw = cvg_pull(t);
    let rk = 0.85 * cvg_knot_r(t) * toscr;
    let reach = 46.0 * (1.0 - 0.4 * draw) * toscr;
    if (length(q) > rk + 1.6 * reach) {
        return col;
    }
    let vis = cv_vis(v, dM);
    let pu = project_rel(M + vec3<f32>(0.0, 12.0, 0.0));
    let du = (pu.xy - pm.xy) * vec2<f32>(asp, 1.0);
    let upn = du / max(length(du), 1.0e-6);
    let across = vec2<f32>(-upn.y, upn.x);
    let thr = 0.3 + 0.5 * fl + 0.4 * draw;
    let wid = max(1.5 * toscr, 1.6 * frame.resolution.w);
    for (var i = 0; i < 3; i = i + 1) {
        let fi = f32(i);
        let rate = 1.7 + 1.3 * fh21(vec2<f32>(fi, 0.7));
        let ph = t * rate + fi * 0.37 + 0.6 * fvnoise(vec2<f32>(t * 1.1, fi * 5.0));
        let ep = floor(ph);
        let fr = fract(ph);
        let want = saturate((thr - fh21(vec2<f32>(ep, fi * 3.1))) / 0.15);
        if (want <= 0.0) {
            continue;
        }
        let ang = fh21(vec2<f32>(ep, fi * 5.7 + 1.0)) * TAU;
        let d0 = normalize(across * cos(ang) + upn * (0.45 * sin(ang)));
        let len = reach * (0.55 + 0.45 * fh21(vec2<f32>(ep, fi + 9.0)));
        let a0 = d0 * rk;
        let sd = ep * 1.7 + fi;
        let tq = t * 1.2;
        let bl = bolt_line(q, a0, a0 + d0 * len, sd, tq, wid);
        let u0 = 0.35 + 0.3 * fh21(vec2<f32>(ep, fi + 2.0));
        let nr = vec2<f32>(-d0.y, d0.x);
        let bp = a0 + d0 * len * u0 + nr * bolt_disp(len, u0, sd, tq);
        let sg = select(-1.0, 1.0, fh21(vec2<f32>(ep, fi + 4.0)) < 0.5);
        let d1 = normalize(d0 + nr * sg * 0.8);
        let br = bolt_line(q, bp, bp + d1 * len * (1.0 - u0) * 0.75, sd + 3.3, tq, wid * 0.7);
        let core = max(bl.x, br.x * 0.8);
        let glow = max(bl.y, br.y * 0.7);
        let halo = 1.0 / (1.0 + pow(length(q - (a0 + d0 * len * 0.4)) / (len * 0.45 + 1.0e-5), 2.0));
        let life = smoothstep(0.0, 0.05, fr) * pow(1.0 - fr, 1.3) * want;
        let tint = select(CVG_FLAME, CVG_GOLD, dot(d0, upn) + 0.3 * fh21(vec2<f32>(ep, fi * 2.3 + 4.0)) - 0.15 > 0.0);
        c = c + (mix(tint, CVG_WHITE, 0.4) * core * 2.4 + tint * glow * 1.4 + tint * halo * 0.1) * life * on * vis * v.veil * (1.0 - bl.z * 0.4) * (0.8 + 0.3 * fl);
    }
    return c;
}
fn cvg_haze(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let t = v.t;
    let k = (cvg_fire(t) + 1.2 * cvg_strain(t)) * cvg_k_haze();
    if (k <= 0.02) {
        return col;
    }
    let nh = normalize(v.C.xz + vec2<f32>(1.0e-3, 0.0));
    let dn = dot(v.rd.xz, nh);
    if (dn < 0.1) {
        return col;
    }
    let th = dot(v.C.xz, nh) / dn;
    if (th <= 1.0 || th > v.len - 1.0) {
        return col;
    }
    let P = v.rd * th - v.C;
    let u = dot(P.xz, vec2<f32>(-nh.y, nh.x));
    let m = (1.0 - smoothstep(25.0, 55.0, abs(u))) * smoothstep(-2.0, 4.0, P.y) * (1.0 - smoothstep(20.0, 70.0, P.y)) * (1.0 - smoothstep(v.len - 16.0, v.len - 1.0, th));
    if (m <= 0.0) {
        return col;
    }
    let n = vec2<f32>(fvnoise(vec2<f32>(u * 0.35, P.y * 0.3 - t * 7.0)), fvnoise(vec2<f32>(u * 0.35 + 9.0, P.y * 0.3 - t * 6.0))) - 0.5;
    let o = n * 0.45 / (th * tan(frame.view_params.w * 0.5) * 2.0) * m * k;
    let s0 = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, v_uv, 0.0).rgb);
    let s1 = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, v_uv + o * vec2<f32>(frame.resolution.y / frame.resolution.x, 1.0), 0.0).rgb);
    return col + (s1 - s0);
}
fn cvg_fold(along: f32, y: f32, a: f32, k: f32, curt: f32) -> vec2<f32> {
    let w1 = fvnoise(vec2<f32>(along * 0.007, y * 0.0055 - a * 0.08));
    let w2 = fvnoise(vec2<f32>(along * 0.022 + k * 1.3, y * 0.014 - a * 0.2));
    let x = along + 80.0 * (w1 - 0.5) + 20.0 * (w2 - 0.5) + 9.0 * k;
    let f1 = fvnoise(vec2<f32>(x * 0.026 + k * 5.1, y * 0.006 - a * 0.06));
    let f2 = fvnoise(vec2<f32>(x * 0.085 + k * 2.3, y * 0.012 - a * 0.15));
    let r1 = 1.0 - abs(2.0 * f1 - 1.0);
    let r2 = 1.0 - abs(2.0 * f2 - 1.0);
    let r2s = r2 * r2;
    let fold = smoothstep(0.25, 1.0, r1) * (0.75 + 0.5 * f2) + r2s * r2s * r2s * 0.35;
    let g = fvnoise(vec2<f32>(along * 0.012 + k * 9.0 + a * 0.06, y * 0.009 - a * 0.18)) + 0.25 * (f2 - 0.5);
    let gap = smoothstep(0.3 + 0.25 * curt, 0.6 + 0.2 * curt, g);
    let knot = smoothstep(0.7, 0.95, fvnoise(vec2<f32>(x * 0.045 + k * 4.0, y * 0.02 - a * 0.35)));
    return vec2<f32>(fold * (0.06 + 0.94 * gap) * (1.0 + 1.2 * knot * gap), w1);
}
fn cvg_sheet_sharp(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let a = cv_since_hit(v.t);
    if (a <= 0.0 || v.t > CV_END + 0.5) {
        return col;
    }
    let sh = cvg_sheet(a);
    if (sh.z <= 0.001 || sh.x < 1.0) {
        return col;
    }
    let S = cvg_seam_dir();
    let Nn = cvg_seam_n();
    let fk = cvg_k_flash();
    let curt = cvg_tear(a);
    var c = col;
    let sc = cv_vseg(v.rd, v.C, 0.0, sh.y * 0.75);
    let gw = 26.0 + 0.04 * sc.y;
    var halo = sh.z * (0.32 * gw / (sc.x + gw) * (0.35 + 0.65 * smoothstep(0.0, 1.0, 1.0 - curt))) * mix(0.35, 1.0, cv_vis(v, sc.y));
    let an = dot(v.rd.xz, Nn);
    let bn = dot(v.C.xz, Nn);
    if (abs(an) > 0.02) {
        let tc = bn / an;
        if (tc > 0.0) {
            let Pc = v.rd * tc - v.C;
            let dl = max(abs(dot(Pc.xz, S)) - sh.x * 0.85, 0.0);
            let dy = max(Pc.y - sh.y * 0.8, 0.0) + max(-Pc.y, 0.0) * 3.0;
            let dout = length(vec2<f32>(dl, dy));
            halo = halo + sh.z * (0.22 * exp(-dout / 22.0) + 0.045 / (1.0 + pow(dout / 80.0, 2.0))) * (0.25 + 0.75 * smoothstep(0.0, 12.0, dout)) * mix(0.4, 1.0, cv_vis(v, tc)) * mix(1.0, 0.4, curt);
        }
    }
    var far = v.rel - v.C;
    if (v.sky) {
        far = v.rd * 1.0e5 - v.C;
    }
    let ns = smoothstep(-0.15, 0.15, dot(normalize(far.xz + vec2<f32>(1.0e-3, 0.0)), Nn));
    let ht = mix(mix(CVG_WHITE, CVG_GOLD, 0.35), mix(vec3<f32>(0.86, 0.9, 0.98), vec3<f32>(1.0, 0.27, 0.05), ns), smoothstep(0.08, 0.5, a));
    c = c + ht * halo * fk * (0.3 + 0.7 * v.veil);
    let W = 4.0 * sh.w;
    var t0 = 0.0;
    var t1 = 6000.0;
    if (abs(an) > 1.0e-5) {
        let ta = (bn - W) / an;
        let tb = (bn + W) / an;
        t0 = max(min(ta, tb), 0.0);
        t1 = min(max(ta, tb), t1);
    } else if (abs(bn) >= W) {
        return c;
    }
    let as_ = dot(v.rd.xz, S);
    let bs = dot(v.C.xz, S);
    let Lx = sh.x * 1.1;
    if (abs(as_) > 1.0e-5) {
        let ta = (bs - Lx) / as_;
        let tb = (bs + Lx) / as_;
        t0 = max(t0, min(ta, tb));
        t1 = min(t1, max(ta, tb));
    } else if (abs(bs) >= Lx) {
        return c;
    }
    if (abs(v.rd.y) > 1.0e-5) {
        let ta = (v.C.y - 2.0) / v.rd.y;
        let tb = (v.C.y + sh.y * 1.05) / v.rd.y;
        t0 = max(t0, min(ta, tb));
        t1 = min(t1, max(ta, tb));
    }
    t1 = min(t1, v.len + 3.0);
    if (t0 >= t1) {
        return c;
    }
    let tm = 0.5 * (t0 + t1);
    let P = v.rd * tm - v.C;
    let along = dot(P.xz, S);
    let across = dot(P.xz, Nn);
    let y = P.y;
    let u = abs(along) / sh.x;
    var fl = vec3<f32>(0.0);
    var fw = 0.5;
    var lc0 = vec3<f32>(1.0, 0.88, 0.66);
    var lc2 = vec3<f32>(1.0, 0.2, 0.03);
    for (var k = 0; k < 3; k = k + 1) {
        let fk_ = f32(k);
        var tk = tm;
        if (abs(an) > 1.0e-4) {
            tk = clamp((bn + (fk_ - 1.0) * 0.55 * W) / an, t0, t1);
        }
        let Pk = v.rd * tk - v.C;
        let f = cvg_fold(dot(Pk.xz, S), Pk.y, a, fk_, curt);
        fl[k] = f.x;
        if (k == 1) {
            fw = f.y;
        }
    }
    var lay = vec3<f32>(fl.x, fl.y, fl.z);
    if (bn < 0.0) {
        lay = vec3<f32>(fl.z, fl.y, fl.x);
        let sw = lc0;
        lc0 = lc2;
        lc2 = sw;
    }
    let w1 = (1.0 - 0.35 * min(lay.x, 1.0)) * 0.8 * lay.y;
    let w2 = (1.0 - 0.35 * min(lay.x, 1.0)) * (1.0 - 0.3 * min(lay.y, 1.0)) * 0.6 * lay.z;
    let F = lay.x + w1 + w2;
    let ltint0 = (lc0 * lay.x + vec3<f32>(1.0, 0.8, 0.6) * w1 + lc2 * w2) / max(F, 1.0e-3);
    let shc = select(vec3<f32>(0.75, 0.32, 0.22), vec3<f32>(0.6, 0.74, 1.05), bn >= 0.0);
    let ltint = ltint0 * mix(shc, vec3<f32>(1.0), smoothstep(0.15, 0.85, lay.x + 0.5 * w1));
    let n = fw;
    let n2 = fvnoise(vec2<f32>(along * 0.08 + 7.0 + 30.0 * (fw - 0.5) * 0.08, y * 0.03 - a * 1.3));
    let topx = sh.y * (0.3 + 0.7 * sqrt(max(1.0 - u * u, 0.0))) * (0.9 + 0.2 * n);
    let env = (1.0 - smoothstep(0.72, 1.0, u + 0.18 * (n2 - 0.5))) * (1.0 - smoothstep(0.6 * topx, topx, y)) * smoothstep(-2.0, 1.5, y);
    if (env <= 0.0) {
        return c;
    }
    let edge = saturate(smoothstep(0.5, 0.95, u) + smoothstep(0.5, 0.95, y / max(topx, 1.0)));
    let strands = 0.08 + 0.85 * F;
    let solid = mix(0.16 + 0.75 * F, strands, edge);
    let body = mix(solid, F * 0.95, curt);
    let foot = exp(-max(y, 0.0) / 45.0);
    let coreu = exp(-u * u * 4.0);
    let hotb = (0.28 + 1.9 * foot + 1.4 * coreu * (0.4 + 0.6 * foot)) * (0.45 + 1.1 * n);
    let ends = exp(-pow((u - 0.93) / 0.07, 2.0)) * (1.0 - smoothstep(0.3, 0.9, a));
    let tint = mix(CVG_GOLD * 1.2, CVG_FLAME * 1.3, smoothstep(0.4, 0.6, n2));
    let wcore = saturate(1.5 * foot * coreu * (1.0 - 0.5 * curt) + exp(-a / 0.3));
    let wc = mix(ltint, CVG_WHITE, wcore);
    let e = (wc * hotb * body + tint * (edge * 0.8 + ends * 2.5) * strands) * env * sh.z * fk;
    let g = exp(-across * across / (sh.w * sh.w)) + 0.12 * exp(-abs(across) / (1.5 * sh.w));
    let path = min((t1 - t0) / (2.0 * W), 1.4) * g;
    let k = path * cv_vis(v, t0) * v.veil * smoothstep(8.0, 70.0, tm);
    let hide = saturate(min(k, 1.0) * (0.35 + 0.65 * min(body, 1.0)) * env * min(sh.z, 1.0) * 0.85);
    var ek = e * k;
    let em = max(ek.r, max(ek.g, ek.b));
    ek = mix(ek * (1.25 / max(em, 1.25)), ek, wcore);
    return c * (1.0 - hide) + ek + c * e * k * 0.15;
}
fn cvg_if_on() -> bool {
    return ((u32(frame.mod_params[3].w + 0.5) >> 1u) & 1u) == 0u;
}
fn cvg_impact(v: CvView, col: vec3<f32>, a: f32) -> vec3<f32> {
    var far = v.rel - v.C;
    if (v.sky) {
        far = v.rd * 1.0e5 - v.C;
    }
    let nether = dot(far.xz, cvg_seam_n()) > 0.0;
    var line = 0.0;
    let sh = cvg_sheet(max(a, 0.01));
    let an = dot(v.rd.xz, cvg_seam_n());
    if (abs(an) > 1.0e-4) {
        let tc = dot(v.C.xz, cvg_seam_n()) / an;
        if (tc > 0.0 && tc < v.len) {
            let P = v.rd * tc - v.C;
            let u = abs(dot(P.xz, cvg_seam_dir())) / max(sh.x, 1.0);
            let topx = sh.y * (0.3 + 0.7 * sqrt(max(1.0 - u * u, 0.0)));
            line = (1.0 - smoothstep(0.9, 1.0, u)) * (1.0 - smoothstep(0.9 * topx, topx, P.y)) * step(0.0, P.y);
        }
    }
    let fig = select(1.0, 0.0, v.sky);
    let f = floor(a / 0.066);
    if (f < 1.0) {
        return mix(vec3<f32>(1.0), vec3<f32>(0.0), fig * (1.0 - line)) * 3.0;
    }
    let sc = select(mix(CVG_GOLD, CVG_WHITE, 0.45) * 2.6, CVG_EMBER * 2.4, nether);
    if (f < 2.0) {
        return mix(sc, vec3<f32>(0.0), fig) + CVG_WHITE * line * 3.0;
    }
    return mix(vec3<f32>(0.0), sc, fig) + CVG_WHITE * line * 3.0;
}
fn cv_ground_sharp(v: CvView, col: vec3<f32>) -> vec3<f32> {
    var c = col;
    let t = v.t;
    let a = cv_since_hit(t);
    c = cvg_haze(v, c);
    c = cvg_land(v, c);
    c = cv_cracks_sharp(v, c);
    c = cvg_embers(v, c);
    c = cvg_arcs(v, c);
    c = cvg_meet(v, c);
    let M = v.C + vec3<f32>(0.0, cv_meet_y(t), 0.0);
    let cl = cvg_collapse(t);
    if (cl > 0.0) {
        let pm = project_rel(M);
        let dq = length((v_uv - pm.xy) * vec2<f32>(frame.resolution.x / frame.resolution.y, 1.0));
        c = c * (1.0 - 0.6 * cl * smoothstep(0.015, 0.35, dq));
    }
    if (a > 0.0 && a < 4.0) {
        var far = v.rel - v.C;
        if (v.sky) {
            far = v.rd * 1.0e5 - v.C;
        }
        let ns = smoothstep(-0.1, 0.1, dot(normalize(far.xz + vec2<f32>(1.0e-3, 0.0)), cvg_seam_n()));
        c = c * (1.0 - mix(0.22, 0.42, ns) * smoothstep(0.12, 0.3, a) * exp(-max(a - 0.3, 0.0) / 1.1) * cvg_k_flash());
    }
    c = cvg_sheet_sharp(v, c);
    if (a > 0.0 && a < 3.0) {
        if (a < 0.2 && cvg_if_on()) {
            c = cvg_impact(v, c, a);
        } else {
            let a0 = select(0.1, 0.2, cvg_if_on());
            let fl = saturate(cvg_k_flash() * (0.92 * exp(-max(a - a0, 0.0) / 0.035) + 0.04 * exp(-a / 0.3)));
            c = mix(c, mix(CVG_WHITE, CVG_CORE, saturate(a * 2.0)) * 3.0, fl);
        }
    }
    var src = M;
    var I = 0.0;
    var Is = 0.0;
    var sl = 2.2;
    let sm = cv_since_meet(t);
    if (sm > 0.0 && t <= CV_HIT) {
        let hit = 3.0 * exp(-sm / 0.18) * smoothstep(0.0, 0.02, sm);
        I = ((0.12 + 0.12 * min(1.2 * max(cvg_feed(t).x - 0.6, 0.0), 1.5) + 1.2 * cvg_pull(t)) * smoothstep(0.0, 0.5, sm) + hit) * (1.0 - 0.8 * cl);
        var pk = 0.0;
        for (var i = 0; i < 6; i = i + 1) {
            let u = t - cv_surge(i) - cv_surge_atk(i);
            pk = pk + smoothstep(24.0, 38.0, cv_surge_amp(i)) * smoothstep(-0.08, 0.0, u) * exp(-max(u, 0.0) / 0.16);
        }
        Is = (3.0 * exp(-sm / 0.12) * smoothstep(0.0, 0.02, sm) + 1.4 * pk) * (1.0 - 0.8 * cl);
        sl = 5.0;
    } else if (a > 0.0 && a < 8.0) {
        src = v.C + vec3<f32>(0.0, 30.0, 0.0);
        I = (1.2 * exp(-a / 0.5) + 0.8 * cvg_sheet(a).z + 0.3 * exp(-a / 4.0)) * (1.0 - smoothstep(6.0, 8.0, a)) * v.veil;
        Is = I;
    }
    if (I + Is > 0.0 && !(a > 0.0 && a < 0.2 && cvg_if_on())) {
        let pr = project_rel(src);
        if (pr.z > 0.0) {
            let asp = frame.resolution.x / frame.resolution.y;
            let d = (v_uv - pr.xy) * vec2<f32>(asp, 1.0);
            let bloom = exp(-length(d) * 9.0);
            let streak = exp(-abs(d.y) * 180.0) * exp(-abs(d.x) * sl);
            let tint = mix(CVG_GOLD, CVG_FLAME, smoothstep(-0.3, 0.3, d.x));
            c = c + mix(CVG_WHITE, tint, 0.5) * bloom * 0.7 * I + mix(CVG_WHITE, tint, 0.3) * streak * 0.6 * Is;
        }
    }
    return c;
}
const CVG_CRACKS: i32 = 7;
const CVG_CRACK_R: f32 = 50.0;
const CVG_CRACK_W: u32 = 16u;
const CVK_HALF: f32 = 0.75;
const CVK_SLAB: f32 = 6.0;
const CVK_Y0: f32 = -8.0;
const CVK_Y1: f32 = 44.0;
const CVK_HMAX: f32 = 34.0;
const CVK_F0: vec3<f32> = vec3<f32>(0.32, 0.035, 0.012);
const CVK_F1: vec3<f32> = vec3<f32>(1.0, 0.2, 0.025);
const CVK_F2: vec3<f32> = vec3<f32>(1.0, 0.5, 0.1);
const CVK_F3: vec3<f32> = vec3<f32>(1.0, 0.7, 0.3);
fn cvg_crack(k: i32) -> vec2<f32> {
    if (abs(cv_w(CVG_CRACK_W + 14u) - 7.0) < 0.5) {
        return vec2<f32>(cv_w(CVG_CRACK_W + u32(k)), cv_w(CVG_CRACK_W + 7u + u32(k)));
    }
    let s = cv_w(2u);
    return vec2<f32>(TAU * (f32(k) + 0.6 * fh21(vec2<f32>(f32(k) * 7.0 + 1.0, s))) / 7.0, CVG_CRACK_R * (0.65 + 0.35 * fh21(vec2<f32>(f32(k) * 7.0 + 3.0, s))));
}
fn cvg_crack_phi(k: i32, base: f32, r: f32) -> f32 {
    let fk = f32(k);
    return base + 0.16 * sin(r * 0.09 + fk * 1.7) + 0.06 * sin(r * 0.31 + fk);
}
fn cvg_crack_d(d: vec2<f32>) -> vec2<f32> {
    let r = length(d);
    let a = atan2(d.y, d.x);
    var best = 1.0e9;
    var along = 1.0;
    for (var k = 0; k < CVG_CRACKS; k = k + 1) {
        let cr = cvg_crack(k);
        let phi = cvg_crack_phi(k, cr.x, r);
        let dd = abs(fract((a - phi) / TAU + 0.5) - 0.5) * TAU * r;
        let e = select(dd + (r - cr.y) * 3.0, dd, r <= cr.y);
        if (e < best) {
            best = e;
            along = r / CVG_CRACK_R;
        }
    }
    return vec2<f32>(best, along);
}
fn cvk_across(k: i32, base: f32, d: vec2<f32>, r: f32) -> f32 {
    let a = atan2(d.y, d.x);
    return (fract((a - cvg_crack_phi(k, base, r)) / TAU + 0.5) - 0.5) * TAU * r;
}
fn cvk_nearest(d: vec2<f32>) -> vec4<f32> {
    let r = length(d);
    let a = atan2(d.y, d.x);
    var best = 1.0e9;
    var out = vec4<f32>(1.0e9, 0.0, 0.0, 0.0);
    for (var k = 0; k < CVG_CRACKS; k = k + 1) {
        let cr = cvg_crack(k);
        let x = (fract((a - cvg_crack_phi(k, cr.x, r)) / TAU + 0.5) - 0.5) * TAU * r;
        let e = abs(x) + max(r - cr.y, 0.0) * 3.0;
        if (e < best) {
            best = e;
            out = vec4<f32>(x, f32(k), cr.x, cr.y);
        }
    }
    return out;
}
fn cvk_t1(r: f32) -> f32 {
    return CV_BREAK + 0.3 + 4.0 * r / CVG_CRACK_R;
}
fn cvk_depth(r: f32) -> f32 {
    return 3.0 + floor(4.0 * saturate(1.0 - r / CVG_CRACK_R));
}
fn cvk_in(k: i32, base: f32, reach: f32, cc: vec2<f32>) -> bool {
    let r = length(cc);
    if (r > reach || r >= CVG_CRACK_R) {
        return false;
    }
    return abs(cvk_across(k, base, cc, r)) < CVK_HALF;
}
fn cvk_terrain() -> bool {
    return fract(frame.mod_params[3].w) > 0.125;
}
const CVK_NS: i32 = 7;
const CVK_RUN0: f32 = 0.35;
const CVK_RUN1: f32 = 4.2;
const CVK_BR: f32 = 4.5;
const CVK_SNAP: bool = false;
fn cvk_h(k: i32, i: i32, salt: f32) -> f32 {
    return fh21(vec2<f32>(f32(k) * 13.0 + f32(i) * 1.618 + 0.5, salt * 7.31 + fract(cv_w(2u) * 0.0137) * 977.0));
}
fn cvk_jag(k: i32, r: f32) -> f32 {
    let fk = f32(k);
    return 1.1 * (fvnoise(vec2<f32>(r * 0.42, fk * 7.3)) - 0.5) + 0.5 * (fvnoise(vec2<f32>(r * 1.6, fk * 3.1 + 9.0)) - 0.5) * smoothstep(1.0, 5.0, r);
}
fn cvk_front(k: i32, reach: f32, r: f32, t: f32) -> vec3<f32> {
    let t0 = CVK_RUN0 + 0.9 * cvk_h(k, 0, 1.0);
    let span = CVK_RUN1 + 0.45 * cvk_h(k, 0, 2.0) - t0;
    var sl = 0.0;
    for (var i = 0; i < CVK_NS; i = i + 1) {
        sl = sl + 0.35 + cvk_h(k, i, 3.0);
    }
    let ls = reach / sl;
    var sd = 0.0;
    var sh = 0.0;
    for (var i = 0; i < CVK_NS; i = i + 1) {
        sd = sd + (0.35 + cvk_h(k, i, 3.0)) * ls / (30.0 + 50.0 * cvk_h(k, i, 4.0));
        sh = sh + 0.2 + cvk_h(k, i, 5.0) * select(1.0, 0.3, i == 0);
    }
    let hs = max(span - sd, 0.0) / sh;
    var at = t0;
    var ar = 0.0;
    var T = -1.0;
    var tip = 0.0;
    var held = -1.0;
    for (var i = 0; i < CVK_NS; i = i + 1) {
        let h = (0.2 + cvk_h(k, i, 5.0) * select(1.0, 0.3, i == 0)) * hs;
        let l = (0.35 + cvk_h(k, i, 3.0)) * ls;
        let d = l / (30.0 + 50.0 * cvk_h(k, i, 4.0));
        if (t >= at && t < at + h) {
            tip = ar;
            held = t - at;
        }
        at = at + h;
        if (T < 0.0 && r < ar + l) {
            T = at + d * (1.0 - pow(1.0 - saturate((r - ar) / l), 1.0 / 1.6));
        }
        if (t >= at && t < at + d) {
            tip = ar + l * (1.0 - pow(1.0 - (t - at) / d, 1.6));
            held = 0.0;
        }
        at = at + d;
        ar = ar + l;
    }
    if (T < 0.0) {
        T = at;
    }
    if (t >= at) {
        tip = reach;
    }
    return vec3<f32>(T, tip, held);
}
fn cvk_heat(k: i32, r: f32, age: f32, sr: f32, t: f32) -> f32 {
    let pl = 0.8 + 0.35 * (fvnoise(vec2<f32>(r * 0.06 - t * 0.45, f32(k) * 3.0 + t * 0.12)) - 0.5);
    return saturate((0.3 + 0.55 * exp(-max(age, 0.0) / 0.9) + 0.25 * exp(-r / 14.0) + 0.45 * sr) * pl);
}
fn cvk_gap(v: CvView, xr: f32, w: f32, D: f32, n: vec2<f32>, heat: f32, fresh: f32, up: bool, f: vec2<f32>) -> vec3<f32> {
    let ra = dot(v.rd.xz, n);
    let dn = max(-v.rd.y, 0.02);
    let sg = select(-1.0, 1.0, ra >= 0.0);
    let s = (sg * 0.5 * w - xr) / max(abs(ra), 1.0e-3) * sg;
    var h = s * dn;
    if (!up) {
        h = D * (0.45 + 0.4 * cvk_tex(f, 3.0));
    }
    let hc = cvk_ramp(0.35 + 0.6 * heat);
    if (h >= D) {
        return hc * (1.3 + 0.8 * cvk_tex(f, 7.0)) * (0.7 + 0.5 * heat);
    }
    let fa = length(f - anchor_xz());
    let tx = 0.7 + 0.6 * cvk_tex(vec2<f32>(fa, h), 2.0);
    let rock = vec3<f32>(0.05, 0.04, 0.035) * tx * (0.25 + 0.6 * v.day * exp(-h / 0.6));
    let below = exp(-(D - h) / (0.18 * D + 0.25));
    let lip = 0.45 * exp(-h / 0.12);
    return rock + hc * ((1.5 * below + lip + 0.5 * fresh * exp(-(D - h) / 0.7)) * tx + 0.06);
}
fn cvk_fracture(v: CvView, land: vec3<f32>, scene: vec3<f32>, P: vec3<f32>, r: f32, k: i32, base: f32, reach: f32, xs: f32, sr: f32) -> vec4<f32> {
    let t = v.t;
    let anc = anchor_xz();
    var q = P.xz;
    var xq = xs;
    if (CVK_SNAP) {
        q = floor(P.xz + anc) + 0.5 - anc;
        xq = cvk_across(k, base, q, length(q));
    }
    let rq = length(q);
    let rc = min(rq, reach);
    let fr = cvk_front(k, reach, rc, t);
    let age = t - fr.x;
    let px = max(cvg_px(v.len), 0.02);
    let f = P.xz + anc;
    var out = land;
    var cover = 0.0;
    let xj = xq - cvk_jag(k, rc);
    let open = 1.0 - exp(-max(age, 0.0) / 0.4);
    let wm = mix(1.2, 0.35, saturate(rc / reach)) * (0.75 + 0.5 * fvnoise(vec2<f32>(rc * 0.3, f32(k) * 5.0)));
    let w = wm * open * (1.0 + 0.45 * cv_beat(t, CV_BREAK - 0.5, CV_BREAK + 0.5)) * (1.0 - smoothstep(reach - 3.0, reach + 0.3, rq));
    let rough = 0.14 * (cvk_tex(f, 11.0) - 0.5);
    let heat = cvk_heat(k, rc, age, sr, t);
    let n = vec2<f32>(-P.z, P.x) / max(r, 1.0e-3);
    let up = cvk_up(v) > 0.7;
    var gx = 0.5 * w + rough - abs(xj);
    if (CVK_SNAP) {
        gx = select(-1.0, 1.0, abs(xj) < max(0.5 * w, 0.0) && w > 0.25);
    }
    if (age > 0.0 && w > 0.0) {
        let c = saturate(gx / px + 0.5) * saturate(w / px * 1.5 + 0.2);
        if (c > 0.0) {
            let D = 1.0 + 2.5 * w;
            let fresh = exp(-age / 0.6);
            let g = cvk_gap(v, xj - sign(xj) * max(rough, 0.0), max(w, 0.05), D, n, heat, fresh, up, f);
            out = mix(out, g, c);
            cover = c;
        }
        let e = max(abs(xj) - 0.5 * w, 0.0);
        out = out + (scene * 2.2 + vec3<f32>(0.04, 0.01, 0.0)) * cvk_ramp(0.3 + 0.6 * heat) * exp(-e / 0.35) * (1.0 - cover) * open;
    }
    if (fr.z > 0.0 && rq > fr.y && rq < reach) {
        let a = rq - fr.y;
        let ln = smoothstep(0.0, 0.5, fr.z) * exp(-a / (0.8 + 2.5 * fr.z)) * exp(-abs(xj) / max(0.06, px * 0.5)) * min(0.12 / px, 1.0);
        out = out + cvk_ramp(0.55) * ln * 1.6;
    }
    let j0 = floor(rq / CVK_BR);
    for (var jj = 0; jj < 3; jj = jj + 1) {
        let j = i32(j0) - jj;
        let hb = cvk_h(k, 20 + j, 6.0);
        if (j < 0 || hb > 0.6) {
            continue;
        }
        let rj = (f32(j) + 0.2 + 0.6 * cvk_h(k, 20 + j, 7.0)) * CVK_BR;
        if (rj < 3.0 || rj > reach - 2.0) {
            continue;
        }
        let u = rq - rj;
        if (u < 0.0) {
            continue;
        }
        let side = select(-1.0, 1.0, cvk_h(k, 20 + j, 8.0) > 0.5);
        let ang = 0.45 + 0.55 * cvk_h(k, 20 + j, 9.0);
        let ca = cos(ang);
        let Lb = (2.5 + 7.5 * cvk_h(k, 20 + j, 10.0)) * (1.0 - 0.45 * rj / reach);
        let s = u / ca;
        if (s > Lb) {
            continue;
        }
        let ab = t - cvk_front(k, reach, rj, t).x - 0.04 - 0.2 * cvk_h(k, 20 + j, 11.0);
        if (ab <= 0.0) {
            continue;
        }
        let Ln = Lb * (1.0 - exp(-ab / 0.22));
        if (s > Ln) {
            continue;
        }
        let xb = cvk_jag(k, rj) + side * (u * tan(ang) + 0.03 * u * u) + 0.35 * (fvnoise(vec2<f32>(s * 1.3, f32(j) * 3.7 + f32(k))) - 0.5);
        let wb = (0.12 + 0.4 * wm) * (1.0 - s / Lb) * (1.0 - exp(-ab / 0.35));
        let d = abs(xq - xb) * ca;
        let cb = saturate((0.5 * wb + rough * 0.5 - d) / px + 0.5) * min(wb / px * 1.5 + 0.15, 1.0);
        let hb2 = cvk_heat(k, rj + s, ab - s * 0.08, sr, t) * (1.0 - 0.6 * s / Lb);
        if (cb > 0.0) {
            let g = cvk_gap(v, 0.0, max(wb, 0.05), 1.0 + 3.0 * wb, n, hb2, exp(-ab / 0.6), false, f);
            out = mix(out, g, cb * (1.0 - cover));
            cover = max(cover, cb);
        }
        out = out + scene * 1.6 * cvk_ramp(0.3 + 0.5 * hb2) * exp(-max(d - 0.5 * wb, 0.0) / 0.3) * (1.0 - cover) * (1.0 - exp(-ab / 0.3));
    }
    return vec4<f32>(out, cover);
}
fn cvk_dust(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let t = v.t;
    if (t < CVK_RUN0 || t > CV_BREAK + 2.5) {
        return col;
    }
    let cy = cvg_cyl(v.rd, v.C, CVG_CRACK_R + 6.0, -4.0, 16.0, v.len + 4.0);
    if (cy.x >= cy.y) {
        return col;
    }
    let sun = max(frame.sun.y, 0.0);
    var tau = 0.0;
    var lit = vec3<f32>(0.0);
    for (var k = 0; k < CVG_CRACKS; k = k + 1) {
        let cr = cvg_crack(k);
        let reach = cr.y;
        let t0 = CVK_RUN0 + 0.9 * cvk_h(k, 0, 1.0);
        if (t < t0) {
            continue;
        }
        let span = CVK_RUN1 + 0.45 * cvk_h(k, 0, 2.0) - t0;
        var sl = 0.0;
        var sd = 0.0;
        var sh = 0.0;
        for (var i = 0; i < CVK_NS; i = i + 1) {
            let l = 0.35 + cvk_h(k, i, 3.0);
            sl = sl + l;
            sd = sd + l / (30.0 + 50.0 * cvk_h(k, i, 4.0));
            sh = sh + 0.2 + cvk_h(k, i, 5.0) * select(1.0, 0.3, i == 0);
        }
        let ls = reach / sl;
        let hs = max(span - sd * ls, 0.0) / sh;
        var at = t0;
        var ar = 0.0;
        for (var i = 0; i < CVK_NS; i = i + 1) {
            let l = (0.35 + cvk_h(k, i, 3.0)) * ls;
            at = at + (0.2 + cvk_h(k, i, 5.0) * select(1.0, 0.3, i == 0)) * hs + l / (30.0 + 50.0 * cvk_h(k, i, 4.0));
            ar = ar + l;
            let a = t - at;
            if (a < 0.0) {
                break;
            }
            if (a > 2.4) {
                continue;
            }
            let rr = min(ar, reach);
            let ph = cvg_crack_phi(k, cr.x, rr);
            let hj = cvk_h(k, i, 12.0);
            let up = (1.0 - exp(-a / 0.18)) * (1.2 + 1.4 * hj) - 0.35 * a;
            let sgm = 0.9 + 2.6 * (1.0 - exp(-a / 0.7)) + 0.03 * l;
            let Q = v.C + vec3<f32>(cos(ph) * rr, cvk_lift(k, rr) + 0.4 + max(up, 0.2), sin(ph) * rr);
            let sc = vec3<f32>(1.0, 2.0, 1.0);
            let d = v.rd * sc;
            let qq = Q * sc;
            let dd = dot(d, d);
            let s = dot(d, qq) / dd;
            let m = max(dot(qq, qq) - s * s * dd, 0.0);
            let e = m / (sgm * sgm);
            if (e > 9.0) {
                continue;
            }
            let A = (1.0 - exp(-a / 0.05)) * exp(-a / 0.75) * (0.18 + 0.02 * l) * (1.0 + exp(-rr / 10.0));
            let clip = smoothstep(-sgm, sgm * 0.5, v.len - s) * smoothstep(0.0, 1.0, s);
            let pw = v.rd * s - Q;
            let gr = 0.55 + 0.9 * fvnoise(vec2<f32>(pw.x + pw.y * 0.7, pw.z - pw.y * 0.6) * 2.3 + vec2<f32>(f32(k) * 9.0 + f32(i) * 3.3, a * 1.7));
            let dtau = A * exp(-e) * sgm * 1.7725 / sqrt(dd) * clip * gr;
            tau = tau + dtau;
            lit = lit + dtau * cvk_ramp(0.5) * 0.25 * exp(-max(up, 0.0) / 1.2) * exp(-a / 0.8);
        }
    }
    if (tau <= 1.0e-4) {
        return col;
    }
    let al = (1.0 - exp(-tau)) * v.veil;
    let dc = vec3<f32>(0.3, 0.26, 0.2) * (0.3 + 0.7 * sun * v.day) + lit / tau;
    return mix(col, dc, al);
}
fn cvk_crouch(t: f32) -> f32 {
    let dip = cv_beat(t, CV_CROUCH, CV_FIRE) * (1.0 - cv_beat(t, CV_FIRE, CV_FIRE + 0.12));
    let u = max(t - CV_FIRE, 0.0);
    return 1.0 - 0.2 * dip + 1.1 * smoothstep(0.0, 0.07, u) * exp(-u / 0.5);
}
fn cvk_jet(k: i32, r: f32, reach: f32, t: f32, fire: f32) -> f32 {
    let fk = f32(k);
    let u = t - cvk_t1(r) + 0.35 * (fvnoise(vec2<f32>(r * 0.45, fk * 9.1)) - 0.5);
    if (u <= 0.0 || fire <= 0.01) {
        return 0.0;
    }
    let hk = fh21(vec2<f32>(fk, 7.0));
    let roar = 3.0 + 12.0 * pow(fvnoise(vec2<f32>(r * 0.13 + fk * 5.3, t * (0.7 + 0.4 * hk))), 1.6);
    let gust = 21.0 * pow(fvnoise(vec2<f32>(r * 0.075 - t * (1.3 + 1.1 * hk), fk * 3.7 + t * 0.21)), 2.2);
    let uv = max(u - 0.8 * fvnoise(vec2<f32>(r * 0.2, fk * 3.3 + 1.0)), 0.0);
    let q = uv / (0.3 + 0.15 * hk);
    let vent = (16.0 + 10.0 * hk) * q * exp(1.0 - q) + 8.0 * exp(-uv / 2.4) * (1.0 - exp(-uv / 0.1));
    var H = roar * smoothstep(0.0, 0.7, u) + gust * smoothstep(0.3, 1.6, u) + vent;
    H = H * mix(0.22, 1.0, cv_beat(t, CV_RED0, CV_RED0 + 0.25));
    H = H * (1.0 + 1.6 * cvk_erupt_wave(r, t)) + 3.0 * cvg_strain(t) * exp(-r / 18.0) * (0.6 + 0.8 * fvnoise(vec2<f32>(t * 5.0 + fk * 3.1, r * 0.3)));
    H = H * (0.5 + 0.5 * min(fire, 2.2)) * saturate(fire * 2.0) * cvk_crouch(t);
    H = H * (1.0 - 0.45 * saturate(r / reach)) * (1.0 - smoothstep(reach - 6.0, reach + 0.5, r)) * smoothstep(0.5, 5.0, r);
    return CVK_HMAX * (1.0 - exp(-H / CVK_HMAX));
}
fn cvk_erupt_wave(r: f32, t: f32) -> f32 {
    let u = t - CV_RED0 - r / 55.0;
    if (u <= 0.0) {
        return 0.0;
    }
    return smoothstep(0.0, 0.08, u) * exp(-u / 0.8);
}
fn cvk_strain(r: f32, t: f32) -> f32 {
    return cvg_strain(t) * exp(-r / 22.0);
}
fn cvk_ramp(T: f32) -> vec3<f32> {
    let c = mix(mix(CVK_F0, CVK_F1, smoothstep(0.1, 0.4, T)), mix(CVK_F2, CVK_F3, smoothstep(0.75, 1.0, T)), smoothstep(0.4, 0.75, T));
    return c * (0.2 + 1.15 * T * T);
}
fn cvk_h3(i: vec3<f32>) -> f32 {
    let q = bitcast<vec3<u32>>(vec3<i32>(i));
    return f32(pcg(q.x * 73856093u ^ q.y * 19349663u ^ q.z * 83492791u)) * (1.0 / 4294967295.0);
}
fn cvk_n3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = mix(cvk_h3(i), cvk_h3(i + vec3<f32>(1.0, 0.0, 0.0)), u.x);
    let b = mix(cvk_h3(i + vec3<f32>(0.0, 1.0, 0.0)), cvk_h3(i + vec3<f32>(1.0, 1.0, 0.0)), u.x);
    let c = mix(cvk_h3(i + vec3<f32>(0.0, 0.0, 1.0)), cvk_h3(i + vec3<f32>(1.0, 0.0, 1.0)), u.x);
    let d = mix(cvk_h3(i + vec3<f32>(0.0, 1.0, 1.0)), cvk_h3(i + vec3<f32>(1.0, 1.0, 1.0)), u.x);
    return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}
fn cvk_fbm3(p: vec3<f32>) -> f32 {
    return 0.62 * cvk_n3(p) + 0.38 * cvk_n3(p * 2.07 + vec3<f32>(5.1, 1.3, 7.7));
}
const CVK_HW: u32 = 145u;
const CVK_HN: i32 = 6;
fn cvk_lift_in() -> bool {
    return abs(cv_w(CVK_HW) - 1.0) < 0.5;
}
fn cvk_lift(k: i32, r: f32) -> f32 {
    if (!cvk_lift_in()) {
        return 0.0;
    }
    let f = clamp(r / CVG_CRACK_R, 0.0, 1.0) * f32(CVK_HN - 1);
    let i = min(i32(f), CVK_HN - 2);
    let b = CVK_HW + 1u + u32(k * CVK_HN + i);
    return mix(cv_w(b), cv_w(b + 1u), f - f32(i));
}
fn cvk_lift_range(k: i32) -> vec2<f32> {
    if (!cvk_lift_in()) {
        return vec2<f32>(0.0);
    }
    var lo = 0.0;
    var hi = 0.0;
    for (var i = 0; i < CVK_HN; i = i + 1) {
        let h = cv_w(CVK_HW + 1u + u32(k * CVK_HN + i));
        lo = min(lo, h);
        hi = max(hi, h);
    }
    return vec2<f32>(lo, hi);
}
fn cvk_dens(k: i32, base: f32, reach: f32, p: vec3<f32>, r: f32, x: f32, t: f32, fire: f32) -> vec3<f32> {
    if (r > reach + 1.0) {
        return vec3<f32>(0.0);
    }
    let H = cvk_jet(k, r, reach, t, fire);
    if (H <= 0.3) {
        return vec3<f32>(0.0);
    }
    let y = p.y;
    let fk = f32(k) * 17.0;
    let yp = max(y, 0.0);
    let xs = x + (0.35 + 0.05 * yp) * sin(y * 0.33 - t * 4.3 + r * 0.45 + fk) + 0.25 * sin(y * 0.9 - t * 7.1 + r * 1.3);
    let w = min(0.6 + 0.07 * yp, 1.9);
    let ax = abs(xs) / w;
    let win = 1.0 - smoothstep(CVK_SLAB - 2.0, CVK_SLAB - 0.3, abs(x));
    var fd = 0.0;
    var T = 0.0;
    let hf = y / H;
    if (ax < 2.6 && hf < 1.3) {
        let n = cvk_fbm3(vec3<f32>(xs * 0.7, y * 0.22 - t * 2.4, r * 0.45 + fk));
        let body = exp(-ax * ax * 0.6) * (1.15 - hf);
        fd = saturate((body + (n - 0.5) * 2.4) * 1.6 - 0.45) * (1.0 - smoothstep(1.9, 2.6, ax)) * mix(0.5, 1.0, smoothstep(0.0, 3.0, y)) * smoothstep(CVK_Y0, CVK_Y0 + 2.0, y) * win;
        T = saturate(exp(-ax * ax) * (1.15 - hf) + (n - 0.5) * 0.7 + 0.15 * saturate(-y));
    }
    var ad = 0.0;
    let wa = min(0.9 + 0.1 * yp, 2.2);
    let aa = abs(x) / wa;
    if (aa < 2.2 && y > H * 0.25 && y < 40.0) {
        let m = cvk_n3(vec3<f32>(x * 0.28, y * 0.1 - t * 0.95, r * 0.21 + fk));
        let u = t - cvk_t1(r);
        let puff = (0.55 + 1.2 * exp(-u / 1.6)) * saturate(H / 8.0) * mix(0.12, 1.0, cv_beat(t, CV_RED0 + 0.15, CV_RED0 + 1.0));
        ad = saturate((m - 0.32) * 2.2) * exp(-aa * aa) * smoothstep(H * 0.25, H * 0.85, y) * (1.0 - smoothstep(24.0, 40.0, y)) * win * puff;
    }
    return vec3<f32>(fd, ad, T);
}
fn cvk_span(k: i32, base: f32, reach: f32, O: vec3<f32>, rd: vec3<f32>, lim: f32, lift: vec2<f32>) -> vec4<f32> {
    let dir = vec2<f32>(cos(base), sin(base));
    let np = vec2<f32>(-dir.y, dir.x);
    var dn = dot(rd.xz, np);
    if (abs(dn) < 1.0e-4) {
        dn = select(-1.0e-4, 1.0e-4, dn >= 0.0);
    }
    let on = dot(O.xz, np);
    var tc = -on / dn;
    for (var i = 0; i < 2; i = i + 1) {
        let rr = clamp(dot((O + rd * tc).xz, dir), 0.0, reach);
        tc = (rr * sin(cvg_crack_phi(k, base, rr) - base) - on) / dn;
    }
    let rr = dot((O + rd * tc).xz, dir);
    let rc = clamp(rr, 0.0, reach);
    let fk = f32(k);
    let ph = cvg_crack_phi(k, base, rc);
    let dph = 0.0144 * cos(rc * 0.09 + fk * 1.7) + 0.0186 * cos(rc * 0.31 + fk);
    let tg = normalize(vec2<f32>(cos(ph), sin(ph)) + rc * dph * vec2<f32>(-sin(ph), cos(ph)));
    let s = abs(tg.x * rd.z - tg.y * rd.x);
    let cy = cvg_cyl(rd, -O, reach + 1.5, CVK_Y0 + lift.x, CVK_Y1 + lift.y, lim);
    if (s > 0.4) {
        let hs = CVK_SLAB * 1.3 / s;
        return vec4<f32>(max(tc - hs, cy.x), min(tc + hs, cy.y), tc, s);
    }
    return vec4<f32>(cy.x, cy.y, clamp(tc, cy.x, cy.y), length(rd.xz) * 1.7 + 0.02);
}
fn cvk_fire(v: CvView) -> vec4<f32> {
    let t = v.t;
    let fire = cvg_fire(t);
    if (t < CV_BREAK + 0.3 || fire <= 0.01) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let O = -v.C;
    var sa: array<f32, 7>;
    var sb: array<f32, 7>;
    var key: array<f32, 7>;
    var bases: array<f32, 7>;
    var reaches: array<f32, 7>;
    var rates: array<f32, 7>;
    var hit = false;
    for (var k = 0; k < CVG_CRACKS; k = k + 1) {
        let cr = cvg_crack(k);
        bases[k] = cr.x;
        reaches[k] = cr.y;
        let s = cvk_span(k, cr.x, cr.y, O, v.rd, v.len, cvk_lift_range(k));
        sa[k] = s.x;
        sb[k] = s.y;
        rates[k] = s.w;
        key[k] = select(1.0e9, s.z, s.x < s.y);
        hit = hit || s.x < s.y;
    }
    if (!hit) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let sun = max(frame.sun.y, 0.0);
    let ash_k = cv_k_haze();
    let ashc = vec3<f32>(0.034, 0.03, 0.028) * (0.35 + 0.9 * sun * v.day) + vec3<f32>(0.004);
    let j = ign(floor(v_uv * frame.resolution.xy * 0.5) + vec2<f32>(fract(t * 7.0) * 41.0, 13.0));
    var out = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    for (var n = 0; n < CVG_CRACKS; n = n + 1) {
        var kb = -1;
        var best = 1.0e8;
        for (var k = 0; k < CVG_CRACKS; k = k + 1) {
            if (key[k] < best) {
                best = key[k];
                kb = k;
            }
        }
        if (kb < 0 || out.a < 0.02) {
            break;
        }
        key[kb] = 1.0e9;
        let b = sb[kb];
        let base = bases[kb];
        let reach = reaches[kb];
        let rate = rates[kb];
        let dmin = max(1.1, (b - sa[kb]) / 16.0);
        var tt = sa[kb] + j * max(dmin, 0.015 * sa[kb]);
        let N = 16 + i32(frame.resolution.x < 0.0);
        for (var i = 0; i < N; i = i + 1) {
            if (tt >= b) {
                break;
            }
            let p0 = O + v.rd * tt;
            let r = length(p0.xz);
            let p = vec3<f32>(p0.x, p0.y - cvk_lift(kb, r), p0.z);
            let x = cvk_across(kb, base, p.xz, r);
            let dt = max(dmin, 0.015 * tt);
            if (abs(x) > 5.0) {
                tt = tt + clamp((abs(x) - 4.5) / rate, dt, 25.0);
                continue;
            }
            tt = tt + dt;
            let d = cvk_dens(kb, base, reach, p, r, x, t, fire) * smoothstep(2.0, 9.0, tt - dt);
            let sf = d.x * 1.5;
            let sa2 = d.y * 0.45 * ash_k;
            let sg = sf + sa2;
            if (sg <= 1.0e-3) {
                continue;
            }
            let al = 1.0 - exp(-sg * dt);
            let under = CVK_F1 * 0.35 * exp(-max(p.y, 0.0) / 9.0) * min(fire, 1.5);
            let ce = (cvk_ramp(d.z) * sf + (ashc + under) * sa2) / sg;
            out = vec4<f32>(out.rgb + out.a * ce * al, out.a * (1.0 - al));
            if (out.a < 0.02) {
                break;
            }
        }
    }
    return out;
}
fn cv_cracks_soft(v: CvView) -> vec4<f32> {
    return cvk_fire(v);
}
fn cvk_tex(f: vec2<f32>, s: f32) -> f32 {
    return fh21(floor(f * 16.0) + vec2<f32>(s * 131.0, s * 71.0));
}
fn cvk_magma(f: vec2<f32>, g: f32, t: f32) -> vec3<f32> {
    let q = floor(f * 16.0) / 16.0;
    let n = fvnoise(q * 3.1 + vec2<f32>(t * 0.15, 0.0)) * 0.65 + fvnoise(q * 7.3 - vec2<f32>(0.0, t * 0.2)) * 0.35;
    let vein = smoothstep(0.5, 0.68, n);
    let tx = 0.8 + 0.4 * cvk_tex(f, 5.0);
    return (vec3<f32>(0.2, 0.035, 0.012) * tx + vec3<f32>(1.25, 0.42, 0.06) * vein * g) * (0.5 + 0.5 * g);
}
fn cvk_trench(v: CvView, k: i32, base: f32, reach: f32, P: vec3<f32>, od: f32, glow: f32) -> vec3<f32> {
    let rd = v.rd;
    let anc = anchor_xz();
    let w0 = P.xz + anc;
    var cell = floor(w0);
    let sx = select(-1.0, 1.0, rd.x >= 0.0);
    let sz = select(-1.0, 1.0, rd.z >= 0.0);
    let ix = 1.0 / max(abs(rd.x), 1.0e-5);
    let iz = 1.0 / max(abs(rd.z), 1.0e-5);
    var tmx = (cell.x + max(sx, 0.0) - w0.x) * sx * ix;
    var tmz = (cell.y + max(sz, 0.0) - w0.y) * sz * iz;
    let down = max(-rd.y, 1.0e-4);
    var D = cvk_depth(length(cell + 0.5 - anc)) * od;
    var tau = 0.0;
    var kind = 0;
    var axis = 0;
    for (var i = 0; i < 14; i = i + 1) {
        let tf = D / down;
        let tn = min(tmx, tmz);
        if (tf <= tn) {
            tau = tf;
            kind = 1;
            break;
        }
        tau = tn;
        if (tmx < tmz) {
            cell.x = cell.x + sx;
            tmx = tmx + ix;
            axis = 0;
        } else {
            cell.y = cell.y + sz;
            tmz = tmz + iz;
            axis = 1;
        }
        let cc = cell + 0.5 - anc;
        let Dn = cvk_depth(length(cc)) * od;
        if (!cvk_in(k, base, reach, cc) || tau * down > Dn) {
            kind = 2;
            break;
        }
        D = Dn;
    }
    let h = tau * down;
    let H = P + rd * tau;
    let wy = H.y + v.C.y + frame.camera_position.y;
    var col = vec3<f32>(0.0);
    if (kind == 1) {
        col = cvk_magma(H.xz + anc, glow, v.t);
    } else {
        let f = select(vec2<f32>(H.x + anc.x, wy), vec2<f32>(H.z + anc.y, wy), axis == 0);
        let tx = 0.75 + 0.5 * cvk_tex(f, f32(axis));
        let alb = mix(vec3<f32>(0.2, 0.13, 0.08), vec3<f32>(0.2, 0.19, 0.19), smoothstep(1.0, 1.6, h)) * tx;
        let hot = exp(-max(D - h, 0.0) / 2.2);
        let Ld = (CVK_F1 * 0.6 + CVK_F2 * 2.6 * hot) * glow + vec3<f32>(0.5, 0.56, 0.68) * v.day * exp(-h / 0.7) * 0.35;
        col = alb * Ld + CVK_F1 * exp(-max(D - h, 0.0) / 1.2) * (0.35 + 0.6 * step(0.92, tx - 0.25)) * glow;
    }
    let fill = (1.0 - exp(-tau * 0.45)) * saturate(glow) * 0.6;
    return mix(col, cvk_ramp(0.55 + 0.35 * saturate(h / max(D, 1.0))), fill);
}
fn cvk_up(v: CvView) -> f32 {
    let px = frame.resolution.zw;
    let ua = v_uv + vec2<f32>(px.x, 0.0);
    let ub = v_uv + vec2<f32>(0.0, px.y);
    let a = world_offset(ua, depth_at(ua)) - v.rel;
    let b = world_offset(ub, depth_at(ub)) - v.rel;
    let n = cross(a, b);
    return abs(n.y) / max(length(n), 1.0e-6);
}
fn cvk_land(v: CvView, col: vec3<f32>, fire: f32) -> vec3<f32> {
    let t = v.t;
    let P = v.rel - v.C;
    let r = length(P.xz);
    if (r > CVG_CRACK_R + 20.0) {
        return col;
    }
    let nc = cvk_nearest(P.xz);
    let x = abs(nc.x);
    if (x > 30.0) {
        return col;
    }
    let k = i32(nc.y + 0.5);
    let base = nc.z;
    let reach = nc.w;
    let rc = min(r, reach);
    let fr = cvk_front(k, reach, rc, t);
    let age = t - fr.x;
    let g = smoothstep(0.0, 0.5, age);
    if (g <= 0.0 && fr.z <= 0.0) {
        return col;
    }
    let H = cvk_jet(k, rc, reach, t, fire);
    let sr = cvk_strain(r, t);
    let heat = cvk_heat(k, rc, age, sr, t);
    let I = g * (0.45 + 0.5 * heat + 0.25 * min(fire, 2.0)) * (1.0 + 0.03 * H) * (1.0 - smoothstep(reach, reach + 8.0, r)) * (1.0 + 1.8 * sr + 1.2 * cvk_erupt_wave(r, t));
    let scene = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, v_uv, 0.0).rgb);
    let lift = 1.0 / (1.0 + max(P.y - cvk_lift(k, rc), 0.0) / (5.0 + 0.5 * H));
    let L = (mix(CVK_F1, CVK_F2, max(sr, 0.4 * heat)) * exp(-x / (1.6 * (1.0 + 1.2 * sr))) + mix(CVK_F1, CVK_F2, 0.3) * exp(-x / 9.0) * 0.3) * I * lift;
    var land = scene * (1.0 + L);
    let dug = cvk_terrain() && t > cvk_t1(rc);
    let oy = P.y - cvk_lift(k, rc);
    let onland = !cvk_lift_in() || (oy > -4.0 && oy < 3.5);
    if (x < 12.0 && r < reach + 3.0 && onland) {
        var keep = 1.0;
        if (cvk_terrain()) {
            keep = 1.0 - cv_beat(t, cvk_t1(rc), cvk_t1(rc) + 1.2) * (1.0 - smoothstep(1.0, 2.5, x));
        }
        if (keep > 0.0) {
            let fx = cvk_fracture(v, land, scene, P, r, k, base, reach, nc.x, sr);
            land = mix(land, fx.rgb, keep);
        }
    }
    if (!cvk_terrain() && x < 1.6 && r < reach + 1.0) {
        let anc = anchor_xz();
        let cc = floor(P.xz + anc) + 0.5 - anc;
        if (cvk_in(k, base, reach, cc)) {
            let u = t - cvk_t1(length(cc));
            if (u > 0.0 && cvk_up(v) > 0.9) {
                let q = saturate(u / 0.3);
                let od = 1.0 - (1.0 - q) * (1.0 - q) * (1.0 - q);
                let tr = cvk_trench(v, k, base, reach, P, max(od, 0.05), I);
                land = mix(land, tr, smoothstep(0.0, 0.12, u));
            }
        }
    }
    if (dug && x < 2.5) {
        let deep = saturate(cvk_lift(k, rc) - P.y - 0.5);
        land = land + scene * CVK_F2 * deep * 2.0 * I * exp(-x / 1.2) + CVK_F1 * exp(-x / 1.0) * (0.05 + 0.4 * deep) * I;
    }
    return col + (land - scene) * v.veil;
}
fn cvk_embers(v: CvView, col: vec3<f32>, fire: f32) -> vec3<f32> {
    let t = v.t;
    if (t < CV_BREAK + 0.3 || fire <= 0.02) {
        return col;
    }
    var c = col;
    let draw = cvg_draw(t);
    let O = mix(v.C, v.C + vec3<f32>(0.0, cv_meet_y(t), 0.0), draw);
    let sc = 1.0 - 0.7 * draw;
    let nh = normalize(O.xz + vec2<f32>(1.0e-3, 0.0));
    let n = vec3<f32>(nh.x, 0.0, nh.y);
    let dn = dot(v.rd, n);
    if (dn < 0.08) {
        return c;
    }
    let right = vec3<f32>(-nh.y, 0.0, nh.x);
    let see = mix(v.veil, 1.0, 0.5);
    for (var i = 0; i < 3; i = i + 1) {
        let fi = f32(i);
        let Q = O + n * (fi - 1.0) * 20.0 * sc;
        let th = dot(Q, n) / dn;
        if (th <= 0.5 || th > v.len) {
            continue;
        }
        let Pw = v.rd * th - O;
        let y = (Pw.y + (O.y - v.C.y)) / sc;
        var g = vec2<f32>(dot(Pw, right), Pw.y) / sc;
        if (abs(g.x) > 70.0 || y < -2.0 || y > 75.0) {
            continue;
        }
        g = g + (vec2<f32>(fvnoise(g * 0.06 + vec2<f32>(t * 0.35, fi * 7.0)), fvnoise(g * 0.06 + vec2<f32>(fi * 3.0, t * 0.3 + 5.0))) - 0.5) * 9.0;
        let cell = 2.4 + 0.5 * fi;
        let rise = 9.0 + 4.5 * fi;
        let gy = g.y - rise * t;
        let row = floor(gy / cell);
        let gx = g.x + fh21(vec2<f32>(row, 31.0 + fi)) * cell;
        let id = vec2<f32>(floor(gx / cell), row);
        let h = fh21(id + vec2<f32>(fi * 17.0, 3.0));
        if (h > 0.4) {
            continue;
        }
        let h2 = fh21(id + vec2<f32>(fi * 5.0 + 9.0, 29.0));
        let h3 = fract(h2 * 13.7);
        let ce = (id + 0.15 + 0.7 * vec2<f32>(h2, h3)) * cell;
        let dd = vec2<f32>(gx, gy) - ce;
        let rw = 0.09 + 0.12 * h3;
        let px = max(rw, cvg_px(th) * 0.9);
        let st = 1.0 + rise * 0.025 / px;
        let d2 = (dd.x * dd.x + dd.y * dd.y / (st * st)) * sc * sc;
        let s = exp(-d2 / (px * px)) * (rw / px);
        if (s < 0.004) {
            continue;
        }
        let src = (v.rd * th - v.C).xz;
        let cd = cvg_crack_d(src);
        let rs = length(src);
        let open = cv_beat(t, cvk_t1(rs), cvk_t1(rs) + 0.8);
        let keep = exp(-cd.x / (1.5 + 0.35 * max(y, 0.0))) * open * smoothstep(-2.0, 1.5, y) * exp(-max(y, 0.0) / (20.0 + 25.0 * h2)) * (1.0 - smoothstep(55.0, 75.0, y)) * (1.0 - smoothstep(55.0, 70.0, abs(g.x)));
        let fl = 0.6 + 0.4 * sin(t * (10.0 + 9.0 * h2) + h3 * 40.0);
        let hot = exp(-max(y, 0.0) / 14.0);
        c = c + mix(CVK_F1, CVK_F3, hot * (0.5 + 0.5 * h3)) * s * keep * fl * (2.5 + 1.5 * min(fire, 2.0) + 4.0 * draw + 5.0 * cvg_burst(t - CV_RED0)) * see;
    }
    return c;
}
fn cv_cracks_sharp(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let fire = cvg_fire(v.t);
    if (fire <= 0.0 && v.t > CV_BREAK) {
        return col;
    }
    var c = col;
    if (!v.sky) {
        c = cvk_land(v, c, fire);
    }
    c = cvk_dust(v, c);
    return cvk_embers(v, c, fire);
}
var<private> v_uv: vec2<f32>;
var<private> cv_tune: vec4<f32> = vec4<f32>(1.0);
fn cv_k_glow() -> f32 { return cv_tune.x; }
fn cv_k_burst() -> f32 { return cv_tune.y; }
fn cv_k_flash() -> f32 { return cv_tune.z; }
fn cv_k_haze() -> f32 { return cv_tune.w; }
var<private> cv_tune_dusk: f32 = 1.0;
fn cv_view(in: StageIn, stage: u32) -> CvView {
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
    v_uv = uv;
    cv_tune = vec4<f32>(tune_knob(0u, 1.0), tune_knob(1u, 1.0), tune_knob(2u, 1.0), tune_knob(3u, 1.0));
    cv_tune_dusk = tune_knob(4u, 1.0);
    var v: CvView;
    v.t = cv_clock();
    v.sky = is_sky(d);
    v.rel = world_offset(uv, select(d, 0.5, v.sky));
    v.len = select(1.0e9, length(v.rel), !v.sky);
    v.rd = normalize(world_offset(uv, 0.5));
    v.C = cv_ground();
    v.fade = 1.0 - smoothstep(CV_LEN - CV_FADE, CV_LEN, v.t);
    v.day = saturate(frame.sun.y * 2.5 + 0.35);
    v.veil = 1.0;
    return v;
}
var<private> cv_gveil: f32 = 1.0;
fn cv_soft(v: CvView) -> vec4<f32> {
    let s = cv_sky_soft(v);
    let g = cv_ground_soft(v);
    cv_gveil = g.a;
    return vec4<f32>(s.rgb * g.a + g.rgb, s.a * g.a);
}
fn cv_idle() -> bool {
    return !cv_ready() || intensity_v() <= 0.0;
}
fn cv_dusk(t: f32) -> f32 {
    let gone = 0.3 * cv_beat(t, 0.4, CV_BREAK) + 0.7 * cv_beat(t, CV_BREAK, CV_CROUCH);
    return gone * (1.0 - cv_beat(t, CV_CLOSE - 2.0, CV_END));
}
fn cv_grade(v: CvView, col: vec3<f32>) -> vec3<f32> {
    let k = saturate(cv_dusk(v.t) * v.fade * v.day * cv_tune_dusk);
    if (k <= 0.0) {
        return col;
    }
    var far = v.len;
    if (v.sky) {
        far = min((v.C.y + 420.0) / max(v.rd.y, 0.03), 5000.0);
    }
    let q = (v.rd * far - v.C).xz;
    let sn = cv_seam();
    let across = dot(q, vec2<f32>(-sin(sn), cos(sn)));
    let ql = length(q);
    let wob = 0.5 * sin(atan2(q.y, q.x) * 7.0 + 1.7) * smoothstep(0.0, 0.2 * far + 40.0, ql) + 0.5 * sin(ql * 0.011 + 0.6);
    let side = smoothstep(-1.0, 1.0, (across + wob * 0.04 * far) / (10.0 + 0.05 * far));
    let tint = mix(vec3<f32>(0.26, 0.38, 0.85), vec3<f32>(0.70, 0.17, 0.10), side);
    let lum = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
    let w = select(0.25 + 0.3 * smoothstep(60.0, 500.0, v.len), 1.0, v.sky);
    var c = mix(col, vec3<f32>(lum) * tint * 1.6, w * k) * mix(1.0, select(0.45, 0.30, v.sky), k);
    if (v.sky) {
        let p = q * 0.0035;
        let hz = smoothstep(4500.0, 2200.0, far);
        let ash = mix(0.5, 0.65 * fvnoise(p + vec2<f32>(0.021, 0.013) * v.t) + 0.35 * fvnoise(p * 2.7 - vec2<f32>(0.017, 0.031) * v.t), hz);
        let roll = mix(0.5, smoothstep(0.38, 0.72, ash), hz);
        let low = 1.0 - smoothstep(0.0, 0.45, v.rd.y);
        let nether = c * mix(1.0, mix(1.25, 0.45, roll), k) + vec3<f32>(0.55, 0.12, 0.03) * (0.10 + 0.22 * low) * (1.0 - roll) * k;
        let band = hz * smoothstep(0.45, 0.8, fvnoise(p * vec2<f32>(0.6, 1.9) + vec2<f32>(-0.012, 0.02) * v.t + vec2<f32>(31.7, 7.3)));
        let aether = c * mix(1.0, 0.9 + 0.25 * band, k) + vec3<f32>(0.55, 0.62, 0.75) * 0.10 * band * k;
        let edge = 1.0 - abs(side * 2.0 - 1.0);
        c = mix(aether, nether, side) + vec3<f32>(1.0, 0.8, 0.6) * 0.30 * edge * edge * k * (0.6 + 0.4 * ash);
    }
    return c;
}
fn cv_finish(in: StageIn, v: CvView, soft: vec4<f32>) -> vec4<f32> {
    var col = cv_grade(v, srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0).rgb));
    col = col * soft.a + soft.rgb;
    var w = v;
    w.veil = cv_gveil;
    col = cv_sky_sharp(w, col);
    col = cv_ground_sharp(w, col);
    let srgb = linear_to_srgb(max(col, vec3<f32>(0.0)));
    if (capture() > 2.5) {
        let sp = floor(in.position.xy);
        let chk = fract((sp.x + sp.y) * 0.5);
        let ycc_y = srgb.g * 0.5 + (srgb.r + srgb.b) * 0.25;
        let ycc_co = srgb.r - srgb.b;
        let ycc_cg = srgb.g - (srgb.r + srgb.b) * 0.5;
        return vec4<f32>(ycc_y, select(ycc_cg, ycc_co, chk < 0.25) * 0.5 + 0.5, 0.0, 1.0);
    }
    return vec4<f32>(srgb, 1.0);
}
fn cv_jolt(in: StageIn) -> StageIn {
    let res = frame.resolution.xy;
    let asp = res.x / res.y;
    var o = in;
    let t = cv_clock();
    let me = cv_me();
    let dist = length(me - (cv_ground() + vec3<f32>(0.0, CV_BURST, 0.0)));
    let s = t - CV_HIT - dist / CV_V;
    var off = vec2<f32>(0.0);
    var roll = 0.0;
    var hitz = 0.0;
    if (s > 0.0 && s < 7.0 && intensity_v() > 0.0) {
        let g = clamp(1.5 / (1.0 + dist / 350.0), 0.2, 1.0);
        let hit = 0.034 * g * exp(-s / 0.22) * smoothstep(0.0, 0.015, s);
        let ring = vec2<f32>(0.65 * sin(s * 53.0 + 0.6) + 0.35 * sin(s * 89.0 + 2.1), 0.65 * cos(s * 47.0 + 1.3) + 0.35 * sin(s * 77.0 + 0.4));
        let shud = 0.005 * g * exp(-s / 1.8) * smoothstep(0.08, 0.4, s);
        let sh = vec2<f32>(0.55 * sin(s * 17.0 + 0.3) + 0.3 * sin(s * 29.0 + 1.9), 0.55 * cos(s * 15.0 + 2.2) + 0.3 * sin(s * 31.0 + 0.7));
        off = ring * hit + sh * shud;
        roll = 0.018 * g * exp(-s / 0.3) * sin(s * 41.0 + 0.9) + 0.0025 * g * exp(-s / 1.8) * sin(s * 11.0);
        hitz = hit + shud;
    }
    let dm = length(me - (cv_ground() + vec3<f32>(0.0, CV_MEET_Y, 0.0)));
    let ui = t - CV_MEET - min(dm / CV_IMPACT_V, 4.0);
    if (ui > 0.0 && ui < 1.5 && intensity_v() > 0.0) {
        let g = clamp(1.8 / (1.0 + dm / 300.0), 0.2, 0.9);
        let k = 0.022 * g * exp(-ui / 0.2) * smoothstep(0.0, 0.015, ui);
        off = off + vec2<f32>(0.6 * sin(ui * 51.0 + 0.7) + 0.4 * sin(ui * 83.0), 0.6 * cos(ui * 43.0 + 1.9) + 0.4 * sin(ui * 71.0 + 1.1)) * k;
        roll = roll + 0.009 * g * exp(-ui / 0.25) * sin(ui * 37.0 + 0.4);
        hitz = hitz + k;
    }
    for (var i = 0; i < 6; i = i + 1) {
        let ds = length(me - (cv_ground() + vec3<f32>(0.0, cv_meet_y(cv_surge(i)), 0.0)));
        let u = t - cv_surge(i) - min(ds / CV_RING_V, 4.0);
        if (u > 0.0 && u < 1.2) {
            let g = clamp(1.6 / (1.0 + ds / 250.0), 0.15, 0.7);
            let k = 0.012 * g * exp(-u / 0.18) * smoothstep(0.0, 0.02, u);
            off = off + vec2<f32>(sin(u * 47.0 + f32(i)), cos(u * 41.0 + 2.0 * f32(i))) * k;
            hitz = hitz + k;
        }
    }
    if (hitz <= 0.0) {
        return o;
    }
    let zoom = 1.0 + 2.2 * hitz + 1.1 * abs(roll) * asp;
    var q = (o.uv - 0.5) * vec2<f32>(asp, 1.0) / zoom;
    q = vec2<f32>(q.x * cos(roll) - q.y * sin(roll), q.x * sin(roll) + q.y * cos(roll)) + off;
    o.uv = clamp(q / vec2<f32>(asp, 1.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    o.position = vec4<f32>(o.uv * res, in.position.zw);
    return o;
}
@fragment
fn fs_main(in0: StageIn) -> @location(0) vec4<f32> {
    let in = cv_jolt(in0);
    let v = cv_view(in, 0u);
    if (cv_idle()) {
        return textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0);
    }
    return cv_finish(in, v, cv_soft(v));
}
@group(0) @binding(6) var half_picture: texture_2d<f32>;
@group(0) @binding(7) var half_extra: texture_2d<f32>;
struct CvHalf {
    @location(0) c: vec4<f32>,
    @location(1) e: vec4<f32>,
}
@fragment
fn fs_half(in: StageIn) -> CvHalf {
    let v = cv_view(in, 1u);
    let e = vec4<f32>(min(v.len, 6.0e4), 1.0, 0.0, 0.0);
    if (cv_idle()) {
        return CvHalf(vec4<f32>(0.0, 0.0, 0.0, 1.0), e);
    }
    let s = cv_soft(v);
    return CvHalf(s, vec4<f32>(e.x, cv_gveil, 0.0, 0.0));
}
fn cv_up(pos: vec2<f32>, len: f32) -> vec4<f32> {
    let hs = vec2<i32>(textureDimensions(half_picture));
    let h = floor(pos) * 0.5 - 0.25;
    let i0 = vec2<i32>(floor(h));
    let f = h - floor(h);
    let lp = min(len, 6.0e4);
    var acc = vec4<f32>(0.0);
    var sw = 0.0;
    var near_dz = 1.0e9;
    var near_c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var veil = 0.0;
    var near_veil = 1.0;
    for (var k = 0; k < 4; k = k + 1) {
        let o = vec2<i32>(k & 1, k >> 1u);
        let q = clamp(i0 + o, vec2<i32>(0), hs - vec2<i32>(1));
        let c = textureLoad(half_picture, q, 0);
        let e = textureLoad(half_extra, q, 0);
        let bw = select(1.0 - f.x, f.x, o.x == 1) * select(1.0 - f.y, f.y, o.y == 1);
        let dz = abs(e.x - lp) / max(lp, 1.0);
        let w = bw * exp(-dz * 24.0);
        acc = acc + c * w;
        veil = veil + e.y * w;
        sw = sw + w;
        if (dz < near_dz) {
            near_dz = dz;
            near_c = c;
            near_veil = e.y;
        }
    }
    if (sw < 1.0e-3) {
        cv_gveil = near_veil;
        return near_c;
    }
    cv_gveil = veil / sw;
    return acc / sw;
}
@fragment
fn fs_join(in0: StageIn) -> @location(0) vec4<f32> {
    let in = cv_jolt(in0);
    let v = cv_view(in, 2u);
    if (cv_idle()) {
        return textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0);
    }
    return cv_finish(in, v, cv_up(in.position.xy, v.len));
}
