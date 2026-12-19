//! Engine-owned frame data and load-time render dispatch slots.
use crate::render_geometry::{EntitySpan, Vertex};
pub use crate::render_views::{
    WorldView, WorldViewDrawn, WorldViewRefusal, WorldViewRefusalReason, WorldViews,
};
use glam::{DVec3, Mat4};
use std::sync::{
    Arc, Mutex, OnceLock,
    atomic::{AtomicBool, Ordering},
};

#[derive(Clone, Copy)]
pub struct CapturedFrame {
    pub yaw: f32,
    pub pitch: f32,
    pub fov_degrees: f32,
    pub bob: Mat4,
    pub spin: Mat4,
    pub depth_far: f32,
    pub distance: f32,
    pub sun_angle: f32,
    pub sky_color: [f32; 3],
    pub fog_color: [f32; 3],
    pub partial_tick: f32,
    pub title: bool,
    pub started_secs: f32,
}

#[derive(Clone)]
pub struct ModPostRequest {
    pub source: Arc<str>,
    pub version: u64,
    pub params: [f32; 16],
    pub data: Option<(Arc<[u32]>, u64)>,
    pub atlas: bool,
    pub history: bool,
}

#[derive(Clone)]
pub struct WorldWarpRequest {
    pub source: Arc<str>,
    pub version: u64,
    pub params: [f32; 16],
    pub data: Arc<[f32]>,
    pub anchor: [f64; 3],
    pub copies: u32,
    pub radius: f32,
}

#[derive(Default)]
struct ModRenderState {
    captured_frame: Option<CapturedFrame>,
    mod_post: Option<ModPostRequest>,
    last_post_query: Option<(u64, bool, bool)>,
    last_post_settled: bool,
    day_time: i64,
    world_warp: Option<WorldWarpRequest>,
    prebuild_warps: Vec<(Arc<str>, u64)>,
    ready_warps: Vec<u64>,
    hand_tint: Option<[f32; 3]>,
    view_offset: Option<[f64; 3]>,
    hold_world: bool,
    hold_within: Vec<(f64, f64, f64)>,
}

static MOD_RENDER: OnceLock<Mutex<ModRenderState>> = OnceLock::new();
static WORLD_HELD: AtomicBool = AtomicBool::new(false);

fn mod_render() -> &'static Mutex<ModRenderState> {
    MOD_RENDER.get_or_init(|| Mutex::new(ModRenderState::default()))
}

pub fn set_captured_frame(frame: CapturedFrame) {
    if let Ok(mut s) = mod_render().lock() {
        s.captured_frame = Some(frame);
    }
}

pub fn captured_frame() -> Option<CapturedFrame> {
    mod_render().lock().ok().and_then(|s| s.captured_frame)
}

pub fn set_world_warp(warp: Option<WorldWarpRequest>) {
    if let Ok(mut s) = mod_render().lock() {
        s.world_warp = warp;
    }
}

pub fn world_warp() -> Option<WorldWarpRequest> {
    mod_render().lock().ok().and_then(|s| s.world_warp.clone())
}

pub fn prebuild_world_warp(source: Arc<str>, version: u64) {
    if let Ok(mut s) = mod_render().lock()
        && !s.ready_warps.contains(&version)
        && !s.prebuild_warps.iter().any(|(_, v)| *v == version)
    {
        s.prebuild_warps.push((source, version));
    }
}

pub fn take_prebuild_warps() -> Vec<(Arc<str>, u64)> {
    mod_render()
        .lock()
        .ok()
        .map(|mut s| std::mem::take(&mut s.prebuild_warps))
        .unwrap_or_default()
}

pub fn record_ready_warp(version: u64) {
    if let Ok(mut s) = mod_render().lock()
        && !s.ready_warps.contains(&version)
    {
        s.ready_warps.push(version);
        if s.ready_warps.len() > 32 {
            s.ready_warps.remove(0);
        }
    }
}

pub fn clear_ready_warps() {
    if let Ok(mut s) = mod_render().lock() {
        s.ready_warps.clear();
    }
}

pub fn is_warp_ready(version: u64) -> bool {
    version == 0
        || mod_render()
            .lock()
            .ok()
            .is_some_and(|s| s.ready_warps.contains(&version))
}

