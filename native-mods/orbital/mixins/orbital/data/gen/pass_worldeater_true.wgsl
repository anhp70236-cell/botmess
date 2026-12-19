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
const WE_R: f32 = 34.0;
const WE_LEN: f32 = 1836.0;
const WE_SPAN: f32 = 260.0;
const WE_APEX: f32 = 250.0;
const WE_SIGN: f32 = 420.0;
const WE_SIGN_T0: f32 = 0.0;
const WE_V_SIGN: f32 = 30.0;
const WE_SIGN_T: f32 = 8.5;
const WE_MOUND_R: f32 = 25.0;
const WE_MOUND_H: f32 = 9.0;
const WE_DOME_T0: f32 = 7.5;
const WE_DOME_LEAD: f32 = 1.5;
const WE_DOME_R: f32 = 45.0;
const WE_DOME_H: f32 = 10.0;
const WE_BREACH: f32 = 9.0;
const WE_BELLOW0: f32 = 12.5;
const WE_BELLOW1: f32 = 14.5;
const WE_BITE: f32 = 19.0;
const WE_TAIL_OUT: f32 = 27.0;
const WE_TAIL_IN: f32 = 31.0;
const WE_SINK0: f32 = 31.0;
const WE_SINK1: f32 = 40.0;
const WE_LEN_S: f32 = 46.0;
const WE_RUN_TURN: f32 = 67.6;
const WE_RUN_DEPTH: f32 = 80.0;
const WE_RUN_MIN: f32 = 160.0;
const WE_RUN_MAX: f32 = 600.0;
const WE_LOOP_D: f32 = 40.0;
const WE_LOOP_R: f32 = 50.0;
const WE_LOOP_ALPHA: f32 = 1.0471975511965976;
const WE_LOOP_LEN: f32 = 446.51914291880917;
const WE_ARCS_MAX: u32 = 6u;
const WE_T_COUNT: u32 = 0u;
const WE_T_MAGIC: u32 = 1u;
const WE_T_SIGN: u32 = 2u;
const WE_T_LEN: u32 = 4u;
const WE_T_T0: u32 = 5u;
const WE_T_V0: u32 = 6u;
const WE_A0: u32 = 16u;
const WE_AW: u32 = 48u;
const WE_R_FROM: u32 = 0u;
const WE_R_TO: u32 = 3u;
const WE_R_APEX: u32 = 6u;
const WE_R_LEN: u32 = 7u;
const WE_R_S: u32 = 8u;
const WE_R_RUN: u32 = 9u;
const WE_R_LOOP: u32 = 9u;
const WE_R_TOUT: u32 = 11u;
const WE_R_VOUT: u32 = 12u;
const WE_R_TIN: u32 = 13u;
const WE_R_VIN: u32 = 14u;
const WE_R_H0: u32 = 15u;
const WE_R_H1: u32 = 16u;
const WE_R_HC: u32 = 17u;
const WE_R_HV: u32 = 18u;
const WE_R_TH: u32 = 19u;
const WE_TN: u32 = 16u;
const WE_R_RUN_LEN: u32 = 36u;
const WE_R_RUN_DIVE: u32 = 37u;
const WE_R_RUN_LAND: u32 = 38u;
const WE_R_RUN_Y: u32 = 39u;
const WE_R_RUN_T: u32 = 40u;
const WE_R_RUN_V: u32 = 41u;
const WE_PATH_END: u32 = 512u;
const WE_BODY_T: u32 = 512u;
const WE_FX_T: u32 = 2048u;
const WE_LAND_T: u32 = 8192u;
const WE_DBG_T: u32 = 16384u;
const WE_EYE_T: u32 = 8704u;
fn we_ss(a: f32, b: f32, x: f32) -> f32 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}
fn we_dir_rule(me: vec3<f32>, seed: f32) -> vec2<f32> {
    let v0 = -me.xz;
    let l = length(v0);
    let v = select(vec2<f32>(0.0, -1.0), v0 / max(l, 1.0e-6), l > 1.0);
    let side = select(-1.0, 1.0, (u32(seed + 0.5) & 1u) == 1u);
    return vec2<f32>(-v.y, v.x) * side;
}
fn we_sign(t: f32) -> vec2<f32> {
    let u = clamp(t / WE_SIGN_T, 0.0, 1.0);
    let g = 1.0 - pow(1.0 - u, 1.7);
    return vec2<f32>(WE_SIGN * g * g * (3.0 - 2.0 * g), WE_MOUND_H * we_ss(0.0, 1.6, t) * (1.0 - we_ss(7.6, 8.6, t)));
}
fn we_dome(t: f32) -> f32 {
    return select(WE_DOME_H * we_ss(WE_DOME_T0, WE_BREACH, t), 0.0, t >= WE_BREACH);
}
fn we_w(i: u32) -> f32 {
    if (i >= arrayLength(&mod_data)) {
        return 0.0;
    }
    return bitcast<f32>(mod_data[i]);
}
fn we_n() -> u32 {
    return min(u32(max(we_w(WE_T_COUNT), 0.0) + 0.5), WE_ARCS_MAX);
}
fn we_aw(i: u32, k: u32) -> f32 {
    return we_w(WE_A0 + i * WE_AW + k);
}
fn we_arch_from(i: u32) -> vec3<f32> {
    return vec3<f32>(we_aw(i, WE_R_FROM), we_aw(i, WE_R_FROM + 1u), we_aw(i, WE_R_FROM + 2u));
}
fn we_arch_to(i: u32) -> vec3<f32> {
    return vec3<f32>(we_aw(i, WE_R_TO), we_aw(i, WE_R_TO + 1u), we_aw(i, WE_R_TO + 2u));
}
fn we_arch_apex(i: u32) -> f32 { return we_aw(i, WE_R_APEX); }
fn we_arch_len(i: u32) -> f32 { return we_aw(i, WE_R_LEN); }
fn we_arch_s0(i: u32) -> f32 { return we_aw(i, WE_R_S); }
fn we_arch_t_out(i: u32) -> f32 { return we_aw(i, WE_R_TOUT); }
fn we_arch_t_in(i: u32) -> f32 { return we_aw(i, WE_R_TIN); }
fn we_arch_hold(i: u32) -> vec4<f32> {
    return vec4<f32>(we_aw(i, WE_R_H0), we_aw(i, WE_R_H1), we_aw(i, WE_R_HC), we_aw(i, WE_R_HV));
}
fn we_s_end() -> f32 {
    let n = we_n();
    if (n == 0u) {
        return 0.0;
    }
    return we_arch_s0(n - 1u) + we_arch_len(n - 1u);
}
fn we_tier() -> u32 {
    return u32(clamp(frame.mod_params[3].w + 0.5, 0.0, 2.0));
}
fn we_detail() -> f32 {
    let t = we_tier();
    if (t >= 2u) {
        return 1.0;
    }
    let s = clamp(1080.0 / max(frame.resolution.y, 1.0), 0.6, 1.0);
    return select(0.5 * s, s, t == 1u);
}
var<private> we_o: vec3<f32>;
var<private> we_sdir: vec2<f32>;
fn we_begin() {
    let cam = frame.camera_position.xyz;
    we_o = (vec3<f32>(frame.mod_params[1].x, frame.mod_params[2].w + 1.0, frame.mod_params[1].y) - cam) - frame.camera_rest.xyz;
    if (we_w(WE_T_MAGIC) > 0.5) {
        we_sdir = vec2<f32>(we_w(WE_T_SIGN), we_w(WE_T_SIGN + 1u));
    } else {
        let me = (frame.mod_params[3].xyz - cam) - frame.camera_rest.xyz - we_o;
        we_sdir = we_dir_rule(me, frame.mod_params[2].x);
    }
}
struct WePt {
    p: vec3<f32>,
    t: vec3<f32>,
}
fn we_herm(p0: f32, m0: f32, p1: f32, m1: f32, u: f32) -> f32 {
    let u2 = u * u;
    let u3 = u2 * u;
    return (2.0 * u3 - 3.0 * u2 + 1.0) * p0 + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * p1 + (u3 - u2) * m1;
}
fn we_arch_at(i: u32, sp: f32) -> WePt {
    let f = we_arch_from(i);
    let to = we_arch_to(i);
    let dd = to.xz - f.xz;
    let w = max(length(dd), 1.0e-4);
    let d = dd / w;
    let ax = 0.5 * w;
    let by = we_arch_apex(i);
    let h = we_arch_len(i) / f32(WE_TN);
    let x = clamp(sp / h, 0.0, f32(WE_TN));
    let k = min(u32(x), WE_TN - 1u);
    let t0 = we_aw(i, WE_R_TH + k);
    let t1 = we_aw(i, WE_R_TH + k + 1u);
    let m0 = h / max(length(vec2<f32>(ax * sin(t0), by * cos(t0))), 1.0e-6);
    let m1 = h / max(length(vec2<f32>(ax * sin(t1), by * cos(t1))), 1.0e-6);
    let th = we_herm(t0, m0, t1, m1, x - f32(k));
    let s = sin(th);
    let c = cos(th);
    let along = ax * (1.0 - c);
    let p = vec3<f32>(f.x + d.x * along, f.y + (to.y - f.y) * 0.5 * (1.0 - c) + by * s, f.z + d.y * along);
    let tg = normalize(vec3<f32>(d.x * ax * s, (to.y - f.y) * 0.5 * s + by * c, d.y * ax * s));
    return WePt(p, tg);
}
fn we_run_from(i: u32) -> vec3<f32> {
    return vec3<f32>(we_aw(i, WE_R_RUN), we_aw(i, WE_R_RUN_LAND), we_aw(i, WE_R_RUN + 1u));
}
fn we_run_y(i: u32) -> f32 { return we_aw(i, WE_R_RUN_Y); }
fn we_run_len(i: u32) -> f32 { return we_aw(i, WE_R_RUN_LEN); }
fn we_run_dive(i: u32) -> bool { return we_aw(i, WE_R_RUN_DIVE) > 0.5; }
fn we_run_s(i: u32) -> f32 { return we_arch_s0(i) - we_run_len(i); }
fn we_run_at(i: u32, u0: f32) -> WePt {
    let rt = WE_RUN_TURN;
    let q = 1.5707963 * rt;
    let st = we_run_from(i);
    let a = we_arch_from(i);
    let dd = a.xz - st.xz;
    let hd = max(length(dd), 1.0e-4);
    let e = dd / hd;
    let y = we_run_y(i);
    var u = u0;
    var x0 = 0.0;
    if (we_run_dive(i)) {
        let v1 = st.y - (y + rt);
        if (u < v1) {
            return WePt(vec3<f32>(st.x, st.y - u, st.z), vec3<f32>(0.0, -1.0, 0.0));
        }
        u = u - v1;
        if (u < q) {
            let s = sin(u / rt);
            let c = cos(u / rt);
            let x = rt - rt * c;
            return WePt(vec3<f32>(st.x + e.x * x, y + rt - rt * s, st.z + e.y * x), vec3<f32>(e.x * s, -c, e.y * s));
        }
        u = u - q;
        x0 = rt;
    }
    let lv = hd - rt - x0;
    if (u < lv) {
        let x = x0 + u;
        return WePt(vec3<f32>(st.x + e.x * x, y, st.z + e.y * x), vec3<f32>(e.x, 0.0, e.y));
    }
    u = u - lv;
    if (u < q) {
        let s = sin(u / rt);
        let c = cos(u / rt);
        let x = hd - rt + rt * s;
        return WePt(vec3<f32>(st.x + e.x * x, y + rt - rt * c, st.z + e.y * x), vec3<f32>(e.x * c, s, e.y * c));
    }
    u = u - q;
    return WePt(vec3<f32>(a.x, y + rt + u, a.z), vec3<f32>(0.0, 1.0, 0.0));
}
fn we_loop_at(k: vec3<f32>, e: vec2<f32>, u: f32) -> WePt {
    let d0 = WE_LOOP_D;
    let r = WE_LOOP_R;
    let al = WE_LOOP_ALPHA;
    let l1 = r * al;
    let l2 = r * (3.14159265 + 2.0 * al);
    var q = vec4<f32>(0.0, d0 - u, 0.0, -1.0);
    if (u >= d0 + 2.0 * l1 + l2) {
        q = vec4<f32>(0.0, u - (d0 + 2.0 * l1 + l2), 0.0, 1.0);
    } else if (u >= d0 + l1 + l2) {
        let f = al - (u - d0 - l1 - l2) / r;
        q = vec4<f32>(-r + r * cos(f), -r * sin(f), sin(f), cos(f));
    } else if (u >= d0 + l1) {
        let b = al - (u - d0 - l1) / r;
        q = vec4<f32>(r * cos(b), -2.0 * r * sin(al) + r * sin(b), sin(b), -cos(b));
    } else if (u >= d0) {
        let f = (u - d0) / r;
        q = vec4<f32>(r - r * cos(f), -r * sin(f), sin(f), -cos(f));
    }
    let n = vec3<f32>(k.x, k.y - d0, k.z);
    return WePt(n + vec3<f32>(e.x * q.x, q.y, e.y * q.x), normalize(vec3<f32>(e.x * q.z, q.w, e.y * q.z)));
}
fn we_pt(s: f32) -> WePt {
    let n = we_n();
    if (n == 0u) {
        return WePt(vec3<f32>(0.0, s, 0.0), vec3<f32>(0.0, 1.0, 0.0));
    }
    for (var i = 0u; i < n; i = i + 1u) {
        let s0 = we_arch_s0(i);
        if (s < s0) {
            return we_run_at(i, s - (s0 - we_run_len(i)));
        }
        if (s <= s0 + we_arch_len(i)) {
            return we_arch_at(i, s - s0);
        }
    }
    let k = we_arch_to(n - 1u);
    return WePt(vec3<f32>(k.x, k.y - (s - we_s_end()), k.z), vec3<f32>(0.0, -1.0, 0.0));
}
fn we_point(s: f32) -> vec3<f32> {
    return we_pt(s).p;
}
fn we_tangent(s: f32) -> vec3<f32> {
    return we_pt(s).t;
}
fn we_at(s: f32) -> vec3<f32> {
    return we_o + we_pt(s).p;
}
fn we_eye_s(t: f32) -> f32 {
    let n = u32(clamp(we_w(WE_EYE_T + 2u), 0.0, 64.0));
    if (n == 0u) {
        return 0.0;
    }
    let b = WE_EYE_T + 24u;
    if (t <= we_w(b)) {
        return we_w(b + 1u);
    }
    for (var i = 1u; i < n; i = i + 1u) {
        let t1 = we_w(b + 3u * i);
        if (t < t1) {
            let t0 = we_w(b + 3u * i - 3u);
            let dt = max(t1 - t0, 1.0e-6);
            return we_herm(we_w(b + 3u * i - 2u), we_w(b + 3u * i - 1u) * dt, we_w(b + 3u * i + 1u), we_w(b + 3u * i + 2u) * dt, (t - t0) / dt);
        }
    }
    return we_w(b + 3u * n - 2u);
}
fn we_eye_v3(i: u32) -> vec3<f32> {
    return vec3<f32>(we_w(WE_EYE_T + i), we_w(WE_EYE_T + i + 1u), we_w(WE_EYE_T + i + 2u));
}
fn we_eye_fly(t: f32, dv: bool) -> vec4<f32> {
    let t0 = we_w(WE_EYE_T + 8u);
    if (t0 <= 0.0 || t < t0) {
        return vec4<f32>(0.0);
    }
    let d = max(we_w(WE_EYE_T + 1u) - t0, 1.0e-3);
    let u = clamp((t - t0) / d, 0.0, 1.0);
    let u2 = u * u;
    let u3 = u2 * u;
    var h = vec4<f32>(2.0 * u3 - 3.0 * u2 + 1.0, (u3 - 2.0 * u2 + u) * d, -2.0 * u3 + 3.0 * u2, (u3 - u2) * d);
    if (dv) {
        h = vec4<f32>((6.0 * u2 - 6.0 * u) / d, 3.0 * u2 - 4.0 * u + 1.0, (6.0 * u - 6.0 * u2) / d, 3.0 * u2 - 2.0 * u);
    }
    return vec4<f32>(h.x * we_eye_v3(9u) + h.y * we_eye_v3(12u) + h.z * we_eye_v3(15u) + h.w * we_eye_v3(18u), 1.0);
}
fn we_eye(t: f32) -> vec4<f32> {
    let t0 = we_w(WE_EYE_T);
    if (t0 <= 0.0) {
        return vec4<f32>(0.0);
    }
    let f = we_eye_fly(t, false);
    if (f.w > 0.5) {
        return vec4<f32>(f.xyz, select(0.0, 1.0, t <= we_w(WE_EYE_T + 1u)));
    }
    let st = vec3<f32>(we_w(WE_EYE_T + 5u), we_w(WE_EYE_T + 6u), we_w(WE_EYE_T + 7u));
    let u = clamp((t - t0 - we_w(WE_EYE_T + 3u)) / max(we_w(WE_EYE_T + 4u), 1.0e-3), 0.0, 1.0);
    let m = u * u * u * (u * (6.0 * u - 15.0) + 10.0);
    return vec4<f32>(mix(st, we_point(we_eye_s(t)), m), select(0.0, 1.0, t >= t0 && t <= we_w(WE_EYE_T + 1u)));
}
fn we_eye_dir(t: f32) -> vec3<f32> {
    let f = we_eye_fly(t, true);
    if (f.w > 0.5) {
        return normalize(f.xyz);
    }
    return we_tangent(we_eye_s(t));
}
fn we_knot(i: u32, j: u32) -> vec3<f32> {
    let s0 = we_arch_s0(i);
    if (j == 0u) {
        return vec3<f32>(we_aw(i, WE_R_TOUT), s0, we_aw(i, WE_R_VOUT));
    }
    if (j == 3u) {
        return vec3<f32>(we_aw(i, WE_R_TIN), s0 + we_arch_len(i), we_aw(i, WE_R_VIN));
    }
    let h = we_arch_hold(i);
    if (h.x < 0.0) {
        return vec3<f32>(-1.0, 0.0, 0.0);
    }
    let half = 0.5 * h.w * (h.y - h.x);
    return select(vec3<f32>(h.y, s0 + h.z + half, h.w), vec3<f32>(h.x, s0 + h.z - half, h.w), j == 1u);
}
fn we_head_sv(t: f32) -> vec2<f32> {
    let n = we_n();
    if (n == 0u) {
        return vec2<f32>(-1.0e4, 0.0);
    }
    var a = vec3<f32>(we_aw(0u, WE_R_RUN_T), we_run_s(0u), we_aw(0u, WE_R_RUN_V));
    if (t <= a.x) {
        return vec2<f32>(a.y + a.z * (t - a.x), a.z);
    }
    for (var i = 0u; i < n; i = i + 1u) {
        for (var j = 0u; j < 4u; j = j + 1u) {
            let b = we_knot(i, j);
            if (b.x < 0.0) {
                continue;
            }
            if (t <= b.x) {
                let dt = b.x - a.x;
                let u = clamp((t - a.x) / dt, 0.0, 1.0);
                let u2 = u * u;
                let s = we_herm(a.y, a.z * dt, b.y, b.z * dt, u);
                let v = ((6.0 * u2 - 6.0 * u) * a.y + (3.0 * u2 - 4.0 * u + 1.0) * a.z * dt + (-6.0 * u2 + 6.0 * u) * b.y + (3.0 * u2 - 2.0 * u) * b.z * dt) / dt;
                return vec2<f32>(s, v);
            }
            a = b;
        }
    }
    return vec2<f32>(a.y + a.z * (t - a.x), a.z);
}
fn we_head(t: f32) -> f32 {
    return we_head_sv(t).x;
}
fn we_head_v(t: f32) -> f32 {
    return we_head_sv(t).y;
}
fn we_time_at(s: f32) -> f32 {
    var lo = -200.0;
    var hi = 400.0;
    for (var k = 0; k < 28; k = k + 1) {
        let m = 0.5 * (lo + hi);
        if (we_head(m) < s) {
            lo = m;
        } else {
            hi = m;
        }
    }
    return 0.5 * (lo + hi);
}
struct WeMnd {
    at: vec3<f32>,
    h: f32,
    dome: f32,
    dome_at: vec3<f32>,
    arch: i32,
}
fn we_mound(t: f32) -> WeMnd {
    var out = WeMnd(vec3<f32>(0.0), 0.0, 0.0, vec3<f32>(0.0), -1);
    let s = we_head(t);
    let n = we_n();
    for (var i = 0u; i < n; i = i + 1u) {
        let s0 = we_arch_s0(i);
        if (s > s0 + we_arch_len(i)) {
            continue;
        }
        if (s >= s0 || (i > 0u && s < we_run_s(i))) {
            return out;
        }
        let p = we_run_at(i, s - we_run_s(i)).p;
        let st = we_run_from(i);
        let a = we_arch_from(i);
        let ex = a.xz - st.xz;
        let f = clamp(dot(p.xz - st.xz, ex) / max(dot(ex, ex), 1.0e-9), 0.0, 1.0);
        let rt = we_aw(i, WE_R_RUN_T);
        let t_out = we_arch_t_out(i);
        let rise = select(we_ss(rt, rt + 1.6, t), we_ss(rt + 0.5, rt + 2.1, t), we_run_dive(i));
        out.at = vec3<f32>(p.x, mix(st.y, a.y, f), p.z);
        out.h = WE_MOUND_H * rise * (1.0 - we_ss(t_out - 1.4, t_out - 0.4, t));
        out.dome = WE_DOME_H * we_ss(t_out - WE_DOME_LEAD, t_out, t);
        out.dome_at = a;
        out.arch = i32(i);
        return out;
    }
    return out;
}
const WE_MISS: f32 = 1.0e9;
const WB_L: f32 = 17.0;
const WB_HEAD: f32 = 58.0;
const WB_HINGE: f32 = 40.0;
const WB_RT: f32 = 17.0;
const WB_RC: f32 = 27.5;
const WB_RB: f32 = 37.5;
const WB_NP: f32 = 12.0;
const WB_NECK: f32 = 240.0;
const WB_LOOK_MAX: f32 = 0.9;
const WB_PET_L: f32 = 46.0;
const WB_PET_R: f32 = 29.0;
const WB_PHI_SHUT: f32 = -0.52;
const WB_PHI_OPEN: f32 = 0.95;
const WB_PHI_GAPE: f32 = 1.32;
const WB_STRIP_B: f32 = 210.0;
const WB_LOD: f32 = 400.0;
const WB_SWAY: f32 = 4.5;
const WB_HEAVE: f32 = 2.5;
const WB_PERI: f32 = 2.0;
const WB_TEAL: vec3<f32> = vec3<f32>(0.10, 0.75, 0.80);
const WB_SOUL: vec3<f32> = vec3<f32>(0.25, 0.85, 1.6);
const WB_M_PLATE: u32 = 0u;   // the armour plates (stone)
const WB_M_JOINT: u32 = 1u;   // the joints between rings (tuff, deepslate)
const WB_M_SCULK: u32 = 2u;   // sculk in the seams and veins (glows teal)
const WB_M_TOOTH: u32 = 3u;   // teeth (bone, calcite, dripstone)
const WB_M_GUM: u32 = 4u;     // the mouth's rim
const WB_M_PETAL: u32 = 5u;   // a jaw petal's outside
const WB_M_PETAL_IN: u32 = 6u; // a jaw petal's inside (lit by the throat)
const WB_M_THROAT: u32 = 7u;  // the throat's wall (inside the body)
const WB_M_LAND: u32 = 8u;    // the land on its back (grass, dirt, oak)
const WB_B_TILES: u32 = 0u;
const WB_B_COBBLED: u32 = 1u;
const WB_B_PBLACK: u32 = 2u;
const WB_B_DBRICKS: u32 = 3u;
const WB_B_PBBRICKS: u32 = 4u;
const WB_B_CRACKED: u32 = 5u;
const WB_B_TUFF: u32 = 6u;
const WB_B_SCULK: u32 = 7u;
const WB_B_DEEPSLATE: u32 = 8u;
const WB_B_BONE: u32 = 9u;
const WB_B_CALCITE: u32 = 10u;
const WB_B_DRIP: u32 = 11u;
const WB_B_GRASS: u32 = 13u;
const WB_B_DIRT: u32 = 14u;
const WB_B_LEAVES: u32 = 15u;
const WB_B_LOG: u32 = 16u;
const WB_B_BLACK: u32 = 17u;
const WB_B_BASALT: u32 = 18u;
const WB_B_CHISEL: u32 = 19u;
const WB_B_PDEEP: u32 = 20u;
const WB_NB: u32 = 22u;
const WB_BK0: u32 = 4u;
const WB_BKW: u32 = 12u;
@group(0) @binding(8) var block_sprites: texture_2d_array<f32>;
@group(0) @binding(9) var block_sampler: sampler;
struct WeHit {
    d: f32,
    p: vec3<f32>,
    n: vec3<f32>,
    mat: u32,
    glow: f32,
    b: f32,
    blk: u32,
    face: u32,
    uv: vec2<f32>,
    ao: f32,
    sh: f32,
    mouth: f32,
    tone: f32,
    ns: vec3<f32>,
    inside: f32,
}
fn wb_miss() -> WeHit {
    return WeHit(WE_MISS, vec3<f32>(0.0), vec3<f32>(0.0, 1.0, 0.0), 0u, 0.0, 0.0, 0u, 2u, vec2<f32>(0.0), 1.0, 1.0, 0.0, 1.0, vec3<f32>(0.0, 1.0, 0.0), 0.0);
}
fn wb_hu(a: u32, b: u32, c: u32) -> u32 {
    return pcg(a ^ pcg(b ^ pcg(c + 0x9E3779B9u)));
}
fn wb_h(a: u32, b: u32, c: u32) -> f32 {
    return f32(wb_hu(a, b, c) >> 8u) * (1.0 / 16777216.0);
}
fn wb_hc(c: vec3<f32>, k: u32) -> f32 {
    let i = vec3<u32>(vec3<i32>(floor(c)) + vec3<i32>(8192));
    return wb_h(i.x ^ (k * 0x632BE5ABu), i.y + (i.z << 14u), k);
}
fn wb_rot(v: vec3<f32>, a: vec3<f32>, ang: f32) -> vec3<f32> {
    let c = cos(ang);
    let s = sin(ang);
    return v * c + cross(a, v) * s + a * dot(a, v) * (1.0 - c);
}
struct WbFr {
    p: vec3<f32>,
    x: vec3<f32>,
    y: vec3<f32>,
    z: vec3<f32>,
    k: vec3<f32>,
}
var<private> wb_ready: f32 = -1.0e9;
var<private> wb_ok: bool = false;
var<private> wb_n: u32 = 0u;
var<private> wb_sh: f32 = 0.0;
var<private> wb_s0: array<f32, 6>;
var<private> wb_s1: array<f32, 6>;
var<private> wb_pl: array<vec3<f32>, 6>;
var<private> wb_af: array<vec3<f32>, 6>;
var<private> wb_at: array<vec3<f32>, 6>;
var<private> wb_ad: array<vec4<f32>, 6>;
var<private> wb_open: f32 = 0.0;
var<private> wb_gape: f32 = 0.0;
var<private> wb_alpha: f32 = 0.0;
var<private> wb_axis: vec3<f32> = vec3<f32>(0.0, 1.0, 0.0);
var<private> wb_pivot: vec3<f32>;
var<private> wb_ho: vec3<f32>;
var<private> wb_hx: vec3<f32>;
var<private> wb_hy: vec3<f32>;
var<private> wb_hz: vec3<f32>;
var<private> wb_phi: array<f32, 6>;
var<private> wb_psi: vec3<f32>;
var<private> wb_glow: f32 = 0.0;
var<private> wb_strip_t: vec2<f32> = vec2<f32>(9.6, 14.0);
var<private> wb_t: f32 = 0.0;
var<private> wb_z: i32 = 0;
var<private> wb_zu: u32 = 0u;
fn wb_plane(i: u32) -> vec3<f32> {
    let dd = we_arch_to(i).xz - we_arch_from(i).xz;
    let d = dd / max(length(dd), 1.0e-4);
    return vec3<f32>(-d.y, 0.0, d.x);
}
fn wb_slerp_h(a: vec3<f32>, b: vec3<f32>, u: f32) -> vec3<f32> {
    let ang = atan2(a.z * b.x - a.x * b.z, dot(a, b));
    return wb_rot(a, vec3<f32>(0.0, 1.0, 0.0), ang * u);
}
fn wb_frame_of(p: vec3<f32>, x: vec3<f32>, z0: vec3<f32>, k: vec3<f32>) -> WbFr {
    let z = normalize(z0 - x * dot(z0, x));
    return WbFr(p, x, cross(z, x), z, k);
}
fn wb_fr(s: f32) -> WbFr {
    let n = wb_n;
    if (n == 0u) {
        return wb_frame_of(vec3<f32>(0.0, s, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(0.0));
    }
    var ri = n;
    for (var i = 0u; i < n; i = i + 1u) {
        let s0 = wb_s0[i];
        let s1 = wb_s1[i];
        if (s < s0) {
            ri = i;
            break;
        }
        if (s <= s1) {
            let f = wb_af[i];
            let to = wb_at[i];
            let ad = wb_ad[i];
            let d = ad.xy;
            let ax = ad.z;
            let by = ad.w;
            let h = (s1 - s0) / f32(WE_TN);
            let xq = clamp((s - s0) / h, 0.0, f32(WE_TN));
            let k = min(u32(xq), WE_TN - 1u);
            let t0 = we_aw(i, WE_R_TH + k);
            let t1 = we_aw(i, WE_R_TH + k + 1u);
            let m0 = h / max(length(vec2<f32>(ax * sin(t0), by * cos(t0))), 1.0e-6);
            let m1 = h / max(length(vec2<f32>(ax * sin(t1), by * cos(t1))), 1.0e-6);
            let th = we_herm(t0, m0, t1, m1, xq - f32(k));
            let sn = sin(th);
            let cs = cos(th);
            let sh = to.y - f.y;
            let along = ax * (1.0 - cs);
            let p = vec3<f32>(f.x + d.x * along, f.y + sh * 0.5 * (1.0 - cs) + by * sn, f.z + d.y * along);
            let pt = vec3<f32>(d.x * ax * sn, sh * 0.5 * sn + by * cs, d.y * ax * sn);
            let ptt = vec3<f32>(d.x * ax * cs, sh * 0.5 * cs - by * sn, d.y * ax * cs);
            let l2 = max(dot(pt, pt), 1.0e-6);
            let tg = pt * inverseSqrt(l2);
            let kv = (ptt - tg * dot(ptt, tg)) / l2;
            return wb_frame_of(p, tg, wb_pl[i], kv);
        }
    }
    var side = wb_pl[n - 1u];
    if (ri == n) {
        let d = wb_at[n - 1u];
        return wb_frame_safe(vec3<f32>(d.x, d.y - (s - wb_s1[n - 1u]), d.z), vec3<f32>(0.0, -1.0, 0.0), side);
    }
    let rs = we_run_s(ri);
    let prev = select(wb_sign_plane(), wb_pl[max(ri, 1u) - 1u], ri > 0u);
    let len = wb_s0[ri] - rs;
    side = wb_slerp_h(prev, wb_pl[ri], we_ss(rs + min(50.0, 0.3 * len), wb_s0[ri] - min(50.0, 0.3 * len), s));
    if (s < rs) {
        let st = we_run_from(0u);
        let e = normalize(wb_af[0].xz - st.xz + vec2<f32>(1.0e-4, 0.0));
        let d = rs - s;
        return wb_frame_safe(vec3<f32>(st.x - e.x * d, we_run_y(0u), st.z - e.y * d), vec3<f32>(e.x, 0.0, e.y), side);
    }
    let q = we_run_at(ri, s - rs);
    return wb_frame_safe(q.p, q.t, side);
}
fn wb_sign_plane() -> vec3<f32> {
    return vec3<f32>(-we_sdir.y, 0.0, we_sdir.x);
}
fn wb_frame_safe(p: vec3<f32>, x: vec3<f32>, z0: vec3<f32>) -> WbFr {
    var z = z0;
    if (abs(dot(z0, x)) > 0.95) {
        z = normalize(cross(x, vec3<f32>(0.0, 1.0, 0.0)) + vec3<f32>(1.0e-4, 0.0, 0.0));
    }
    return wb_frame_of(p, x, z, vec3<f32>(0.0));
}
fn wb_sway(s: f32) -> vec2<f32> {
    var env = 0.0;
    var flick = 0.0;
    let b = wb_sh - s;
    let tail = wb_sh - WE_LEN;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        let s0 = wb_s0[i];
        let s1 = wb_s1[i];
        if (s >= s0 && s <= s1) {
            env = we_ss(8.0, 110.0, min(s - s0, s1 - s));
            let u = tail - s0;
            if (u > -6.0 && u < 600.0) {
                let m = clamp((b - (WE_LEN - 150.0)) / 150.0, 0.0, 1.0);
                let a = 10.0 * exp(-u / 120.0) * we_ss(-6.0, 20.0, u);
                flick = a * m * m * sin(m * 4.2 - u / 15.0) * we_ss(0.0, 30.0, s - s0);
            }
        }
    }
    let t = wb_t;
    let a1 = b * TAU / 320.0 - 1.7 * t + 1.3;
    let a2 = b * TAU / 130.0 + 2.3 * t;
    let a3 = b * TAU / 240.0 - 1.3 * t + 0.4;
    wb_sway_d = -env * vec2<f32>(WB_SWAY * cos(a1) * TAU / 320.0 + 1.4 * cos(a2) * TAU / 130.0, WB_HEAVE * cos(a3) * TAU / 240.0);
    let z = env * (WB_SWAY * sin(a1) + 1.4 * sin(a2)) + flick;
    let y = env * WB_HEAVE * sin(a3);
    return vec2<f32>(z, y);
}
var<private> wb_sway_d: vec2<f32>;
fn wb_bendw(b: f32) -> f32 {
    return we_ss(WB_NECK, WB_HINGE, b);
}
fn wb_frame(s: f32) -> WbFr {
    let f = wb_fr(s);
    let sw = wb_sway(s);
    let dw = wb_sway_d;
    var p = f.p + f.z * sw.x + f.y * sw.y;
    var x = normalize(f.x + f.z * dw.x + f.y * dw.y);
    var z = normalize(f.z - x * dot(f.z, x));
    var y = cross(z, x);
    var k = f.k;
    let b = wb_sh - s;
    if (wb_alpha > 1.0e-4 && b < WB_NECK) {
        let ang = wb_alpha * wb_bendw(b);
        p = wb_pivot + wb_rot(p - wb_pivot, wb_axis, ang);
        x = wb_rot(x, wb_axis, ang);
        y = wb_rot(y, wb_axis, ang);
        z = wb_rot(z, wb_axis, ang);
        k = wb_rot(k, wb_axis, ang);
        let da = wb_alpha * (wb_bendw(b - 1.0) - wb_bendw(b + 1.0)) * 0.5;
        k = k + cross(wb_axis, x) * da;
    }
    return WbFr(p, x, y, z, k);
}
fn wb_ring_b(k: i32) -> f32 {
    let b0 = WB_HEAD + (f32(k) + 0.5) * WB_L;
    return b0 + WB_PERI * sin(TAU * b0 / 110.0 - 2.6 * wb_t);
}
fn wb_taper(b: f32) -> f32 {
    return mix(0.22, 1.0, pow(we_ss(0.0, 150.0, WE_LEN - b), 0.7));
}
fn wb_strip(b: f32) -> f32 {
    if (b > WB_STRIP_B) {
        return 0.0;
    }
    return (1.0 - we_ss(wb_strip_t.x, wb_strip_t.y, wb_t)) * we_ss(WB_STRIP_B, 130.0, b);
}
fn wb_setup_core(t: f32) {
    if (t == wb_ready) {
        return;
    }
    wb_ready = t;
    wb_setup_lite(t);
    if (!wb_ok) {
        return;
    }
    for (var i = 0u; i < wb_n; i = i + 1u) {
        wb_s0[i] = we_arch_s0(i);
        wb_s1[i] = wb_s0[i] + we_arch_len(i);
        wb_pl[i] = wb_plane(i);
        let f = we_arch_from(i);
        let to = we_arch_to(i);
        let dd = to.xz - f.xz;
        let w = max(length(dd), 1.0e-4);
        wb_af[i] = f;
        wb_at[i] = to;
        wb_ad[i] = vec4<f32>(dd / w, 0.5 * w, we_arch_apex(i));
    }
}
var<private> wb_ready_l: f32 = -1.0e9;
fn wb_setup_lite(t: f32) {
    if (t == wb_ready_l) {
        return;
    }
    wb_ready_l = t;
    wb_t = t;
    wb_z = select(0, 1, frame.time.x < -1.0);
    wb_zu = u32(wb_z);
    wb_n = we_n();
    wb_ok = wb_n > 0u;
    if (!wb_ok) {
        return;
    }
    wb_sh = we_head(t);
    var op = 0.0;
    var gp = 0.0;
    var lk = 0.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        let h = we_arch_hold(i);
        if (h.x >= 0.0) {
            op = max(op, we_ss(h.x - 0.35, h.x + 0.55, t) * (1.0 - we_ss(h.y - 0.25, h.y + 0.7, t)));
            lk = max(lk, we_ss(h.x - 0.7, h.x + 0.9, t) * (1.0 - we_ss(h.y - 0.2, h.y + 1.1, t)));
            let ti = we_arch_t_in(i);
            gp = max(gp, we_ss(ti - 1.15, ti - 0.3, t) * (1.0 - we_ss(ti + 0.05, ti + 0.6, t)));
        }
    }
    let spit = we_w(WE_BODY_T + 2u);
    if (spit > 0.0) {
        gp = max(gp, we_ss(spit - 0.7, spit - 0.15, t) * (1.0 - we_ss(spit + 0.9, spit + 1.7, t)));
    }
    wb_open = op;
    wb_gape = gp;
    wb_strip_t = vec2<f32>(we_arch_t_out(0u) + 0.6, max(14.0, we_arch_t_out(0u) + 3.0));
    wb_psi = vec3<f32>(0.14 * t, -0.19 * t + 0.3, 0.25 * t + 0.1);
    wb_glow = 0.25 + 1.2 * max(op, gp) + 0.35 * op * (0.5 + 0.5 * sin(TAU * 2.3 * t));
    wb_alpha = 0.0;
}
var<private> wb_ready_h: f32 = -1.0e9;
fn wb_setup(t: f32) {
    wb_setup_core(t);
    if (!wb_ok || t == wb_ready_h) {
        return;
    }
    wb_ready_h = t;
    let op = wb_open;
    let gp = wb_gape;
    var lk = 0.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        let h = we_arch_hold(i);
        if (h.x >= 0.0) {
            lk = max(lk, we_ss(h.x - 0.7, h.x + 0.9, t) * (1.0 - we_ss(h.y - 0.2, h.y + 1.1, t)));
        }
    }
    wb_alpha = 0.0;
    var hf = wb_frame(wb_sh - WB_HINGE);
    if (lk > 1.0e-3) {
        let sp = wb_sh - WB_NECK;
        let pv = wb_fr(sp);
        let sv = wb_sway(sp);
        wb_pivot = pv.p + pv.z * sv.x + pv.y * sv.y;
        let hp = hf.p;
        let g = normalize(-we_o - hp);
        let c = clamp(dot(hf.x, g), -1.0, 1.0);
        let ax = cross(hf.x, g);
        if (length(ax) > 1.0e-4) {
            wb_axis = normalize(ax);
            var inland = 0.0;
            for (var i = 0u; i < wb_n; i = i + 1u) {
                if (sp >= wb_s0[i] && sp <= wb_s1[i]) {
                    inland = we_ss(0.0, 60.0, min(sp - wb_s0[i], wb_s1[i] - sp));
                }
            }
            wb_alpha = min(acos(c), WB_LOOK_MAX) * lk * inland * we_ss(60.0, 160.0, length(we_o + hp));
        }
    }
    if (wb_alpha > 1.0e-4) {
        let ang = wb_alpha * wb_bendw(WB_HINGE);
        hf.p = wb_pivot + wb_rot(hf.p - wb_pivot, wb_axis, ang);
        hf.x = wb_rot(hf.x, wb_axis, ang);
        hf.y = wb_rot(hf.y, wb_axis, ang);
        hf.z = wb_rot(hf.z, wb_axis, ang);
    }
    let sk = 0.012 * op;
    let a1 = sk * sin(29.0 * t) + 0.6 * sk * sin(47.0 * t + 1.3);
    let a2 = sk * sin(33.0 * t + 1.0) + 0.6 * sk * sin(41.0 * t + 0.2);
    let hx = normalize(hf.x + hf.y * a1 + hf.z * a2);
    let hz = normalize(hf.z - hx * dot(hf.z, hx));
    wb_hx = hx;
    wb_hz = hz;
    wb_hy = cross(hz, hx);
    wb_ho = we_o + hf.p;
    let phi = mix(mix(WB_PHI_SHUT, WB_PHI_OPEN, op), WB_PHI_GAPE, gp);
    for (var j = 0; j < 6 + wb_z; j = j + 1) {
        let fj = f32(j);
        let var_j = (0.08 * sin(fj * 2.1 + 1.0)) * max(op, gp);
        let shake = 0.035 * op * (sin(37.0 * t + 1.7 * fj) + 0.6 * sin(23.0 * t + fj * 0.9));
        wb_phi[j] = phi + var_j + shake;
    }
}
var<private> wb_lho: vec3<f32>;
var<private> wb_lhx: vec3<f32>;
fn wb_head_lite() {
    if (wb_ready_h == wb_t) {
        wb_lho = wb_ho;
        wb_lhx = wb_hx;
        return;
    }
    wb_lho = vec3<f32>(1.0e7);
    wb_lhx = vec3<f32>(0.0, 1.0, 0.0);
    let s = wb_sh - WB_HINGE;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        if (s >= wb_s0[i] && s <= wb_s1[i]) {
            let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
            let x = (s - wb_s0[i]) / h;
            let j = min(u32(x), WE_TN - 1u);
            let pa = wb_cpt(i, j);
            let pb = wb_cpt(i, j + 1u);
            wb_lho = mix(pa, pb, x - f32(j));
            wb_lhx = normalize(pb - pa);
        }
    }
}
struct WbCtx {
    kind: u32,
    id: i32,
    o: vec3<f32>,
    x: vec3<f32>,
    y: vec3<f32>,
    z: vec3<f32>,
    k: vec2<f32>,
    a: vec4<f32>,
    lo: vec3<f32>,
    hi: vec3<f32>,
}
var<private> wb_c: WbCtx;
var<private> wb_shadow: bool = false;
fn wb_blk(m: u32, b: u32) -> u32 {
    return 1u | (b << 1u) | (m << 8u);
}
fn wb_rib(b: f32) -> f32 {
    return select(0.0, 1.0, fract(b / 6.0) < 0.34);
}
fn wb_plate_stone(ph: f32, hc: f32) -> u32 {
    if (ph < 0.26) {
        return select(WB_B_TILES, WB_B_CRACKED, hc < 0.08);
    }
    if (ph < 0.5) {
        return select(WB_B_COBBLED, WB_B_DEEPSLATE, hc < 0.1);
    }
    if (ph < 0.6) {
        return select(WB_B_PBLACK, WB_B_BLACK, hc < 0.06);
    }
    if (ph < 0.8) {
        return WB_B_DBRICKS;
    }
    if (ph < 0.95) {
        return WB_B_PDEEP;
    }
    return WB_B_DEEPSLATE;
}
fn wb_atan2(y: f32, x: f32) -> f32 {
    let ax = abs(x);
    let ay = abs(y);
    let a = min(ax, ay) / max(max(ax, ay), 1.0e-20);
    let s = a * a;
    var r = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * a + a;
    r = select(r, 1.5707963 - r, ay > ax);
    r = select(r, 3.1415927 - r, x < 0.0);
    return select(r, -r, y < 0.0);
}
fn wb_ring_occ(c: vec3<f32>) -> u32 {
    let tau = wb_c.a.y;
    let yz = c.yz;
    let rr = length(yz);
    let rho = rr / tau;
    let f = clamp(1.0 - dot(wb_c.k, yz), 0.4, 1.9);
    let xf = c.x / f;
    let half = WB_L * 0.5;
    let strip = wb_c.a.z;
    if (abs(xf) > half + 7.0 && !(strip > 0.0 && xf > -half - 3.5 && xf < half + 1.0)) {
        return 0u;
    }
    let bc = wb_c.a.x;
    let bcell = bc - xf;
    if (bcell > WE_LEN - 1.0 - 0.25 * rr) {
        return 0u;
    }
    if (wb_shadow && xf > half && xf < half + 3.5 && rho > WB_RC + 1.0 && rho < 35.0) {
        return 1u;
    }
    let rin = WB_RT - 1.5 * wb_rib(bcell);
    if (rho < rin || (rho > 36.6 && strip <= 0.0)) {
        return 0u;
    }
    let kh = u32(wb_c.id + 4096);
    if (rho <= WB_RC && abs(xf) <= half + 7.0) {
        let hc = wb_hc(c, kh);
        if (rho < rin + 1.0) {
            let groove = 1.0 - wb_rib(bcell);
            if (groove > 0.5 && hc < 0.45) {
                return wb_blk(WB_M_SCULK, WB_B_SCULK);
            }
            return wb_blk(WB_M_THROAT, select(select(WB_B_DEEPSLATE, WB_B_BLACK, hc < 0.35), WB_B_PDEEP, hc > 0.8));
        }
        if (abs(xf) > half + 2.5) {
            return wb_blk(WB_M_JOINT, select(WB_B_BLACK, WB_B_DEEPSLATE, hc < 0.5));
        }
        let seam = we_ss(half - 3.0, half + 2.0, abs(xf));
        if (hc < 0.15 + 0.2 * seam) {
            return wb_blk(WB_M_SCULK, WB_B_SCULK);
        }
        return wb_blk(WB_M_JOINT, select(WB_B_TUFF, WB_B_DEEPSLATE, hc < 0.55 + 0.25 * seam));
    }
    let th = wb_atan2(yz.y, yz.x);
    let sect = TAU / WB_NP;
    let thp = th + wb_c.a.w + 4.0 * TAU;
    let jf = floor(thp / sect);
    let u = thp / sect - jf - 0.5;
    let j = u32(jf) % 12u;
    let arc = u * sect * rho;
    let hw = 0.5 * sect * rho - 0.85;
    let ph = wb_h(kh, j, 1u);
    let along = clamp((half - xf) / (WB_L + 2.5), 0.0, 1.0);
    let rflat = 30.8 + 4.6 * along + (ph - 0.5) * 1.8;
    let edge = min(abs(arc) / max(hw, 1.0), 1.0);
    let rtop = rflat - 2.6 * edge * edge * edge - 1.4 * (1.0 - we_ss(0.0, 0.14, along));
    let inplate = xf >= -half - 3.0 && xf <= half - 0.5;
    if (inplate && rho >= WB_RC - 0.5) {
        if (abs(arc) <= hw && rho <= rtop) {
            let hc = wb_hc(c, kh);
            let streak = wb_h(kh, j * 64u + u32(floor((xf + 40.0) / 2.5)), select(3u, 4u, arc > 0.0));
            if ((hw - abs(arc) < 1.7 && streak < 0.3) || hc < 0.004) {
                return wb_blk(WB_M_SCULK, WB_B_SCULK);
            }
            let worn = select(0u, 0x10000u, rho > rtop - 1.2 && (hw - abs(arc) < 1.4 || along > 0.9 || along < 0.1));
            if (along > 0.86 && wb_h(kh, j, 5u) < 0.55) {
                return wb_blk(WB_M_PLATE, WB_B_PBBRICKS) | worn;
            }
            return wb_blk(WB_M_PLATE, wb_plate_stone(wb_h(kh, j, 2u), hc)) | worn;
        }
        if (abs(arc) > hw && rho <= WB_RC + 1.6) {
            return wb_blk(WB_M_SCULK, WB_B_SCULK);
        }
    }
    if (strip > 0.0) {
        let ath = abs(th);
        if (ath < 1.1 && xf > -half - 3.0 && xf < half + 0.5) {
            let dep = 1.0 + 3.2 * (1.0 - (ath / 1.1) * (ath / 1.1)) * (0.6 + 0.4 * wb_h(kh, u32(floor(xf + 20.0)), 9u));
            let base = select(rtop, WB_RC + 1.6, abs(arc) > hw);
            if (rho > base && rho <= rflat + dep) {
                let hc = wb_hc(c, kh);
                let clump = wb_hc(floor(c / 3.0), kh + 17u);
                let keep = strip * 1.4 - 0.45 * ath - 0.1 * (rho - rflat);
                if (0.75 * clump + 0.25 * hc < keep) {
                    return wb_blk(WB_M_LAND, select(WB_B_DIRT, WB_B_GRASS, rho > rflat + dep - 1.0));
                }
                return 0u;
            }
        }
        for (var tr = 0u; tr < 2u + wb_zu; tr = tr + 1u) {
            if (c.y < 29.0 || abs(c.z) > 16.0) {
                break;
            }
            if (wb_h(kh, 7u, tr) < 0.6 && wb_h(kh, 8u, tr) < strip * 1.5 - 0.45) {
                let xt = floor(-half + 2.0 + wb_h(kh, 10u, tr) * (WB_L - 4.0)) + 0.5;
                let zt = floor((wb_h(kh, 11u, tr) - 0.5) * 26.0) + 0.5;
                let al = clamp((half - xt) / (WB_L + 2.5), 0.0, 1.0);
                let rs = 30.8 + 4.6 * al + 2.6;
                let yb = floor(sqrt(max(rs * rs - zt * zt, 0.0))) + 0.5;
                let dy = c.y - yb;
                let dx = abs(c.x - xt);
                let dz = abs(c.z - zt);
                if (dx < 0.1 && dz < 0.1 && dy > -1.5 && dy < 5.0) {
                    return wb_blk(WB_M_LAND, WB_B_LOG);
                }
                if (dy > 2.5 && dy < 4.5 && dx < 2.1 && dz < 2.1 && !(dx > 1.9 && dz > 1.9 && wb_hc(c, kh + 3u) < 0.6)) {
                    return wb_blk(WB_M_LAND, WB_B_LEAVES);
                }
                if (dy > 4.5 && dy < 6.5 && dx < 1.1 && dz < 1.1 && !(dx > 0.9 && dz > 0.9 && dy > 5.5)) {
                    return wb_blk(WB_M_LAND, WB_B_LEAVES);
                }
            }
        }
    }
    return 0u;
}
fn wb_head_occ(c: vec3<f32>) -> u32 {
    let x = c.x;
    let rho = length(c.yz);
    let hc = wb_hc(c, 777u);
    if (x > -1.5 - 1.5 * wb_hc(floor(c / 2.0), 778u) && x < 2.6 && rho > 23.0 && rho < 29.0 + 1.6 * wb_hc(floor(c / 2.0), 779u)) {
        return wb_blk(WB_M_GUM, select(select(WB_B_BLACK, WB_B_PBLACK, hc < 0.35), select(WB_B_DEEPSLATE, WB_B_SCULK, rho < 26.0), hc > 0.62));
    }
    if (x < -17.0 || x > 0.0) {
        return 0u;
    }
    if (rho < WB_RC) {
        let rw = mix(WB_RT, 24.0, we_ss(-15.0, -1.0, x)) - 1.2 * wb_rib(-x + 40.0);
        if (rho >= rw) {
            if (rho < rw + 1.0 && wb_rib(-x + 40.0) < 0.5 && hc < 0.4) {
                return wb_blk(WB_M_SCULK, WB_B_SCULK);
            }
            return wb_blk(WB_M_THROAT, select(WB_B_DEEPSLATE, WB_B_BLACK, hc < 0.4));
        }
        return 0u;
    }
    return 0xFFFFFFFFu;
}
fn wb_petal_occ(c: vec3<f32>) -> u32 {
    let u = c.x;
    let w = c.y;
    let v = c.z;
    if (u < 0.0 || u > WB_PET_L) {
        return 0u;
    }
    let un = u / WB_PET_L;
    let hw = 14.5 + 5.0 * sin(3.14159 * min(un * 1.25, 1.0)) - 6.0 * we_ss(0.7, 1.0, un);
    let vn = v / hw;
    if (abs(vn) > 1.0 || u > WB_PET_L - 9.0 * vn * vn) {
        return 0u;
    }
    let phi = wb_c.a.x;
    let rr = WB_PET_R + u * sin(phi) + w * cos(phi);
    if (rr <= 0.5 || abs(v) > 0.5774 * rr + 0.35) {
        return 0u;
    }
    let rc = max(WB_PET_R - 0.5 * u, 7.0);
    let w0 = -v * v / (2.0 * rc);
    let band = fract(u / 9.0);
    let spine = abs(v) < 1.6 && u < WB_PET_L - 5.0;
    let th = 6.0 - 2.4 * un + 1.6 * (1.0 - vn * vn) + select(0.0, 1.5, spine) + select(0.0, 1.0, band > 0.55);
    if (w < w0 - 0.5 || w > w0 + th) {
        return 0u;
    }
    let pid = u32(wb_c.id);
    let hc = wb_hc(c, 900u + pid);
    if (w < w0 + 1.0) {
        if ((abs(v) < 1.6 && hc < 0.6) || (abs(fract(u / 7.0 + v * 0.05) - 0.5) < 0.08 && hc < 0.7) || hc < 0.05) {
            return wb_blk(WB_M_SCULK, WB_B_SCULK);
        }
        return wb_blk(WB_M_PETAL_IN, select(WB_B_PDEEP, WB_B_DEEPSLATE, hc < 0.4));
    }
    if (hw - abs(v) < 1.3 || u > WB_PET_L - 9.0 * vn * vn - 1.3) {
        return wb_blk(WB_M_PETAL, WB_B_PBBRICKS) | 0x10000u;
    }
    if (spine) {
        return wb_blk(WB_M_PETAL, select(WB_B_BASALT, WB_B_CHISEL, hc < 0.25));
    }
    let bh = wb_h(pid, u32(floor(u / 9.0)), select(21u, 22u, v > 0.0));
    if (hc < 0.03) {
        return wb_blk(WB_M_SCULK, WB_B_SCULK);
    }
    return wb_blk(WB_M_PETAL, wb_plate_stone(bh, hc));
}
fn wb_tooth_occ(c: vec3<f32>) -> u32 {
    let m = wb_c.id;
    var x0 = 0.5;
    var r0 = 26.0;
    var nt = 24.0;
    var len = 11.0;
    var beta = 0.75;
    if (m == 1) {
        x0 = -6.0;
        r0 = 22.5;
        nt = 20.0;
        len = 9.0;
        beta = 0.45;
    } else if (m == 2) {
        x0 = -11.5;
        r0 = 19.0;
        nt = 16.0;
        len = 8.0;
        beta = 0.25;
    }
    let rho = length(c.yz);
    let th = atan2(c.z, c.y);
    let sect = TAU / nt;
    let jf = round(th / sect + 0.5 * f32(m & 1));
    let thj = (jf - 0.5 * f32(m & 1)) * sect;
    var dth = th - thj;
    dth = dth - TAU * round(dth / TAU);
    let q = vec2<f32>(c.x - x0, rho - r0);
    let a = q.x * sin(beta) - q.y * cos(beta);
    let p = q.x * cos(beta) + q.y * sin(beta);
    let tq = rho * dth;
    let tid = u32(i32(jf) + 64) + u32(m) * 128u;
    let ln = len * (0.8 + 0.35 * wb_h(tid, 3u, 7u));
    if (a < -1.5 || a > ln) {
        return 0u;
    }
    let hs = 1.75 * (1.0 - a / ln) + 0.3;
    if (abs(p) > hs || abs(tq) > hs) {
        return 0u;
    }
    let f = a / ln;
    if (f < 0.22) {
        return wb_blk(WB_M_TOOTH, WB_B_DRIP);
    }
    return wb_blk(WB_M_TOOTH, select(WB_B_BONE, WB_B_CALCITE, f > 0.68));
}
fn wb_occ(c: vec3<f32>) -> u32 {
    var q = c;
    var collar = false;
    if (wb_c.kind == 2u) {
        return wb_petal_occ(c);
    }
    if (wb_c.kind == 3u) {
        return wb_tooth_occ(c);
    }
    if (wb_c.kind == 1u) {
        let h = wb_head_occ(c);
        if (h != 0xFFFFFFFFu) {
            return h;
        }
        collar = true;
        q = vec3<f32>(c.x + 8.5, c.y, c.z);
    }
    let sa = wb_c.a;
    let sid = wb_c.id;
    let sk = wb_c.k;
    if (collar) {
        wb_c.a = vec4<f32>(WB_HINGE + 8.5, 1.07, 0.0, 0.2);
        wb_c.id = 3000;
        wb_c.k = vec2<f32>(0.0);
    }
    let v = wb_ring_occ(q);
    if (collar) {
        wb_c.a = sa;
        wb_c.id = sid;
        wb_c.k = sk;
    }
    return v;
}
struct WbV {
    t: f32,
    n: vec3<f32>,
    c: vec3<f32>,
    v: u32,
}
fn wb_dda(o: vec3<f32>, d: vec3<f32>, t0in: f32, t1in: f32, maxn: i32, ring: bool) -> WbV {
    let dd = select(d, vec3<f32>(1.0e-7), abs(d) < vec3<f32>(1.0e-7));
    let inv = 1.0 / dd;
    let ta = (wb_c.lo - o) * inv;
    let tb = (wb_c.hi - o) * inv;
    let tn = min(ta, tb);
    let tf = max(ta, tb);
    let tb0 = max(max(tn.x, tn.y), tn.z);
    let t0 = max(tb0, t0in);
    let t1 = min(min(min(tf.x, tf.y), tf.z), t1in);
    var out = WbV(WE_MISS, vec3<f32>(0.0), vec3<f32>(0.0), 0u);
    if (t0 >= t1) {
        return out;
    }
    let st = sign(dd);
    var nrm = vec3<f32>(0.0);
    let ad = abs(dd);
    var ax = select(select(2, 1, ad.y >= ad.z), 0, ad.x >= ad.y && ad.x >= ad.z);
    if (tb0 >= t0in) {
        ax = select(select(2, 1, tn.y >= tn.z), 0, tn.x >= tn.y && tn.x >= tn.z);
    }
    if (ax == 0) {
        nrm.x = -st.x;
    } else if (ax == 1) {
        nrm.y = -st.y;
    } else {
        nrm.z = -st.z;
    }
    let p0 = o + d * (t0 + 1.0e-3);
    var cell = clamp(floor(p0), wb_c.lo, wb_c.hi - vec3<f32>(1.0));
    let tdel = abs(inv);
    var tside = (cell + max(st, vec3<f32>(0.0)) - o) * inv;
    var t = t0;
    var leaving = tb0 < t0in + 1.0e-4 && t0in < 0.5;
    for (var i = 0; i < maxn + wb_z; i = i + 1) {
        if (wb_shadow && wb_c.kind == 0u && dot(cell.yz + 0.5, cell.yz + 0.5) > 1369.0 && dot(cell.yz + 0.5, dd.yz) > 0.0) {
            break;
        }
        var v = 0u;
        if (ring) {
            v = wb_ring_occ(cell + 0.5);
        } else {
            v = wb_occ(cell + 0.5);
        }
        if (v != 0u && !leaving) {
            out = WbV(t, nrm, cell, v);
            return out;
        }
        leaving = leaving && v != 0u;
        if (tside.x < tside.y && tside.x < tside.z) {
            t = tside.x;
            cell.x = cell.x + st.x;
            tside.x = tside.x + tdel.x;
            nrm = vec3<f32>(-st.x, 0.0, 0.0);
        } else if (tside.y < tside.z) {
            t = tside.y;
            cell.y = cell.y + st.y;
            tside.y = tside.y + tdel.y;
            nrm = vec3<f32>(0.0, -st.y, 0.0);
        } else {
            t = tside.z;
            cell.z = cell.z + st.z;
            tside.z = tside.z + tdel.z;
            nrm = vec3<f32>(0.0, 0.0, -st.z);
        }
        if (t > t1) {
            break;
        }
    }
    return out;
}
var<private> wb_bt: f32 = 1.0e9;
var<private> wb_bv: WbV;
var<private> wb_bc: WbCtx;
fn wb_trace(ro: vec3<f32>, rd: vec3<f32>, t0: f32, t1: f32, maxn: i32, ring: bool) {
    let q = ro - wb_c.o;
    let o = vec3<f32>(dot(q, wb_c.x), dot(q, wb_c.y), dot(q, wb_c.z));
    let d = vec3<f32>(dot(rd, wb_c.x), dot(rd, wb_c.y), dot(rd, wb_c.z));
    let h = wb_dda(o, d, t0, min(t1, wb_bt), maxn, ring);
    if (h.v != 0u && h.t < wb_bt) {
        wb_bt = h.t;
        wb_bv = h;
        wb_bc = wb_c;
    }
}
fn wb_cone(o: vec3<f32>, d: vec3<f32>, A: f32, B: f32, x0: f32, x1: f32, t_lo: f32) -> f32 {
    let r0 = A + B * o.x;
    let a2 = d.y * d.y + d.z * d.z - B * B * d.x * d.x;
    let b2 = o.y * d.y + o.z * d.z - B * d.x * r0;
    let c2 = o.y * o.y + o.z * o.z - r0 * r0;
    let disc = b2 * b2 - a2 * c2;
    if (disc < 0.0 || abs(a2) < 1.0e-9) {
        return 1.0e9;
    }
    let sq = sqrt(disc);
    let ta = (-b2 - sq) / a2;
    let tb = (-b2 + sq) / a2;
    var best = 1.0e9;
    for (var k = 0; k < 2 + wb_z; k = k + 1) {
        let tt = select(tb, ta, k == 0);
        let x = o.x + d.x * tt;
        if (tt > t_lo && tt < best && x >= x0 && x <= x1 && A + B * x > 0.0) {
            best = tt;
        }
    }
    return best;
}
fn wb_ring_coarse(ro: vec3<f32>, rd: vec3<f32>) {
    let q = ro - wb_c.o;
    let o = vec3<f32>(dot(q, wb_c.x), dot(q, wb_c.y), dot(q, wb_c.z));
    let d = vec3<f32>(dot(rd, wb_c.x), dot(rd, wb_c.y), dot(rd, wb_c.z));
    let tau = wb_c.a.y;
    let half = WB_L * 0.5;
    let kc = 4.6 / (WB_L + 2.5);
    let A = (30.8 + kc * half) * tau;
    let B = -kc * tau;
    let xm = max(wb_c.hi.x, half + 5.0);
    let t1 = wb_cone(o, d, A, B, -half - 3.0 - (xm - half - 5.0), xm - 5.5, 0.0);
    let t2 = wb_cone(o, d, WB_RC * tau, 0.0, -xm, xm, 0.0);
    let t = min(t1, t2);
    if (t >= wb_bt) {
        return;
    }
    let pl = o + d * t;
    let rho = max(length(pl.yz), 1.0e-3);
    var nl = vec3<f32>(0.0, pl.y / rho, pl.z / rho);
    if (t1 <= t2) {
        nl = normalize(vec3<f32>(-B, pl.y / rho, pl.z / rho));
    }
    let sect = TAU / WB_NP;
    let thp = wb_atan2(pl.z, pl.y) + wb_c.a.w + 4.0 * TAU;
    let kh = u32(wb_c.id + 4096);
    let jp = u32(floor(thp / sect)) % 12u;
    var v = wb_blk(WB_M_PLATE, wb_plate_stone(wb_h(kh, jp, 2u), 0.5));
    if (t2 < t1) {
        v = wb_blk(WB_M_JOINT, WB_B_DEEPSLATE);
    }
    let ua = abs(fract(thp / sect) - 0.5) * sect * rho / tau;
    if (t1 <= t2 && ua > 0.5 * sect * rho / tau - 1.6) {
        v = wb_blk(WB_M_SCULK, WB_B_SCULK);
    }
    if (v == 0u) {
        v = wb_blk(WB_M_PLATE, WB_B_TILES);
    }
    wb_bt = t;
    wb_bv = WbV(t, nl, floor(pl), v);
    wb_bc = wb_c;
    wb_bc.kind = 4u;
}
fn wb_ring_prep(ro: vec3<f32>, rd: vec3<f32>, k: i32) -> vec4<f32> {
    let bc = wb_ring_b(k);
    if (bc - WB_L * 0.5 - 6.0 > WE_LEN) {
        return vec4<f32>(0.0);
    }
    let fr = wb_frame(wb_sh - bc);
    let tau = wb_taper(bc);
    let strip = select(0.0, wb_strip(bc), wb_strip(bc) > 0.05);
    let kl = vec2<f32>(dot(fr.k, fr.y), dot(fr.k, fr.z));
    let rb = 36.6 * tau + select(0.0, 9.0, strip > 0.0);
    let fm = clamp(1.0 + length(kl) * rb, 1.0, 1.9);
    let xm = (WB_L * 0.5 + 7.0) * fm;
    let toff = select(0.0, 0.5, (k & 1) == 1) * (TAU / WB_NP) + (wb_h(u32(k + 4096), 0u, 6u) - 0.5) * 0.35 * (TAU / WB_NP);
    let up = select(0.0, 5.0, strip > 0.0);
    wb_c = WbCtx(0u, k, we_o + fr.p, fr.x, fr.y, fr.z, kl, vec4<f32>(bc, tau, strip, toff),
        vec3<f32>(-xm, -rb, -rb), vec3<f32>(xm, rb + up, rb));
    if (strip <= 0.0 && length(wb_c.o) - rb > WB_LOD + 60.0 * (wb_h(u32(k + 4096), 0u, 9u) - 0.5)) {
        wb_ring_coarse(ro, rd);
        return vec4<f32>(0.0);
    }
    let q = ro - wb_c.o;
    let oy = vec2<f32>(dot(q, fr.y), dot(q, fr.z));
    let dy = vec2<f32>(dot(rd, fr.y), dot(rd, fr.z));
    let rc = rb + up;
    let a = dot(dy, dy);
    let b = dot(oy, dy);
    let cc = dot(oy, oy) - rc * rc;
    let disc = b * b - a * cc;
    var tin = 0.0;
    let ri = (WB_RT - 1.6) * tau;
    let ci = dot(oy, oy) - ri * ri;
    if (ci < 0.0) {
        if (a < 1.0e-8) {
            return vec4<f32>(0.0);
        }
        tin = max((-b + sqrt(b * b - a * ci)) / a - 0.5, 0.0);
    }
    if (disc < 0.0 || a < 1.0e-8) {
        if (cc > 0.0) {
            return vec4<f32>(0.0);
        }
        return vec4<f32>(1.0, tin, 1.0e9, 80.0);
    }
    let sq = sqrt(disc);
    let t0 = (-b - sq) / a;
    let t1 = (-b + sq) / a;
    if (t1 < 0.0 || t0 > wb_bt) {
        return vec4<f32>(0.0);
    }
    return vec4<f32>(1.0, max(max(t0, 0.0), tin), t1, 44.0);
}
fn wb_cyl(o: vec3<f32>, rd: vec3<f32>, a: vec3<f32>, r: f32) -> vec2<f32> {
    let oy = o - a * dot(o, a);
    let dy = rd - a * dot(rd, a);
    let qa = dot(dy, dy);
    let qb = dot(oy, dy);
    let qc = dot(oy, oy) - r * r;
    let disc = qb * qb - qa * qc;
    if (qa < 1.0e-8) {
        return select(vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0e9), qc < 0.0);
    }
    if (disc < 0.0) {
        return vec2<f32>(1.0, 0.0);
    }
    let sq = sqrt(disc);
    return vec2<f32>(max((-qb - sq) / qa, 0.0), (-qb + sq) / qa);
}
fn wb_head_prep(ro: vec3<f32>, rd: vec3<f32>, q: i32) -> vec4<f32> {
    if (q == 0) {
        wb_c = WbCtx(1u, 0, wb_ho, wb_hx, wb_hy, wb_hz, vec2<f32>(0.0), vec4<f32>(0.0), vec3<f32>(-19.0, -40.0, -40.0), vec3<f32>(3.0, 40.0, 40.0));
        let cy = wb_cyl(ro - wb_ho, rd, wb_hx, 39.5);
        return vec4<f32>(select(0.0, 1.0, cy.x < cy.y), cy.x, cy.y, 80.0);
    }
    if (q <= 6) {
        let j = q - 1;
        let th = f32(j) * (TAU / 6.0);
        let rh = wb_hy * cos(th) + wb_hz * sin(th);
        let phi = wb_phi[j];
        let U = wb_hx * cos(phi) + rh * sin(phi);
        let W = -wb_hx * sin(phi) + rh * cos(phi);
        let pc = wb_ho + rh * WB_PET_R + U * (0.5 * WB_PET_L) - ro;
        let pb = dot(pc, rd);
        let pd = dot(pc, pc) - pb * pb;
        if (pd > 34.0 * 34.0 || pb + 34.0 < 0.0 || pb - 34.0 > wb_bt) {
            return vec4<f32>(0.0);
        }
        wb_c = WbCtx(2u, j, wb_ho + rh * WB_PET_R, U, W, cross(U, W), vec2<f32>(0.0), vec4<f32>(phi, 0.0, 0.0, 0.0), vec3<f32>(-1.0, -14.0, -20.5), vec3<f32>(WB_PET_L + 1.0, 11.0, 20.5));
        return vec4<f32>(1.0, 0.0, 1.0e9, 72.0);
    }
    if (max(wb_open, wb_gape) <= 0.01) {
        return vec4<f32>(0.0);
    }
    let m = q - 7;
    let ps = wb_psi[m];
    let x0 = select(select(0.5, -6.0, m == 1), -11.5, m == 2);
    let r0 = select(select(26.0, 22.5, m == 1), 19.0, m == 2);
    wb_c = WbCtx(3u, m, wb_ho, wb_hx, wb_hy * cos(ps) + wb_hz * sin(ps), -wb_hy * sin(ps) + wb_hz * cos(ps), vec2<f32>(0.0), vec4<f32>(0.0), vec3<f32>(x0 - 3.0, -r0 - 3.0, -r0 - 3.0), vec3<f32>(x0 + 12.0, r0 + 3.0, r0 + 3.0));
    return vec4<f32>(1.0, 0.0, 1.0e9, 72.0);
}
fn wb_cap(ro: vec3<f32>, rd: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let ba = b - a;
    let u = clamp(dot(ro - a, ba) / max(dot(ba, ba), 1.0e-6), 0.0, 1.0);
    if (length(ro - a - ba * u) < r) {
        return 0.0;
    }
    return we_capsule(ro, rd, a, b, r);
}
fn wb_ray_seg(ro: vec3<f32>, rd: vec3<f32>, a: vec3<f32>, b: vec3<f32>) -> f32 {
    let ba = b - a;
    let oa = ro - a;
    let bb = dot(ba, ba);
    let bd = dot(ba, rd);
    let den = bb - bd * bd;
    var v = 0.0;
    if (den > 1.0e-6) {
        v = clamp((dot(oa, ba) - dot(oa, rd) * bd) / den, 0.0, 1.0);
    }
    var u = max(dot(a + ba * v - ro, rd), 0.0);
    v = clamp(dot(ro + rd * u - a, ba) / max(bb, 1.0e-6), 0.0, 1.0);
    u = max(dot(a + ba * v - ro, rd), 0.0);
    return length(ro + rd * u - a - ba * v);
}
fn wb_bent(s: f32, p: vec3<f32>) -> vec3<f32> {
    let b = wb_sh - s;
    if (wb_alpha > 1.0e-4 && b < WB_NECK) {
        return wb_pivot + wb_rot(p - wb_pivot, wb_axis, wb_alpha * wb_bendw(b));
    }
    return p;
}
fn wb_cpt(i: u32, j: u32) -> vec3<f32> {
    let f = wb_af[i];
    let to = wb_at[i];
    let ad = wb_ad[i];
    let th = we_aw(i, WE_R_TH + j);
    let sn = sin(th);
    let cs = cos(th);
    let along = ad.z * (1.0 - cs);
    let p = vec3<f32>(f.x + ad.x * along, f.y + (to.y - f.y) * 0.5 * (1.0 - cs) + ad.w * sn, f.z + ad.y * along);
    return we_o + wb_bent(wb_s0[i] + (wb_s1[i] - wb_s0[i]) * f32(j) / f32(WE_TN), p);
}
struct WbPc {
    a: vec3<f32>,
    b: vec3<f32>,
    sa: f32,
    sb: f32,
}
const WB_NPC: u32 = 22u;
fn wb_piece(i: u32, q: u32) -> WbPc {
    let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
    if (q < 16u) {
        return WbPc(wb_cpt(i, q), wb_cpt(i, q + 1u), wb_s0[i] + h * f32(q), wb_s0[i] + h * f32(q + 1u));
    }
    var sa = wb_s0[i] - 120.0 + 40.0 * f32(q - 16u);
    if (q >= 19u) {
        sa = wb_s1[i] + 40.0 * f32(q - 19u);
    }
    let sb = sa + 40.0;
    let pa = select(we_o + we_pt(sa).p, wb_cpt(i, 16u), q == 19u);
    let pb = select(we_o + we_pt(sb).p, wb_cpt(i, 0u), q == 18u);
    return WbPc(pa, pb, sa, sb);
}
fn wb_near_hole(ro: vec3<f32>, rd: vec3<f32>, i: u32, end: u32, tmax: f32) -> bool {
    let k = we_o + select(wb_af[i], wb_at[i], end == 1u);
    let e = wb_cap(ro, rd, k - vec3<f32>(0.0, 130.0, 0.0), k, 125.0);
    return e >= 0.0 && e < tmax;
}
var<private> wb_cand: array<vec4<f32>, 6>;
var<private> wb_cpa: array<vec4<f32>, 6>;
var<private> wb_cpb: array<vec4<f32>, 6>;
var<private> wb_ncand: u32 = 0u;
fn wb_add(e: f32, sa: f32, sb: f32, se: f32, pa: vec3<f32>, pb: vec3<f32>) {
    let lo = wb_sh - WE_LEN - 12.0;
    let hi = wb_sh - WB_HEAD + 14.0;
    let a = max(sa, lo);
    let b = min(sb, hi);
    if (b <= a) {
        return;
    }
    if (wb_ncand == 6u && e >= wb_cand[5].x) {
        return;
    }
    var k = i32(min(wb_ncand, 5u));
    while (k > 0 && wb_cand[k - 1].x > e) {
        wb_cand[k] = wb_cand[k - 1];
        wb_cpa[k] = wb_cpa[k - 1];
        wb_cpb[k] = wb_cpb[k - 1];
        k = k - 1;
    }
    wb_cand[k] = vec4<f32>(e, a, b, clamp(se, a, b));
    wb_cpa[k] = vec4<f32>(pa, sa);
    wb_cpb[k] = vec4<f32>(pb, sb);
    wb_ncand = min(wb_ncand + 1u, 6u);
}
fn wb_arch_box(ro: vec3<f32>, rd: vec3<f32>, i: u32, m: f32, tmax: f32) -> bool {
    let f = we_o + we_arch_from(i);
    let to = we_arch_to(i) - we_arch_from(i);
    let w = max(length(to.xz), 1.0e-4);
    let d3 = vec3<f32>(to.x / w, 0.0, to.z / w);
    let z = wb_pl[i];
    let q = ro - f;
    let o = vec3<f32>(dot(q, d3), q.y, dot(q, z));
    let dv = vec3<f32>(dot(rd, d3), rd.y, dot(rd, z));
    let lo = vec3<f32>(-m, min(0.0, to.y) - 100.0, -m);
    let hi = vec3<f32>(w + m, max(0.0, to.y) + we_arch_apex(i) + m, m);
    let dd = select(dv, vec3<f32>(1.0e-7), abs(dv) < vec3<f32>(1.0e-7));
    let ta = (lo - o) / dd;
    let tb = (hi - o) / dd;
    let tn = min(ta, tb);
    let tf = max(ta, tb);
    let t0 = max(max(tn.x, tn.y), max(tn.z, 0.0));
    let t1 = min(min(min(tf.x, tf.y), tf.z), tmax);
    let mx = vec3<f32>(m - min(m, 52.0), 0.0, m - min(m, 52.0));
    let ta2 = (lo + mx - o) / dd;
    let tb2 = (hi - mx - o) / dd;
    let u0 = max(max(min(ta2, tb2).x, min(ta2, tb2).y), max(min(ta2, tb2).z, 0.0));
    let u1 = min(min(min(max(ta2, tb2).x, max(ta2, tb2).y), max(ta2, tb2).z), tmax);
    wb_span = vec2<f32>(1.0, 0.0);
    if (u0 < u1) {
        let a0 = o.x + dv.x * u0;
        let a1 = o.x + dv.x * u1;
        wb_span = vec2<f32>(min(a0, a1) - min(m, 52.0), max(a0, a1) + min(m, 52.0));
    }
    return t0 < t1;
}
var<private> wb_span: vec2<f32>;
fn wb_chord_in(i: u32, j: u32) -> bool {
    let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
    if (wb_alpha > 1.0e-4 && wb_s0[i] + h * f32(j + 1u) > wb_sh - WB_NECK) {
        return true;
    }
    let ax = wb_ad[i].z;
    let a0 = ax * (1.0 - cos(we_aw(i, WE_R_TH + j)));
    let a1 = ax * (1.0 - cos(we_aw(i, WE_R_TH + j + 1u)));
    return max(a0, a1) >= wb_span.x && min(a0, a1) <= wb_span.y;
}
fn wb_gather(ro: vec3<f32>, rd: vec3<f32>, tmax: f32) {
    wb_ncand = 0u;
    if (wb_headonly || (wb_headfwd && dot(rd, wb_hx) > 0.0)) {
        return;
    }
    let rcap = WB_RB + 8.0;
    let m = rcap + 6.0 + select(0.0, 130.0, wb_alpha > 1.0e-4);
    let lo = wb_sh - WE_LEN - 12.0;
    let hi = wb_sh - WB_HEAD + 14.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        if (wb_s1[i] + 120.0 < lo || wb_s0[i] - 120.0 > hi || !wb_arch_box(ro, rd, i, m, tmax)) {
            continue;
        }
        let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
        var pa = vec3<f32>(0.0);
        var have = 99u;
        for (var q = 0u; q < 16u + wb_zu; q = q + 1u) {
            if (!wb_chord_in(i, q)) {
                continue;
            }
            if (have != q) {
                pa = wb_cpt(i, q);
            }
            let pb = wb_cpt(i, q + 1u);
            have = q + 1u;
            let sa = wb_s0[i] + h * f32(q);
            if (sa + h >= lo && sa <= hi) {
                let e = wb_cap(ro, rd, pa, pb, rcap);
                if (e >= 0.0 && e < tmax) {
                    let ba = pb - pa;
                    let u = clamp(dot(ro + rd * (e + 8.0) - pa, ba) / max(dot(ba, ba), 1.0e-6), 0.0, 1.0);
                    wb_add(e, sa, sa + h, sa + h * u, pa, pb);
                }
            }
            pa = pb;
        }
        for (var end = 0u; end < 2u + wb_zu; end = end + 1u) {
            let s_end = select(wb_s0[i] - 120.0, wb_s1[i], end == 1u);
            if (s_end + 120.0 < lo || s_end > hi || !wb_near_hole(ro, rd, i, end, tmax)) {
                continue;
            }
            for (var q = 16u + 3u * end; q < 19u + 3u * end; q = q + 1u) {
                let pc = wb_piece(i, q);
                if (pc.sb < lo || pc.sa > hi) {
                    continue;
                }
                let e = wb_cap(ro, rd, pc.a, pc.b, rcap);
                if (e >= 0.0 && e < tmax) {
                    let ba = pc.b - pc.a;
                    let u = clamp(dot(ro + rd * (e + 8.0) - pc.a, ba) / max(dot(ba, ba), 1.0e-6), 0.0, 1.0);
                    wb_add(e, pc.sa, pc.sb, mix(pc.sa, pc.sb, u), pc.a, pc.b);
                }
            }
        }
    }
}
fn we_body_hit(ro: vec3<f32>, rd: vec3<f32>, tmax: f32, t: f32) -> WeHit {
    wb_setup(t);
    if (!wb_ok) {
        return wb_miss();
    }
    wb_bt = min(tmax, WE_MISS);
    let t_in = wb_bt;
    wb_gather(ro, rd, wb_bt);
    let kmax = i32(floor((WE_LEN - WB_HEAD) / WB_L));
    let hr = 52.0 + 42.0 * max(wb_open, wb_gape);
    let hc = wb_ho + wb_hx * 8.0 - ro;
    let hb = dot(hc, rd);
    let hd = dot(hc, hc) - hb * hb;
    var pk0 = 1000000;
    var pk1 = -1000000;
    for (var c = 0u; c < wb_ncand; c = c + 1u) {
        let cd = wb_cand[c];
        if (cd.x > wb_bt) {
            break;
        }
        let k0 = max(i32(floor((wb_sh - cd.z - 16.0 - WB_HEAD) / WB_L - 0.5)), 0);
        let k1 = min(i32(ceil((wb_sh - cd.y + 16.0 - WB_HEAD) / WB_L - 0.5)), kmax);
        let kc = clamp(i32(floor((wb_sh - cd.w - WB_HEAD) / WB_L)), k0, k1);
        for (var jq = 0; jq <= 2 * (k1 - k0) + 1; jq = jq + 1) {
            let k = kc + select(-(jq / 2), (jq + 1) / 2, (jq & 1) == 1);
            if (k < k0 || k > k1 || (k >= pk0 && k <= pk1)) {
                continue;
            }
            if (!(wb_alpha > 1.0e-4 && wb_ring_b(k) < WB_NECK + 20.0)) {
                let pa = wb_cpa[c];
                let pb = wb_cpb[c];
                let sc = wb_sh - wb_ring_b(k);
                let cc = mix(pa.xyz, pb.xyz, (sc - pa.w) / max(pb.w - pa.w, 1.0e-3)) - ro;
                let cb = dot(cc, rd);
                let cr = select(54.0, 66.0, wb_ring_b(k) < WB_STRIP_B + 10.0);
                let cd2 = dot(cc, cc) - cb * cb;
                if (cd2 > cr * cr || cb + cr < 0.0 || cb - sqrt(cr * cr - cd2) > wb_bt) {
                    continue;
                }
            }
            let job = wb_ring_prep(ro, rd, k);
            if (job.x > 0.5 && job.y < job.z) {
                wb_trace(ro, rd, job.y, job.z, i32(job.w), true);
            }
        }
        if (k1 >= pk0 - 1 && k0 <= pk1 + 1) {
            pk0 = min(pk0, k0);
            pk1 = max(pk1, k1);
        } else {
            pk0 = k0;
            pk1 = k1;
        }
    }
    if (hd < hr * hr && hb + hr > 0.0 && hb - sqrt(hr * hr - hd) < wb_bt) {
        for (var hq = 0; hq < 10 + wb_z; hq = hq + 1) {
            let job = wb_head_prep(ro, rd, hq);
            if (job.x > 0.5 && job.y < job.z) {
                wb_trace(ro, rd, job.y, job.z, i32(job.w), false);
            }
        }
    }
    if (max(wb_open, wb_gape) > 0.02) {
        let oh = ro - wb_ho;
        let hx0 = dot(oh, wb_hx);
        let dx = dot(rd, wb_hx);
        if (hx0 > 0.0 && dx < -0.05) {
            let tp = -hx0 / dx;
            let q = oh + rd * tp;
            let rr = length(q - wb_hx * dot(q, wb_hx));
            let td = tp + 45.0 / -dx;
            if (rr < 22.0 && tp < wb_bt && td < t_in && (wb_bt >= t_in || wb_bt > td)) {
                let core = 1.0 - (rr / 22.0) * (rr / 22.0);
                return WeHit(td, ro + rd * td, wb_hx, WB_M_THROAT, wb_glow, 400.0, WB_B_DEEPSLATE, 2u, vec2<f32>(0.5), 1.0, 0.0, wb_glow, 0.45 + 0.75 * core * core, wb_hx, 0.0);
            }
        }
    }
    if (wb_bt >= t_in) {
        return wb_miss();
    }
    return wb_finish(ro, rd);
}
fn wb_finish(ro: vec3<f32>, rd: vec3<f32>) -> WeHit {
    wb_c = wb_bc;
    let coarse = wb_c.kind == 4u;
    if (coarse) {
        wb_c.kind = 0u;
    }
    let v = wb_bv;
    let q = ro - wb_c.o;
    let o = vec3<f32>(dot(q, wb_c.x), dot(q, wb_c.y), dot(q, wb_c.z));
    let d = vec3<f32>(dot(rd, wb_c.x), dot(rd, wb_c.y), dot(rd, wb_c.z));
    let pl = o + d * v.t;
    let nl = v.n;
    let n = wb_c.x * nl.x + wb_c.y * nl.y + wb_c.z * nl.z;
    let mat = (v.v >> 8u) & 255u;
    let blk = (v.v >> 1u) & 127u;
    let worn = (v.v & 0x10000u) != 0u;
    let fp = clamp(pl - v.c, vec3<f32>(0.0), vec3<f32>(1.0));
    let an = abs(nl);
    let fax = select(select(2, 1, an.y >= an.z), 0, an.x >= an.y && an.x >= an.z);
    let uv = select(select(fp.xy, fp.xz, fax == 1), fp.zy, fax == 0);
    let face = select(2u, select(1u, 0u, nl.y > 0.0), fax == 1);
    let dist = v.t;
    var nsl = nl;
    let rho_l = max(length(pl.yz), 1.0e-3);
    let radial = vec3<f32>(0.0, pl.y / rho_l, pl.z / rho_l);
    var inner = false;
    if (wb_c.kind == 0u) {
        inner = rho_l < (WB_RC - 3.0) * wb_c.a.y;
        nsl = select(normalize(radial + vec3<f32>(0.24, 0.0, 0.0)), -radial, inner);
    } else if (wb_c.kind == 1u) {
        nsl = select(radial, -radial, dot(nl, radial) < -0.3);
    }
    let ns = normalize(wb_c.x * nsl.x + wb_c.y * nsl.y + wb_c.z * nsl.z);
    var ao = 1.0;
    if (wb_c.kind == 0u && !inner) {
        let along = clamp((WB_L * 0.5 - pl.x) / (WB_L + 2.5), 0.0, 1.0);
        ao = mix(0.62, 1.0, we_ss(0.0, 0.32, along)) * select(1.0, 0.6, rho_l < (WB_RC + 0.6) * wb_c.a.y);
    }
    let sun = frame.sun.xyz;
    let L = normalize(select(-sun, sun, sun.y > -0.04));
    var sh = 1.0;
    if (dot(n, L) <= 0.0 && !coarse) {
        sh = 0.0;
    }
    if (wb_c.kind == 0u && !inner) {
        let Ll = vec3<f32>(dot(L, wb_c.x), dot(L, wb_c.y), dot(L, wb_c.z));
        let lr = dot(Ll.yz, radial.yz);
        let xe = WB_L * 0.5 - 3.0;
        let lip = 35.0 * wb_c.a.y;
        if (Ll.x > 0.05) {
            let rho_at = rho_l + lr * max(xe - pl.x, 0.0) / Ll.x;
            sh = sh * we_ss(lip - 2.5, lip + 1.5, rho_at);
        }
    }
    let pw = ro + rd * v.t;
    var b = 0.0;
    var mouth = 0.0;
    var glow = 0.0;
    let mo = wb_ho - wb_hx * 20.0;
    if (wb_c.kind == 0u) {
        b = wb_c.a.x - pl.x;
    } else if (wb_c.kind == 2u) {
        b = WB_HINGE - dot(pw - wb_ho, wb_hx);
    } else {
        b = WB_HINGE - pl.x;
    }
    if (wb_c.kind != 0u || inner) {
        let lv = mo - pw;
        let ld = length(lv);
        let fall = 1.0 / (1.0 + (ld / 24.0) * (ld / 24.0));
        mouth = wb_glow * fall * max(dot(n, lv / max(ld, 1.0e-3)), 0.0);
        if (inner) {
            mouth = mouth + wb_glow * 0.9 * we_ss(WB_HEAD, 220.0, b);
        }
    }
    var m2 = mat;
    if (inner && mat != WB_M_SCULK) {
        m2 = WB_M_THROAT;
    }
    if (mat == WB_M_SCULK) {
        glow = 1.0;
    } else if (m2 == WB_M_THROAT) {
        glow = mouth;
    }
    var tone = 0.9 + 0.2 * wb_hc(v.c, 31u + u32(wb_c.id + 64) * 7u + wb_c.kind);
    if (worn) {
        tone = tone * 1.38;
    }
    tone = tone * (0.84 + 0.32 * (0.5 + 0.5 * sin(b / 97.0 + 1.3) * sin(b / 41.0 + 0.7)));
    let oh = ro - wb_ho;
    let xh = dot(oh, wb_hx);
    let rh = length(oh - wb_hx * xh);
    let lit_in = max(wb_open, wb_gape);
    let behind = (1.0 - we_ss(-6.0, 6.0, xh) * lit_in) * (1.0 - we_ss(18.0, 28.0, rh));
    let deep = 1.0 - we_ss(24.0, 30.0, wb_eye_d);
    var inside = deep * (1.0 - we_ss(-6.0, 6.0, xh) * lit_in * select(0.0, 1.0, length(oh) < 95.0));
    if (wb_c.kind != 0u) {
        inside = max(behind, deep * we_ss(35.0, 45.0, length(oh)));
    }
    return WeHit(v.t, pw, n, m2, glow, b, blk, face, uv, ao, sh, mouth, tone, ns, inside);
}
fn wb_u(i: u32) -> u32 {
    let n = arrayLength(&mod_data);
    return select(0u, mod_data[min(i, n - 1u)], i < n);
}
fn wb_565(c: u32) -> vec3<f32> {
    return srgb_to_linear(vec3<f32>(f32((c >> 11u) & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32(c & 31u) / 31.0));
}
fn wb_tint(c: u32) -> vec3<f32> {
    if (c == 0xFFFFu) {
        return vec3<f32>(1.0);
    }
    return vec3<f32>(f32((c >> 11u) & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32(c & 31u) / 31.0);
}
fn wb_face_st(m: u32, uv: vec2<f32>) -> vec2<f32> {
    let q = vec3<f32>(vec3<u32>(m, m >> 2u, m >> 4u) & vec3<u32>(3u)) - 1.0;
    let r = vec3<f32>(vec3<u32>(m >> 6u, m >> 8u, m >> 10u) & vec3<u32>(3u)) - 1.0;
    return fract(vec2<f32>(q.x + uv.x * q.z + uv.y * r.y, q.y + uv.x * r.x + uv.y * r.z) * 0.99999 + 0.000005);
}
fn wb_lod(t: f32) -> f32 {
    let px = 2.0 * tan(0.5 * frame.view_params.w) * frame.resolution.w;
    return log2(max(t * px * 16.0, 1.0e-4));
}
fn wb_tex(b: u32, face: u32, uv: vec2<f32>, lod: f32) -> vec4<f32> {
    if (wb_u(WE_BODY_T + 1u) != 0x3F800000u || b >= WB_NB) {
        return vec4<f32>(0.04, 0.04, 0.045, 1.0);
    }
    let o = WE_BODY_T + WB_BK0 + b * WB_BKW;
    let wa = wb_u(o);
    let wb2 = wb_u(o + 1u);
    let avg = wb_565(select(select(wa >> 16u, wb2 & 0xFFFFu, face == 1u), wa & 0xFFFFu, face == 0u));
    let f0 = wb_u(o + 2u + 3u * face);
    if ((f0 & 1u) == 0u || lod > 3.5) {
        return vec4<f32>(avg, 1.0);
    }
    let st = wb_face_st(wb_u(o + 4u + 3u * face), uv);
    let lv = clamp(lod, 0.0, f32(textureNumLevels(block_sprites) - 1));
    let c0 = textureSampleLevel(block_sprites, block_sampler, st, i32((f0 >> 2u) & 0x1FFFu), lv);
    var rgb = srgb_to_linear(c0.rgb * wb_tint(f0 >> 16u));
    if ((f0 & 2u) != 0u && c0.a < 0.5) {
        rgb = avg * 0.3;
    }
    let f1 = wb_u(o + 3u + 3u * face);
    if ((f1 & 1u) != 0u) {
        let c1 = textureSampleLevel(block_sprites, block_sampler, st, i32((f1 >> 2u) & 0x1FFFu), lv);
        rgb = mix(rgb, srgb_to_linear(c1.rgb * wb_tint(f1 >> 16u)), c1.a);
    }
    let la = max(dot(avg, vec3<f32>(0.3, 0.55, 0.15)), 1.0e-3);
    return vec4<f32>(rgb, mix(dot(rgb, vec3<f32>(0.3, 0.55, 0.15)) / la, 1.0, we_ss(1.5, 3.5, lod)));
}
struct WbLt {
    L: vec3<f32>,
    sunc: vec3<f32>,
    amb: vec3<f32>,
    haze: vec3<f32>,
    day: f32,
}
fn wb_lights(sun: vec3<f32>) -> WbLt {
    let day = saturate(sun.y * 2.5 + 0.35);
    let up = smoothstep(-0.12, 0.06, sun.y);
    let warm = (1.0 - smoothstep(0.02, 0.4, sun.y)) * smoothstep(-0.2, -0.02, sun.y);
    let L = normalize(select(-sun, sun, sun.y > -0.04) + vec3<f32>(0.0, 0.03, 0.0));
    let skyl = srgb_to_linear(frame.sky_color.rgb);
    let sunc = mix(vec3<f32>(1.25, 1.18, 1.05), vec3<f32>(1.4, 0.62, 0.3), warm) * up + vec3<f32>(0.05, 0.07, 0.11) * (1.0 - up);
    let amb = mix(vec3<f32>(0.02, 0.025, 0.035), skyl * 0.6 + vec3<f32>(0.03), day);
    return WbLt(L, sunc, amb, srgb_to_linear(frame.fog_color.rgb), day);
}
fn wb_fog(c: vec3<f32>, d: f32, rd: vec3<f32>, fogl: vec3<f32>) -> vec3<f32> {
    let p = rd * d;
    let cyl = max(length(p.xz), abs(p.y));
    let r = frame.view_params.z;
    let f = saturate((cyl - 0.9 * r) / max(0.1 * r, 1.0)) * frame.fog_color.a;
    return mix(mix(c, fogl * 0.72, (1.0 - exp(-d * 0.00013)) * 0.75), fogl, f);
}
fn we_body_colour(hit: WeHit, rd: vec3<f32>, sun: vec3<f32>, t: f32) -> vec3<f32> {
    if (hit.inside > 0.999) {
        return wb_inside_colour(hit, rd, t);
    }
    let lt = wb_lights(sun);
    let lod = wb_lod(hit.d);
    let tx = wb_tex(hit.blk, hit.face, hit.uv, lod);
    let alb = tx.rgb * hit.tone;
    let n = normalize(mix(hit.n, hit.ns, 0.4 + 0.45 * we_ss(60.0, 400.0, hit.d)));
    let ndl = max(dot(n, lt.L), 0.0);
    let fs = hit.n.x * hit.n.x * 0.6 + hit.n.z * hit.n.z * 0.8 + hit.n.y * hit.n.y * select(0.5, 1.0, hit.n.y > 0.0);
    let fsl = pow(fs, 2.2);
    let sunw = lt.sunc / max(dot(lt.sunc, vec3<f32>(0.2126, 0.7152, 0.0722)), 1.0e-3);
    let dayc = mix(vec3<f32>(0.05, 0.065, 0.1), mix(vec3<f32>(1.0), sunw, 0.25), lt.day);
    var c = alb * fsl * (dayc * (0.78 + 0.4 * ndl * hit.sh) * hit.ao + vec3<f32>(0.01));
    let hv = normalize(lt.L - rd);
    let spec = pow(max(dot(n, hv), 0.0), 40.0) * hit.sh * ndl;
    if (hit.blk == WB_B_PBLACK || hit.blk == WB_B_PDEEP || hit.blk == WB_B_PBBRICKS || hit.mat == WB_M_TOOTH) {
        c = c + lt.sunc * spec * 0.08;
    }
    if (hit.mat == WB_M_SCULK) {
        let pulse = 0.55 + 0.45 * sin(TAU * hit.b / 110.0 - 2.6 * t + 1.2);
        let spot = we_ss(1.25, 2.4, tx.w);
        c = c + alb * WB_TEAL * (1.2 + 3.5 * spot) * (0.35 + 0.65 * pulse) * (0.7 + 1.0 * (1.0 - lt.day));
    }
    if (hit.mouth > 0.0) {
        c = c + alb * WB_SOUL * hit.mouth * select(0.9, 0.45, hit.mat == WB_M_TOOTH);
    }
    if (hit.mat == WB_M_THROAT || (hit.mat == WB_M_SCULK && hit.mouth > 0.0)) {
        let deep = we_ss(WB_HINGE + 4.0, 120.0, hit.b);
        c = mix(c, WB_SOUL * wb_glow * 1.3 * min(hit.tone, 1.2), deep * 0.92);
    }
    let co = wb_fog(c, hit.d, rd, lt.haze);
    if (hit.inside > 0.001) {
        return mix(co, wb_inside_colour(hit, rd, t), hit.inside);
    }
    return co;
}
fn we_body_shade(p: vec3<f32>, sun: vec3<f32>, t: f32) -> f32 {
    if (wb_caught(t)) {
        return 1.0;
    }
    wb_setup_core(t);
    if (!wb_ok) {
        return 1.0;
    }
    wb_head_lite();
    let L = normalize(select(-sun, sun, sun.y > -0.04));
    var lit = 1.0;
    let r = 33.0;
    let lo = wb_sh - WE_LEN;
    let hi = wb_sh - 30.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        if (!wb_arch_box(p, L, i, WB_RB + 20.0 + select(0.0, 130.0, wb_alpha > 1.0e-4), 1.0e9)) {
            continue;
        }
        let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
        var pa = vec3<f32>(0.0);
        var have = 99u;
        for (var q = 0u; q < 16u + wb_zu; q = q + 1u) {
            if (!wb_chord_in(i, q)) {
                continue;
            }
            if (have != q) {
                pa = wb_cpt(i, q);
            }
            let pb = wb_cpt(i, q + 1u);
            have = q + 1u;
            let sa = wb_s0[i] + h * f32(q);
            let pc = WbPc(pa, pb, sa, sa + h);
            pa = pb;
            let a = max(pc.sa, lo);
            let bb = min(pc.sb, hi);
            if (bb > a) {
                let u0 = (a - pc.sa) / (pc.sb - pc.sa);
                let u1 = (bb - pc.sa) / (pc.sb - pc.sa);
                let dd = wb_ray_seg(p, L, mix(pc.a, pc.b, u0), mix(pc.a, pc.b, u1));
                let rr = r * wb_taper(wb_sh - a);
                lit = min(lit, we_ss(rr - 9.0, rr + 7.0, dd));
            }
        }
    }
    let hc = wb_lho + wb_lhx * 10.0;
    let dh = wb_ray_seg(p, L, hc - wb_lhx * 25.0, hc + wb_lhx * 10.0);
    let rh = 32.0 + 22.0 * max(wb_open, wb_gape);
    lit = min(lit, we_ss(rh - 9.0, rh + 8.0, dh));
    return lit;
}
fn wb_near_s(p: vec3<f32>) -> vec2<f32> {
    var bs = wb_sh;
    var bd = 1.0e9;
    var s = wb_sh - 20.0;
    for (var k = 0; k < 50 + wb_z; k = k + 1) {
        var sk = wb_sh - 20.0 - 40.0 * f32(k);
        if (k >= 47) {
            sk = s;
        }
        let q = we_pt(sk);
        let v = p - we_o - q.p;
        let d = length(v);
        if (k < 47) {
            if (d < bd) {
                bd = d;
                bs = sk;
            }
            if (k == 46) {
                s = bs;
            }
        } else {
            s = clamp(sk + clamp(dot(v, q.t), -40.0, 40.0), wb_sh - WE_LEN, wb_sh);
            bd = d;
        }
    }
    return vec2<f32>(s, bd);
}
fn wb_caught(t: f32) -> bool {
    return we_w(WE_EYE_T) > 0.0 && t >= we_w(WE_EYE_T) && t < wb_tip_t();
}
fn wb_tip_t() -> f32 {
    let tf = we_w(WE_EYE_T + 8u);
    return select(we_w(WE_EYE_T + 1u), tf, tf > 0.0);
}
fn we_body_sd(p: vec3<f32>, t: f32) -> f32 {
    if (wb_caught(t) && length(p) < 1.0) {
        return -1.0;
    }
    wb_setup_core(t);
    if (!wb_ok) {
        return 1.0e9;
    }
    wb_head_lite();
    var d = 1.0e9;
    let r = 33.0;
    let lo = wb_sh - WE_LEN;
    let hi = wb_sh - 30.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        for (var q = 0u; q < WB_NPC + wb_zu; q = q + 1u) {
            if (q >= 16u && length(p - we_o - select(wb_af[i], wb_at[i], q >= 19u)) > 260.0) {
                continue;
            }
            let pc = wb_piece(i, q);
            let a = max(pc.sa, lo);
            let bb = min(pc.sb, hi);
            if (bb > a) {
                let qa = mix(pc.a, pc.b, (a - pc.sa) / (pc.sb - pc.sa));
                let qb = mix(pc.a, pc.b, (bb - pc.sa) / (pc.sb - pc.sa));
                let ba = qb - qa;
                let u = clamp(dot(p - qa, ba) / max(dot(ba, ba), 1.0e-6), 0.0, 1.0);
                d = min(d, length(p - qa - ba * u) - r * wb_taper(wb_sh - mix(a, bb, u)));
            }
        }
    }
    let hc = wb_lho - wb_lhx * 18.0;
    let ba = wb_lhx * 40.0;
    let u = clamp(dot(p - hc, ba) / dot(ba, ba), 0.0, 1.0);
    d = min(d, length(p - hc - ba * u) - (34.0 - 18.0 * u * (1.0 - max(wb_open, wb_gape))));
    var near_run = d < 60.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        let a0 = we_o.xz + we_run_from(i).xz;
        let ab = we_o.xz + wb_af[i].xz - a0;
        let u = clamp(dot(p.xz - a0, ab) / max(dot(ab, ab), 1.0e-6), 0.0, 1.0);
        near_run = near_run || (length(p.xz - a0 - ab * u) < 110.0 && p.y < we_o.y + max(wb_af[i].y, we_run_from(i).y) + 10.0);
    }
    if (d > -6.0 && near_run) {
        var ns = vec2<f32>(we_eye_s(t), 0.0);
        if (we_eye(t).w > 0.5) {
            ns.y = length(p - we_o - we_pt(ns.x).p);
        } else {
            ns = wb_near_s(p);
        }
        d = min(d, ns.y - r * wb_taper(wb_sh - ns.x));
    }
    return d;
}
fn we_body_hit_coarse(ro: vec3<f32>, rd: vec3<f32>, tmax: f32, t: f32) -> f32 {
    wb_setup_core(t);
    if (!wb_ok) {
        return WE_MISS;
    }
    wb_head_lite();
    var best = min(tmax, WE_MISS);
    let lo = wb_sh - WE_LEN;
    let hi = wb_sh - 30.0;
    for (var i = 0u; i < wb_n; i = i + 1u) {
        if (wb_s1[i] + 120.0 < lo || wb_s0[i] - 120.0 > hi || !wb_arch_box(ro, rd, i, WE_R + 10.0 + select(0.0, 130.0, wb_alpha > 1.0e-4), best)) {
            continue;
        }
        let h = (wb_s1[i] - wb_s0[i]) / f32(WE_TN);
        var pa = vec3<f32>(0.0);
        var have = 99u;
        for (var q = 0u; q < 16u + wb_zu; q = q + 1u) {
            if (!wb_chord_in(i, q)) {
                continue;
            }
            if (have != q) {
                pa = wb_cpt(i, q);
            }
            let pb = wb_cpt(i, q + 1u);
            have = q + 1u;
            let sa = wb_s0[i] + h * f32(q);
            let a = max(sa, lo);
            let bb = min(sa + h, hi);
            if (bb > a) {
                let e = we_capsule(ro, rd, mix(pa, pb, (a - sa) / h), mix(pa, pb, (bb - sa) / h), WE_R * wb_taper(wb_sh - a));
                if (e > 0.0 && e < best) {
                    best = e;
                }
            }
            pa = pb;
        }
        for (var end = 0u; end < 2u + wb_zu; end = end + 1u) {
            if (!wb_near_hole(ro, rd, i, end, best)) {
                continue;
            }
            for (var q = 16u + 3u * end; q < 19u + 3u * end; q = q + 1u) {
                let pc = wb_piece(i, q);
                let a = max(pc.sa, lo);
                let bb = min(pc.sb, hi);
                if (bb > a) {
                    let e = we_capsule(ro, rd, mix(pc.a, pc.b, (a - pc.sa) / 40.0), mix(pc.a, pc.b, (bb - pc.sa) / 40.0), WE_R * wb_taper(wb_sh - a));
                    if (e > 0.0 && e < best) {
                        best = e;
                    }
                }
            }
        }
    }
    let hc = wb_lho - wb_lhx * 18.0;
    let e = we_capsule(ro, rd, hc, hc + wb_lhx * 40.0, 34.0 - 10.0 * (1.0 - max(wb_open, wb_gape)));
    if (e > 0.0 && e < best) {
        best = e;
    }
    return select(WE_MISS, best, best < min(tmax, WE_MISS));
}
fn we_body_head_near(rd: vec3<f32>, tmax: f32, t: f32) -> bool {
    wb_setup_core(t);
    if (!wb_ok) {
        return false;
    }
    wb_head_lite();
    let hr = 92.0 + 42.0 * max(wb_open, wb_gape);
    let hc = wb_lho + wb_lhx * 8.0;
    let hb = dot(hc, rd);
    let hd = dot(hc, hc) - hb * hb;
    return hd < hr * hr && hb + hr > 0.0 && hb - sqrt(hr * hr - hd) < tmax;
}
fn we_eye_hit_at(eo: vec3<f32>, rd: vec3<f32>, tmax: f32, t: f32, es: f32) -> WeHit {
    wb_eye_d = 1.0e9;
    wb_eye_o = eo;
    wb_tube = false;
    wb_trd = rd;
    var t0 = 0.0;
    let ub = t - we_w(WE_EYE_T);
    if (es > -1.0e8 && we_w(WE_EYE_T) > 0.0 && ub > 0.35 && ub < we_w(WE_EYE_T + 3u)) {
        wb_tube = true;
        wb_tm = 600.0;
        return wb_miss();
    }
    if (es > -1.0e8 && !(we_w(WE_EYE_T) > 0.0 && t >= wb_tip_t())) {
        wb_setup_lite(t);
        wb_eb = wb_sh - es;
        if (wb_ok && wb_sh - es > WB_HEAD + 3.0 && es > wb_sh - WE_LEN + 40.0) {
            let h = wb_tube_hit(eo, rd, tmax, es);
            if (!wb_thead) {
                wb_tube = true;
                return h;
            }
            t0 = wb_thd;
            wb_headonly = t0 > 0.0;
        } else {
            wb_eye_d = 0.0;
            wb_headfwd = true;
        }
    }
    var h = we_body_hit(eo + rd * t0, rd, tmax - t0, t);
    wb_headonly = false;
    wb_headfwd = false;
    if (h.d < WE_MISS) {
        h.d = h.d + t0;
    }
    return h;
}
var<private> wb_eye_d: f32 = 1.0e9;
var<private> wb_eye_o: vec3<f32>;
var<private> wb_tube: bool;
var<private> wb_thead: bool;
var<private> wb_tm: f32;
var<private> wb_thd: f32;
var<private> wb_headonly: bool;
var<private> wb_headfwd: bool;
fn we_throat_miss() -> vec4<f32> {
    let fogc = WB_SOUL * (0.45 + 0.5 * wb_glow);
    if (wb_tube) {
        return vec4<f32>(WB_SOUL * (0.06 + 0.12 * wb_glow), wb_tm);
    }
    let o = max(wb_open, wb_gape);
    let dx = dot(wb_trd, wb_hx);
    let th = dot(wb_ho - wb_eye_o, wb_hx) / max(dx, 1.0e-4);
    let qh = wb_eye_o + wb_trd * th - wb_ho;
    let out = o > 0.05 && dx > 0.2 && length(qh - wb_hx * dot(qh, wb_hx)) < 20.0 + 40.0 * o;
    if (wb_eye_d < 27.0 && !out) {
        return vec4<f32>(WB_SOUL * (0.06 + 0.12 * wb_glow), 600.0);
    }
    if ((wb_eye_o - we_o).y < -6.0) {
        return vec4<f32>(WB_SOUL * (0.06 + 0.12 * wb_glow), 600.0);
    }
    return vec4<f32>(fogc, 1.0e9);
}
const WB_TNA: f32 = 108.0;
fn wb_tcell(c: vec2<f32>) -> f32 {
    let k = u32((i32(c.y) % 108 + 108) % 108);
    var h = floor(wb_h(u32(i32(c.x) + 100000), k, 71u) * 1.9) + 2.0 * wb_rib(c.x + 0.5);
    return select(h, 0.0, k % 9u == 0u);
}
fn wb_tpos(t: f32) -> vec4<f32> {
    let p = wb_eye_o + wb_trd * t - wb_tpa;
    let x = dot(p, wb_tax);
    let w = p - wb_tax * x;
    let f = clamp(x / wb_tl, 0.0, 1.0);
    let ph = atan2(dot(w, mix(wb_tfa.y, wb_tfb.y, f)), dot(w, mix(wb_tfa.z, wb_tfb.z, f)));
    let c = vec2<f32>(wb_sh - wb_tsa - wb_tdir * x, (ph / TAU + 0.5) * WB_TNA);
    return vec4<f32>(c, length(w), wb_tcell(floor(c)));
}
var<private> wb_trd: vec3<f32>;
var<private> wb_tpa: vec3<f32>;
var<private> wb_tax: vec3<f32>;
var<private> wb_tl: f32;
var<private> wb_tsa: f32;
var<private> wb_tdir: f32;
var<private> wb_tfa: WbFr;
var<private> wb_tfb: WbFr;
fn wb_trad(b: f32) -> f32 {
    return max((WB_RT + 0.5) * wb_taper(b), wb_eye_d + 1.5);
}
fn wb_tfr(s: f32, tg: vec3<f32>) -> WbFr {
    var side = wb_plane(wb_n - 1u);
    for (var i = 0u; i < wb_n; i = i + 1u) {
        let s0 = we_arch_s0(i);
        if (s < s0) {
            let rs = we_run_s(i);
            let m = min(50.0, 0.3 * (s0 - rs));
            side = wb_slerp_h(select(wb_sign_plane(), wb_plane(max(i, 1u) - 1u), i > 0u), wb_plane(i), we_ss(rs + m, s0 - m, s));
            break;
        }
        if (s <= s0 + we_arch_len(i)) {
            side = wb_plane(i);
            break;
        }
    }
    return wb_frame_safe(vec3<f32>(0.0), tg, side);
}
fn wb_tube_hit(eo: vec3<f32>, rd: vec3<f32>, tmax: f32, es: f32) -> WeHit {
    let s_hi = wb_sh - WB_HEAD;
    wb_thead = false;
    wb_tm = 600.0;
    let s_lo = wb_sh - WE_LEN + 30.0;
    var sa = floor(es / 12.0) * 12.0;
    var qa = WePt(vec3<f32>(0.0), vec3<f32>(0.0, 1.0, 0.0));
    var dir = 1.0;
    var pa = vec3<f32>(0.0);
    var sb = sa;
    var tb = qa.t;
    var th = -1.0;
    var rw = WB_RT;
    var ax = qa.t;
    var len = 1.0;
    var tc = -1.0;
    var nst = vec3<f32>(0.0);
    for (var k = 0; k < 37 + wb_z; k = k + 1) {
        if (k > 0) {
            if ((dir > 0.0 && sa >= s_hi - 0.05) || sa <= s_lo) {
                wb_thead = dir > 0.0;
                break;
            }
            let g = select(24.0, 12.0, abs(sa - es) < 48.0);
            sb = min(select(ceil(sa / g - 1.0), floor(sa / g + 1.0), dir > 0.0) * g, s_hi);
        }
        let qb = we_pt(sb);
        let pb = we_o + qb.p;
        tb = qb.t;
        if (k == 0) {
            dir = select(-1.0, 1.0, dot(rd, qb.t) >= 0.0);
            let v = eo - pb;
            wb_eye_d = length(v - qb.t * dot(v, qb.t));
            if (wb_eye_d >= 20.0) {
                wb_thead = true;
                wb_thd = 0.0;
                return wb_miss();
            }
            pa = pb;
            qa = qb;
            continue;
        }
        len = max(length(pb - pa), 1.0e-3);
        ax = (pb - pa) / len;
        rw = wb_trad(wb_sh - 0.5 * (sa + sb));
        if (tc > 0.0) {
            let o = eo + rd * tc - pa;
            if (length(o - ax * dot(o, ax)) > rw) {
                th = tc;
                break;
            }
        }
        let te = wb_cyl(eo - pa, rd, ax, rw).y;
        let nb = qb.t * dir;
        let dn = dot(rd, nb);
        if (dn < 1.0e-5 || te < dot(pb - eo, nb) / dn) {
            th = te;
            break;
        }
        tc = dot(pb - eo, nb) / dn;
        nst = -nb;
        sa = sb;
        pa = pb;
        qa = qb;
    }
    if (wb_thead) {
        wb_thd = max(dot(pa - eo, qa.t) / max(dot(rd, qa.t), 1.0e-5), 0.0);
        return wb_miss();
    }
    if (th == tc && tc > 0.0) {
        let pm = eo + rd * th;
        return WeHit(th, pm, nst, WB_M_THROAT, wb_glow, wb_sh - sa, WB_B_TILES, 0u, fract(pm.xz + pm.y), 0.5, 1.0, 0.0,
            0.7, nst, 1.0);
    }
    if (th < 0.0 || th > min(tmax, 700.0)) {
        return wb_miss();
    }
    wb_trd = rd;
    wb_tpa = pa;
    wb_tax = ax;
    wb_tl = len;
    wb_tsa = sa;
    wb_tdir = dir;
    for (var e = 0; e < 2 + wb_z; e = e + 1) {
        let f = wb_tfr(select(sa, sb, e == 1), select(qa.t, tb, e == 1));
        if (e == 0) {
            wb_tfa = f;
        } else {
            wb_tfb = f;
        }
    }
    let ti = clamp(wb_cyl(eo - pa, rd, ax, rw - 3.2).y, 0.0, th);
    var lo = ti;
    var hi = th;
    var q0 = vec4<f32>(0.0, 0.0, 0.0, -1.0);
    var q = q0;
    var found = false;
    for (var i = 1; i <= 14 + wb_z; i = i + 1) {
        let tt = select(mix(ti, th, f32(i) / 10.0), 0.5 * (lo + hi), found);
        let qt = wb_tpos(tt);
        if (qt.z > rw - qt.w || (!found && i == 10)) {
            hi = tt;
            q = qt;
            found = true;
        } else {
            lo = tt;
            q0 = qt;
        }
    }
    let pw = eo + rd * hi;
    let w = pw - pa - ax * dot(pw - pa, ax);
    let rn = w / max(length(w), 1.0e-4);
    var n = -rn;
    var face = 0u;
    var uv = fract(q.xy);
    let c0 = floor(q0.xy);
    let c1 = floor(q.xy);
    if (c0.x != c1.x && q0.w >= 0.0 && q0.w < q.w) {
        n = -sign(dot(rd, ax)) * ax;
        face = 2u;
        uv = vec2<f32>(fract(q.y), fract(q.z));
    } else if (c0.y != c1.y && q0.w >= 0.0 && q0.w < q.w) {
        let tg = cross(ax, rn);
        n = -sign(dot(rd, tg)) * tg;
        face = 2u;
        uv = vec2<f32>(fract(q.x), fract(q.z));
    }
    let k = u32((i32(c1.y) % 108 + 108) % 108);
    let hb = wb_h(u32(i32(c1.x) + 100000), k, 72u);
    var blk = select(select(WB_B_PBLACK, WB_B_DEEPSLATE, hb < 0.7), WB_B_TILES, hb < 0.42);
    var mat = WB_M_THROAT;
    if (k % 9u == 0u || hb > 0.9) {
        blk = WB_B_SCULK;
        mat = WB_M_SCULK;
    } else if (q.w >= 2.0) {
        blk = WB_B_DBRICKS;
    }
    return WeHit(hi, pw, n, mat, wb_glow, wb_sh - wb_tsa - dir * dot(pw - pa, ax), blk, face, uv,
        0.5 + 0.17 * q.w, 1.0, 0.0, 0.8 + 0.3 * hb, n, 1.0);
}
fn wb_band(b: f32, t: f32) -> f32 {
    let tc = we_w(WE_FX_T);
    let sw = 1.0 + 1.5 * select(0.0, exp((tc - t) / 2.5), tc > 0.0 && t > tc);
    return pow(0.5 + 0.5 * sin(TAU * (b / 46.0 + t * 1.1)), 6.0) * sw;
}
fn we_throat_glow(s: f32, t: f32) -> vec3<f32> {
    return WB_TEAL * (0.06 + 0.55 * wb_band(wb_sh - s, t));
}
fn we_throat_far(t: f32) -> vec3<f32> {
    wb_setup_lite(t);
    return WB_SOUL * (0.06 + 0.12 * wb_glow);
}
fn wb_inside_colour(h: WeHit, rd: vec3<f32>, t: f32) -> vec3<f32> {
    let tx = wb_tex(h.blk, h.face, h.uv, wb_lod(h.d));
    let alb = tx.rgb * h.tone;
    let band = wb_band(h.b, t);
    let fac = 0.4 + 0.6 * pow(max(dot(h.n, -rd), 0.0), 1.2);
    var col = alb * (WB_TEAL * (0.03 + 0.45 * band) * h.ao * fac + vec3<f32>(0.003, 0.004, 0.006));
    col = col + alb * WB_SOUL * (h.mouth * 0.6 + select(0.0, 0.05 + 0.15 * wb_glow, h.mat == WB_M_TOOTH));
    if (wb_ready_h == wb_t) {
        let dv = h.p - wb_ho;
        col = col + alb * vec3<f32>(0.7, 0.72, 0.75) * max(wb_open, wb_gape) / (1.0 + dot(dv, dv) / 900.0)
            * (0.3 + 0.7 * max(dot(h.n, wb_hx), 0.0));
    }
    if (h.mat == WB_M_SCULK) {
        let pulse = 0.5 + 0.5 * sin(TAU * h.b / 110.0 - 2.6 * t + 1.2);
        col = col + alb * WB_TEAL * (1.2 + 9.0 * we_ss(1.25, 2.4, tx.w)) * (0.25 + 0.6 * pulse + band);
    }
    let fogc = WB_SOUL * (0.06 + 0.12 * wb_glow) * select(0.3, 1.0, h.b < wb_eb);
    return mix(col, fogc, we_ss(30.0, 260.0, h.d));
}
var<private> wb_eb: f32 = 0.0;
fn we_capsule(ro: vec3<f32>, rd: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let ba = b - a;
    let oa = ro - a;
    let baba = dot(ba, ba);
    let bard = dot(ba, rd);
    let baoa = dot(ba, oa);
    let rdoa = dot(rd, oa);
    let oaoa = dot(oa, oa);
    let qa = baba - bard * bard;
    let qb = baba * rdoa - baoa * bard;
    let qc = baba * oaoa - baoa * baoa - r * r * baba;
    let h = qb * qb - qa * qc;
    if (h < 0.0) {
        return -1.0;
    }
    var y = -1.0;
    if (abs(qa) > 1.0e-6) {
        let t = (-qb - sqrt(h)) / qa;
        y = baoa + t * bard;
        if (y > 0.0 && y < baba) {
            return t;
        }
    } else {
        y = select(baba, 0.0, bard > 0.0);
    }
    let oc = select(ro - b, oa, y <= 0.0);
    let b2 = dot(rd, oc);
    let c2 = dot(oc, oc) - r * r;
    let h2 = b2 * b2 - c2;
    if (h2 > 0.0) {
        return -b2 - sqrt(h2);
    }
    return -1.0;
}
const WE_STANDIN_MOUND: bool = false;
const WEF_TEST_CATCH: vec2<f32> = vec2<f32>(-1.0, -1.0);
const WEF_WIND: f32 = 1.0;
const WEF_DETAIL: f32 = 1.0;
const WEF_SHUT_D: f32 = 0.3;
const WEF_W_CAUGHT: u32 = 0u;      // when the jaws close on the player (strike seconds; 0 or less: not caught)
const WEF_W_SPIT: u32 = 1u;        // when it spits them out
const WEF_W_END: u32 = 2u;         // the strike's last second (the land's; 0: worked out here, wef_end)
const WEF_HF: u32 = 16u;
const WEF_BK: u32 = 1024u;
const WEF_B_DIRT: u32 = 0u;
const WEF_B_COARSE: u32 = 1u;
const WEF_B_GRASS: u32 = 2u;
const WEF_B_STONE: u32 = 3u;
const WEF_B_COBBLE: u32 = 4u;
const WEF_B_DEEP: u32 = 5u;
const WEF_B_GRAVEL: u32 = 6u;
const WEF_B_SAND: u32 = 7u;
const WEF_B_LOG: u32 = 8u;
const WEF_B_LEAVES: u32 = 12u;
const WEF_B_IRON: u32 = 16u;
const WEF_B_DIAMOND: u32 = 17u;
const WEF_B_SCULK: u32 = 18u;           // the land's heightfield, if given (wef_hf)
const WEF_G: f32 = 26.0;
const WEF_AMOUNT: f32 = 0.5;
const WEF_FALL: f32 = 32.0;
const WEF_LIFE: f32 = 16.0;
const WEF_NB: u32 = 90u;           // pieces a breach throws (the first; the hops fewer)
const WEF_NI: u32 = 48u;           // pieces a bite draws in
const WEF_SRC: u32 = 20u;          // dust sources at most: holes (12), runs (6)
struct WeOut {
    c: vec4<f32>,
    e: vec4<f32>,
}
fn we_ellipsoid(rd: vec3<f32>, c: vec3<f32>, r: vec3<f32>) -> f32 {
    let oc = -c / r;
    let d = rd / r;
    let a = dot(d, d);
    let b = dot(oc, d);
    let cc = dot(oc, oc) - 1.0;
    let h = b * b - a * cc;
    if (h < 0.0) {
        return -1.0;
    }
    return (-b - sqrt(h)) / a;
}
fn we_debug(uv: vec2<f32>, rd: vec3<f32>, scene_len: f32, col: vec3<f32>) -> vec3<f32> {
    let m = u32(we_w(WE_DBG_T));
    if (m == 0u) {
        return col;
    }
    var out = col;
    var tr = 1.0e9;
    var tg = 1.0e9;
    var err = 0.0;
    for (var k = 0u; k < min(m, 64u); k = k + 1u) {
        let o = WE_DBG_T + 1u + 4u * k;
        let s = we_w(o);
        let pr = vec3<f32>(we_w(o + 1u), we_w(o + 2u), we_w(o + 3u));
        let pg = we_point(s);
        err = max(err, length(pr - pg));
        let a = we_ellipsoid(rd, we_o + pr, vec3<f32>(3.0));
        if (a > 0.0) {
            tr = min(tr, a);
        }
        let b = we_ellipsoid(rd, we_o + pg, vec3<f32>(3.0));
        if (b > 0.0) {
            tg = min(tg, b);
        }
    }
    let hq = WE_DBG_T + 1u + 4u * 64u;
    let q = u32(we_w(hq));
    var herr = 0.0;
    for (var k = 0u; k < min(q, 64u); k = k + 1u) {
        herr = max(herr, abs(we_head(we_w(hq + 1u + 2u * k)) - we_w(hq + 2u + 2u * k)));
    }
    let near = min(tr, tg);
    if (near < scene_len + 2.0 && near < 1.0e8) {
        out = select(select(vec3<f32>(0.0, 0.9, 0.1), vec3<f32>(0.9, 0.05, 0.05), tr < tg), vec3<f32>(1.0, 0.85, 0.0), abs(tr - tg) < 0.5);
    }
    if (uv.x < 0.06 && uv.y < 0.06) {
        out = select(vec3<f32>(0.9, 0.0, 0.0), vec3<f32>(0.0, 0.8, 0.0), err < 0.05 && herr < 0.05);
    }
    return out;
}
fn wef_knot(h: u32) -> vec3<f32> {
    return select(we_arch_to(h / 2u), we_arch_from(h / 2u), (h & 1u) == 0u);
}
fn wef_tb(h: u32) -> f32 {
    return select(-1.0e4, we_arch_t_out(h / 2u), (h & 1u) == 0u);
}
fn wef_ti(h: u32) -> f32 {
    return select(-1.0e4, we_arch_t_in(h / 2u), (h & 1u) == 1u);
}
fn wef_lw(i: u32, w: u32) -> f32 {
    if (we_w(WE_LAND_T) < 0.5 || i >= we_n()) {
        return -1.0;
    }
    let v = we_w(WE_LAND_T + 224u + 16u * i + w);
    return select(-1.0, v, v > 0.0);
}
fn wef_tail_in(h: u32) -> f32 {
    let i = h / 2u;
    let lw = wef_lw(i + 1u, 11u);
    if (lw > 0.0) {
        return lw;
    }
    return we_arch_t_in(i) + WE_LEN / max(we_aw(i, WE_R_VIN), 60.0);
}
fn wef_tail_out(h: u32) -> f32 {
    let i = h / 2u;
    let lw = wef_lw(i, 12u);
    if (lw > 0.0) {
        return lw;
    }
    return wef_tail_in(h + 1u) - we_arch_len(i) / max(we_aw(i, WE_R_VIN), 60.0);
}
fn wef_sb(h: u32) -> f32 {
    let i = h / 2u;
    if (i == 0u) {
        return 1.0;
    }
    let ap = we_arch_apex(i);
    return clamp(0.45 + 0.4 * sqrt(max(ap, 1.0) / WE_APEX), 0.45, 0.85) * (0.9 + 0.2 * fh21(vec2<f32>(f32(i), 3.7)));
}
fn wef_bs(h: u32) -> f32 {
    let i = h / 2u;
    let ap = we_arch_apex(i);
    return clamp(0.4 + 0.6 * sqrt(max(ap, 1.0) / WE_APEX), 0.5, 1.0) * select(0.85, 1.0, i + 1u == we_n() || we_arch_hold(i).x >= 0.0);
}
fn wef_gone(t: f32) -> bool {
    let n = we_n();
    return n > 0u && t > wef_tail_in(2u * n - 1u) + 2.0;
}
fn wef_end() -> f32 {
    let e = we_w(WE_FX_T + WEF_W_END);
    if (e > 0.0) {
        return e;
    }
    let n = we_n();
    if (n == 0u) {
        return WE_LEN_S;
    }
    return max(WE_LEN_S, wef_tail_in(2u * n - 1u) + 15.0);
}
fn wef_fade(t: f32) -> f32 {
    let e = wef_end();
    return 1.0 - smoothstep(e - 7.0, e, t);
}
fn wef_vh(p: vec2<f32>) -> f32 {
    let q = fract(p * vec2<f32>(0.1031, 0.1030));
    let r = q + dot(q, q.yx + 33.33);
    return fract((r.x + r.y) * r.x);
}
fn wef_vn(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(wef_vh(i), wef_vh(i + vec2<f32>(1.0, 0.0)), u.x), mix(wef_vh(i + vec2<f32>(0.0, 1.0)), wef_vh(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn wef_b(q2: f32) -> f32 {
    let u = max(1.0 - q2, 0.0);
    return u * u;
}
var<private> wef_m: WeMnd;
var<private> wef_hd: vec2<f32>;
fn wef_begin(t: f32) {
    wef_m = we_mound(t);
    wef_hd = we_sdir;
    if (wef_m.arch >= 0) {
        let i = u32(wef_m.arch);
        let d = we_arch_from(i).xz - we_run_from(i).xz;
        if (dot(d, d) > 1.0) {
            wef_hd = normalize(d);
        }
    }
}
fn wef_dome_lift(x: vec2<f32>, dh: f32, t: f32) -> f32 {
    if (dh <= 0.01) {
        return 0.0;
    }
    let q2 = dot(x, x) / (WE_DOME_R * WE_DOME_R) * (0.85 + 0.3 * wef_vn(x * 0.05 + vec2<f32>(3.0, 9.0)));
    let shiver = 1.0 + 0.05 * (dh / WE_DOME_H) * sin(t * 37.0 + x.x * 0.9 + x.y * 0.6);
    return dh * wef_b(q2) * shiver;
}
fn wef_lift_at(x: vec2<f32>, mc: vec2<f32>, mh: f32, dir: vec2<f32>, dc: vec2<f32>, dh: f32, t: f32) -> f32 {
    var lift = 0.0;
    if (mh > 0.01) {
        let d = x - mc;
        let u = dot(d, dir);
        let v = d.x * dir.y - d.y * dir.x;
        let hb = mh * (0.8 + 0.4 * wef_vn(x * 0.04 + vec2<f32>(0.0, t * 0.35)));
        let ua = u / (WE_MOUND_R * select(1.4, 0.95, u > 0.0));
        let va = v / (WE_MOUND_R * (0.85 + 0.3 * wef_vn(x * 0.06 + vec2<f32>(7.0, 1.0))));
        var m = wef_b(ua * ua + va * va);
        let ub = (u - WE_MOUND_R * 1.3) / 13.0;
        let vb = v / (WE_MOUND_R * 1.35);
        m = m + 0.16 * wef_b(ub * ub + vb * vb);
        let us = (u + WE_MOUND_R * 1.75) / 24.0;
        let vs = v / (WE_MOUND_R * 0.6);
        m = m - 0.2 * wef_b(us * us + vs * vs);
        lift = hb * m * (1.0 + 0.07 * sin(t * 5.3 - u * 0.15));
    }
    return lift + wef_dome_lift(x - dc, dh, t);
}
fn wef_lift(x: vec2<f32>, t: f32) -> f32 {
    return 0.0 * wef_lift_at(x, wef_m.at.xz, 0.0, wef_hd, wef_m.dome_at.xz, 0.0, t);
}
fn wef_cracks(x: vec2<f32>, t: f32) -> vec2<f32> {
    return wef_crack(x - wef_m.dome_at.xz, wef_m.dome / WE_DOME_H);
}
fn wef_crack(x: vec2<f32>, g: f32) -> vec2<f32> {
    if (g <= 0.0) {
        return vec2<f32>(0.0);
    }
    let r = length(x);
    let open = g * smoothstep(WE_DOME_R * 1.15 * g + 4.0, WE_DOME_R * 0.25 * g, r);
    if (open <= 0.001) {
        return vec2<f32>(0.0);
    }
    let ang = atan2(x.y, x.x);
    let q = vec2<f32>(r / 7.5, ang * max(r, 6.0) / 10.0) + vec2<f32>(wef_vn(x * 0.11), wef_vn(x * 0.11 + 5.0)) * 0.8;
    let i = floor(q);
    let f = q - i;
    var d1 = 9.0;
    var d2 = 9.0;
    for (var a = -1; a <= 1; a = a + 1) {
        for (var b = -1; b <= 1; b = b + 1) {
            let o = vec2<f32>(f32(a), f32(b));
            let pt = o + vec2<f32>(wef_vh(i + o), wef_vh(i + o + 17.0)) * 0.8 + 0.1 - f;
            let dd = dot(pt, pt);
            if (dd < d1) {
                d2 = d1;
                d1 = dd;
            } else if (dd < d2) {
                d2 = dd;
            }
        }
    }
    let e = (sqrt(d2) - sqrt(d1)) * 4.0;
    let w = 0.06 + 0.3 * open * (0.6 + 0.8 * wef_vn(x * 0.2));
    let core = smoothstep(w, w * 0.25, e) * open;
    let lips = exp(-e / (0.3 + 0.5 * open)) * open;
    return vec2<f32>(core, lips);
}
struct WefLight {
    fog: vec3<f32>,
    sunc: vec3<f32>,
    amb: vec3<f32>,
    haze: vec3<f32>,
    L: vec3<f32>,
    day: f32,
}
fn wef_light() -> WefLight {
    let sun = frame.sun.xyz;
    let day = saturate(sun.y * 2.5 + 0.35);
    let sun_up = smoothstep(-0.12, 0.06, sun.y);
    let warm = (1.0 - smoothstep(0.02, 0.4, sun.y)) * smoothstep(-0.2, -0.02, sun.y);
    let moon = smoothstep(-0.02, -0.2, sun.y);
    let L = normalize(select(-sun, sun, sun.y > -0.04) + vec3<f32>(0.0, 0.03, 0.0));
    var skyl = srgb_to_linear(frame.sky_color.rgb);
    var nsk = 1.0;
    for (var s = 0; s < 3; s = s + 1) {
        let su = vec2<f32>(0.2 + 0.3 * f32(s), 0.04);
        if (is_sky(depth_at(su))) {
            skyl = skyl + srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, su, 0.0).rgb);
            nsk = nsk + 1.0;
        }
    }
    skyl = skyl / nsk;
    let amb = mix(vec3<f32>(0.03, 0.035, 0.05), skyl * 0.8 + vec3<f32>(0.04), day);
    let sunc = mix(vec3<f32>(1.3, 1.2, 1.04), mix(vec3<f32>(1.5, 0.68, 0.3), vec3<f32>(1.3, 0.38, 0.14), smoothstep(0.0, -0.1, sun.y)), warm) * sun_up + vec3<f32>(0.07, 0.09, 0.14) * moon;
    let haze = mix(vec3<f32>(0.02, 0.025, 0.04), skyl * 1.05, day);
    let sund = mix(vec3<f32>(dot(sunc, vec3<f32>(0.2126, 0.7152, 0.0722))), sunc, 0.35);
    return WefLight(srgb_to_linear(frame.fog_color.rgb), sund, amb, haze, L, day);
}
fn wef_fog(t: f32) -> f32 {
    let R = max(frame.view_params.z, 64.0);
    let u = saturate((t - 0.4 * R) / (1.0 * R));
    return u * u * (3.0 - 2.0 * u) * 0.9;
}
var<private> wef_loc: vec4<f32>;
fn wef_hf(xz: vec2<f32>) -> vec2<f32> {
    let b = WE_FX_T + WEF_HF;
    let nx = we_w(b);
    let nz = we_w(b + 1u);
    if (nx < 2.0 || nz < 2.0) {
        return vec2<f32>(0.0, 0.0);
    }
    let cell = max(we_w(b + 4u), 1.0);
    let f = (xz - vec2<f32>(we_w(b + 2u), we_w(b + 3u))) / cell;
    let fc = clamp(f, vec2<f32>(0.0), vec2<f32>(nx - 1.001, nz - 1.001));
    let i0 = vec2<u32>(floor(fc));
    let u = fc - floor(fc);
    let w0 = b + 8u + i0.y * u32(nx) + i0.x;
    let h00 = we_w(w0);
    let h10 = we_w(w0 + 1u);
    let h01 = we_w(w0 + u32(nx));
    let h11 = we_w(w0 + u32(nx) + 1u);
    let g = mix(mix(h00, h10, u.x), mix(h01, h11, u.x), u.y);
    let out = max(max(-f.x, f.x - (nx - 1.0)), max(-f.y, f.y - (nz - 1.0)));
    return vec2<f32>(g, 1.0 - smoothstep(0.0, 3.0, out));
}
fn wef_ssg(xz: vec2<f32>, base: f32) -> f32 {
    var lo = base - 70.0;
    var hi = base + 50.0;
    var g = base;
    for (var i = 0; i < 4; i = i + 1) {
        let q = we_o + vec3<f32>(xz.x, g, xz.y);
        let sp = project_rel(q);
        if (sp.z < 0.0 || any(sp.xy < vec2<f32>(0.002)) || any(sp.xy > vec2<f32>(0.998))) {
            return select(base, g, i > 0);
        }
        let d = depth_at(sp.xy);
        let lq = length(q);
        let tol = 2.0 + 0.008 * lq;
        if (is_sky(d)) {
            if (i == 0) {
                return -1.0e5;
            }
            hi = g;
        } else {
            let Q = world_offset(sp.xy, d) - we_o;
            let e = length(Q.xz - xz);
            if (e < tol) {
                return Q.y;
            }
            if (length(Q + we_o) > lq) {
                hi = g;
            } else if (e < 12.0 * tol) {
                lo = g;
            } else {
                return min(hi, max(g, base));
            }
        }
        g = 0.5 * (lo + hi);
    }
    return g;
}
var<private> wef_landw: f32;
fn wef_ground(xz: vec2<f32>, base: f32) -> f32 {
    let hf = wef_hf(xz);
    var g = base;
    wef_landw = 1.0;
    if (hf.y > 0.99) {
        g = hf.x;
    } else {
        let c = xz / 10.0 - 0.5;
        let i = floor(c);
        let f = c - i;
        let u = f * f * (3.0 - 2.0 * f);
        var gs = 0.0;
        var ws = 0.0;
        for (var k = 0; k < 4; k = k + 1) {
            let o = vec2<f32>(f32(k & 1), f32(k >> 1u));
            let gk = wef_ssg((i + o + vec2<f32>(0.5)) * 10.0, base);
            let wk = mix(1.0 - u.x, u.x, o.x) * mix(1.0 - u.y, u.y, o.y);
            if (gk > -1.0e4) {
                gs = gs + gk * wk;
                ws = ws + wk;
            }
        }
        wef_landw = smoothstep(0.15, 0.85, ws);
        g = select(base, gs / max(ws, 1.0e-4), ws > 1.0e-3);
        g = mix(g, hf.x, hf.y);
    }
    return g;
}
fn wef_dome(p: vec3<f32>) -> f32 {
    let b = floor(p - 0.5);
    var hmax = 0.0;
    for (var c = 0u; c < 8u; c = c + 1u) {
        let o = vec3<f32>(f32(c & 1u), f32((c >> 1u) & 1u), f32(c >> 2u));
        let cell = b + o;
        let q = bitcast<vec3<u32>>(vec3<i32>(cell));
        let hs = pcg(q.x ^ pcg(q.y ^ pcg(q.z + 0x77u)));
        let jit = vec3<f32>(f32(hs & 1023u), f32((hs >> 10u) & 1023u), f32((hs >> 20u) & 1023u)) * (0.7 / 1023.0) + 0.15;
        let sz = 0.7 + 0.55 * f32(pcg(hs) & 1023u) / 1023.0;
        let e = cell + jit - p;
        hmax = max(hmax, sz * sqrt(saturate(1.0 - dot(e, e) * 1.7 / (sz * sz))));
    }
    return hmax;
}
fn wef_turn(k: i32, p: vec3<f32>) -> vec3<f32> {
    if (k == 0) {
        return mat3x3<f32>(0.3360, 0.8941, -0.2961, -0.6542, 0.4410, 0.6146, 0.6801, -0.0779, 0.7290) * p;
    }
    if (k == 1) {
        return mat3x3<f32>(-0.5370, 0.2440, 0.8075, 0.7970, -0.1867, 0.5744, 0.2909, 0.9516, -0.0985) * p;
    }
    return mat3x3<f32>(0.8660, -0.3536, 0.3536, 0.0, 0.7071, 0.7071, -0.5, -0.6124, 0.6124) * p;
}
fn wef_roll(r: f32, h: f32, cr: f32, ch: f32, ang: f32, rad: f32) -> vec2<f32> {
    let d = vec2<f32>(r - cr, h - ch);
    let a = ang * exp(-dot(d, d) / (rad * rad));
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(cr + d.x * c - d.y * s, ch + d.x * s + d.y * c);
}
const WEF_NP: u32 = 10u;
var<private> wef_puf: array<vec4<f32>, 12>;
var<private> wef_pax: array<vec4<f32>, 12>;
var<private> wef_plife: array<f32, 12>;
var<private> wef_pmax: vec2<f32>;
const WEF_NC: u32 = 14u;
var<private> wef_cl: array<vec4<f32>, 14>;
var<private> wef_ct: array<vec4<f32>, 14>;
var<private> wef_ctl: array<f32, 14>;
var<private> wef_cmax: vec2<f32>;
var<private> wef_pni: u32;
var<private> wef_crease: f32;
var<private> wef_glow: f32;
var<private> wef_earth: vec3<f32>;
var<private> wef_clear: f32;
var<private> wef_dt: f32;
var<private> wef_L: vec3<f32>;
var<private> wef_tt: f32;
var<private> wef_fr: f32;
struct WefHk {
    H: vec3<f32>,
    k: u32,
    ab: f32,       // since the head broke out of it (or -1e4)
    ai: f32,       // since it went in
    sb: f32,
    bs: f32,
    tout: f32,     // the tail out of it, and into it
    tin: f32,
    climb: f32,    // how high the head has climbed out of it, to 90
    reach: vec2<f32>, // wef_hole_reach's: the dust is faded out before it
    dome: f32,     // how high the land over it is domed now (before a breach), 0 to 1
    fade: f32,
}
var<private> wef_tab: bool;
var<private> wef_hkf: f32;
fn wef_hk4(k: u32, q: u32) -> vec4<f32> {
    let a = WEP_T + WEP_HK + 2u * WEP_HKS * k + q;
    return mix(wep_v4(a), wep_v4(a + WEP_HKS), wef_hkf);
}
fn wef_hk1(k: u32, q: u32) -> f32 {
    let a = WEP_T + WEP_HK + 2u * WEP_HKS * k + q;
    return mix(wep_f(a), wep_f(a + WEP_HKS), wef_hkf);
}
fn wef_gpuf(k: u32, m: u32) -> vec4<f32> {
    if (wef_tab) {
        return wef_hk4(k, 9u * m);
    }
    return wef_puf[m];
}
fn wef_gpax(k: u32, m: u32) -> vec4<f32> {
    if (wef_tab) {
        return wef_hk4(k, 9u * m + 4u);
    }
    return wef_pax[m];
}
fn wef_gplife(k: u32, m: u32) -> f32 {
    if (wef_tab) {
        return wef_hk1(k, 9u * m + 8u);
    }
    return wef_plife[m];
}
fn wef_gcl(k: u32, m: u32) -> vec4<f32> {
    if (wef_tab) {
        return wef_hk4(k, 90u + 9u * m);
    }
    return wef_cl[m];
}
fn wef_gct(k: u32, m: u32) -> vec4<f32> {
    if (wef_tab) {
        return wef_hk4(k, 94u + 9u * m);
    }
    return wef_ct[m];
}
fn wef_gctl(k: u32, m: u32) -> f32 {
    if (wef_tab) {
        return wef_hk1(k, 98u + 9u * m);
    }
    return wef_ctl[m];
}
fn wef_hk(k: u32, t: f32) -> WefHk {
    var o: WefHk;
    o.H = wef_knot(k);
    o.k = k;
    o.ab = t - wef_tb(k);
    o.ai = t - wef_ti(k);
    let bh = (k & 1u) == 1u;
    o.dome = select(0.0, wef_m.dome / WE_DOME_H, !bh && length(wef_m.dome_at.xz - o.H.xz) < 4.0);
    o.fade = wef_fade(t);
    wef_tab = false;
    if (wep_nev_ok() && mod_data[WEP_T + 8u] == 1u && k < 12u) {
        wef_tab = true;
        wef_hkf = clamp((t - wep_f(WEP_T + 1u)) / wep_f(WEP_T + 6u), 0.0, 1.0);
        let a = WEP_T + WEP_HK + 2u * WEP_HKS * k;
        let b = a + WEP_HKS;
        wef_pmax = max(vec2<f32>(wep_f(a + 216u), wep_f(a + 217u)), vec2<f32>(wep_f(b + 216u), wep_f(b + 217u)));
        wef_cmax = max(vec2<f32>(wep_f(a + 218u), wep_f(a + 219u)), vec2<f32>(wep_f(b + 218u), wep_f(b + 219u)));
        o.reach = wef_hole_reach(k, t);
        o.climb = wef_hk1(k, 222u);
        o.tout = wep_f(a + 223u);
        o.tin = wep_f(a + 224u);
        o.sb = wep_f(a + 225u);
        o.bs = wep_f(a + 226u);
        return o;
    }
    o.sb = wef_sb(k);
    o.bs = select(1.0, wef_bs(k), bh);
    o.tout = select(wef_tail_out(k), -1.0e4, bh);
    o.tin = select(-1.0e4, wef_tail_in(k), bh);
    o.climb = 0.0;
    if (o.ab > 0.3 && t < o.tout + 1.0) {
        o.climb = min(max(we_head(t) - we_arch_s0(k / 2u), 0.0), 90.0);
    }
    o.reach = wef_hole_reach(k, t);
    wef_cmax = vec2<f32>(0.0, -1.0e9);
    for (var m = 0u; m < WEF_NC; m = m + 1u) {
        wef_cl[m] = vec4<f32>(0.0);
        let tau = o.ai - (0.1 + 0.35 * wef_ph(m, k, 61u));
        if ((k & 1u) == 0u || tau <= 0.0 || o.ai > 10.0) {
            continue;
        }
        let th = (f32(m) + 0.6 * wef_ph(m, k, 62u)) / f32(WEF_NC) * 6.2831853 + 0.7 * f32(k);
        let dir = vec3<f32>(cos(th), 0.0, sin(th));
        let p0 = dir * (WE_R + 3.0) + vec3<f32>(0.0, 2.0, 0.0);
        let v0 = dir * (18.0 + 26.0 * wef_ph(m, k, 63u)) + vec3<f32>(0.0, o.bs * (60.0 + 60.0 * wef_ph(m, k, 64u)), 0.0);
        let ph = wef_fly(p0, v0, tau, 0.08, 24.0);
        let pt = wef_fly(p0, v0, max(tau - 0.45, 0.0), 0.08, 24.0);
        let rad = o.bs * (5.0 + 5.0 * wef_ph(m, k, 65u)) * (0.5 + 0.5 * smoothstep(0.0, 0.3, tau)) + 0.8 * tau;
        wef_cl[m] = vec4<f32>(o.H + ph, rad);
        wef_ct[m] = vec4<f32>(o.H + pt, rad * 1.5 + 1.0);
        wef_ctl[m] = smoothstep(-8.0, 2.0, ph.y) * exp(-max(tau - 3.0, 0.0) / 2.0);
        let rr = max(length(ph.xz), length(pt.xz)) + rad * 2.0;
        wef_cmax = max(wef_cmax, vec2<f32>(rr, max(ph.y, pt.y) + rad * 2.0));
    }
    wef_pmax = vec2<f32>(0.0, -1.0e9);
    let bite = o.ai > 0.0 && (o.ab <= 0.0 || o.ai < o.ab);
    let a0 = select(o.ab, o.ai - 0.15, bite);
    let S = select(o.sb, 1.1 * o.bs, bite);
    for (var m = 0u; m < WEF_NP; m = m + 1u) {
        wef_puf[m] = vec4<f32>(0.0);
        let a = a0 - (0.04 + select(1.3, 0.8, bite) * pow(wef_ph(m, k, 51u), 1.5));
        if (a <= 0.0 || a0 > 12.0) {
            continue;
        }
        let th = (f32(m) + 0.6 * wef_ph(m, k, 52u)) / f32(WEF_NP) * 6.2831853 + f32(k);
        let dir = vec3<f32>(cos(th), 0.0, sin(th));
        let top = S * (16.0 + 34.0 * wef_ph(m, k, 53u));
        let y = top * (1.0 - exp(-a / 1.3)) - 1.4 * max(a - 6.0, 0.0);
        let rr = WE_R + 6.0 + 16.0 * wef_ph(m, k, 54u) + select(12.0, 24.0, bite) * (1.0 - exp(-a / 2.0)) + 2.5 * a;
        let rad = min(S * (5.0 + 10.0 * (1.0 - exp(-a / 1.2))) + 0.6 * a, 16.0);
        wef_puf[m] = vec4<f32>(o.H + dir * rr + vec3<f32>(0.0, max(y, rad * 0.4), 0.0), rad);
        wef_pax[m] = vec4<f32>(vec3<f32>(-dir.z, 0.0, dir.x), -1.6 * (1.0 - exp(-a / 2.2)));
        wef_plife[m] = smoothstep(0.0, 0.25, a) * exp(-max(a - 2.0, 0.0) / 2.2);
        wef_pmax = max(wef_pmax, vec2<f32>(rr + rad * 1.4, max(y, rad * 0.4) + rad * 1.4));
    }
    return o;
}
fn wef_boil(ab: f32, S: f32) -> vec4<f32> {
    let rf = WE_R + 10.0 + S * 75.0 * (1.0 - exp(-ab / 2.5)) + 1.0 * ab;
    let rc = WE_R + 12.0 + 26.0 * S * (1.0 - exp(-ab / 1.6)) + 1.5 * ab;
    let hc = S * (8.0 + 66.0 * (1.0 - exp(-ab / 1.5))) * (1.0 - 0.35 * smoothstep(6.0, 18.0, ab));
    let tube = S * (10.0 + 24.0 * (1.0 - exp(-ab / 1.3))) + 1.1 * ab;
    return vec4<f32>(rf, rc, hc, tube);
}
fn wef_splash(ai: f32, S: f32) -> vec4<f32> {
    let tt = max(ai - 0.12, 0.0);
    let top = max(S * 230.0 * (1.0 - exp(-tt / 0.6)) - 9.0 * max(tt - 2.6, 0.0) * max(tt - 2.6, 0.0), 0.0);
    let rf = 45.0 + 310.0 * S * (1.0 - exp(-ai / 1.8));
    let rc = (WE_R + 17.0) - 8.0 * smoothstep(0.0, 5.0, ai);
    let wid = 10.0 + 2.2 * min(ai, 6.0) + 0.5 * max(ai - 6.0, 0.0);
    return vec4<f32>(top, rf, rc, wid);
}
fn wef_hole_dust(p: vec3<f32>, hk: WefHk, t: f32, g0: f32, lite: bool) -> vec4<f32> {
    let H = hk.H;
    let k = hk.k;
    let q = p - H;
    let r = length(q.xz);
    let inhole = smoothstep(WE_R + 14.0, WE_R + 4.0, r);
    let g = mix(g0, H.y, smoothstep(WE_R + 22.0, WE_R + 6.0, r));
    let h = p.y - g;
    if (h < -4.0 - 30.0 * inhole || h > 260.0) {
        return vec4<f32>(0.0, h, 0.0, 0.0);
    }
    let w = p + vec3<f32>(f32(k) * 71.0, 0.0, f32(k) * 37.0);
    let cs = q.xz / max(r, 1.0e-3);
    var den = 0.0;
    var keep = 0.0;
    var grey = 0.0;
    var dark = 0.0;
    let ab = hk.ab;
    if (ab > 0.0 && ab < WEF_LIFE) {
        let S = hk.sb;
        let bo = wef_boil(ab, S);
        if (ab < 2.0) {
            let rb = WE_R + 4.0 + 95.0 * S * (1.0 - exp(-ab / 0.3));
            let hb = S * (6.0 + 14.0 * (1.0 - exp(-ab / 0.2))) * (1.0 - 0.6 * saturate((r - WE_R) / 110.0));
            if (r < rb + 18.0 && h < hb * 1.6) {
                let m1 = wef_dome(wef_turn(0, w * (1.0 / 7.0) + vec3<f32>(0.0, -2.0 * ab, 0.0)));
                let top = hb * (0.25 + 0.95 * m1);
                let sheet = smoothstep(rb + 12.0, rb - 6.0, r + (m1 - 0.5) * 20.0) * saturate((top - h) / 2.5) * smoothstep(-4.0 - 20.0 * inhole, 0.0, h);
                let bd = 0.12 * S * exp(-ab / 0.45) * sheet;
                den = den + bd;
                dark = dark + 0.7 * bd;
            }
        }
        let hw0 = S * (5.0 + 7.0 * exp(-max(bo.x - r, 0.0) / 30.0)) + 0.25 * ab;
        if (r < bo.x + 30.0 && h < hw0 * 2.2 + 4.0 && ab > 0.4) {
            let rl = wef_roll(r, h, bo.x - 0.45 * hw0, 0.35 * hw0, -1.3 * ab / (1.0 + 0.25 * ab), 0.6 * hw0 + 4.0);
            let wq = vec3<f32>(cs.x * rl.x, rl.y, cs.y * rl.x) + H + vec3<f32>(f32(k) * 71.0, 0.0, 0.0);
            let sc = 1.0 / (9.0 + 0.9 * ab);
            let wl = w - vec3<f32>(cs.x, 0.0, cs.y) * (0.5 * (bo.x - WE_R)) - vec3<f32>(0.0, 0.6 * ab, 0.0);
            let b1 = wef_dome(wef_turn(0, wl * sc));
            let lob = wef_vn(vec2<f32>(cs.x * r, cs.y * r) * (1.0 / 45.0) + vec2<f32>(f32(k) * 3.0, 0.03 * ab));
            var b2 = 0.45;
            let top0 = hw0 * (0.55 + 0.6 * lob) * (0.55 + 0.6 * b1);
            let s0 = bo.x - r + (b1 - 0.5) * 24.0 * S;
            if (!lite && (abs(top0 - h) < 0.35 * hw0 || abs(s0) < 12.0)) {
                b2 = wef_dome(wef_turn(1, wl * sc * 2.6 + vec3<f32>(3.0, 0.0, 1.0)));
            }
            let s = s0 + (b2 - 0.45) * 16.0 + (lob - 0.5) * 20.0;
            let head = 1.0 + 0.35 * exp(-(s - 0.4 * hw0) * (s - 0.4 * hw0) / (hw0 * hw0 + 30.0));
            let top = hw0 * head * (0.55 + 0.6 * lob) * (0.55 + 0.6 * b1 + 0.3 * (b2 - 0.45));
            if (!lite) {
                wef_crease = saturate(0.4 + 0.55 * b1 + 0.25 * (b2 - 0.45));
            }
            let inside = saturate((top - h) / (1.0 + 0.12 * hw0)) * saturate(s / 5.0) * smoothstep(-4.0 - 20.0 * inhole, 0.0, h) * smoothstep(0.4, 2.0, ab);
            let life = 0.75 * exp(-ab / 3.0) + 0.15 * exp(-ab / 8.0);
            den = den + 0.3 * S * inside * life;
        }
        if (!lite) {
            if (ab < 6.0 && r < WE_R + 12.0 + 18.0 * ab) {
                let hc = S * 120.0 * (1.0 - exp(-ab / 0.45)) - 16.0 * max(ab - 1.3, 0.0) * max(ab - 1.3, 0.0);
                if (h < hc) {
                    let shell = exp(-max(r - WE_R - 1.0, 0.0) / (3.0 + 5.0 * ab)) * smoothstep(WE_R - 6.0, WE_R, r);
                    let st = wef_dome(wef_turn(1, vec3<f32>(cs.x * WE_R, h - 40.0 * ab, cs.y * WE_R) * (1.0 / 9.0) + vec3<f32>(f32(k) * 9.0, 0.0, 0.0)));
                    let dd = 0.22 * S * shell * smoothstep(max(hc, 0.0), max(hc, 0.0) * 0.4, h) * exp(-ab / 1.4) * smoothstep(0.35, 0.75, st);
                    keep = keep + dd;
                    dark = dark + dd;
                }
            }
            if (hk.climb > 0.0 && r < WE_R + 10.0 && r > WE_R - 2.0 && h < hk.climb) {
                let shell = smoothstep(WE_R - 2.0, WE_R + 1.0, r) * smoothstep(WE_R + 10.0, WE_R + 2.0, r);
                let fall = wef_dome(wef_turn(2, vec3<f32>(cs.x * WE_R, (h + 30.0 * ab) * 0.6, cs.y * WE_R) * (1.0 / 5.0) + vec3<f32>(f32(k) * 5.0, 0.0, 0.0)));
                let fine = 0.5;
                let pour = (exp(-(ab - 0.3) / 4.0) + 0.3) * smoothstep(hk.tout + 1.0, hk.tout - 1.0, t);
                let dd = 0.55 * S * shell * smoothstep(hk.climb, hk.climb * 0.55, h) * smoothstep(0.5, 0.72, fall * 0.75 + fine * 0.25) * pour;
                keep = keep + dd;
                dark = dark + dd;
            }
        }
        grey = grey + 0.2 * exp(-ab / 3.0);
    }
    if (h < wef_pmax.y && r < wef_pmax.x) {
        var f = 1.0e9;
        var near = wef_pni;
        if (lite) {
            let pf = wef_gpuf(k, near);
            var dv = p - pf.xyz;
            dv.y = dv.y / select(1.0, 1.6, dv.y < 0.0);
            f = select(1.0e9, length(dv) - pf.w, pf.w > 0.0);
        } else {
            var nd = 1.0e9;
            for (var m = 0u; m < WEF_NP; m = m + 1u) {
                let pf = wef_gpuf(k, m);
                if (pf.w <= 0.0) {
                    continue;
                }
                var dv = p - pf.xyz;
                dv.y = dv.y / select(1.0, 1.6, dv.y < 0.0);
                let d = length(dv) - pf.w;
                let hh = saturate(0.5 + 0.5 * (f - d) / 10.0);
                f = mix(f, d, hh) - 10.0 * hh * (1.0 - hh);
                if (d < nd) {
                    nd = d;
                    near = m;
                }
            }
            wef_pni = near;
        }
        let pf = wef_gpuf(k, near);
        if (pf.w > 0.0 && f < pf.w * 0.6) {
            let lp = wef_rot(p - pf.xyz, wef_gpax(k, near).xyz, wef_gpax(k, near).w) + vec3<f32>(f32(near) * 37.0, f32(k) * 11.0, 0.0);
            let sc = 1.0 / (0.42 * pf.w);
            let lq = lp * sc;
            let wq3 = lq + 0.35 * sin(lq.yzx * 0.9 + vec3<f32>(1.3, 4.1, 2.7));
            let b1 = wef_dome(wef_turn(0, wq3));
            var b2 = 0.45;
            if (!lite && abs(f - 0.45 * pf.w * (b1 - 0.3)) < 0.3 * pf.w) {
                b2 = wef_dome(wef_turn(1, wq3 * 2.4 + vec3<f32>(1.7, 0.0, 3.1)));
            }
            let d = min(f - (0.65 * pf.w * (b1 - 0.3) + 0.2 * pf.w * (b2 - 0.4)), f + 0.3 * pf.w);
            let bd = 0.5 * saturate(-d / (1.2 + 0.08 * pf.w)) * wef_gplife(k, near) * smoothstep(-4.0 - 20.0 * inhole, 1.0, h);
            if (!lite) {
                wef_crease = mix(wef_crease, saturate(0.35 + 0.6 * b1 + 0.25 * (b2 - 0.45)), saturate(bd * 8.0));
            }
            den = den + bd;
            dark = dark + bd * 0.3;
        }
    }
    if (!lite && hk.dome > 0.01 && h < 8.0 && r < WE_DOME_R * 1.2) {
        let c = wef_crack(q.xz, hk.dome);
        den = den + 0.06 * (c.y + c.x) * smoothstep(3.0 + 4.0 * hk.dome, 0.0, h) * hk.dome;
    }
    let ai = hk.ai;
    if ((k & 1u) == 1u && ai > -1.8 && ai < WEF_LIFE) {
        let S = hk.bs;
        if (!lite && ai < 0.1 && r < 55.0 && h < 7.0) {
            let sh = gnoise3(vec3<f32>(w.x / 4.0, w.z / 4.0, t * 6.0));
            den = den + 0.07 * S * smoothstep(-1.8, 0.0, ai) * smoothstep(55.0, 30.0, r) * smoothstep(2.0 + 4.0 * smoothstep(-1.8, 0.0, ai), 0.0, h) * saturate(sh * 2.0 - 0.6);
        }
        if (ai > 0.0) {
            let sp = wef_splash(ai, S);
            let n3 = gnoise3(w * (1.0 / 34.0) + vec3<f32>(0.0, -0.05 * ai, 11.0));
            if (ai < 12.0) {
                let hw = (5.0 + 14.0 * exp(-ai / 2.0)) * (1.0 - 0.55 * saturate((r - 45.0) / 300.0)) * (0.45 + 1.1 * n3 * n3);
                if (r < sp.y + 10.0 && h < hw) {
                    let n1 = wef_dome(wef_turn(0, w * (1.0 / 6.0) + vec3<f32>(0.0, -0.9 * ai, 0.0)));
                    let s = sp.y - r + (n1 - 0.5) * 14.0;
                    let ring = exp(-max(s, 0.0) / (8.0 + 4.0 * ai)) * smoothstep(-2.5, 2.0, s);
                    den = den + 0.4 * S * ring * saturate((hw * (0.3 + 0.9 * n1) - h) / 1.5) * smoothstep(-3.0, 0.0, h) * exp(-ai / 4.0);
                }
            }
            if (h < wef_cmax.y && r < wef_cmax.x) {
                var f = 1.0e9;
                var near = 0u;
                var nu = 0.0;
                for (var m = 0u; m < WEF_NC; m = m + 1u) {
                    let hc = wef_gcl(k, m);
                    if (hc.w <= 0.0) {
                        continue;
                    }
                    let tc = wef_gct(k, m);
                    let ab2 = hc.xyz - tc.xyz;
                    let u = saturate(dot(p - tc.xyz, ab2) / max(dot(ab2, ab2), 1.0e-3));
                    let d = length(p - tc.xyz - ab2 * u) - mix(tc.w, hc.w, u);
                    if (d < f) {
                        f = d;
                        near = m;
                        nu = u;
                    }
                }
                let rad = wef_gcl(k, near).w;
                if (rad > 0.0 && f < rad * 0.7) {
                    let lp = p - wef_gcl(k, near).xyz + vec3<f32>(f32(near) * 19.0, f32(k) * 7.0, 0.0);
                    let b1 = wef_dome(wef_turn(0, lp * (1.0 / (0.45 * rad))));
                    let d = min(f - 0.5 * rad * (b1 - 0.3), f + 0.35 * rad);
                    let dd = 0.22 * saturate(-d / (2.0 + 0.2 * rad)) * wef_gctl(k, near) * (0.45 + 0.55 * nu);
                    keep = keep + dd;
                    dark = dark + dd * mix(0.05, 0.45, nu * nu);
                }
            }
            let Hc = 6.0 + 26.0 * smoothstep(0.2, 3.0, ai) + 0.2 * ai;
            if (abs(r - sp.z) < 2.6 * sp.w && h < Hc * 1.6) {
                let rl = wef_roll(r, h, sp.z, 0.45 * Hc, 0.9 * ai / (1.0 + 0.3 * ai), 0.6 * Hc + 4.0);
                let wq = vec3<f32>(cs.x * rl.x, rl.y, cs.y * rl.x) + H + vec3<f32>(f32(k) * 13.0, 0.0, 0.0);
                let m1 = wef_dome(wef_turn(0, wq / (9.0 + 0.8 * ai) + vec3<f32>(0.0, -0.2 * ai, 0.0)));
                var m2 = 0.45;
                let dt0 = length(vec2<f32>((r - sp.z) / sp.w, (h - 0.42 * Hc) / (0.55 * Hc))) - 1.0 - 0.5 * (m1 - 0.45);
                if (!lite && abs(dt0) < 0.3) {
                    m2 = wef_dome(wef_turn(1, wq / (3.6 + 0.3 * ai) + vec3<f32>(5.0, -0.4 * ai, 2.0)));
                }
                let dt = length(vec2<f32>((r - sp.z) / sp.w, (h - 0.38 * Hc) / (0.5 * Hc))) - 1.0 - (0.6 * (m1 - 0.5) + 0.25 * (m2 - 0.45) + 0.25 * (n3 - 0.5));
                let tor = saturate(-dt / 0.12) * smoothstep(-30.0 * inhole - 3.0, 0.0, h);
                den = den + 0.2 * S * smoothstep(0.05, 0.6, ai) * (exp(-ai / 3.5) + 0.15 * exp(-ai / 9.0)) * tor;
            }
            if (!lite && ai < 4.0 && r < 95.0 && h < 30.0) {
                let zin = 1.0 + 1.2 * ai;
                let st = gnoise3(vec3<f32>(cs.x * 5.0, cs.y * 5.0, r * zin / 16.0 + (h + 9.0 * ai) / 12.0 + f32(k)));
                den = den + 0.3 * S * exp(-ai / 1.2) * smoothstep(95.0, 40.0, r) * smoothstep(30.0, 2.0, h) * smoothstep(-20.0 * inhole - 2.0, 0.0, h) * saturate(st * 2.2 - 0.9);
            }
            grey = grey + 0.25;
        }
        if (!lite && ai > 0.2 && t < hk.tin + 3.0 && r > WE_R - 1.0 && r < WE_R + 9.0 && h < 45.0) {
            let shell = smoothstep(WE_R - 1.0, WE_R + 1.5, r) * smoothstep(WE_R + 9.0, WE_R + 2.5, r);
            let fall = wef_dome(wef_turn(2, vec3<f32>(cs.x * WE_R, h + 45.0 * ai, cs.y * WE_R) * (1.0 / 6.0) + vec3<f32>(f32(k) * 3.0, 0.0, 0.0)));
            let on = smoothstep(0.2, 1.0, ai) * smoothstep(hk.tin + 3.0, hk.tin, t);
            den = den + 0.07 * S * shell * smoothstep(45.0, 6.0, h) * smoothstep(-14.0, 0.0, h) * smoothstep(0.5, 0.85, fall) * on;
        }
    }
    let fall = exp(-max(r - (WE_R + 12.0), 0.0) / WEF_FALL);
    let age = select(ab, ai, (k & 1u) == 1u);
    var dsum = (den * fall + keep) * smoothstep(WEF_LIFE, WEF_LIFE - 5.0, age);
    if (age > 2.0 && h < 12.0) {
        let hz = wef_dome(wef_turn(2, w * (1.0 / 14.0) + vec3<f32>(0.0, -0.1 * t, 0.0)));
        dsum = dsum + 0.1 * smoothstep(2.0, 9.0, age) * fall * saturate((4.0 + 6.0 * hz - h) / 2.5) * smoothstep(-3.0 - 20.0 * inhole, 0.0, h);
    }
    dsum = dsum * smoothstep(hk.reach.x, hk.reach.x * 0.82, r) * smoothstep(hk.reach.y, hk.reach.y * 0.8, h);
    return vec4<f32>(dsum * hk.fade * WEF_AMOUNT, h, saturate(grey), dark / max(den + keep, 1.0e-5));
}
fn wef_hole_reach(k: u32, t: f32) -> vec2<f32> {
    let dm0 = select(0.0, wef_m.dome, (k & 1u) == 0u && length(wef_m.dome_at.xz - wef_knot(k).xz) < 4.0);
    if (wep_nev_ok() && mod_data[WEP_T + 8u] == 1u && k < 12u) {
        let a = WEP_T + WEP_HK + 2u * WEP_HKS * k;
        let f = clamp((t - wep_f(WEP_T + 1u)) / wep_f(WEP_T + 6u), 0.0, 1.0);
        var rr = mix(vec2<f32>(wep_f(a + 220u), wep_f(a + 221u)), vec2<f32>(wep_f(a + WEP_HKS + 220u), wep_f(a + WEP_HKS + 221u)), f);
        if (dm0 > 0.01) {
            rr = max(rr, vec2<f32>(WE_DOME_R * 1.2, 18.0));
        }
        return vec2<f32>(min(rr.x, WE_R + 12.0 + 4.5 * WEF_FALL + 60.0), rr.y);
    }
    var R = 0.0;
    var top = 0.0;
    let ab = t - wef_tb(k);
    if (ab > 0.0 && ab < WEF_LIFE) {
        let S = wef_sb(k);
        let bo = wef_boil(ab, S);
        R = max(bo.x + 30.0, WE_R + 34.0 + 3.5 * ab + 40.0 * S);
        top = S * 80.0 + 30.0;
        if (ab < 6.0) {
            top = max(top, S * 125.0);
        }
    }
    let dm = select(0.0, wef_m.dome, (k & 1u) == 0u && length(wef_m.dome_at.xz - wef_knot(k).xz) < 4.0);
    if (dm > 0.01) {
        R = max(R, WE_DOME_R * 1.2);
        top = max(top, 18.0);
    }
    let ai = t - wef_ti(k);
    if ((k & 1u) == 1u && ai > -1.8 && ai < WEF_LIFE) {
        let S = wef_bs(k);
        let sp = wef_splash(max(ai, 0.0), S);
        R = max(R, max(95.0, sp.z + 2.6 * sp.w));
        top = max(top, 1.1 * S * 80.0 + 30.0);
        if (ai > 0.0 && ai < 12.0) {
            R = max(R, sp.y + 14.0);
        }
        if (ai > 0.0 && ai < 10.0) {
            top = max(top, 250.0);
            R = max(R, 200.0);
        }
    }
    let age = select(ab, ai, (k & 1u) == 1u);
    if (age > 2.0 && age < WEF_LIFE) {
        R = max(R, WE_R + 12.0 + 3.0 * WEF_FALL);
        top = max(top, 14.0);
    }
    return vec2<f32>(min(R, WE_R + 12.0 + 4.5 * WEF_FALL + 60.0), top);
}
fn wef_run_n() -> u32 {
    return we_n();
}
fn wef_run_a(i: u32) -> vec3<f32> {
    return we_run_from(i);
}
fn wef_run_b(i: u32) -> vec3<f32> {
    return we_arch_from(i);
}
fn wef_run_sink(i: u32) -> vec2<f32> {
    let s0 = wef_lw(i, 6u);
    let s1 = wef_lw(i, 7u);
    if (s0 > 0.0 && s1 > s0) {
        return vec2<f32>(s0, s1 - s0);
    }
    let end = wef_tail_out(2u * i) + 0.3;
    let dur = clamp(we_run_len(i) / max(we_aw(i, WE_R_VIN), 60.0), 3.0, 9.0);
    return vec2<f32>(end - dur, dur);
}
fn wef_run_pass(i: u32, f: f32) -> f32 {
    let t0 = we_aw(i, WE_R_RUN_T);
    let t1 = we_arch_t_out(i);
    let L = max(we_run_len(i), 1.0);
    let A = we_run_from(i);
    let B = we_arch_from(i);
    let ry = we_run_y(i);
    let down = select(0.0, max(A.y - ry, 0.0), we_run_dive(i));
    let up = max(B.y - ry, 0.0);
    let u = clamp((down + f * max(L - down - up, 1.0)) / L, 0.0, 1.0);
    let T = max(t1 - t0, 0.1);
    let m0 = we_aw(i, WE_R_RUN_V) * T / L;
    let m1 = we_aw(i, WE_R_VOUT) * T / L;
    var x = u;
    for (var k = 0; k < 4; k = k + 1) {
        let x2 = x * x;
        let x3 = x2 * x;
        let hv = (x3 - 2.0 * x2 + x) * m0 + (-2.0 * x3 + 3.0 * x2) + (x3 - x2) * m1;
        let dv = (3.0 * x2 - 4.0 * x + 1.0) * m0 + (-6.0 * x2 + 6.0 * x) + (3.0 * x2 - 2.0 * x) * m1;
        x = clamp(x - (hv - u) / max(dv, 0.05), 0.0, 1.0);
    }
    return t0 + x * T;
}
fn wef_run_dust(p: vec3<f32>, i: u32, t: f32, g: f32, tp: f32) -> vec4<f32> {
    let F = wef_run_a(i);
    let T = wef_run_b(i);
    let dv = (T - F).xz;
    let len = max(length(dv), 1.0);
    let d = dv / len;
    let q = p.xz - F.xz;
    let x = dot(q, d);
    let v = q.x * d.y - q.y * d.x;
    let h = p.y - g;
    let intr = smoothstep(30.0, 20.0, abs(v)) * step(0.0, x) * step(x, len);
    if (h < -3.0 - 24.0 * intr || h > 95.0 || x < -70.0 || x > len + 30.0) {
        return vec4<f32>(0.0, h, 0.0, 0.0);
    }
    let w = p + vec3<f32>(f32(i) * 53.0, 0.0, 0.0);
    let ap = t - tp;
    let sk = wef_run_sink(i);
    let ar = t - (sk.x + sk.y * clamp(x, 0.0, len) / len);
    let x0 = select(8.0, 45.0, we_run_dive(i));
    let trail_on = ap > -0.3 && ap < 6.0 && x > x0 - 60.0 && x < len && h < 85.0 && abs(v) < 72.0;
    if (!trail_on && ar <= 0.0) {
        return vec4<f32>(0.0, h, 0.0, 0.0);
    }
    var den = 0.0;
    var dark = 0.0;
    var wsh = 0.0;
    if (trail_on) {
        let f = saturate(x / len);
        let n2 = wef_dome(wef_turn(1, (w + vec3<f32>(2.0 * ap, -7.0 * max(ap, 0.0), 0.0)) * (1.0 / 7.0)));
        if (ap > -0.05 && ap < 2.6 && x > -5.0) {
            let fr = wef_fr;
            let hw = mix(28.0, 34.0, fr);
            let nx = wef_vn(vec2<f32>(x * 0.09, f32(i) * 7.0 + 3.0));
            let Hw = mix(10.0 + 8.0 * nx, 20.0 + 16.0 * nx, fr) * (1.0 + 0.25 * f * f);
            let ap0 = max(ap, 0.0);
            let rise = 1.0 - exp(-ap0 / 0.12);
            let fall = 1.0 - smoothstep(0.3, 1.4, ap0);
            let hh = max(h, 0.0);
            let vv = abs(v) - 0.35 * hh * smoothstep(0.0, 0.8, ap0);
            let across = saturate(1.0 - (vv / hw) * (vv / hw));
            let top = Hw * rise * (0.15 + 0.85 * fall) * sqrt(across) * (0.55 + 0.7 * n2);
            let uh = hh / max(top, 1.0);
            let sw = max(1.0, 0.8 * wef_dt);
            let core = saturate((top - hh) / sw) * smoothstep(0.0, 1.5, h) * saturate((hw - vv) / sw);
            let torn = mix(1.0, saturate(1.5 * n2 - 0.1), smoothstep(0.45, 0.95, uh) + smoothstep(0.75, 1.0, abs(vv) / hw));
            let wv = mix(1.4, 2.6, fr) * core * saturate(torn) * smoothstep(-0.05, 0.04, ap) * smoothstep(0.15, 0.6, fall) * smoothstep(3.0, 7.0, top) * mix(0.55, 1.0, smoothstep(0.0, x0 + 15.0, x)) * smoothstep(-5.0, 10.0, x);
            let side = sign(v) * vec3<f32>(d.y, 0.0, -d.x);
            let nrm = normalize(side * smoothstep(0.3, 1.0, abs(vv) / hw) + vec3<f32>(0.0, 0.25 + uh * uh, 0.0) + (n2 - 0.5) * vec3<f32>(0.6, 0.0, -0.6));
            let lit = saturate(0.3 + 0.8 * dot(nrm, wef_L));
            let deep = saturate(min(top - hh, hw - vv) / 7.0);
            let shade = 0.8 * lit * mix(1.0, 0.4, deep) * (0.5 + 0.5 * n2) * mix(0.55, 1.0, saturate(hh / 6.0));
            wsh = wsh + wv * shade;
            den = den + wv;
            dark = dark + wv;
        }
        let u = x / 24.0 + (f * f * f) * len * (1.0 / 11.0 - 1.0 / 24.0) / 3.0;
        let spc = mix(24.0, 11.0, f * f);
        for (var m = -1; m <= 1; m = m + 1) {
            let c = floor(u) + f32(m);
            let hc = wef_vh(vec2<f32>(c, f32(i) + 31.0));
            if (hc <= mix(0.6, 0.45, wef_fr)) {
                continue;
            }
            let dx = (u - c - 0.5 - (wef_vh(vec2<f32>(c, f32(i) + 37.0)) - 0.5) * 0.6) * spc;
            let a = ap - 0.12 * wef_vh(vec2<f32>(c, f32(i) + 41.0));
            if (a <= 0.0 || a > 5.5) {
                continue;
            }
            let Hb = mix(18.0 + 17.0 * saturate((hc - 0.6) / 0.4), 30.0 + 30.0 * (hc - 0.45) / 0.55, wef_fr) * (1.0 + 0.2 * f * f);
            let vc = (wef_vh(vec2<f32>(c, f32(i) + 43.0)) - 0.5) * 44.0;
            let top = max(Hb * (1.0 - exp(-a / 0.16)) - 14.0 * max(a - 0.55, 0.0) * max(a - 0.55, 0.0), 0.0);
            let hh = max(h, 0.0);
            let b1 = n2;
            var earth = 0.0;
            var wid = 0.0;
            for (var s = 0; s < 3; s = s + 1) {
                let hs = wef_vh(vec2<f32>(c * 3.0 + f32(s), f32(i) + 47.0));
                let Hs = top * (0.45 + 0.55 * hs);
                let tilt = 0.15 + 0.7 * wef_vh(vec2<f32>(c * 3.0 + f32(s), f32(i) + 53.0));
                let side = (f32(s) - 1.0) * (0.12 + 0.1 * hs);
                let ax = dx + tilt * hh + 3.0 * a + f32(s - 1) * 1.5;
                let av = v - vc - side * hh;
                let ws = (2.5 + 0.16 * hh) * (1.0 + 0.3 * f * f);
                wid = max(wid, ws);
                let r = length(vec2<f32>(ax, av * 1.3));
                let u = hh / max(Hs, 1.0);
                let tear = mix(1.0, saturate(1.7 * b1 - 0.15), smoothstep(0.35, 0.95, u));
                let ut = 0.6 + 0.55 * b1;
                earth = max(earth, saturate((ws - r) / max(1.0, 1.2 * wef_dt)) * smoothstep(ut, ut - 0.3, u) * tear);
            }
            earth = earth * smoothstep(0.0, 1.5, h);
            let rr = abs(dx + 0.4 * hh + 3.0 * a);
            let rag = top;
            let alive = smoothstep(0.0, 0.05, a) * smoothstep(2.4, 1.2, a);
            let bd = 3.0 * earth * alive * smoothstep(x0 - 20.0, x0 + 10.0, x - dx);
            let veil = saturate((wid * 1.4 + 1.5 - length(vec2<f32>(rr, v - vc))) / 2.5) * smoothstep(rag * (0.6 + 0.5 * b1), rag * 0.3, h) * smoothstep(0.0, 1.5, h);
            let vd = 0.04 * veil * smoothstep(0.1, 0.4, a) * smoothstep(2.2, 1.0, a) * smoothstep(x0 - 20.0, x0 + 10.0, x - dx);
            den = den + bd + vd;
            dark = dark + bd;
            wsh = wsh + bd * (0.45 + 0.55 * b1) * mix(0.6, 1.0, saturate(hh / 8.0)) + vd;
            wef_glow = max(wef_glow, saturate(bd * 6.0) * exp(-a / 0.45) * smoothstep(max(top, 2.0) * 0.6, 0.0, h) * (0.6 + 0.4 * sin(t * 31.0 + c * 2.3)));
        }
        let edge = smoothstep(len, len - 25.0, x) * smoothstep(72.0, 58.0, abs(v));
        den = den * edge;
        dark = dark * edge;
        wsh = wsh * edge;
    }
    if (ar > 0.0) {
        let n1 = gnoise3(w * vec3<f32>(1.0 / 6.0, 1.0 / 8.0, 1.0 / 6.0) + vec3<f32>(0.0, -0.8 * t, 0.0));
        let n3 = gnoise3(w * (1.0 / 26.0) + vec3<f32>(0.0, -0.04 * t, 2.0));
        let ends = smoothstep(-25.0, 15.0, x) * smoothstep(len + 25.0, len - 15.0, x);
        var jet = 0.0;
        var pall = 0.0;
        let c0 = floor(x / 20.0);
        for (var m = -1; m <= 1; m = m + 1) {
            let c = c0 + f32(m);
            let hj = wef_vh(vec2<f32>(c, f32(i) + 3.0));
            let xc = (c + 0.5) * 20.0 + (hj - 0.5) * 8.0;
            if (xc < 0.0 || xc > len) {
                continue;
            }
            let vc = select(-1.0, 1.0, (i32(c) & 1) == 0) * (4.0 + 10.0 * wef_vh(vec2<f32>(c, f32(i) + 9.0)));
            let aj = t - (sk.x + sk.y * xc / len) - 0.3 * wef_vh(vec2<f32>(c, f32(i) + 5.0));
            if (aj <= 0.0) {
                continue;
            }
            let top = (14.0 + 18.0 * hj) * (1.0 - exp(-aj / 0.45)) + 1.0 * aj;
            let bot = 9.0 * max(aj - 1.2, 0.0);
            let la = 6.2831853 * wef_vh(vec2<f32>(c, f32(i) + 7.0));
            let lean = vec2<f32>(cos(la), sin(la)) * ((0.18 + 0.06 * aj) * max(h, 0.0) + 2.0 * aj);
            let dd = vec2<f32>(x - xc, v - vc) - lean;
            let u = saturate(h / max(top, 1.0));
            let rj = (3.0 + 1.3 * aj + 0.1 * max(h, 0.0)) * (1.0 + 1.0 * smoothstep(0.55, 1.0, u));
            let env = smoothstep(top * (0.8 + 0.4 * n1), top * 0.55, h) * smoothstep(bot - 2.0, bot + 4.0, h);
            jet = jet + exp(-dot(dd, dd) / (2.0 * rj * rj)) * env * exp(-aj / 1.8) * step(0.2, hj);
            let pr = 9.0 + 3.5 * aj;
            let pd = vec2<f32>(x - xc, v - vc);
            pall = pall + exp(-dot(pd, pd) / (2.0 * pr * pr)) * smoothstep(0.3, 1.5, aj) * (0.75 * exp(-aj / 3.5) + 0.25) * smoothstep(9.0, 4.0, aj);
        }
        let ph = (2.5 + 0.6 * ar) * (0.5 + 1.0 * n3);
        pall = pall * smoothstep(ph, 0.0, h) * smoothstep(-3.0 - 22.0 * intr, 0.0, h);
        den = den + (0.3 * jet * saturate(1.7 * n1 - 0.3) + 0.06 * pall * saturate(1.6 * n1 + 0.6 * n3 - 0.6)) * ends * smoothstep(80.0, 55.0, abs(v));
    }
    wef_crease = (wsh + max(den - dark, 0.0) * 1.0) / max(den, 1.0e-5);
    return vec4<f32>(den * wef_fade(t) * WEF_AMOUNT, h, 0.6, dark / max(den, 1.0e-5));
}
var<private> wef_full: bool;
var<private> wef_land_sh: f32;
var<private> wef_rel: vec3<f32>;
var<private> wef_sc: array<vec4<f32>, 20>;
var<private> wef_st: array<f32, 20>;
var<private> wef_ns: u32;
fn wef_cyl(rd: vec3<f32>, c: vec3<f32>, R: f32, y0: f32, y1: f32) -> vec2<f32> {
    let a2 = max(dot(rd.xz, rd.xz), 1.0e-8);
    let b = -dot(rd.xz, c.xz);
    let cc = dot(c.xz, c.xz) - R * R;
    let hh = b * b - a2 * cc;
    if (hh < 0.0) {
        return vec2<f32>(1.0, -1.0);
    }
    var t0 = (-b - sqrt(hh)) / a2;
    var t1 = (-b + sqrt(hh)) / a2;
    if (abs(rd.y) > 1.0e-5) {
        let ya = (c.y + y0) / rd.y;
        let yb = (c.y + y1) / rd.y;
        t0 = max(t0, min(ya, yb));
        t1 = min(t1, max(ya, yb));
    } else if (c.y + y0 > 0.0 || c.y + y1 < 0.0) {
        return vec2<f32>(1.0, -1.0);
    }
    return vec2<f32>(max(t0, 0.0), t1);
}
fn wef_obox(rd: vec3<f32>, a: vec3<f32>, d: vec2<f32>, len: f32, hw: f32, y0: f32, y1: f32) -> vec2<f32> {
    let e = vec3<f32>(d.x, 0.0, d.y);
    let s = vec3<f32>(-d.y, 0.0, d.x);
    let o = -a;
    let ro = vec3<f32>(dot(o, e), o.y, dot(o, s));
    let rv = vec3<f32>(dot(rd, e), rd.y, dot(rd, s));
    let inv = 1.0 / select(rv, vec3<f32>(1.0e-6), abs(rv) < vec3<f32>(1.0e-6));
    let ta = (vec3<f32>(0.0, y0, -hw) - ro) * inv;
    let tb = (vec3<f32>(len, y1, hw) - ro) * inv;
    let tn = min(ta, tb);
    let tf = max(ta, tb);
    return vec2<f32>(max(max(tn.x, tn.y), max(tn.z, 0.0)), min(min(tf.x, tf.y), tf.z));
}
fn wef_src_ground(kind: u32, k: u32, p: vec3<f32>, t: f32) -> f32 {
    if (kind == 0u) {
        return wef_ground(p.xz, wef_knot(k).y);
    }
    let F = wef_run_a(k);
    let T = wef_run_b(k);
    let dv = (T - F).xz;
    let f = clamp(dot(p.xz - F.xz, dv) / max(dot(dv, dv), 1.0), 0.0, 1.0);
    return wef_ground(p.xz, mix(F.y, T.y, f)) + select(0.0, wef_lift(p.xz, t), WE_STANDIN_MOUND);
}
fn wef_run_headx(i: u32, tau: f32, F: vec3<f32>, d: vec2<f32>) -> f32 {
    let p = we_run_at(i, clamp(we_head(tau) - we_run_s(i), 0.0, we_run_len(i))).p;
    return dot(p.xz - F.xz, d);
}
fn wef_src_pass(k: u32, p: vec3<f32>) -> f32 {
    let F = wef_run_a(k);
    let T = wef_run_b(k);
    let dv = (T - F).xz;
    return wef_run_pass(k, clamp(dot(p.xz - F.xz, dv) / max(dot(dv, dv), 1.0), 0.0, 1.0));
}
fn wef_march(kind: u32, k: u32, rd: vec3<f32>, ta: f32, tb: f32, n0: i32, j: f32, t: f32, lt: WefLight, sun: vec3<f32>) {
    if (tb <= ta || wef_ns >= WEF_SRC) {
        return;
    }
    let far = clamp(350.0 / max(ta, 1.0), 0.45, 1.0);
    let n = clamp(i32(f32(n0) * select(wef_det(), 0.5, wef_full) * clamp(sqrt((tb - ta) / 120.0), 0.6, 1.3) * far), 5, 36);
    var tr = 1.0;
    var acs = vec3<f32>(0.0);
    var aca = vec3<f32>(0.0);
    var tw = 0.0;
    var ws = 0.0;
    var hk: WefHk;
    if (kind == 0u) {
        hk = wef_hk(k, t);
    }
    var ts = 1.0;
    var gl_acc = 0.0;
    var gs = array<f32, 3>(0.0, 0.0, 0.0);
    var lws = array<f32, 3>(1.0, 1.0, 1.0);
    for (var m = 0; m < 3; m = m + 2) {
        let pm = rd * (ta + (tb - ta) * f32(m) * 0.5) - we_o;
        gs[m] = wef_src_ground(kind, k, pm, t);
        lws[m] = wef_landw;
    }
    gs[1] = 0.5 * (gs[0] + gs[2]);
    lws[1] = 0.5 * (lws[0] + lws[2]);
    let jj = j;
    let rlive = kind == 1u && t < we_arch_t_out(k) + 6.0;
    for (var i = 0; i < n; i = i + 1) {
        let u0 = (f32(i) + jj) / f32(n);
        let u1 = (f32(i) + jj + 1.0) / f32(n);
        let lin = kind == 1u;
        let tt = ta + (tb - ta) * select(u0 * u0, u0, lin);
        let dt = (tb - ta) * select(u1 * u1 - u0 * u0, u1 - u0, lin);
        wef_dt = dt;
        wef_tt = tt;
        wef_L = lt.L;
        let p = rd * tt - we_o;
        let gu = select(u0 * u0, u0, lin) * 2.0;
        let gi = min(i32(gu), 1);
        let g = mix(gs[gi], gs[gi + 1], gu - f32(gi));
        var dh = vec4<f32>(0.0);
        wef_crease = 1.0;
        wef_glow = 0.0;
        if (kind == 0u) {
            dh = wef_hole_dust(p, hk, t, g, false);
        } else {
            var tp = -1.0e9;
            if (rlive) {
                tp = wef_src_pass(k, p);
            }
            dh = wef_run_dust(p, k, t, g, tp);
        }
        let fg = 1.0 - 0.55 * wef_fog(tt);
        let den = dh.x * smoothstep(1.5, 18.0 + 110.0 * wef_clear, tt) * mix(1.0, 0.3, wef_clear) * fg * mix(lws[gi], lws[gi + 1], gu - f32(gi));
        if (den <= 1.0e-4) {
            continue;
        }
        let al = 1.0 - exp(-den * dt);
        let lo = (0.5 + 0.5 * saturate(dh.y / 20.0)) * wef_crease;
        if (kind == 0u && den > 0.01 && (i & 3) == 0) {
            ts = exp(-wef_hole_dust(p + lt.L * 8.0, hk, t, g, true).x * 14.0);
        }
        let up = smoothstep(-2.0, 45.0, dh.y);
        var alb = mix(vec3<f32>(0.15, 0.12, 0.092), vec3<f32>(0.36, 0.33, 0.29), up);
        alb = mix(alb, vec3<f32>(0.3, 0.3, 0.3) * (0.6 + 0.4 * up), dh.z * 0.6);
        alb = mix(alb, wef_earth, saturate(dh.w));
        acs = acs + tr * al * alb * lo * ts;
        gl_acc = gl_acc + tr * al * wef_glow * smoothstep(8.0, 40.0, tt);
        aca = aca + tr * al * alb * (0.55 + 0.45 * lo) * (0.6 + 0.4 * ts);
        tw = tw + tr * al * tt;
        ws = ws + tr * al;
        tr = tr * (1.0 - al);
        if (tr < 0.04) {
            break;
        }
    }
    if (ws < 1.0e-4) {
        return;
    }
    let tm = tw / ws;
    var sh = wef_land_sh;
    if (wef_land_sh < 0.0 || length(rd * tm - wef_rel) > 40.0) {
        sh = we_body_shade(rd * tm, sun, t);
    }
    let ambd = mix(lt.amb, vec3<f32>(dot(lt.amb, vec3<f32>(0.2126, 0.7152, 0.0722))) * vec3<f32>(1.0, 0.96, 0.9), 0.8);
    var c = acs * lt.sunc * 1.05 * (0.3 + 0.7 * smoothstep(0.03, 0.45, lt.L.y)) * mix(0.25, 1.0, sh) + aca * (ambd * 0.5 + vec3<f32>(0.04, 0.04, 0.03) * lt.day);
    c = c + vec3<f32>(0.06, 0.55, 0.5) * min(1.2 * gl_acc, 0.3);
    c = mix(c, lt.haze * ws, (1.0 - exp(-tm / 2600.0)) * 0.6);
    wef_sc[wef_ns] = vec4<f32>(c, tr);
    wef_st[wef_ns] = ta;
    wef_ns = wef_ns + 1u;
}
fn wef_dust(rd: vec3<f32>, t_end: f32, j: f32, t: f32, lt: WefLight, sun: vec3<f32>) -> vec4<f32> {
    wef_ns = 0u;
    let n = we_n();
    let tmax = min(t_end, 2400.0);
    if (n > 0u) {
        for (var k = 0u; k < 2u * n; k = k + 1u) {
            let rr = wef_hole_reach(k, t);
            if (rr.x > 0.0) {
                let c = we_o + wef_knot(k);
                let sp = wef_cyl(rd, c, rr.x, -30.0, rr.y);
                wef_march(0u, k, rd, sp.x, min(sp.y, tmax), 14, j, t, lt, sun);
            }
        }
        for (var i = 0u; i < wef_run_n(); i = i + 1u) {
            let trail = t > we_aw(i, WE_R_RUN_T) - 0.5 && t < we_arch_t_out(i) + 6.0;
            let sk = wef_run_sink(i);
            if ((trail || (t > sk.x && t < sk.x + sk.y + 9.5)) && t < wef_end()) {
                let F = wef_run_a(i);
                let T = wef_run_b(i);
                let dv = (T - F).xz;
                let len = max(length(dv), 1.0);
                let d = dv / len;
                var xa = -70.0;
                var xl = len + 100.0;
                var hwb = 85.0;
                wef_fr = 0.0;
                if (t < wef_run_sink(i).x) {
                    let xh = wef_run_headx(i, t, F, d);
                    let xb = wef_run_headx(i, t - 2.8, F, d);
                    xa = max(min(xb, xh) - 30.0, -70.0);
                    xl = max(xh + 25.0 - xa, 1.0);
                    hwb = 66.0;
                    wef_fr = smoothstep(100.0, 160.0, length(we_o + F + vec3<f32>(d.x, 0.0, d.y) * xh));
                }
                let a = we_o + F + vec3<f32>(d.x, 0.0, d.y) * xa;
                let sp = wef_obox(rd, a, d, xl, hwb, min(T.y - F.y, 0.0) - 28.0, max(T.y - F.y, 0.0) + 95.0);
                wef_march(1u, i, rd, sp.x, min(sp.y, tmax), 20, j, t, lt, sun);
            }
        }
    }
    var out = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var used = 0u;
    for (var m = 0u; m < wef_ns; m = m + 1u) {
        var best = 0u;
        var bt = 1.0e9;
        for (var q = 0u; q < wef_ns; q = q + 1u) {
            if ((used & (1u << q)) == 0u && wef_st[q] < bt) {
                bt = wef_st[q];
                best = q;
            }
        }
        used = used | (1u << best);
        let s = wef_sc[best];
        out = vec4<f32>(out.rgb + s.rgb * out.a, out.a * s.a);
    }
    return out;
}
fn wef_dust_shadow(p: vec3<f32>, L: vec3<f32>, t: f32) -> f32 {
    let n = we_n();
    var tau = 0.0;
    for (var k = 0u; k < 2u * n; k = k + 1u) {
        let rr = wef_hole_reach(k, t);
        if (rr.x <= 0.0 || length((p - wef_knot(k)).xz) > rr.x + 20.0) {
            continue;
        }
        let hk = wef_hk(k, t);
        tau = tau + wef_hole_dust(p + L * 10.0, hk, t, p.y, true).x * 26.0;
    }
    return exp(-tau);
}
fn wef_ph(i: u32, k: u32, s: u32) -> f32 {
    return f32(pcg(i * 747796405u + k * 2891336453u + s * 0x9e3779b9u)) * (1.0 / 4294967296.0);
}
fn wef_rot(v: vec3<f32>, ax: vec3<f32>, an: f32) -> vec3<f32> {
    let c = cos(an);
    let s = sin(an);
    return v * c + cross(ax, v) * s + ax * dot(ax, v) * (1.0 - c);
}
fn wef_fly(p0: vec3<f32>, v0: vec3<f32>, tau: f32, kd: f32, g: f32) -> vec3<f32> {
    let e = (1.0 - exp(-kd * tau)) / kd;
    return p0 + vec3<f32>(v0.x * e, v0.y * e - g * (tau - e) / kd, v0.z * e);
}
fn wef_pdet() -> f32 {
    return select(clamp(wef_det(), 0.35, 1.0), 1.0, wef_full);
}
fn wef_box(ro: vec3<f32>, rv: vec3<f32>, lo: vec3<f32>, hi: vec3<f32>) -> vec4<f32> {
    let inv = 1.0 / select(rv, vec3<f32>(1.0e-6), abs(rv) < vec3<f32>(1.0e-6));
    let t1 = (lo - ro) * inv;
    let t2 = (hi - ro) * inv;
    let tn = min(t1, t2);
    let tf = max(t1, t2);
    let tin = max(max(tn.x, tn.y), tn.z);
    let tout = min(min(tf.x, tf.y), tf.z);
    if (tin > tout || tout < 0.0 || tin < 0.0) {
        return vec4<f32>(-1.0, 0.0, 0.0, 0.0);
    }
    let n = select(select(vec3<f32>(0.0, 0.0, -sign(rv.z)), vec3<f32>(0.0, -sign(rv.y), 0.0), tin == tn.y), vec3<f32>(-sign(rv.x), 0.0, 0.0), tin == tn.x);
    return vec4<f32>(tin, n);
}
fn wef_face(kind: i32, lp: vec3<f32>, n: vec3<f32>, top: f32, seed: f32, t: f32, e: vec3<f32>) -> vec3<f32> {
    let d = top - lp.y;
    var b = wef_bof(kind);
    if (kind >= 10) {
        b = select(select(select(select(select(WEF_B_DEEP, WEF_B_STONE, d < 6.0), WEF_B_DIRT, d < 3.0), WEF_B_GRASS, d < 1.0), WEF_B_STONE, n.y < -0.5), WEF_B_GRASS, n.y > 0.5);
    }
    let f = select(wef_fuv(fract(lp) - 0.5, n, vec3<f32>(1.0)), wef_fuv(lp - 64.0, n, 2.0 * e), kind < 10);
    let c = wef_btex(b, u32(f.x), f.yz, wef_lod(t, select(1.0, 2.0 * max(e.x, e.z), kind < 10)));
    if (c.x >= 0.0) {
        return c;
    }
    let fuv = select(select(lp.xy, lp.xz, abs(n.y) > 0.5), lp.zy, abs(n.x) > 0.5);
    let px = floor(fuv * 16.0);
    if (kind < 10) {
        return srgb_to_linear(debris_tex(kind, px, n.y > 0.5, 0.0, seed));
    }
    let fb = abs(fract(fuv) - 0.5);
    let seam = mix(0.72, 1.0, smoothstep(0.43, 0.47, 0.5 - max(fb.x, fb.y) + 0.43));
    if (n.y > 0.5) {
        return srgb_to_linear(debris_tex(0, px, true, 0.0, seed)) * seam;
    }
    if (n.y < -0.5) {
        return srgb_to_linear(debris_tex(2, px, false, 0.0, seed)) * seam;
    }
    let k2 = select(select(select(1, 2, d > 3.0), 3, d > 6.0), 0, d < 1.0);
    return srgb_to_linear(debris_tex(k2, px, false, 1.0 - d * 5.0, seed)) * seam;
}
fn wef_plit(tex: vec3<f32>, nl: vec3<f32>, nw: vec3<f32>, d: f32, rd: vec3<f32>, lt: WefLight, t: f32) -> vec3<f32> {
    let an = abs(nl);
    let mcs = select(select(select(0.8, 0.6, an.x > an.z), 0.5, nl.y < -0.5), 1.0, nl.y > 0.5);
    var sh = 1.0;
    if (lt.L.y > 0.0 && dot(nw, lt.L) > 0.0) {
        sh = we_body_shade(rd * d, frame.sun.xyz, t);
    }
    let c = tex * mcs * (lt.amb * (1.5 + 0.6 * nw.y) + lt.sunc * max(dot(nw, lt.L), 0.0) * 0.9 * sh + vec3<f32>(0.012));
    return mix(c, lt.fog, wef_fog(d));
}
const WEP_T: u32 = 20480u;
const WEP_SRC: u32 = 16u;
const WEP_SUP: u32 = 272u;
const WEP_GRP: u32 = 1040u;
const WEP_PC: u32 = 5136u;
const WEP_W: u32 = 12u;
const WEP_EV: u32 = 54288u;
const WEP_HK: u32 = 54544u;
const WEP_HKS: u32 = 232u;
const WEP_LEN: u32 = 60112u;
fn wep_nev_ok() -> bool {
    return arrayLength(&mod_data) >= WEP_T + WEP_LEN && mod_data[WEP_T] == 1u;
}
fn wep_nev() -> u32 {
    if (!wep_nev_ok()) {
        return 0u;
    }
    return min(mod_data[WEP_T + 7u], 32u);
}
fn wep_v4(i: u32) -> vec4<f32> {
    return vec4<f32>(wep_f(i), wep_f(i + 1u), wep_f(i + 2u), wep_f(i + 3u));
}
fn wep_f(i: u32) -> f32 {
    return bitcast<f32>(mod_data[i]);
}
fn wep_v3(i: u32) -> vec3<f32> {
    return vec3<f32>(wep_f(i), wep_f(i + 1u), wep_f(i + 2u));
}
fn wep_in(b: u32, inv: vec3<f32>, tmax: f32, pad: f32) -> bool {
    let lo = we_o + wep_v3(b);
    let hi = we_o + wep_v3(b + 3u);
    let g = pad * (length(0.5 * (lo + hi)) + 0.5 * length(hi - lo));
    let t1 = (lo - g) * inv;
    let t2 = (hi + g) * inv;
    let tn = min(t1, t2);
    let tf = max(t1, t2);
    let tin = max(max(tn.x, tn.y), max(tn.z, 0.0));
    return tin <= min(min(tf.x, tf.y), tf.z) && tin <= tmax;
}
fn wep_axis(w: u32) -> vec3<f32> {
    let e = unpack2x16snorm(w);
    var v = vec3<f32>(e.x, e.y, 1.0 - abs(e.x) - abs(e.y));
    let k = max(-v.z, 0.0);
    v.x = v.x + select(k, -k, v.x >= 0.0);
    v.y = v.y + select(k, -k, v.y >= 0.0);
    return normalize(v);
}
fn wep_draw(rd: vec3<f32>, c: vec3<f32>, e: vec3<f32>, ax: vec3<f32>, an: f32, kind: i32, lump: bool, hR: f32, id: u32, fseed: f32, lv: f32, best: f32, lt: WefLight, t: f32) -> vec4<f32> {
    var ro = -c;
    var rv = rd;
    let slab = kind >= 10;
    let out = vec3<f32>(ax.z, 0.0, -ax.x);
    if (slab) {
        let m = mat3x3<f32>(out, vec3<f32>(0.0, 1.0, 0.0), ax);
        ro = wef_rot(ro, ax, -an) * m;
        rv = wef_rot(rv, ax, -an) * m;
    } else {
        ro = wef_rot(ro, ax, -an);
        rv = wef_rot(rv, ax, -an);
    }
    let eb = select(e, vec3<f32>(hR + 0.6), lump);
    var bh = wef_box(ro, rv, -eb, eb);
    var k2 = kind;
    let hty = select(select(5u, 6u, kind == 3), 4u, kind == 2);
    if (lump && bh.x >= 0.0) {
        bh = wef_obj(ro + vec3<f32>(4.5), rv, hty, i32(hR * 10.0), id);
    }
    if (kind == 11) {
        let tc = vec3<f32>(e.x * 0.2, e.y, -e.z * 0.25);
        let tr = wef_box(ro, rv, tc + vec3<f32>(-0.5, 0.0, -0.5) * lv, tc + vec3<f32>(0.5, 5.0, 0.5) * lv);
        if (tr.x > 0.0 && (bh.x < 0.0 || tr.x < bh.x)) {
            bh = tr;
            k2 = 4;
        }
        let cr = wef_box(ro, rv, tc + vec3<f32>(-2.5, 3.0, -2.5) * lv, tc + vec3<f32>(2.5, 7.0, 2.5) * lv);
        if (cr.x > 0.0 && (bh.x < 0.0 || cr.x < bh.x)) {
            bh = cr;
            k2 = 5;
        }
    }
    if (bh.x < 0.0 || bh.x > best) {
        return vec4<f32>(-1.0, 0.0, 0.0, 0.0);
    }
    let lp = ro + rv * bh.x;
    var nw = wef_rot(bh.yzw, ax, an);
    if (slab) {
        nw = wef_rot(out * bh.y + vec3<f32>(0.0, bh.z, 0.0) + ax * bh.w, ax, an);
    }
    var tex = vec3<f32>(0.0);
    if (lump) {
        tex = wef_vox_col(wef_ok, hty, lp + vec3<f32>(4.5), bh.yzw, bh.x, id);
    } else {
        tex = wef_face(k2, lp + vec3<f32>(64.0), bh.yzw, e.y + 64.0, fseed, bh.x, e);
    }
    return vec4<f32>(bh.x, wef_plit(tex, bh.yzw, nw, bh.x, rd, lt, t));
}
fn wef_pieces(rd: vec3<f32>, tmax: f32, t: f32, lt: WefLight, near: bool) -> vec4<f32> {
    var best = tmax;
    var col = vec3<f32>(0.0);
    var hit = false;
    if (arrayLength(&mod_data) < WEP_T + WEP_LEN || mod_data[WEP_T] != 1u || mod_data[WEP_T + 5u] == 0u) {
        return vec4<f32>(select(1.0e9, 0.0, near), col);
    }
    let dt = clamp(t - wep_f(WEP_T + 1u), 0.0, wep_f(WEP_T + 6u));
    let px_a = 4.0 * frame.view_params.w / frame.resolution.y;
    let pad = select(0.0, px_a, near);
    let inv = 1.0 / select(rd, vec3<f32>(1.0e-6), abs(rd) < vec3<f32>(1.0e-6));
    let pdet = wef_pdet();
    let nsup = mod_data[WEP_T + 3u];
    for (var su = 0u; su < nsup; su = su + 1u) {
        let sp = WEP_T + WEP_SUP + 8u * su;
        if (!wep_in(sp, inv, best, pad)) {
            continue;
        }
        let gr = mod_data[sp + 6u];
        for (var g = gr & 0xffffu; g < (gr & 0xffffu) + (gr >> 16u); g = g + 1u) {
            let gb = WEP_T + WEP_GRP + 8u * g;
            if (!wep_in(gb, inv, best, pad)) {
                continue;
            }
            let sb = WEP_T + WEP_SRC + 8u * mod_data[gb + 7u];
            let sty = mod_data[sb] & 3u;
            let S = wep_v3(sb + 1u);
            var cnt = 0xffffffffu;
            var grow = 1.0;
            var hd = 0.0;
            var e3 = vec3<f32>(0.0);
            if (sty == 0u) {
                let base = wep_f(sb + 4u);
                if (base > 0.0) {
                    cnt = u32(base * clamp(260.0 / max(length(we_o + S), 1.0), 0.3, 1.0) * pdet);
                }
            } else if (sty == 1u) {
                e3 = vec3<f32>(wep_f(sb + 4u), 0.0, wep_f(sb + 5u));
                hd = length(we_o + S + e3 * (wep_f(sb + 6u) + wep_f(sb + 7u) * dt));
                grow = mix(1.0, 2.2, smoothstep(110.0, 260.0, hd));
            }
            let pr = mod_data[gb + 6u];
            for (var p = pr & 0xffffu; p < (pr & 0xffffu) + (pr >> 16u); p = p + 1u) {
                let b = WEP_T + WEP_PC + WEP_W * p;
                let m = mod_data[b + 10u];
                let cl = (m >> 2u) & 7u;
                let bk = (m >> 5u) & 7u;
                let idx = m >> 16u;
                let w3 = unpack2x16float(mod_data[b + 3u]);
                let w4 = unpack2x16float(mod_data[b + 4u]);
                let w5 = unpack2x16float(mod_data[b + 5u]);
                let c = we_o + wep_v3(b) + vec3<f32>(w3.x, w3.y, w4.x) * dt;
                var lv = clamp(w4.y + w5.x * dt, 0.0, 1.0);
                let tp = dot(c, rd);
                var e = vec3<f32>(0.0);
                var lump = false;
                var hR = 0.0;
                var id = idx;
                var fseed = f32(idx % 37u);
                var kind = i32(bk);
                if (sty == 0u) {
                    if (idx >= cnt) {
                        continue;
                    }
                    let w7 = unpack2x16float(mod_data[b + 7u]);
                    let e0 = vec3<f32>(w7.x, w7.y, unpack2x16float(mod_data[b + 8u]).x);
                    if (bk >= 6u) {
                        let dc = length(c);
                        lv = lv * smoothstep(12.0, 40.0, dc) * mix(min(2.0 / max(e0.x, e0.z), 1.0), 1.0, smoothstep(120.0, 200.0, dc));
                        kind = select(10, 11, bk == 7u);
                    }
                    if (lv <= 0.02) {
                        continue;
                    }
                    let rb0 = unpack2x16float(mod_data[b + 6u]).x;
                    if (rb0 * lv < tp * px_a * 0.08) {
                        continue;
                    }
                    let rb = rb0 * lv + select(0.0, tp * px_a, near);
                    if (tp - rb > best || length(c - rd * tp) > rb) {
                        continue;
                    }
                    if (near) {
                        return vec4<f32>(1.0, 0.0, 0.0, 0.0);
                    }
                    e = e0 * lv;
                    lump = kind < 10 && max(max(e.x, e.y), e.z) > 0.75;
                    hR = min(max(max(e.x, e.y), e.z), 4.2);
                    id = idx + 7u * cl;
                } else if (sty == 1u) {
                    if (cl == 2u && wef_full) {
                        continue;
                    }
                    let dk = length(we_o + S + e3 * (f32(idx) * 1.3));
                    let mm = u32(clamp(dk / select(140.0, 100.0, wef_full), 1.0, 4.0));
                    if ((idx % mm) != 0u && ((m & 512u) == 0u || hd < 150.0)) {
                        continue;
                    }
                    let w7 = unpack2x16float(mod_data[b + 7u]);
                    let es = w7.x * grow;
                    if (w7.y + unpack2x16float(mod_data[b + 8u]).x * dt < -es) {
                        continue;
                    }
                    lump = es > 0.75;
                    hR = min(es, 4.2) * lv;
                    e = select(vec3<f32>(0.5 * lv), vec3<f32>(hR + 0.6), lump);
                    if (es < tp * px_a * 0.06) {
                        continue;
                    }
                    let rb = length(e) + select(0.0, tp * px_a, near);
                    if (tp - rb > best || length(c - rd * tp) > rb) {
                        continue;
                    }
                    if (near) {
                        return vec4<f32>(1.0, 0.0, 0.0, 0.0);
                    }
                    id = idx * 3u + cl;
                    fseed = f32(id % 37u);
                } else {
                    let rb = 0.9 + select(0.0, tp * px_a, near);
                    if (tp < 0.5 || tp - rb > best || length(c - rd * tp) > rb) {
                        continue;
                    }
                    if (near) {
                        return vec4<f32>(1.0, 0.0, 0.0, 0.0);
                    }
                    e = vec3<f32>(0.5 * lv);
                }
                let an = wep_f(b + 11u) + w5.y * dt;
                let h = wep_draw(rd, c, e, wep_axis(mod_data[b + 9u]), an, kind, lump, hR, id, fseed, lv, best, lt, t);
                if (h.x >= 0.0) {
                    best = h.x;
                    hit = true;
                    col = h.yzw;
                }
            }
        }
    }
    if (near) {
        return vec4<f32>(0.0);
    }
    return vec4<f32>(select(1.0e9, best, hit), col);
}
var<private> wef_px: vec2<f32>;
fn wef_jolt(in: StageIn) -> StageIn {
    wef_px = in.position.xy;
    var o = in;
    we_begin();
    wef_begin(now());
    let n = we_n();
    if (n == 0u || intensity_v() <= 0.0) {
        return o;
    }
    let t = now();
    let res = frame.resolution.xy;
    let asp = res.x / res.y;
    var off = vec2<f32>(0.0);
    var roll = 0.0;
    var zk = 0.0;
    let nev = wep_nev();
    var rum = 0.0;
    for (var e = 0u; e < nev; e = e + 1u) {
        let eb = WEP_T + WEP_EV + 8u * e;
        let ek = mod_data[eb];
        let te = wep_f(eb + 1u);
        let S = wep_f(eb + 2u);
        let dk = length(we_o + wep_v3(eb + 4u));
        if (ek == 2u) {
            rum = rum + 0.0012 * smoothstep(te, te + 0.5, t) * smoothstep(te + S + 1.5, te + S, t) * clamp(1.4 / (1.0 + dk / 200.0), 0.1, 1.0);
            continue;
        }
        let k = mod_data[eb + 3u];
        let bite = ek == 1u;
        let s = t - te - dk / 900.0;
        if (s <= 0.0 || s > 6.0) {
            continue;
        }
        let g = S * clamp(1.6 / (1.0 + dk / 260.0), 0.12, 1.0);
        let ph = f32(k) * 1.7 + select(0.0, 2.3, bite);
        let hit = 0.026 * g * exp(-s / 0.26) * smoothstep(0.0, 0.02, s);
        let ring = vec2<f32>(0.65 * sin(s * 47.0 + ph) + 0.35 * sin(s * 83.0 + 2.1 + ph), 0.7 * cos(s * 41.0 + 1.3 + ph) + 0.3 * sin(s * 71.0 + 0.4));
        let shud = 0.0045 * g * exp(-s / 1.6) * smoothstep(0.08, 0.4, s);
        let sh = vec2<f32>(0.6 * sin(s * 15.0 + 0.3 + ph) + 0.4 * sin(s * 27.0 + 1.9), 0.6 * cos(s * 13.0 + 2.2) + 0.4 * sin(s * 29.0 + 0.7 + ph));
        let heave = 0.012 * g * exp(-s / 0.5) * sin(min(s / 0.35, 1.0) * 3.14159);
        off = off + ring * hit + sh * shud + vec2<f32>(0.0, heave);
        roll = roll + 0.012 * g * exp(-s / 0.35) * sin(s * 37.0 + ph) + 0.002 * g * exp(-s / 1.6) * sin(s * 9.0);
        zk = zk + hit + shud + abs(heave);
    }
    let dm = length(we_o + wef_m.at);
    let trem = 0.0018 * saturate(wef_m.h / WE_MOUND_H + wef_m.dome / WE_DOME_H) * clamp(1.4 / (1.0 + dm / 200.0), 0.1, 1.0);
    let tr = trem + rum;
    off = off + tr * vec2<f32>(sin(t * 31.0) + 0.5 * sin(t * 53.0 + 1.0), cos(t * 27.0 + 0.5) + 0.5 * sin(t * 47.0));
    zk = zk + tr;
    if (zk <= 1.0e-5) {
        return o;
    }
    let zoom = 1.0 + 2.2 * zk + 1.1 * abs(roll) * asp;
    var q = (o.uv - 0.5) * vec2<f32>(asp, 1.0) / zoom;
    q = vec2<f32>(q.x * cos(roll) - q.y * sin(roll), q.x * sin(roll) + q.y * cos(roll)) + off;
    o.uv = clamp(q / vec2<f32>(asp, 1.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    o.position = vec4<f32>(o.uv * res, in.position.zw);
    return o;
}
fn wef_lens(col: vec3<f32>, t: f32, lt: WefLight) -> vec3<f32> {
    let n = we_n();
    let res = frame.resolution.xy;
    let pxy = wef_px;
    var keep = 1.0;
    var shine = 0.0;
    let nev = wep_nev();
    for (var e = 0u; e < nev; e = e + 1u) {
        let eb = WEP_T + WEP_EV + 8u * e;
        let ek = mod_data[eb];
        let dk = length(we_o + wep_v3(eb + 4u));
        if (ek == 2u || dk > 150.0) {
            continue;
        }
        let k = mod_data[eb + 3u];
        let b = ek;
        let bite = ek == 1u;
        {
            let a0 = t - wep_f(eb + 1u);
            let a = a0 - min(dk / 70.0, 2.5);
            if (a < 0.0 || a > 22.0) {
                continue;
            }
            let vis = smoothstep(150.0, 70.0, dk) * select(1.0, 0.7, bite);
            let sk = k * 2u + b + 7u;
            for (var i = 0u; i < 11u; i = i + 1u) {
                let t0 = 0.4 + 1.6 * wef_ph(i, sk, 20u);
                let age = a - t0;
                if (age <= 0.0) {
                    continue;
                }
                let c = vec2<f32>(0.04 + 0.92 * wef_ph(i, sk, 21u), 0.03 + 0.85 * pow(wef_ph(i, sk, 22u), 1.6)) * res;
                let r = (0.014 + 0.04 * pow(wef_ph(i, sk, 23u), 1.4)) * res.y;
                let d0 = pxy - c;
                if (dot(d0, d0) > 4.0 * r * r) {
                    continue;
                }
                let life = smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(5.0, 14.0, age + 5.0 * wef_ph(i, sk, 24u)));
                let rot = 6.2831853 * wef_ph(i, sk, 25u);
                let e = vec2<f32>((d0.x * cos(rot) + d0.y * sin(rot)) / (1.0 + 0.5 * wef_ph(i, sk, 26u)), -d0.x * sin(rot) + d0.y * cos(rot));
                let th = atan2(e.y, e.x);
                let q = length(e) / r * (1.0 + 0.06 * sin(3.0 * th + rot) + 0.04 * sin(5.0 * th - rot));
                let body = 1.0 - smoothstep(0.25, 1.35, q);
                let op = (0.12 + 0.3 * pow(wef_ph(i, sk, 27u), 0.8)) * life * vis;
                keep = keep * (1.0 - body * op);
                shine = shine + body * smoothstep(0.3, -0.9, d0.y / r) * op;
            }
        }
    }
    let dirt = vec3<f32>(0.33, 0.25, 0.18) * (lt.sunc * 0.35 + lt.amb * 0.8);
    return col * keep + dirt * (1.0 - keep) * 0.8 + dirt * 0.25 * min(shine, 1.0);
}
fn wef_catch() -> vec2<f32> {
    if (WEF_TEST_CATCH.x > 0.0) {
        return WEF_TEST_CATCH;
    }
    return vec2<f32>(we_w(WE_FX_T + WEF_W_CAUGHT), we_w(WE_FX_T + WEF_W_SPIT));
}
fn wef_rdr(uv: vec2<f32>, t: f32, cw: vec2<f32>) -> vec3<f32> {
    let asp = frame.resolution.x / frame.resolution.y;
    let q = (uv - 0.5) * vec2<f32>(asp, 1.0);
    let roll = 0.32 * sin((t - cw.x) * 0.55) + 0.06 * (t - cw.x);
    let qr = vec2<f32>(q.x * cos(roll) - q.y * sin(roll), q.x * sin(roll) + q.y * cos(roll));
    return normalize(world_offset(qr / vec2<f32>(asp, 1.0) + 0.5, 0.5));
}
fn wef_u32(i: u32) -> u32 {
    let n = arrayLength(&mod_data);
    return select(0u, mod_data[min(i, n - 1u)], i < n);
}
fn wef_565(c: u32) -> vec3<f32> {
    return srgb_to_linear(vec3<f32>(f32((c >> 11u) & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32(c & 31u) / 31.0));
}
fn wef_tint(c: u32) -> vec3<f32> {
    if (c == 0xFFFFu) {
        return vec3<f32>(1.0);
    }
    return vec3<f32>(f32((c >> 11u) & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32(c & 31u) / 31.0);
}
fn wef_face_st(m: u32, uv: vec2<f32>) -> vec2<f32> {
    let q = vec3<f32>(vec3<u32>(m, m >> 2u, m >> 4u) & vec3<u32>(3u)) - 1.0;
    let r = vec3<f32>(vec3<u32>(m >> 6u, m >> 8u, m >> 10u) & vec3<u32>(3u)) - 1.0;
    return fract(vec2<f32>(q.x + uv.x * q.z + uv.y * r.y, q.y + uv.x * r.x + uv.y * r.z) * 0.99999 + 0.000005);
}
fn wef_lod(t: f32, sz: f32) -> f32 {
    let px = 2.0 * tan(0.5 * frame.view_params.w) * frame.resolution.w;
    return log2(max(t * px * 16.0 / max(sz, 0.05), 1.0e-4));
}
fn wef_btex(b: u32, face: u32, uv: vec2<f32>, lod: f32) -> vec3<f32> {
    let h = WE_FX_T + WEF_BK;
    if (wef_u32(h + 1u) != 0x3F800000u || b >= wef_u32(h)) {
        return vec3<f32>(-1.0);
    }
    let o = h + 4u + b * 12u;
    let wa = wef_u32(o);
    let wb2 = wef_u32(o + 1u);
    let avg = wef_565(select(select(wa >> 16u, wb2 & 0xFFFFu, face == 1u), wa & 0xFFFFu, face == 0u));
    let f0 = wef_u32(o + 2u + 3u * face);
    if ((f0 & 1u) == 0u || lod > 3.5) {
        return avg;
    }
    let st = wef_face_st(wef_u32(o + 4u + 3u * face), uv);
    let lv = clamp(lod, 0.0, f32(textureNumLevels(block_sprites) - 1));
    let c0 = textureSampleLevel(block_sprites, block_sampler, st, i32((f0 >> 2u) & 0x1FFFu), lv);
    var rgb = srgb_to_linear(c0.rgb * wef_tint(f0 >> 16u));
    if ((f0 & 2u) != 0u && c0.a < 0.5) {
        rgb = avg * 0.3;
    }
    let f1 = wef_u32(o + 3u + 3u * face);
    if ((f1 & 1u) != 0u) {
        let c1 = textureSampleLevel(block_sprites, block_sampler, st, i32((f1 >> 2u) & 0x1FFFu), lv);
        rgb = mix(rgb, srgb_to_linear(c1.rgb * wef_tint(f1 >> 16u)), c1.a);
    }
    return rgb;
}
fn wef_fuv(lp: vec3<f32>, n: vec3<f32>, sz: vec3<f32>) -> vec3<f32> {
    let q = lp / sz + 0.5;
    if (abs(n.y) > 0.5) {
        return vec3<f32>(select(1.0, 0.0, n.y > 0.0), q.x, q.z);
    }
    let u = select(q.x, q.z, abs(n.x) > 0.5) * select(1.0, -1.0, (n.x + n.z) < 0.0);
    return vec3<f32>(2.0, fract(u), 1.0 - q.y);
}
fn wef_bof(kind: i32) -> u32 {
    return select(select(select(select(select(WEF_B_LEAVES, WEF_B_LOG, kind == 4), WEF_B_DEEP, kind == 3), WEF_B_STONE, kind == 2), WEF_B_DIRT, kind == 1), WEF_B_GRASS, kind == 0);
}
fn wef_block_col(b: u32, lp: vec3<f32>, n: vec3<f32>, sz: vec3<f32>, t: f32, kind: i32, seed: f32) -> vec3<f32> {
    let f = wef_fuv(lp, n, sz);
    let c = wef_btex(b, u32(f.x), f.yz, wef_lod(t, max(sz.x, sz.z)));
    if (c.x >= 0.0) {
        return c;
    }
    return srgb_to_linear(debris_tex(kind, floor(f.yz * 16.0), n.y > 0.5, 0.0, seed));
}
fn wef_occ(ty: u32, h: i32, q: vec3<i32>, sd: u32) -> i32 {
    let hq = wef_ph(u32(q.x + 9 * (q.y + 12 * q.z)), sd, 1u);
    let dx = f32(q.x) - 4.0;
    let dz = f32(q.z) - 4.0;
    let rxz = sqrt(dx * dx + dz * dz);
    if (ty >= 4u) {
        let R = f32(h) * 0.1;
        let dy = f32(q.y) - 4.0;
        let rr = length(vec3<f32>(dx, dy, dz));
        if (rr > R + 0.35 - 0.9 * hq) {
            return -1;
        }
        if (ty == 4u) {
            return select(2, 7, hq > 0.88);
        }
        if (ty == 5u) {
            return select(1, 0, dy > R * 0.35);
        }
        return select(3, 2, hq > 0.7);
    }
    if (q.y == 0) {
        return select(-1, 1, rxz < 1.5 && hq < 0.35 && (sd & 1u) == 0u);
    }
    let tx = select(0, 1, ty == 3u && q.y > h / 2 + 1);
    if (q.x == 4 + tx && q.z == 4 && q.y <= h) {
        return select(4, 6, ty == 1u);
    }
    let y = f32(q.y - h);
    var leaf = false;
    if (ty == 2u) {
        leaf = q.y >= 3 && y <= 2.0 && rxz <= (2.0 - y) * 0.75 + 0.5;
    } else if (ty == 3u) {
        leaf = (y >= 1.0 && y <= 1.0 && length(vec2<f32>(dx - 1.0, dz)) <= 3.6) || (y == 2.0 && length(vec2<f32>(dx - 1.0, dz)) <= 2.2);
    } else {
        let rc = select(2.6, 2.1, ty == 1u) - select(0.0, 1.0, y >= 2.0);
        leaf = y >= -1.0 && y <= 2.0 && rxz <= rc;
    }
    return select(-1, 5, leaf && hq > 0.12);
}
var<private> wef_ok: i32;
fn wef_vox_col(k: i32, ty: u32, lp: vec3<f32>, n: vec3<f32>, t: f32, id: u32) -> vec3<f32> {
    let tsp = min(ty, 3u);
    var bk = WEF_B_DIRT;
    if (k == 4 || k == 6) {
        bk = WEF_B_LOG + tsp;
    } else if (k == 5) {
        bk = WEF_B_LEAVES + tsp;
    } else if (k == 7) {
        bk = select(WEF_B_IRON, WEF_B_DIAMOND, wef_ph(id, 161u, 9u) > 0.6);
    } else if (k == 2) {
        bk = select(WEF_B_STONE, WEF_B_COBBLE, ty == 6u);
    } else if (k == 3) {
        bk = WEF_B_DEEP;
    } else if (k == 0) {
        bk = WEF_B_GRASS;
    }
    return wef_block_col(bk, fract(lp) - 0.5, n, vec3<f32>(1.0), t, select(k, 4, k == 6), f32(id % 37u));
}
fn wef_obj(ro: vec3<f32>, rv: vec3<f32>, ty: u32, h: i32, sd: u32) -> vec4<f32> {
    let hi = vec3<f32>(9.0, 12.0, 9.0);
    let inv = 1.0 / select(rv, vec3<f32>(1.0e-6), abs(rv) < vec3<f32>(1.0e-6));
    let t1 = -ro * inv;
    let t2 = (hi - ro) * inv;
    let tn = min(t1, t2);
    let tf = max(t1, t2);
    var t0 = max(max(max(tn.x, tn.y), tn.z), 0.0);
    let t9 = min(min(tf.x, tf.y), tf.z);
    if (t0 >= t9) {
        return vec4<f32>(-1.0, 0.0, 0.0, 0.0);
    }
    let p = ro + rv * (t0 + 1.0e-3);
    var q = vec3<i32>(clamp(floor(p), vec3<f32>(0.0), hi - 1.0));
    let st = vec3<i32>(sign(rv));
    let dl = abs(inv);
    var sm = (select(vec3<f32>(q), vec3<f32>(q) + 1.0, rv > vec3<f32>(0.0)) - ro) * inv;
    var nrm = select(select(vec3<f32>(0.0, 0.0, -sign(rv.z)), vec3<f32>(0.0, -sign(rv.y), 0.0), t0 == tn.y), vec3<f32>(-sign(rv.x), 0.0, 0.0), t0 == tn.x);
    for (var i = 0; i < 26; i = i + 1) {
        if (any(q < vec3<i32>(0)) || any(q > vec3<i32>(8, 11, 8))) {
            break;
        }
        let k = wef_occ(ty, h, q, sd);
        if (k >= 0) {
            wef_ok = k;
            return vec4<f32>(t0, nrm);
        }
        if (sm.x < sm.y && sm.x < sm.z) {
            t0 = sm.x;
            sm.x = sm.x + dl.x;
            q.x = q.x + st.x;
            nrm = vec3<f32>(-f32(st.x), 0.0, 0.0);
        } else if (sm.y < sm.z) {
            t0 = sm.y;
            sm.y = sm.y + dl.y;
            q.y = q.y + st.y;
            nrm = vec3<f32>(0.0, -f32(st.y), 0.0);
        } else {
            t0 = sm.z;
            sm.z = sm.z + dl.z;
            q.z = q.z + st.z;
            nrm = vec3<f32>(0.0, 0.0, -f32(st.z));
        }
    }
    return vec4<f32>(-1.0, 0.0, 0.0, 0.0);
}
fn wef_tip() -> f32 {
    let tp = we_w(WE_EYE_T + 8u);
    return select(we_w(WE_EYE_T + 1u), tp, tp > 0.0);
}
fn wef_eye_sv(t: f32) -> vec2<f32> {
    let n = u32(clamp(we_w(WE_EYE_T + 2u), 0.0, 64.0));
    if (n == 0u) {
        return vec2<f32>(0.0);
    }
    let b = WE_EYE_T + 24u;
    if (t <= we_w(b)) {
        return vec2<f32>(we_w(b + 1u), 0.0);
    }
    if (t >= we_w(b + 3u * (n - 1u))) {
        return vec2<f32>(we_w(b + 3u * n - 2u), 0.0);
    }
    var lo = 0u;
    var hi = n - 1u;
    for (var k = 0; k < 7 && hi - lo > 1u; k = k + 1) {
        let m = (lo + hi) / 2u;
        if (we_w(b + 3u * m) <= t) {
            lo = m;
        } else {
            hi = m;
        }
    }
    let t0 = we_w(b + 3u * lo);
    let dt = max(we_w(b + 3u * hi) - t0, 1.0e-6);
    let p0 = we_w(b + 3u * lo + 1u);
    let m0 = we_w(b + 3u * lo + 2u) * dt;
    let p1 = we_w(b + 3u * hi + 1u);
    let m1 = we_w(b + 3u * hi + 2u) * dt;
    let u = (t - t0) / dt;
    let u2 = u * u;
    let dh = (6.0 * u2 - 6.0 * u) * p0 + (3.0 * u2 - 4.0 * u + 1.0) * m0 + (-6.0 * u2 + 6.0 * u) * p1 + (3.0 * u2 - 2.0 * u) * m1;
    return vec2<f32>(we_herm(p0, m0, p1, m1, u), dh / dt);
}
var<private> wef_eye_t: f32 = -1.0e9;
var<private> wef_eye_c: vec4<f32>;
var<private> wef_eye_v: f32;
fn wef_eye(t: f32, cw: vec2<f32>) -> vec4<f32> {
    if (t == wef_eye_t) {
        return wef_eye_c;
    }
    let cam = -we_o;
    if (we_w(WE_EYE_T) > 0.0) {
        let tf = wef_tip();
        let sv = wef_eye_sv(t);
        let t0 = we_w(WE_EYE_T);
        let st = vec3<f32>(we_w(WE_EYE_T + 5u), we_w(WE_EYE_T + 6u), we_w(WE_EYE_T + 7u));
        let uu = clamp((t - t0 - we_w(WE_EYE_T + 3u)) / max(we_w(WE_EYE_T + 4u), 1.0e-3), 0.0, 1.0);
        let m = uu * uu * uu * (uu * (6.0 * uu - 15.0) + 10.0);
        wef_eye_t = t;
        wef_eye_v = sv.y;
        wef_eye_c = vec4<f32>((mix(st, we_point(sv.x), m) - cam) * (1.0 - smoothstep(tf - 0.3, tf, t)), sv.x);
        return wef_eye_c;
    }
    let sh = we_head(t);
    var s = sh;
    var bd = 1.0e9;
    for (var k = 0; k < 26; k = k + 1) {
        let sk = sh - f32(k) * 20.0;
        let dd = length(we_point(sk) - cam);
        if (dd < bd) {
            bd = dd;
            s = sk;
        }
    }
    for (var k = 0; k < 3; k = k + 1) {
        s = s + dot(cam - we_point(s), we_tangent(s));
    }
    let ts = max(cw.y, cw.x + 1.5);
    return vec4<f32>((we_point(s) - cam) * (1.0 - smoothstep(ts - 0.3, ts, t)), s);
}
fn wef_tlight(P: vec3<f32>, n: vec3<f32>, rd: vec3<f32>, E: vec4<f32>, D: vec3<f32>, t: f32, tf: f32) -> vec3<f32> {
    let y = P - E.xyz;
    let z = dot(y, D);
    let lat = y - D * z;
    let r = length(lat);
    let out = lat / max(r, 1.0e-3);
    let gap = max(WB_RT - r, 0.0);
    let far = we_throat_far(t);
    let wall = we_throat_glow(E.w + z, t) * 4.0 * exp(-gap / 6.0) * saturate(0.85 * dot(n, out) + 0.15);
    let ahead = far * 3.0 * saturate(dot(n, D));
    let rim = far * 2.4 * pow(1.0 - saturate(dot(n, -rd)), 3.0) * saturate(dot(rd, D));
    let ao = mix(0.55, 1.0, smoothstep(0.5, 3.0, gap));
    let Ls = normalize(frame.sun.xyz + vec3<f32>(0.0, 0.03, 0.0));
    let day = (vec3<f32>(0.6, 0.65, 0.75) * (0.75 + 0.25 * n.y) + vec3<f32>(1.1, 1.05, 0.95) * max(dot(n, Ls), 0.0) * smoothstep(-0.05, 0.1, Ls.y)) * smoothstep(tf - 2.9, tf - 1.9, t);
    return (wall + ahead + day) * ao + rim + vec3<f32>(0.012, 0.014, 0.018);
}
fn wef_caught(col0: vec3<f32>, uv: vec2<f32>, rd: vec3<f32>, t: f32, cw: vec2<f32>, lt: WefLight, th: vec4<f32>) -> vec3<f32> {
    let rdr = wef_rdr(uv, t, cw);
    let eyed = we_w(WE_EYE_T) > 0.0;
    let tc = select(cw.x, we_w(WE_EYE_T), eyed);
    let ts = select(max(cw.y, cw.x + 1.5), wef_tip(), eyed);
    let bl = select(0.7, we_w(WE_EYE_T + 3u), eyed);
    let u = t - tc;
    let beat = smoothstep(0.1, 0.35, u) * (1.0 - smoothstep(bl, bl + 0.6, u));
    let go = smoothstep(bl, bl + 1.6, u);
    if (!wef_inside(t)) {
        let dk = select(0.9 * smoothstep(0.15, 0.55, u), smoothstep(0.06, WEF_SHUT_D, u), eyed);
        return col0 * (1.0 - dk * (1.0 - smoothstep(ts - 0.6, ts + 0.3, t)));
    }
    let E = wef_eye(t, cw);
    let D = normalize(we_tangent(E.w));
    let U0 = select(vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), abs(D.y) > 0.9);
    let U = normalize(cross(D, U0));
    let V = cross(D, U);
    let wall = min(th.a, 400.0);
    var col = select(th.rgb, col0, th.a >= 1.0e8);
    let sg = max(t - (ts - 2.4), 0.0);
    let sf = E.w + 15.0 * max(u - bl, 0.0) - 6.0 * sg * sg * sg;
    let dens = 0.26 + 0.3 * exp(-max(u - 1.0, 0.0) / 2.5);
    var best = wall;
    var bcol = vec3<f32>(0.0);
    var hsel = 0;
    var hbk = 0u;
    var hlp = vec3<f32>(0.0);
    var hnl = vec3<f32>(0.0);
    var hsz = vec3<f32>(1.0);
    var hkind = 0;
    var hid = 0u;
    var hnw = vec3<f32>(0.0);
    var hty = 0u;
    var hsh = 1.0;
    var motes = 0.0;
    let wspd = go * clamp(select(we_head_v(t), wef_eye_v, eyed) / 70.0, 0.25, 1.6) * (1.0 + 1.3 * smoothstep(ts - 2.4, ts - 0.1, t));
    var last = vec3<i32>(-99999);
    let tmax = min(wall, 70.0);
    let n = 12;
    for (var q = 0; q < n; q = q + 1) {
        if (go <= 0.0) {
            break;
        }
        let tq = 1.5 + (tmax - 1.5) * (f32(q) + 0.5) / f32(n);
        if (tq > best) {
            break;
        }
        let y = rdr * tq - E.xyz;
        let z = dot(y, D);
        let lat = y - D * z;
        let r = length(lat);
        let th0 = atan2(dot(lat, V), dot(lat, U));
        let cell = vec3<i32>(i32(floor((z + sf) / 4.0)), i32(floor((th0 / 6.2831853 + 0.5) * 10.0)), i32(floor(r / 3.6)));
        if (all(cell == last) || cell.z > 3) {
            continue;
        }
        last = cell;
        let id = u32(cell.x * 7919 + cell.y * 131 + cell.z * 17 + 100000);
        if (wef_ph(id, 152u, 1u) < 0.3) {
            let am = (f32(cell.x) + wef_ph(id, 152u, 2u)) * 4.0 - sf;
            let gm = ((f32(cell.y) + wef_ph(id, 152u, 3u)) / 10.0 - 0.5) * 6.2831853;
            let rm = (f32(cell.z) + wef_ph(id, 152u, 4u)) * 3.6;
            let pm = E.xyz + D * am + (U * cos(gm) + V * sin(gm)) * rm;
            let ln = 0.15 + 1.2 * wspd;
            let w0 = pm;
            let b = dot(rdr, D);
            let dd0 = dot(rdr, w0);
            let ee = dot(D, w0);
            let den2 = max(1.0 - b * b, 1.0e-4);
            let sc = clamp((b * dd0 - ee) / den2, 0.0, ln);
            let tr = dd0 + b * sc;
            if (tr > 0.5 && tr < best) {
                let dm = length(w0 + D * sc - rdr * tr) / (0.012 + tr * 0.0012);
                motes = motes + exp(-dm * dm) * (1.0 - sc / max(ln, 1.0e-3) * 0.7) * smoothstep(3.0, 8.0, tr);
            }
        }
        if (wef_ph(id, 151u, 1u) > dens) {
            continue;
        }
        let a = (f32(cell.x) + 0.3 + 0.4 * wef_ph(id, 151u, 2u)) * 4.0;
        let ang = ((f32(cell.y) + 0.3 + 0.4 * wef_ph(id, 151u, 3u)) / 10.0 - 0.5) * 6.2831853;
        let rr = clamp((f32(cell.z) + 0.3 + 0.4 * wef_ph(id, 151u, 4u)) * 3.6 + 0.8 * abs(sin(t * (1.5 + wef_ph(id, 151u, 5u) * 2.0) + f32(id))), 4.2, 13.5);
        let c = E.xyz + D * (a - sf) + (U * cos(ang) + V * sin(ang)) * rr;
        let big = wef_ph(id, 151u, 6u);
        let es = (0.3 + 0.2 * big) * smoothstep(3.0, 6.0, length(c));
        let ax = normalize(vec3<f32>(wef_ph(id, 151u, 7u), wef_ph(id, 151u, 8u), wef_ph(id, 151u, 9u)) - 0.5 + vec3<f32>(0.0, 0.0, 1.0e-3));
        let an = (0.8 + 3.0 * wef_ph(id, 151u, 10u)) * t;
        let ro = wef_rot(-c, ax, -an);
        let rv = wef_rot(rdr, ax, -an);
        let e = vec3<f32>(es, es * (0.75 + 0.4 * wef_ph(id, 151u, 11u)), es * (0.8 + 0.3 * wef_ph(id, 151u, 12u)));
        let bh = wef_box(ro, rv, -e, e);
        if (bh.x < 0.5 || bh.x > best) {
            continue;
        }
        best = bh.x;
        let m = wef_ph(id, 151u, 13u);
        let kind = select(select(select(select(select(1, 2, m > 0.3), 0, m > 0.55), 4, m > 0.72), 5, m > 0.82), 3, m > 0.92);
        let lp = ro + rv * bh.x;
        let sp = u32(wef_ph(id, 151u, 15u) * 3.99);
        var bk = wef_bof(kind);
        bk = select(bk, select(WEF_B_IRON, WEF_B_DIAMOND, wef_ph(id, 151u, 15u) > 0.75), kind == 2 && wef_ph(id, 151u, 14u) > 0.7);
        bk = select(bk, bk + sp, kind == 4 || kind == 5);
        bk = select(bk, select(WEF_B_GRAVEL, WEF_B_COBBLE, wef_ph(id, 151u, 15u) > 0.5), kind == 1 && wef_ph(id, 151u, 14u) > 0.75);
        hsel = 1;
        hbk = bk;
        hlp = lp;
        hnl = bh.yzw;
        hsz = 2.0 * e;
        hkind = kind;
        hid = id;
        hnw = wef_rot(bh.yzw, ax, an);
    }
    if (go > 0.0) {
        let z0 = dot(-E.xyz, D);
        let z1 = dot(rdr * tmax - E.xyz, D);
        let c0 = i32(floor((min(z0, z1) + sf - 10.0) / 22.0));
        let c1 = i32(floor((max(z0, z1) + sf + 10.0) / 22.0));
        for (var cc = c0; cc <= min(c1, c0 + 5); cc = cc + 1) {
            let id = u32(cc + 100000);
            if (wef_ph(id, 161u, 1u) > mix(0.6, 0.97, exp(-max(u - bl, 0.0) / 2.5))) {
                continue;
            }
            let ty = select(u32(wef_ph(id, 161u, 2u) * 4.0), 4u + u32(wef_ph(id, 161u, 3u) * 2.0), wef_ph(id, 161u, 4u) > 0.82);
            let h = select(4 + i32(wef_ph(id, 161u, 5u) * 3.99), 26, ty >= 4u);
            let ga = (f32(cc) + 0.5) * 22.0 - sf;
            let gg = wef_ph(id, 161u, 6u) * 6.2831853;
            let rad = select(10.5, 7.0, ty >= 4u);
            let cen = E.xyz + D * ga + (U * cos(gg) + V * sin(gg)) * rad;
            let tc2 = dot(cen, rdr);
            if (length(cen) > best + 9.0 || tc2 < -8.0 || length(cen - rdr * tc2) > select(8.5, 4.5, ty >= 4u)) {
                continue;
            }
            let tax = normalize(cross(D, U * cos(gg + 1.3) + V * sin(gg + 1.3)));
            let tan = t * (0.35 + 0.4 * wef_ph(id, 161u, 7u)) + wef_ph(id, 161u, 8u) * 6.28;
            let mid = select(vec3<f32>(4.5, 0.5 + 0.5 * f32(h + 3), 4.5), vec3<f32>(4.5), ty >= 4u);
            let ro = wef_rot(-cen, tax, -tan) + mid;
            let rv = wef_rot(rdr, tax, -tan);
            let oh = wef_obj(ro, rv, ty, h, id);
            if (oh.x < 0.5 || oh.x > best) {
                continue;
            }
            best = oh.x;
            let lp = ro + rv * oh.x;
            let k = wef_ok;
            let nw = wef_rot(oh.yzw, tax, tan);
            let po = rdr * oh.x - E.xyz;
            let lo = wef_rot(normalize(po - D * dot(po, D) + vec3<f32>(1.0e-4)), tax, -tan);
            let la = abs(lo);
            let st = select(select(vec3<i32>(0, 0, i32(sign(lo.z))), vec3<i32>(0, i32(sign(lo.y)), 0), la.y > la.z), vec3<i32>(i32(sign(lo.x)), 0, 0), la.x > max(la.y, la.z));
            let qn = vec3<i32>(floor(lp - oh.yzw * 0.5)) + st;
            let sh = select(1.0, 0.4, all(qn >= vec3<i32>(0)) && all(qn <= vec3<i32>(8, 11, 8)) && wef_occ(ty, h, qn, id) >= 0);
            hsel = 2;
            hkind = k;
            hty = ty;
            hlp = lp;
            hnl = oh.yzw;
            hid = id;
            hnw = nw;
            hsh = sh * smoothstep(3.0, 6.0, oh.x);
        }
    }
    if (hsel != 0) {
        let tl = wef_tlight(rdr * best, hnw, rdr, E, D, t, ts);
        if (hsel == 1) {
            bcol = wef_block_col(hbk, hlp, hnl, hsz, best, hkind, f32(hid % 37u)) * tl;
        } else {
            bcol = wef_vox_col(hkind, hty, hlp, hnl, best, hid) * tl * hsh;
        }
    }
    if (best < wall) {
        col = bcol;
    }
    col = col + WB_SOUL * 0.035 * WEF_WIND * min(motes, 1.5);
    let spd = wspd;
    if (spd > 0.01) {
        let fw = dot(D, rdr);
        let pv = rdr - D * fw;
        let rad = length(pv) / max(fw, 0.05);
        let ang2 = atan2(dot(pv, V), dot(pv, U));
        let lr = log(max(rad, 0.02));
        let gust = 0.7 + 0.3 * sin(t * 2.3) * sin(t * 0.9 + 1.0);
        let lane = floor(ang2 * 38.0);
        let ph = lr * 3.0 - t * (5.0 + 9.0 * spd) * gust + wef_vh(vec2<f32>(lane, 7.0)) * 20.0;
        let streak = smoothstep(0.9, 0.98, wef_vh(vec2<f32>(lane, floor(ph)))) * smoothstep(0.0, 0.25, fract(ph)) * smoothstep(1.0, 0.45, fract(ph));
        let thin = smoothstep(0.25, 0.0, abs(fract(ang2 * 38.0) - 0.5) * 2.0 - 0.6);
        col = col + WB_SOUL * 0.006 * WEF_WIND * streak * thin * spd * smoothstep(0.08, 0.6, rad) * select(1.0, 0.0, fw < 0.0);
        let q2 = (uv - 0.5) * 2.0;
        col = col * (1.0 - 0.12 * spd * dot(q2, q2) * 0.5);
    }
    let fw2 = dot(D, rdr);
    let ahead = WB_SOUL * 0.08 * exp(-(1.0 - fw2) * 14.0);
    col = mix(col, ahead, beat * 0.9);
    col = col * mix(1.0, smoothstep(bl - 0.1, bl + 0.6, u), 1.0 - step(bl + 0.6, u));
    return col;
}
var<private> wef_pre_hit: WeHit;
var<private> wef_cam_sh: f32;
var<private> wef_pnear: bool;
var<private> wef_up_ds: f32;
fn wef_det() -> f32 {
    let r = clamp(1080.0 / frame.resolution.y, 0.5, 1.0);
    return WEF_DETAIL * r * r;
}
fn wef_black(t: f32) -> bool {
    let t0 = we_w(WE_EYE_T);
    return t0 > 0.0 && t >= t0 + WEF_SHUT_D && t < t0 + we_w(WE_EYE_T + 3u) - 0.1;
}
fn wef_lean(t: f32) -> bool {
    let t0 = we_w(WE_EYE_T);
    return t0 > 0.0 && t > t0 + 0.35 && t < wef_tip();
}
fn wef_lean_half(t: f32) -> bool {
    return wef_lean(t) && t < wef_tip() - 1.3;
}
fn wef_sees_out(hit: WeHit) -> bool {
    return hit.d >= 1.0e8 && we_throat_miss().a >= 1.0e8;
}
fn wef_lean_view(in: StageIn, hit: WeHit) -> vec4<f32> {
    return vec4<f32>(linear_to_srgb(max(wef_lean_col(in, hit), vec3<f32>(0.0))), 1.0);
}
fn wef_lean_col(in: StageIn, hit: WeHit) -> vec3<f32> {
    let t = now();
    let cw = wef_catch();
    var th = we_throat_miss();
    if (hit.d < 1.0e8) {
        th = vec4<f32>(wef_pre_bc, hit.d);
    }
    let col0 = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0).rgb);
    var lt: WefLight;
    return wef_caught(col0, in.uv, normalize(world_offset(in.uv, 0.5)), t, cw, lt, th);
}
fn wef_inside(t: f32) -> bool {
    if (we_w(WE_EYE_T) > 0.0) {
        return t >= we_w(WE_EYE_T) + WEF_SHUT_D && t <= wef_tip();
    }
    let cw = wef_catch();
    if (cw.x <= 0.0 || t < cw.x || t > max(cw.y, cw.x + 1.5) + 0.5) {
        return false;
    }
    return (t > cw.x + 1.2 && t < max(cw.y, cw.x + 1.5) - 0.4) || we_body_sd(vec3<f32>(0.0), t) < 0.0;
}
fn wef_line(lr: vec3<f32>, scene_len: f32, time: f32) -> vec3<f32> {
    var acc = vec3<f32>(0.0);
    for (var i = 0u; i < wef_run_n(); i = i + 1u) {
        let tout = we_arch_t_out(i);
        if (time < we_aw(i, WE_R_RUN_T) || time > tout + 2.0) {
            continue;
        }
        let F = wef_run_a(i);
        let T = wef_run_b(i);
        let dv = (T - F).xz;
        let len = max(length(dv), 1.0);
        let d = dv / len;
        let q = lr.xz - F.xz;
        let x = dot(q, d);
        let v = q.x * d.y - q.y * d.x;
        let x0 = select(8.0, 45.0, we_run_dive(i));
        let wander = (wef_vn(vec2<f32>(x * 0.12, f32(i) * 7.0)) - 0.5) * 5.0;
        let lw = clamp(scene_len * 3.0 * frame.resolution.w, 0.2, 6.0);
        if (abs(v - wander) > 4.0 * lw || x < x0 || x > len - WE_R * 0.4) {
            continue;
        }
        let ap = time - wef_run_pass(i, x / len);
        if (ap <= 0.0 || ap > 1.8) {
            continue;
        }
        let piece = step(0.4, wef_vh(vec2<f32>(floor(x / (2.5 * sqrt(lw / 1.1))), f32(i) + 51.0)));
        let line = exp(-(v - wander) * (v - wander) / (2.0 * lw * lw));
        let fl = 0.55 + 0.45 * sin(time * 37.0 + x * 1.7);
        let g = piece * line * fl * smoothstep(1.5, 0.5, ap) * (0.75 + 0.25 * exp(-ap / 0.3)) * smoothstep(0.0, 0.06, ap) * (1.0 - wef_fog(scene_len));
        acc = acc + vec3<f32>(0.08, 0.75, 0.68) * min(mix(0.5, 3.6, smoothstep(12.0, 200.0, scene_len)) * g, 0.9) * smoothstep(3.0, 14.0, scene_len);
    }
    return acc;
}
fn worldeater(in: StageIn, stage: u32, up: vec4<f32>, up_t: f32) -> WeOut {
    var uv = in.uv;
    let time = now();
    we_begin();
    wef_begin(time);
    let lt = wef_light();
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
    let sky = is_sky(d);
    var rel = world_offset(uv, select(d, 0.5, sky));
    let scene_len = select(1.0e9, length(rel), !sky);
    let rd = normalize(world_offset(uv, 0.5));
    let sun = frame.sun.xyz;
    let j = ign(in.position.xy + vec2<f32>(fract(time * 7.0) * 37.0, fract(time * 3.0) * 11.0));
    let lr = rel - we_o;
    wef_loc = vec4<f32>(lr.xz, select(lr.y, 0.0, sky), pow(0.06 * min(scene_len, 2000.0) + 8.0, 2.0));
    let cw = wef_catch();
    let inside = wef_inside(time);
    wef_clear = 0.0;
    if (cw.x > 0.0 && time > cw.y - 0.5) {
        wef_clear = 1.0 - smoothstep(cw.y + 1.0, cw.y + 3.5, time);
    }
    wef_earth = vec3<f32>(0.1, 0.082, 0.065);
    if (!sky) {
        let sl = dot(srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv, 0.0).rgb), vec3<f32>(0.2126, 0.7152, 0.0722));
        wef_earth = vec3<f32>(1.0, 0.9, 0.76) * clamp(sl * 0.28, 0.045, 0.22);
    }
    if (stage == 1u) {
        var hd = WE_MISS;
        var bc = vec3<f32>(0.0);
        let gone = wef_gone(time);
        if (!inside && !gone) {
            let bh = we_eye_hit_at(vec3<f32>(0.0), rd, scene_len, time, -1.0e9);
            if (bh.d < scene_len) {
                hd = bh.d;
                bc = we_body_colour(bh, rd, sun, time);
            }
        }
        let t_end = min(scene_len, hd);
        var dc = vec4<f32>(0.0, 0.0, 0.0, 1.0);
        wef_land_sh = -1.0;
        if (!inside) {
            dc = wef_dust(rd, t_end, j, time, lt, sun);
        }
        var cs = 1.0;
        if (all(floor(in.position.xy) == vec2<f32>(0.0)) && time > WE_BREACH && lt.L.y > 0.03) {
            cs = we_body_shade(vec3<f32>(0.0, 0.5, 0.0), sun, time);
        }
        let pn = wef_pieces(rd, t_end, time, lt, true).x;
        var ds = 1.0;
        if (!sky && hd >= scene_len) {
            if (time > WE_BREACH && lt.L.y > 0.03 && !gone) {
                ds = mix(0.42, 1.0, we_body_shade(rel, sun, time));
            }
            if (lt.L.y > 0.03 && wef_det() > 0.75) {
                ds = ds * mix(1.0, wef_dust_shadow(rel - we_o, lt.L, time), 0.75);
            }
        }
        var lay = dc;
        if (!sky) {
            lay = vec4<f32>(lay.rgb + wef_line(lr, scene_len, time) * lay.a, lay.a);
        }
        var fl = 0.0;
        if (hd < scene_len) {
            lay = vec4<f32>(dc.rgb + dc.a * bc, 0.0);
            fl = 2.0;
        }
        return WeOut(lay, vec4<f32>(min(t_end, 6.0e4), cs + fl, pn, ds));
    }
    let scene = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv, 0.0).rgb);
    var col = scene;
    if (!sky) {
        let n = we_n();
        for (var k = 1u; k < 2u * n; k = k + 2u) {
            let ai = time - wef_ti(k);
            if (ai > -1.6 && ai < 0.15) {
                let rr = length((lr - wef_knot(k)).xz);
                let amt = smoothstep(-1.6, -0.1, ai) * smoothstep(0.15, 0.0, ai) * smoothstep(60.0, 30.0, rr);
                if (amt > 0.0) {
                    let fpx = frame.resolution.y / (2.0 * tan(frame.view_params.w * 0.5));
                    let a = min(0.35 * fpx / max(scene_len, 1.0), 3.0) * amt;
                    let ph = dot(floor(lr.xz), vec2<f32>(0.37, 0.71));
                    let o = vec2<f32>(sin(time * 41.0 + ph * 5.0), cos(time * 37.0 + ph * 3.0)) * a;
                    col = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv + o * frame.resolution.zw, 0.0).rgb);
                }
            }
        }
    }
    if (!sky && wef_m.arch >= 0) {
        let rr = length((lr - wef_m.at).xz);
        let amt = smoothstep(40.0, 10.0, rr) * smoothstep(0.0, 1.0, time - we_aw(u32(wef_m.arch), WE_R_RUN_T));
        if (amt > 0.0) {
            let fpx = frame.resolution.y / (2.0 * tan(frame.view_params.w * 0.5));
            let a = min(0.25 * fpx / max(scene_len, 1.0), 2.0) * amt;
            let ph = dot(floor(lr.xz), vec2<f32>(0.37, 0.71));
            let o = vec2<f32>(sin(time * 43.0 + ph * 5.0), cos(time * 39.0 + ph * 3.0)) * a;
            col = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, uv + o * frame.resolution.zw, 0.0).rgb);
        }
    }
    if (!sky) {
        col = col + wef_line(lr, scene_len, time);
    }
    if (WE_STANDIN_MOUND && !sky && wef_m.dome > 0.01) {
        let xk = lr.xz - wef_m.dome_at.xz;
        let gr = smoothstep(5.0, 2.0, lr.y - wef_m.dome_at.y) * smoothstep(-8.0, -4.0, lr.y - wef_m.dome_at.y);
        if (gr > 0.0 && dot(xk, xk) < WE_DOME_R * WE_DOME_R * 1.3) {
            let k = wef_crack(xk, wef_m.dome / WE_DOME_H);
            let fd = gr * smoothstep(WE_DOME_R * 1.1, WE_DOME_R * 0.4, length(xk));
            let core = saturate(k.x) * fd;
            col = col * (1.0 - 0.35 * saturate(k.y) * fd);
            col = mix(col, vec3<f32>(0.05, 0.5, 0.46) * (0.8 + 0.2 * sin(time * 9.0)), 0.7 * core);
        }
    }
    var t_land = scene_len;
    if (WE_STANDIN_MOUND) {
        let dh = 0.0;
        let by = wef_m.dome_at.y;
        if (wef_m.dome > 0.05) {
            let top = dh * 1.25 + 0.5;
            var ta = 0.0;
            var tb = min(scene_len + 4.0, 4000.0);
            if (abs(rd.y) > 1.0e-5) {
                let ya = (we_o.y + by - 2.5) / rd.y;
                let yb = (we_o.y + by + top) / rd.y;
                ta = max(ta, min(ya, yb));
                tb = min(tb, max(ya, yb));
            }
            if (tb > ta) {
                var prev = ta;
                var found = -1.0;
                let N = 64;
                for (var i = 0; i <= N; i = i + 1) {
                    let tt = ta + (tb - ta) * (f32(i) + 0.5 * j) / f32(N);
                    let p = rd * tt - we_o;
                    let lf = wef_lift(p.xz, time);
                    if (lf > 0.05 && p.y < by + lf) {
                        var lo = prev;
                        var hi = tt;
                        for (var b = 0; b < 6; b = b + 1) {
                            let m = 0.5 * (lo + hi);
                            let pm = rd * m - we_o;
                            if (pm.y < by + wef_lift(pm.xz, time)) {
                                hi = m;
                            } else {
                                lo = m;
                            }
                        }
                        found = hi;
                        break;
                    }
                    prev = tt;
                }
                if (found > 0.0 && found < scene_len + 3.0) {
                    let p = rd * found - we_o;
                    let lf = wef_lift(p.xz, time);
                    let src = project_rel(we_o + vec3<f32>(p.x, p.y - lf, p.z));
                    var c = col;
                    if (src.z > 0.0 && all(src.xy > vec2<f32>(0.0)) && all(src.xy < vec2<f32>(1.0))) {
                        c = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, src.xy, 0.0).rgb);
                    }
                    let e = 1.0;
                    let gx = wef_lift(p.xz + vec2<f32>(e, 0.0), time) - wef_lift(p.xz - vec2<f32>(e, 0.0), time);
                    let gz = wef_lift(p.xz + vec2<f32>(0.0, e), time) - wef_lift(p.xz - vec2<f32>(0.0, e), time);
                    let nn = normalize(vec3<f32>(-gx / (2.0 * e), 1.0, -gz / (2.0 * e)));
                    let L = lt.L;
                    let lit = (0.35 + max(dot(nn, L), 0.0)) / (0.35 + max(L.y, 0.05));
                    c = c * clamp(lit, 0.3, 1.6);
                    let k = wef_cracks(p.xz, time);
                    let teal = vec3<f32>(0.06, 0.62, 0.58) * (0.8 + 0.2 * sin(time * 9.0));
                    c = mix(c * (1.0 - 0.55 * min(k.y, 1.0)), teal * 1.6, min(k.x, 1.0)) + teal * 0.35 * k.y;
                    col = c;
                    t_land = found;
                    rel = rd * found;
                }
            }
        }
    }
    if (WE_STANDIN_MOUND && rd.y < -1.0e-4) {
        let n = we_n();
        for (var k = 0u; k < 2u * n; k = k + 1u) {
            var R = 0.0;
            if ((k & 1u) == 0u && time > wef_tb(k)) {
                R = 40.0 * smoothstep(0.0, 0.25, time - wef_tb(k));
            }
            if ((k & 1u) == 1u && time > wef_ti(k)) {
                R = max(R, 45.0 * smoothstep(0.0, 0.4, time - wef_ti(k)));
            }
            if (R < 0.5) {
                continue;
            }
            let H = we_o + wef_knot(k);
            let tp = H.y / rd.y;
            if (tp <= 0.0) {
                continue;
            }
            let pp = rd * tp;
            let o2 = (pp - H).xz;
            if (length(o2) > R) {
                continue;
            }
            if (!sky && t_land < tp - 1.0 && length((rel - H).xz) > R + 1.0) {
                continue;
            }
            let d2 = rd.xz;
            let a2 = max(dot(d2, d2), 1.0e-8);
            let b2 = dot(o2, d2);
            let c2 = dot(o2, o2) - R * R;
            let sw = (-b2 + sqrt(max(b2 * b2 - a2 * c2, 0.0))) / a2;
            let sf = -140.0 / rd.y;
            let sh = min(sw, sf);
            let P = pp + rd * sh;
            let dd = H.y - P.y;
            let wn = -normalize(vec3<f32>((P - H).x, 0.0, (P - H).z) + vec3<f32>(1.0e-4, 0.0, 0.0));
            let nrm = select(wn, vec3<f32>(0.0, 1.0, 0.0), sw > sf);
            let ang = atan2((P - H).z, (P - H).x);
            let fuv = vec2<f32>(ang * R, dd) + vec2<f32>(512.0);
            let kind = select(select(select(1, 2, dd > 4.0), 3, dd > 30.0), 0, dd < 1.0);
            let tex = srgb_to_linear(debris_tex(kind, floor(fuv * 16.0), false, 1.0 - dd * 5.0, f32(k)));
            let li = max(dot(nrm, lt.L), 0.0) * exp(-dd / 25.0);
            col = tex * (lt.sunc * li * 0.8 + lt.amb * (0.45 * exp(-dd / 35.0) + 0.02));
            t_land = tp + sh;
            rel = P;
        }
    }
    wef_land_sh = -1.0;
    wef_rel = rel;
    if (!sky && t_land < 1.0e8) {
        wef_land_sh = we_body_shade(rel, sun, time);
        col = col * mix(0.42, 1.0, wef_land_sh);
        if (lt.L.y > 0.03) {
            let ds = select(wef_dust_shadow(rel - we_o, lt.L, time), wef_up_ds, stage == 2u);
            col = col * mix(1.0, ds, 0.75);
        }
    }
    var hit = wef_pre_hit;
    var t_end = t_land;
    var th = vec4<f32>(0.0, 0.0, 0.0, 1.0e9);
    if (hit.d < select(t_land, 1.0e8, inside)) {
        let bc = wef_pre_bc;
        th = vec4<f32>(bc, hit.d);
        if (!inside) {
            col = bc;
            t_end = hit.d;
        }
    } else if (inside) {
        th = we_throat_miss();
    }
    if (inside) {
        hit.d = WE_MISS;
    }
    var pc = vec4<f32>(1.0e9, 0.0, 0.0, 0.0);
    if (stage == 0u || wef_pnear) {
        pc = wef_pieces(rd, t_end, time, lt, false);
    }
    if (!inside) {
        if (stage == 0u) {
            let dc = wef_dust(rd, min(t_end, pc.x), j, time, lt, sun);
            if (pc.x < t_end) {
                col = pc.yzw;
            }
            col = col * dc.a + dc.rgb;
        } else {
            if (up_t < t_end) {
                col = col * up.a + up.rgb;
            }
            if (pc.x < t_end) {
                col = mix(col, pc.yzw, 0.35 + 0.65 * up.a);
            }
        }
    }
    if (time > WE_BREACH && lt.L.y > 0.03) {
        var cs = wef_cam_sh;
        if (cs < 0.0) {
            cs = we_body_shade(vec3<f32>(0.0, 0.5, 0.0), sun, time);
        }
        col = col * mix(0.8 + 0.2 * f32(sky), 1.0, cs);
    }
    col = wef_lens(col, time, lt);
    if (cw.x > 0.0 && time > cw.x && time < max(cw.y, cw.x + 1.5) + 1.5) {
        col = wef_caught(col, uv, rd, time, cw, lt, th);
    }
    col = we_debug(uv, rd, min(t_land, hit.d), col);
    return WeOut(vec4<f32>(linear_to_srgb(max(col, vec3<f32>(0.0))), 1.0), vec4<f32>(0.0));
}
var<private> wef_pre_bc: vec3<f32>;
fn wef_body(in: StageIn, near: f32) -> WeHit {
    let t = now();
    let d = depth_at(in.uv);
    let len0 = select(1.0e9, length(world_offset(in.uv, d)), !is_sky(d));
    let inside = wef_inside(t);
    var ey = vec4<f32>(0.0, 0.0, 0.0, -1.0e9);
    if (inside) {
        ey = wef_eye(t, wef_catch());
    }
    let need = inside || near < min(len0, 6.0e4) - 0.5 || we_body_head_near(normalize(world_offset(in.uv, 0.5)), len0, t);
    let rdh = select(normalize(world_offset(in.uv, 0.5)), wef_rdr(in.uv, t, wef_catch()), inside);
    var hit = WeHit();
    hit.d = WE_MISS;
    wef_pre_bc = vec3<f32>(0.0);
    if (need) {
        hit = we_eye_hit_at(ey.xyz, rdh, select(len0, 1.0e9, inside), t, ey.w);
        if (hit.d < 1.0e8) {
            wef_pre_bc = we_body_colour(hit, rdh, frame.sun.xyz, t);
        }
    }
    wef_pre_hit = hit;
    return hit;
}
@fragment
fn fs_main(in0: StageIn) -> @location(0) vec4<f32> {
    we_begin();
    if (wef_black(now())) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    let lean = wef_lean(now());
    var in = in0;
    if (!lean) {
        in = wef_jolt(in0);
    }
    let hit = wef_body(in, -1.0);
    if (lean && !wef_sees_out(hit)) {
        return wef_lean_view(in, hit);
    }
    wef_full = true;
    wef_cam_sh = -1.0;
    return worldeater(in, 0u, vec4<f32>(0.0, 0.0, 0.0, 1.0), 1.0e9).c;
}
@group(0) @binding(6) var half_picture: texture_2d<f32>;
@group(0) @binding(7) var half_extra: texture_2d<f32>;
struct WeHalf {
    @location(0) c: vec4<f32>,
    @location(1) e: vec4<f32>,
}
@fragment
fn fs_half(in: StageIn) -> WeHalf {
    we_begin();
    let t = now();
    if (wef_black(t)) {
        return WeHalf(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0e4, 3.0, 0.0, 1.0));
    }
    if (wef_inside(t)) {
        var inh = in;
        inh.uv = (floor(in.position.xy) * 2.0 + 1.0) * frame.resolution.zw;
        let hit = wef_body(inh, -1.0);
        return WeHalf(vec4<f32>(max(wef_lean_col(inh, hit), vec3<f32>(0.0)), 0.0), vec4<f32>(1.0e4, 3.0, 0.0, 1.0));
    }
    let o = worldeater(in, 1u, vec4<f32>(0.0, 0.0, 0.0, 1.0), 1.0e9);
    return WeHalf(o.c, o.e);
}
fn we_up(pos: vec2<f32>, len: f32) -> WeOut {
    let hs = vec2<i32>(textureDimensions(half_picture));
    let h = floor(pos) * 0.5 - 0.25;
    let i0 = vec2<i32>(floor(h));
    let f = h - floor(h);
    let lp = min(len, 6.0e4);
    var acc = vec4<f32>(0.0);
    var sw = 0.0;
    var near_dz = 1.0e9;
    var near_c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    var pn = 0.0;
    var ds = 0.0;
    var dw = 0.0;
    var empty = true;
    for (var k = 0; k < 4; k = k + 1) {
        let q = clamp(i0 + vec2<i32>(k & 1, k >> 1u), vec2<i32>(0), hs - vec2<i32>(1));
        let c = textureLoad(half_picture, q, 0);
        let e = textureLoad(half_extra, q, 0);
        empty = empty && c.a > 0.999 && e.z < 0.5 && e.w > 0.999 && e.y < 1.5;
    }
    if (empty) {
        return WeOut(vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(1.0e9, 0.0, 1.0, 0.0));
    }
    var bd = 1.0e9;
    var accb = vec4<f32>(0.0);
    var swb = 0.0;
    var cvb = 0.0;
    var cvt = 0.0;
    for (var k = 0; k < 16; k = k + 1) {
        let o = vec2<i32>((k & 3) - 1, (k >> 2u) - 1);
        let q = clamp(i0 + o, vec2<i32>(0), hs - vec2<i32>(1));
        let c = textureLoad(half_picture, q, 0);
        let e = textureLoad(half_extra, q, 0);
        let dd = abs(vec2<f32>(o) - f);
        let bw = max(1.0 - dd.x * 0.5, 0.0) * max(1.0 - dd.y * 0.5, 0.0);
        let inner = dd.x < 1.0 && dd.y < 1.0;
        if (inner) {
            pn = max(pn, e.z);
        }
        ds = ds + e.w * bw;
        dw = dw + bw;
        let dz = abs(e.x - lp) / max(lp, 1.0);
        let w = bw * exp(-dz * 24.0);
        let bil = select(0.0, (1.0 - dd.x) * (1.0 - dd.y), inner);
        cvt = cvt + bil;
        if (e.y > 1.5) {
            if (!(e.y < 2.5 && e.x > lp * 1.02 + 0.5)) {
                accb = accb + c * bw;
                swb = swb + bw;
                cvb = cvb + bil;
            }
            if (inner && e.y < 2.5) {
                bd = min(bd, e.x);
            }
            continue;
        }
        acc = acc + c * w;
        sw = sw + w;
        if (dz < near_dz) {
            near_dz = dz;
            near_c = c;
        }
    }
    let cov = cvb / max(cvt, 1.0e-4);
    let land = select(near_c, acc / max(sw, 1.0e-6), sw >= 1.0e-3);
    let body = accb / max(swb, 1.0e-6);
    let ex = vec4<f32>(bd, pn, ds / max(dw, 1.0e-4), 0.0);
    if (swb < 1.0e-4) {
        return WeOut(land, ex);
    }
    if (sw < 1.0e-3 && cov > 0.0) {
        return WeOut(body, ex);
    }
    return WeOut(mix(land, body, cov), ex);
}
@fragment
fn fs_join(in0: StageIn) -> @location(0) vec4<f32> {
    we_begin();
    let t = now();
    if (wef_black(t)) {
        return vec4<f32>(0.0, 0.0, 0.0, 1.0);
    }
    var in = in0;
    if (!wef_lean(t)) {
        in = wef_jolt(in0);
    }
    let d = depth_at(in.uv);
    let sky = is_sky(d);
    let len0 = select(1.0e9, length(world_offset(in.uv, d)), !sky);
    let u = we_up(in.position.xy, len0);
    var col = srgb_to_linear(textureSampleLevel(scene_color, linear_sampler, in.uv, 0.0).rgb) * u.e.z;
    let tend = min(len0, u.e.x);
    var pc = vec4<f32>(1.0e9, 0.0, 0.0, 0.0);
    let lt = wef_light();
    if (u.e.y > 0.5 && !wef_inside(t)) {
        pc = wef_pieces(normalize(world_offset(in.uv, 0.5)), tend, t, lt, false);
    }
    col = col * u.c.a + u.c.rgb;
    if (pc.x < tend) {
        col = mix(col, pc.yzw, 0.35 + 0.65 * u.c.a);
    }
    if (t > WE_BREACH && lt.L.y > 0.03) {
        var cs = textureLoad(half_extra, vec2<i32>(0), 0).y;
        cs = cs - 2.0 * step(1.5, cs);
        col = col * mix(0.8 + 0.2 * f32(sky), 1.0, saturate(cs));
    }
    col = wef_lens(col, t, lt);
    let e0 = we_w(WE_EYE_T);
    if (e0 > 0.0 && t >= e0 && t < e0 + WEF_SHUT_D) {
        col = col * (1.0 - smoothstep(0.06, WEF_SHUT_D, t - e0));
    }
    return vec4<f32>(linear_to_srgb(max(col, vec3<f32>(0.0))), 1.0);
}
