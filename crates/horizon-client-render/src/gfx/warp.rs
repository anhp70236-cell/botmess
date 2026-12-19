//! A mod's world warp (`render.set-warp`): a WGSL function the terrain's and the entities' vertices
//! go through, wherever they are, the far terrain's tiles too, so a mod can bend the world's real
//! geometry: real blocks, light and depth, seen from every side.
use super::*;

pub struct WorldWarp<'a> {
    pub source: &'a str,
    pub version: u64,
    pub params: [f32; 16],
    pub anchor: [f64; 3],
    pub copies: u32,
    pub radius: f32,
    pub data: &'a [f32],
    pub partial_tick: f32,
}

#[derive(Clone)]
pub(super) struct Kit {
    pub layout: wgpu::PipelineLayout,
    pub pulled_layout: Option<wgpu::PipelineLayout>,
    pub entity_layout: wgpu::PipelineLayout,
    pub format: wgpu::TextureFormat,
    pub linear_light: bool,
    pub sprite_constants: [f64; 2],
}

pub(super) struct Pipelines {
    version: u64,
    pub solid: wgpu::RenderPipeline,
    pub translucent: wgpu::RenderPipeline,
    pub entity: wgpu::RenderPipeline,
}

pub(super) fn uniform(w: &WorldWarp<'_>, camera: DVec3) -> [[f32; 4]; 6] {
    let mut u = [[0.0; 4]; 6];
    for (to, from) in u.iter_mut().zip(w.params.chunks(4)) {
        to.copy_from_slice(from);
    }
    let at = camera.to_array().map(|c| c as f32);
    u[4] = [at[0], at[1], at[2], w.partial_tick];
    u[5] = [
        (camera.x - f64::from(at[0])) as f32,
        (camera.y - f64::from(at[1])) as f32,
        (camera.z - f64::from(at[2])) as f32,
        1.0,
    ];
    u
}

pub(super) fn data_uniform(data: &[f32]) -> [[f32; 4]; WARP_DATA_VEC4] {
    let mut u = [[0.0; 4]; WARP_DATA_VEC4];
    for (k, &f) in data.iter().take(4 * WARP_DATA_VEC4).enumerate() {
        u[k / 4][k % 4] = f;
    }
    u
}

pub(super) const WARP_DATA_VEC4: usize = 64;

pub(super) fn near(w: &WorldWarp<'_>, camera: DVec3, visible: &[resident::Visible]) -> Vec<usize> {
    if w.copies == 0 {
        return Vec::new();
    }
    let r = f64::from(w.radius) + 12.0;
    let (ax, az) = (w.anchor[0] - camera.x, w.anchor[2] - camera.z);
    visible
        .iter()
        .enumerate()
        .filter(|(_, v)| {
            let (dx, dz) = (
                f64::from(v.origin[0]) + 8.0 - ax,
                f64::from(v.origin[2]) + 8.0 - az,
            );
            dx * dx + dz * dz <= r * r
        })
        .map(|(i, _)| i)
        .collect()
}

pub(super) fn with_warp(shader: &str, source: &str) -> Option<String> {
    const FROM: &str = "fn world_warp(pos: vec3<f32>, copy: u32)";
    const TO: &str = "// [end world warp]";
    let a = shader.find(FROM)?;
    let b = shader[a..].find(TO)? + a;
    Some(format!("{}{source}\n{}", &shader[..a], &shader[b..]))
}

const DEFAULT: &str = "fn world_fragment(f: Fragment) -> Painted {
    if f.cut > 0.0 || (f.light.x < 0.5 && f.light.y < 0.5) { return Painted(vec4(0.0, 0.0, 0.0, -1.0), 1.0); }
    return Painted(sprite(f.uv, f.layer) * f.color, 1.0);
}
";
const OUT_FIELDS: &str = "home: vec3<f32>,
    at: vec3<f32>,
    warp_light: vec2<f32>,
    cut: f32,
    copy: u32,
";
const VARYINGS: &str = "@location(5) home: vec3<f32>,
    @location(6) at: vec3<f32>,
    @location(7) warp_light: vec2<f32>,
    @location(8) cut: f32,
    @location(9) @interpolate(flat) copy: u32,