pub fn set_hand_tint(tint: Option<[f32; 3]>) {
    if let Ok(mut s) = mod_render().lock() {
        s.hand_tint = tint;
    }
}

pub fn hand_tint() -> Option<[f32; 3]> {
    mod_render().lock().ok().and_then(|s| s.hand_tint)
}

pub fn set_view_offset(offset: Option<[f64; 3]>) {
    if let Ok(mut s) = mod_render().lock() {
        s.view_offset = offset;
    }
}

pub fn view_offset() -> Option<[f64; 3]> {
    mod_render().lock().ok().and_then(|s| s.view_offset)
}

pub fn set_hold_world(on: bool, within: Vec<(f64, f64, f64)>) {
    if let Ok(mut s) = mod_render().lock() {
        s.hold_world = on;
        if on {
            s.hold_within = within;
        } else {
            s.hold_within.clear();
        }
    }
}

pub fn set_hold_world_within(within: Vec<(f64, f64, f64)>) {
    if let Ok(mut s) = mod_render().lock()
        && s.hold_world
    {
        s.hold_within = within;
    }
}

pub fn hold_world_state() -> (bool, Vec<(f64, f64, f64)>) {
    mod_render()
        .lock()
        .ok()
        .map(|s| (s.hold_world, s.hold_within.clone()))
        .unwrap_or((false, Vec::new()))
}

pub fn set_world_held(held: bool) {
    WORLD_HELD.store(held, Ordering::Relaxed);
}

pub fn world_held() -> bool {
    WORLD_HELD.load(Ordering::Relaxed)
}

pub fn set_mod_post(post: Option<ModPostRequest>) {
    if let Ok(mut s) = mod_render().lock() {
        if let Some(mp) = &post {
            let q = (mp.version, mp.atlas, mp.history);
            if s.last_post_query != Some(q) {
                s.last_post_query = Some(q);
                s.last_post_settled = false;
            }
        }
        s.mod_post = post;
    }
}

pub fn mod_post() -> Option<ModPostRequest> {
    mod_render().lock().ok().and_then(|s| s.mod_post.clone())
}

pub fn set_mod_post_query(query: Option<(u64, bool, bool)>) {
    if let Ok(mut s) = mod_render().lock()
        && s.last_post_query != query
    {
        s.last_post_query = query;
        s.last_post_settled = false;
    }
}

pub fn last_post_query() -> Option<(u64, bool, bool)> {
    mod_render().lock().ok().and_then(|s| s.last_post_query)
}

pub fn set_last_post_settled(settled: bool) {
    if let Ok(mut s) = mod_render().lock() {
        s.last_post_settled = settled;
    }
}

pub fn is_post_settled() -> bool {
    mod_render()
        .lock()
        .ok()
        .is_some_and(|s| s.last_post_settled)
}

pub fn set_mod_day_time(day_time: i64) {
    if let Ok(mut s) = mod_render().lock() {
        s.day_time = day_time;
    }
}

pub fn mod_day_time() -> i64 {
    mod_render().lock().ok().map_or(0, |s| s.day_time)
}

pub fn clear_mod_render_state() {
    if let Ok(mut s) = mod_render().lock() {
        s.mod_post = None;
        s.world_warp = None;
        s.hand_tint = None;
        s.view_offset = None;
        s.hold_world = false;
        s.hold_within.clear();
    }
    WORLD_HELD.store(false, Ordering::Relaxed);
}
pub struct WorldDrawn<'a> {
    pub device: &'a wgpu::Device,
    pub queue: &'a wgpu::Queue,
    pub encoder: &'a mut wgpu::CommandEncoder,
    pub color: &'a wgpu::Texture,
    pub color_view: &'a wgpu::TextureView,
    pub color_format: wgpu::TextureFormat,
    pub size: [u32; 2],
    pub depth: &'a wgpu::TextureView,
    pub depth_size: [u32; 2],
    pub view_proj: Mat4,
    pub jittered: Mat4,
    pub camera: DVec3,
    pub entities: &'a [Vertex],
    pub spans: &'a [EntitySpan],
    pub motion: &'a [(u32, u64)],
    pub atlas: Option<&'a wgpu::Texture>,
    pub quad_indices: &'a wgpu::Buffer,
    pub block_sprites: BlockSpriteArrays<'a>,
}
pub struct BlockSpriteArrays<'a> {
    pub views: &'a [wgpu::TextureView],
    pub split: u32,
    pub size: u32,
    pub nearest: &'a wgpu::Sampler,
    pub filtered: &'a wgpu::Sampler,
}
pub struct HandDrawn<'a> {
    pub device: &'a wgpu::Device,
    pub queue: &'a wgpu::Queue,
    pub encoder: &'a mut wgpu::CommandEncoder,
    pub color: &'a wgpu::Texture,
    pub color_view: &'a wgpu::TextureView,
    pub color_format: wgpu::TextureFormat,
    pub size: [u32; 2],
    pub hand: &'a [Vertex],
    pub view_proj: Mat4,
    pub camera: DVec3,
    pub atlas: Option<&'a wgpu::Texture>,
    pub quad_indices: &'a wgpu::Buffer,
}
#[derive(Default)]
pub struct RenderNeeds {
    pub entity_spans: bool,
    pub world_depth: bool,
}
/// Installed once by the rendering provider before startup. Dispatch never allocates.
pub struct Slots {
    pub world_views: fn(&mut WorldViews),
    pub world_views_hooked: fn() -> bool,
    pub world_view_drawn: for<'a> fn(&mut WorldViewDrawn<'a>),
    pub world_drawn: for<'a> fn(&mut WorldDrawn<'a>),
    pub hand_drawn: for<'a> fn(&mut HandDrawn<'a>),
    pub render_needs: fn(&mut RenderNeeds),
    pub world_drawn_hooked: fn() -> bool,
}
static SLOTS: OnceLock<Slots> = OnceLock::new();
static MOD_WORLD_DRAWN: OnceLock<for<'a> fn(&mut WorldDrawn<'a>)> = OnceLock::new();
static MOD_WORLD_DRAWN_ACTIVE: AtomicBool = AtomicBool::new(false);
static MOD_WORLD_DEPTH: AtomicBool = AtomicBool::new(false);

pub fn install(slots: Slots) {
    let _ = SLOTS.set(slots);
}
pub fn install_mod_world_drawn(cb: for<'a> fn(&mut WorldDrawn<'a>)) {
    let _ = MOD_WORLD_DRAWN.set(cb);
}
pub fn set_mod_world_drawn_active(active: bool) {
    MOD_WORLD_DRAWN_ACTIVE.store(active, Ordering::Relaxed);
}
pub fn set_mod_world_depth(needed: bool) {
    MOD_WORLD_DEPTH.store(needed, Ordering::Relaxed);
}
pub fn world_drawn(world: &mut WorldDrawn<'_>) {
    if let Some(s) = SLOTS.get() {
        (s.world_drawn)(world);
    }
    if MOD_WORLD_DRAWN_ACTIVE.load(Ordering::Relaxed)
        && let Some(cb) = MOD_WORLD_DRAWN.get()
    {
        cb(world);
    }
}
pub fn hand_drawn(hand: &mut HandDrawn<'_>) {
    if let Some(s) = SLOTS.get() {
        (s.hand_drawn)(hand);
    }
}
pub fn needs() -> RenderNeeds {
    let mut n = RenderNeeds::default();
    if let Some(s) = SLOTS.get() {
        (s.render_needs)(&mut n);
    }
    if MOD_WORLD_DEPTH.load(Ordering::Relaxed) {
        n.world_depth = true;
    }
    n
}
pub fn world_drawn_hooked() -> bool {
    SLOTS.get().is_some_and(|s| (s.world_drawn_hooked)())
        || MOD_WORLD_DRAWN_ACTIVE.load(Ordering::Relaxed)
}

/// Gather the provider's requested views, each taken or refused as it is pushed.
pub fn world_views(views: &mut WorldViews) {
    if let Some(s) = SLOTS.get() {
        (s.world_views)(views);
    }
}
pub fn world_views_hooked() -> bool {
    SLOTS.get().is_some_and(|s| (s.world_views_hooked)())
}
pub fn world_view_drawn(view: &mut WorldViewDrawn<'_>) {
    if let Some(s) = SLOTS.get() {
        (s.world_view_drawn)(view);
    }
}