";
const TO_WIRE: &str = "w.home = o.home;
    w.at = o.at;
    w.warp_light = o.warp_light;
    w.cut = o.cut;
    w.copy = o.copy;
";
const FROM_WIRE: &str = "o.home = w.home;
    o.at = w.at;
    o.warp_light = w.warp_light;
    o.cut = w.cut;
    o.copy = w.copy;
";
const VERTEX: &str = "out.home = position + origin;
    out.at = pos;
    out.warp_light = vec2(f32(light.x), f32(light.y)) / 16.0;
    out.cut = select(0.0, 1.0, warped.tint.r < 0.0);
    out.copy = copy;
";

fn fill(shader: &str, name: &str, with: &str) -> Option<String> {
    let (from, to) = (format!("// [{name}]"), format!("// [end {name}]"));
    let a = shader.find(&from)?;
    let b = shader[a..].find(&to)? + a;
    Some(format!("{}{with}{}", &shader[..a], &shader[b + to.len()..]))
}

pub(super) fn warped_terrain(source: &str) -> Option<String> {
    let shader = with_warp(&super::terrain_shader(), source)?;
    let shader = fill(&shader, "warp out", OUT_FIELDS)?;
    let shader = fill(&shader, "warp varyings", VARYINGS)?;
    let shader = fill(&shader, "warp to wire", TO_WIRE)?;
    let shader = fill(&shader, "warp from wire", FROM_WIRE)?;
    let shader = fill(&shader, "warp vertex", VERTEX)?;
    let fragment = if source.contains("fn world_fragment") {
        ""
    } else {
        DEFAULT
    };
    Some(format!(
        "{shader}\n{}\n{fragment}",
        include_str!("warp_fragment.wgsl")
    ))
}

pub(super) fn for_entities(source: &str) -> &str {
    source.split("// [fragments]").next().unwrap_or(source)
}

fn validate(source: &str) -> std::result::Result<(), String> {
    let module = naga::front::wgsl::parse_str(source).map_err(|e| e.emit_to_string(source))?;
    naga::valid::Validator::new(
        naga::valid::ValidationFlags::all(),
        naga::valid::Capabilities::all(),
    )
    .validate(&module)
    .map_err(|e| e.emit_to_string(source))?;
    Ok(())
}

const KEPT: usize = 4;
const BUILDS: usize = 2;

type Built = std::result::Result<Pipelines, String>;

#[derive(Default)]
pub(super) struct Builds {
    kept: Vec<Pipelines>,
    under_way: Vec<(u64, std::sync::mpsc::Receiver<Built>)>,
    refused: Vec<u64>,
}

impl Builds {
    fn keep(&mut self, p: Pipelines) {
        self.kept.retain(|k| k.version != p.version);
        self.kept.push(p);
        if self.kept.len() > KEPT {
            self.kept.remove(0);
        }
    }

    pub fn clear(&mut self) {
        self.kept.clear();
        self.under_way.clear();
        self.refused.clear();
    }

    fn tend(&mut self, wait: Option<u64>) {
        use std::sync::mpsc::TryRecvError;
        let stopped = || Err("its build stopped".to_string());
        let mut i = 0;
        while i < self.under_way.len() {
            let (version, done) = &self.under_way[i];
            let got = if wait == Some(*version) {
                Some(done.recv().unwrap_or_else(|_| stopped()))
            } else {
                match done.try_recv() {
                    Ok(built) => Some(built),
                    Err(TryRecvError::Empty) => None,
                    Err(TryRecvError::Disconnected) => Some(stopped()),
                }
            };
            let Some(built) = got else {
                i += 1;
                continue;
            };
            let version = self.under_way.swap_remove(i).0;
            crate::render_slots::record_ready_warp(version);
            match built {
                Ok(p) => self.keep(p),
                Err(e) => {
                    log::warn!("Horizon: a mod's world warp did not compile: {e}");
                    self.refused.push(version);
                    if self.refused.len() > 16 {
                        self.refused.remove(0);
                    }
                }
            }
        }
    }
}

impl Renderer {
    fn sync_warp_format(&mut self) {
        let format = self.output.frame.format;
        let linear = self.output.frame.linear_light;
        if self.warp_kit.format != format || self.warp_kit.linear_light != linear {
            self.warp_kit.format = format;
            self.warp_kit.linear_light = linear;
            self.warp = None;
            self.warp_builds.clear();
            crate::render_slots::clear_ready_warps();
        }
    }

    pub(super) fn tend_warps(&mut self) {
        self.sync_warp_format();
        for (source, version) in crate::render_slots::take_prebuild_warps() {
            self.start_warp_build(version, &source);
        }
        self.warp_builds.tend(None);
    }

    pub fn mod_warp_ready(&self, version: u64) -> bool {
        self.warp.as_ref().is_some_and(|p| p.version == version)
            || self.warp_builds.kept.iter().any(|p| p.version == version)
            || self.warp_builds.refused.contains(&version)
    }

    fn start_warp_build(&mut self, version: u64, source: &str) -> bool {
        if self.mod_warp_ready(version) {
            crate::render_slots::record_ready_warp(version);
            return true;
        }
        let builds = &mut self.warp_builds;
        if builds.under_way.iter().any(|(v, _)| *v == version) || builds.under_way.len() >= BUILDS {
            return false;
        }
        let (device, kit, source) = (
            self.device.clone(),
            self.warp_kit.clone(),
            source.to_string(),
        );
        let (send, done) = std::sync::mpsc::channel();
        // Keep stack generous for naga WGSL -> MSL lowering on iOS / Apple Silicon.
        let thread = std::thread::Builder::new()
            .name("mod world warp".into())
            .stack_size(16 << 20)
            .spawn(move || {
                horizon_threads::behind_server();
                let _ = send.send(build(&device, &kit, version, &source));
            });
        match thread {
            Ok(_) => {
                builds.under_way.push((version, done));
                true
            }
            Err(e) => {
                log::warn!("Horizon: a mod's world warp was not built: {e}");
                false
            }
        }
    }

    pub(super) fn prepare_warp(&mut self, w: &WorldWarp<'_>) -> bool {
        self.sync_warp_format();
        for (source, version) in crate::render_slots::take_prebuild_warps() {
            self.start_warp_build(version, &source);
        }
        let wait = cfg!(target_os = "macos");
        for _ in 0..2 {
            self.warp_builds.tend(wait.then_some(w.version));
            if self.warp.as_ref().is_some_and(|p| p.version == w.version) {
                crate::render_slots::record_ready_warp(w.version);
                return true;
            }
            let builds = &mut self.warp_builds;
            if let Some(i) = builds.kept.iter().position(|p| p.version == w.version) {
                let p = builds.kept.remove(i);
                if let Some(was) = self.warp.replace(p) {
                    builds.keep(was);
                }
                crate::render_slots::record_ready_warp(w.version);
                return true;
            }
            if builds.refused.contains(&w.version) {
                crate::render_slots::record_ready_warp(w.version);
                return false;
            }
            self.start_warp_build(w.version, w.source);
            if !wait {
                return false;
            }
        }
        false
    }
}

fn scoped<T>(device: &wgpu::Device, f: impl FnOnce() -> T) -> std::result::Result<T, String> {
    let validation = device.push_error_scope(wgpu::ErrorFilter::Validation);
    let internal = device.push_error_scope(wgpu::ErrorFilter::Internal);
    let memory = device.push_error_scope(wgpu::ErrorFilter::OutOfMemory);
    let out = f();
    if let Some(err) = pollster::block_on(memory.pop())
        .or_else(|| pollster::block_on(internal.pop()))
        .or_else(|| pollster::block_on(validation.pop()))
    {
        return Err(err.to_string());
    }
    Ok(out)
}

fn build(device: &wgpu::Device, kit: &Kit, version: u64, source: &str) -> Built {
    let started = std::time::Instant::now();
    let terrain = warped_terrain(source).ok_or("no warp marker in the terrain's shader")?;
    let entity = with_warp(&super::entity_shader(), for_entities(source))
        .ok_or("no warp marker in the entities' shader")?;
    validate(&terrain)?;
    validate(&entity)?;
    let pipelines = scoped(device, || pipelines(device, kit, version, terrain, entity))?;
    log::info!(
        "Horizon: a mod's world warp built in {} ms",
        started.elapsed().as_millis()
    );
    Ok(pipelines)
}

fn pipelines(
    device: &wgpu::Device,
    kit: &Kit,
    version: u64,
    terrain: String,
    entity: String,
) -> Pipelines {
    let module = |label, source: String| {
        device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some(label),
            source: wgpu::ShaderSource::Wgsl(source.into()),
        })
    };
    let terrain = module("Warped terrain", terrain);
    let entity = module("Warped entities", entity);
    let instance_attributes = wgpu::vertex_attr_array![5=>Float32x4];
    let instance_layout = Some(wgpu::VertexBufferLayout {
        array_stride: 16,
        step_mode: wgpu::VertexStepMode::Instance,
        attributes: &instance_attributes,
    });
    let full_buffers = [
        Some(wgpu::VertexBufferLayout {
            array_stride: std::mem::size_of::<TerrainVertex>() as u64,
            step_mode: wgpu::VertexStepMode::Vertex,
            attributes: &TERRAIN_ATTRIBUTES,
        }),
        instance_layout.clone(),
    ];
    let pulled_buffers = [None, instance_layout];
    let frame_consts = linear_blend::frame_constants(kit.format, kit.linear_light);
    let mut constants = vec![
        ("SPRITE_ARRAYS", kit.sprite_constants[0]),
        ("SPRITE_SPLIT", kit.sprite_constants[1]),
    ];
    constants.extend_from_slice(&frame_consts);
    let depth = wgpu::DepthStencilState {
        format: wgpu::TextureFormat::Depth32Float,
        depth_write_enabled: Some(true),
        depth_compare: Some(wgpu::CompareFunction::GreaterEqual),
        stencil: Default::default(),
        bias: Default::default(),
    };
    let alpha_blend = wgpu::BlendState::ALPHA_BLENDING;
    let terrain_pipeline = |label,
                            layout: &wgpu::PipelineLayout,
                            vertex_entry: &str,
                            buffers: &[Option<wgpu::VertexBufferLayout<'_>>],
                            fragment,
                            blend| {
        device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some(label),
            layout: Some(layout),
            vertex: wgpu::VertexState {
                module: &terrain,
                entry_point: Some(vertex_entry),
                compilation_options: Default::default(),
                buffers,
            },
            primitive: wgpu::PrimitiveState::default(),
            depth_stencil: Some(depth.clone()),
            multisample: Default::default(),
            fragment: Some(wgpu::FragmentState {
                module: &terrain,
                entry_point: Some(fragment),
                compilation_options: wgpu::PipelineCompilationOptions {
                    constants: &constants,
                    ..Default::default()
                },
                targets: &[Some(wgpu::ColorTargetState {
                    format: kit.format,
                    blend,
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            multiview_mask: None,
            cache: None,
        })
    };
    let solid = match &kit.pulled_layout {
        Some(pulled) => terrain_pipeline(
            "Warped terrain solid",
            pulled,
            "vs_section",
            &pulled_buffers,
            "fs_warp_solid",
            None,
        ),
        None => terrain_pipeline(
            "Warped terrain solid",
            &kit.layout,
            "vs_terrain",
            &full_buffers,
            "fs_warp_solid",
            None,
        ),
    };
    let translucent = terrain_pipeline(
        "Warped terrain translucent",
        &kit.layout,
        "vs_terrain",
        &full_buffers,
        "fs_warp_translucent",
        Some(alpha_blend),
    );
    let entity_bias = wgpu::DepthBiasState {
        constant: 128,
        slope_scale: 0.0,
        clamp: 0.0,
    };
    let entity = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("Warped entities"),
        layout: Some(&kit.entity_layout),
        vertex: wgpu::VertexState {
            module: &entity,
            entry_point: Some("vs_entity"),
            compilation_options: Default::default(),
            buffers: &[Some(wgpu::VertexBufferLayout {
                array_stride: std::mem::size_of::<Vertex>() as u64,
                step_mode: wgpu::VertexStepMode::Vertex,
                attributes: &ENTITY_ATTRIBUTES,
            })],
        },
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: Some(wgpu::DepthStencilState {
            format: wgpu::TextureFormat::Depth32Float,
            depth_write_enabled: Some(true),
            depth_compare: Some(wgpu::CompareFunction::GreaterEqual),
            stencil: Default::default(),
            bias: entity_bias,
        }),
        multisample: Default::default(),
        fragment: Some(wgpu::FragmentState {
            module: &entity,
            entry_point: Some("fs_entity"),
            compilation_options: wgpu::PipelineCompilationOptions {
                constants: &frame_consts,
                ..Default::default()
            },
            targets: &[Some(wgpu::ColorTargetState {
                format: kit.format,
                blend: Some(alpha_blend),
                write_mask: wgpu::ColorWrites::ALL,
            })],
        }),
        multiview_mask: None,
        cache: None,
    });
    Pipelines {
        version,
        solid,
        translucent,
        entity,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const WARP: &str = "fn world_warp(pos: vec3<f32>, copy: u32) -> Warped { return Warped(pos, vec3<f32>(1.0)); }\n";

    #[test]
    fn a_warp_without_fragments_keeps_the_default() {
        let terrain = warped_terrain(WARP).expect("the markers");
        validate(&terrain).expect("valid");
        assert!(terrain.contains(DEFAULT));
    }

    #[test]
    fn a_warps_own_fragments_take_the_place_of_the_default_and_stay_out_of_the_entities() {
        let source = format!(
            "{WARP}// [fragments]\nfn world_fragment(f: Fragment) -> Painted {{
                if f.copy > 0u || !f.front {{ return Painted(vec4(0.0, 0.0, 0.0, -1.0), 1.0); }}
                return Painted(sprite(f.uv * 2.0, f.layer) * f.color, length(f.home - f.at) * f.light.x);
            }}\n"
        );
        let terrain = warped_terrain(&source).expect("the markers");
        validate(&terrain).expect("valid");
        assert!(!terrain.contains(DEFAULT));
        let entity =
            with_warp(&super::super::entity_shader(), for_entities(&source)).expect("the markers");
        validate(&entity).expect("valid");
        assert!(!entity.contains("world_fragment"));
    }

    #[test]
    fn the_warps_data_fills_its_vec4_in_order_and_zeros_the_rest() {
        let u = data_uniform(&[1.0, 2.0, 3.0, 4.0, 5.0]);
        assert_eq!(u[0], [1.0, 2.0, 3.0, 4.0]);
        assert_eq!(u[1], [5.0, 0.0, 0.0, 0.0]);
        assert!(u[2..].iter().all(|v| *v == [0.0; 4]));
        let long: Vec<f32> = (0..300).map(|i| i as f32).collect();
        let u = data_uniform(&long);
        assert_eq!(
            u[63],
            [252.0, 253.0, 254.0, 255.0],
            "what is past 256 is left out"
        );
        assert_eq!(data_uniform(&[]), [[0.0; 4]; WARP_DATA_VEC4]);
    }

    #[test]
    fn a_warp_can_read_its_data() {
        let source = "fn world_warp(pos: vec3<f32>, copy: u32) -> Warped { return Warped(pos + globals.warp_data[63].xyz, vec3<f32>(1.0)); }\n";
        let terrain = warped_terrain(source).expect("the markers");
        validate(&terrain).expect("valid");
        let entity =
            with_warp(&super::super::entity_shader(), for_entities(source)).expect("the markers");
        validate(&entity).expect("valid");
    }

    #[test]
    fn the_shader_without_a_warp_has_none_of_the_warps_fragments() {
        let terrain = super::super::terrain_shader();
        validate(&terrain).expect("valid");
        assert!(!terrain.contains("home:") && !terrain.contains("world_fragment"));
    }
}
