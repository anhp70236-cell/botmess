// Sound Physics in the mixer (inside `audio`, beside the private mixer it plays through):
// each world sound heard through what stands between it and the listener, and the
// space around the listener ringing with it.
//
// The game (game/sound_physics_glue.rs) looks at the world once a frame: for every
// positional sound the mixer last played it walks the straight path from the listener
// through the blocks between them, and it casts rays around the listener to measure the
// room. It hands the mixer a target per sound (how loud the direct path is, how low the
// low-pass, how much goes to the reverb) and the reverb's size. Here, per output buffer,
// each mono world sound glides to its target, is low-passed by two one-pole stages and
// turned down, and sends to a small stereo reverb (four comb filters and two all-passes
// a side) that is added to the output. Music, records, the interface and the sounds of
// mods' voices are left as they were.
//
// Distant echo: the game also finds the far walls, cliffs and hillsides around the
// listener and how long sound takes to reach them and come back. Every world sound is sent
// to a delay line read at those times (four taps, each panned to where its wall is, the
// farthest fed back a little), so a shout in a valley or a step in a ravine comes back
// from the rock a moment later.
//
// Inspired by Sound Physics Remastered (henkelmax, sonicether): written anew for this
// mixer, no code is shared.
use super::*;
use std::sync::atomic::{AtomicBool, Ordering};

/// Whether the mixer plays through Sound Physics (the game sets it once a frame).
static ENABLED: AtomicBool = AtomicBool::new(false);

/// The echo's taps.
const ECHO_TAPS: usize = 4;
/// The longest echo, in seconds (a wall about 210 blocks away).
const ECHO_MAX_SECONDS: f32 = 1.25;

/// What the game and the mixer hand each other.
struct Shared {
    /// The listener the mixer heard from last.
    listener: [f64; 3],
    /// The mono world sounds playing, by channel, where they are.
    sources: Vec<(ChannelId, [f32; 3])>,
    /// Per channel: where it was measured and its target `[gain, cutoff Hz, send]`.
    targets: Vec<(ChannelId, [f32; 3], [f32; 3])>,
    /// The reverb: `[feedback, damping, wet]`.
    reverb: [f32; 3],
    /// The echo's taps, `[delay s, x, z, gain]` (x, z: the way to its wall), and how much
    /// of the farthest comes round again.
    echo: [[f32; 4]; ECHO_TAPS],
    echo_feedback: f32,
    /// A new target was given since the mixer last read them.
    fresh: bool,
}

static SHARED: Mutex<Shared> = Mutex::new(Shared {
    listener: [0.0; 3],
    sources: Vec::new(),
    targets: Vec::new(),
    reverb: [0.8, 0.4, 0.0],
    echo: [[0.0; 4]; ECHO_TAPS],
    echo_feedback: 0.0,
    fresh: false,
});

/// Turns the mixer's Sound Physics on or off.
pub fn set_enabled(on: bool) {
    ENABLED.store(on, Ordering::Relaxed);
}

pub(super) fn enabled() -> bool {
    ENABLED.load(Ordering::Relaxed)
}

/// The listener the mixer heard from, and its mono world sounds (channel, position).
pub fn snapshot(sources: &mut Vec<(u64, [f32; 3])>) -> [f64; 3] {
    let shared = SHARED.lock().unwrap_or_else(|e| e.into_inner());
    sources.clear();
    sources.extend(shared.sources.iter().copied());
    shared.listener
}

/// The game's measure of each sound (channel, where, `[gain, cutoff Hz, send]`) and of
/// the space around the listener (`[feedback, damping, wet]`).
pub fn publish(targets: &[(u64, [f32; 3], [f32; 3])], reverb: [f32; 3]) {
    let mut shared = SHARED.lock().unwrap_or_else(|e| e.into_inner());
    shared.targets.clear();
    shared.targets.extend_from_slice(targets);
    shared.reverb = reverb;
    shared.fresh = true;
}

/// The game's distant echoes: up to four taps `[delay s, x, z, gain]`, the way to each wall
/// (x, z) from the listener, and the feedback of the farthest.
pub fn publish_echo(taps: &[[f32; 4]], feedback: f32) {
    let mut shared = SHARED.lock().unwrap_or_else(|e| e.into_inner());
    shared.echo = [[0.0; 4]; ECHO_TAPS];
    for (slot, tap) in shared.echo.iter_mut().zip(taps) {
        *slot = *tap;
    }
    shared.echo_feedback = feedback;
}

/// One world sound's path, as the mixer plays it.
pub(super) struct ChanFx {
    target: [f32; 3],
    current: [f32; 3],
    /// This buffer's gain, from its start to its end.
    gain_from: f32,
    gain_to: f32,
    /// This buffer's low-pass coefficient and reverb send.
    a: f32,
    send: f32,
    frames: f32,
    stages: [f32; 2],
}

impl ChanFx {
    fn new(target: [f32; 3]) -> Self {
        Self {
            target,
            current: target,
            gain_from: target[0],
            gain_to: target[0],
            a: 1.0,
            send: target[2],
            frames: 1.0,
            stages: [0.0; 2],
        }
    }
    /// Sample `s`, frame `n` of the buffer, of a sound at `gain`: the direct path, and its
    /// send added to the reverb's input (the first half of `reverb_in`) and to the echo's
    /// (the second half).
    #[inline]
    pub(super) fn process(&mut self, s: f32, n: usize, gain: f32, reverb_in: &mut [f32]) -> f32 {
        let k = n as f32 / self.frames;
        let direct = self.gain_from + (self.gain_to - self.gain_from) * k;
        self.stages[0] += (s - self.stages[0]) * self.a;
        self.stages[1] += (self.stages[0] - self.stages[1]) * self.a;
        if self.send > 0.0
            && let Some(r) = reverb_in.get_mut(n)
        {
            *r += (s * 0.35 + self.stages[1] * 0.65) * gain * self.send;
        }
        // The echo hears the sound as it leaves its source: only distance turns it down.
        if let Some(e) = reverb_in.get_mut(self.frames as usize + n) {
            *e += (s * 0.5 + self.stages[0] * 0.5) * gain;
        }
        self.stages[1] * direct
    }
}

struct Comb {
    buf: Vec<f32>,
    at: usize,
    store: f32,
}

impl Comb {
    fn new(len: usize) -> Self {
        Self { buf: vec![0.0; len.max(1)], at: 0, store: 0.0 }
    }
    #[inline]
    fn process(&mut self, x: f32, feedback: f32, damp: f32) -> f32 {
        let y = self.buf[self.at];
        self.store = y * (1.0 - damp) + self.store * damp;
        self.buf[self.at] = x + self.store * feedback;
        self.at += 1;
        if self.at == self.buf.len() {
            self.at = 0;
        }
        y
    }
}

struct AllPass {
    buf: Vec<f32>,
    at: usize,
}

impl AllPass {
    fn new(len: usize) -> Self {
        Self { buf: vec![0.0; len.max(1)], at: 0 }
    }
    #[inline]
    fn process(&mut self, x: f32) -> f32 {
        let b = self.buf[self.at];
        self.buf[self.at] = x + b * 0.5;
        self.at += 1;
        if self.at == self.buf.len() {
            self.at = 0;
        }
        b - x
    }
}

/// A small Freeverb-like room: mono in, stereo out.
struct Reverb {
    rate: u32,
    combs: [Vec<Comb>; 2],
    passes: [Vec<AllPass>; 2],
}

impl Reverb {
    fn new(rate: u32) -> Self {
        let scale = rate as f32 / 44_100.0;
        let len = |n: usize| ((n as f32) * scale) as usize;
        const COMBS: [usize; 4] = [1116, 1277, 1422, 1557];
        const PASSES: [usize; 2] = [556, 341];
        const SPREAD: usize = 23;
        let side = |spread: usize| {
            (
                COMBS.iter().map(|&n| Comb::new(len(n + spread))).collect::<Vec<_>>(),
                PASSES.iter().map(|&n| AllPass::new(len(n + spread))).collect::<Vec<_>>(),
            )
        };
        let (cl, pl) = side(0);
        let (cr, pr) = side(SPREAD);
        Self { rate, combs: [cl, cr], passes: [pl, pr] }
    }
    #[inline]
    fn process(&mut self, x: f32, feedback: f32, damp: f32) -> [f32; 2] {
        let mut out = [0.0; 2];
        for side in 0..2 {
            let mut y = 0.0;
            for comb in &mut self.combs[side] {
                y += comb.process(x, feedback, damp);
            }
            for pass in &mut self.passes[side] {
                y = pass.process(y);
            }
            out[side] = y;
        }
        out
    }
}

/// The distant echo: a mono delay line read at a few times, each tap panned to its wall.
struct Echo {
    rate: u32,
    buf: Vec<f32>,
    at: usize,
    /// The send's low-pass (far reflections lose their highs), and the feedback's.
    send_lp: f32,
    feedback_lp: f32,
    /// Per tap: `[delay in samples, left gain, right gain]`, gliding to the game's.
    taps: [[f32; 3]; ECHO_TAPS],
}

impl Echo {
    fn new(rate: u32) -> Self {
        let len = (ECHO_MAX_SECONDS * rate as f32) as usize + 4;
        Self {
            rate,
            buf: vec![0.0; len],
            at: 0,
            send_lp: 0.0,
            feedback_lp: 0.0,
            taps: [[rate as f32 * 0.2, 0.0, 0.0]; ECHO_TAPS],
        }
    }

    /// The line `delay` samples back, between samples.
    #[inline]
    fn read(&self, delay: f32) -> f32 {
        let len = self.buf.len();
        let delay = delay.clamp(1.0, (len - 2) as f32);
        let whole = delay as usize;
        let t = delay - whole as f32;
        let a = self.buf[(self.at + len - whole) % len];
        let b = self.buf[(self.at + len - whole - 1) % len];
        a + (b - a) * t
    }

    #[inline]
    fn process(&mut self, x: f32, feedback: f32) -> [f32; 2] {
        self.send_lp += (x - self.send_lp) * 0.32;
        let mut out = [0.0; 2];
        let mut longest = (0.0f32, 0.0f32);
        for [delay, left, right] in self.taps {
            if left == 0.0 && right == 0.0 {
                continue;
            }
            let y = self.read(delay);
            out[0] += y * left;
            out[1] += y * right;
            if delay > longest.0 {
                longest = (delay, y);
            }
        }
        self.feedback_lp += (longest.1 - self.feedback_lp) * 0.25;
        self.buf[self.at] = self.send_lp + self.feedback_lp * feedback;
        self.at += 1;
        if self.at == self.buf.len() {
            self.at = 0;
        }
        out
    }
}

/// The mixer's side: kept by the audio thread between buffers.
pub(super) struct AudioFx {
    chans: HashMap<ChannelId, ChanFx>,
    /// Where each target was measured, to start a new sound near one at once.
    known: Vec<([f32; 3], [f32; 3])>,
    reverb_in: Vec<f32>,
    reverb: Option<Reverb>,
    /// `[feedback, damping, wet]`, gliding to `reverb_target`.
    room: [f32; 3],
    room_target: [f32; 3],
    echo: Option<Echo>,
    /// The game's echo taps `[delay s, x, z, gain]` and feedback, as last given.
    echo_target: ([[f32; 4]; ECHO_TAPS], f32),
    echo_feedback: f32,
}

static AUDIO: std::sync::LazyLock<Mutex<AudioFx>> = std::sync::LazyLock::new(|| {
    Mutex::new(AudioFx {
        chans: HashMap::new(),
        known: Vec::new(),
        reverb_in: Vec::new(),
        reverb: None,
        room: [0.8, 0.4, 0.0],
        room_target: [0.8, 0.4, 0.0],
        echo: None,
        echo_target: ([[0.0; 4]; ECHO_TAPS], 0.0),
        echo_feedback: 0.0,
    })
});

impl AudioFx {
    fn split(&mut self) -> (&mut HashMap<ChannelId, ChanFx>, &mut [f32]) {
        (&mut self.chans, &mut self.reverb_in[..])
    }

    /// The start of a buffer of `frames`: the game's targets taken, the mixer's sounds
    /// handed to the game, and each sound's glide for this buffer.
    fn begin(&mut self, mixer: &Mixer, frames: usize, rate: u32) {
        // The reverb's input, then the echo's.
        self.reverb_in.clear();
        self.reverb_in.resize(frames * 2, 0.0);
        if let Ok(mut shared) = SHARED.try_lock() {
            shared.listener = mixer.listener;
            self.echo_target = (shared.echo, shared.echo_feedback);
            shared.sources.clear();
            for (id, c) in &mixer.channels {
                if c.state == State::Playing && !c.relative && matches!(c.samples, Some((_, _, 1))) {
                    shared.sources.push((*id, c.at));
                }
            }
            if shared.fresh {
                shared.fresh = false;
                self.room_target = shared.reverb;
                self.known.clear();
                for &(id, at, target) in &shared.targets {
                    self.known.push((at, target));
                    self.chans
                        .entry(id)
                        .and_modify(|c| c.target = target)
                        .or_insert_with(|| ChanFx::new(target));
                }
            }
        }
        self.chans.retain(|id, _| mixer.channels.contains_key(id));
        // A sound the game has not measured yet: as the nearest one it has, close by.
        for (id, c) in &mixer.channels {
            if c.state != State::Playing || c.relative || !matches!(c.samples, Some((_, _, 1))) {
                continue;
            }
            if self.chans.contains_key(id) {
                continue;
            }
            let near = self
                .known
                .iter()
                .map(|(at, target)| {
                    let d = [at[0] - c.at[0], at[1] - c.at[1], at[2] - c.at[2]];
                    (d[0] * d[0] + d[1] * d[1] + d[2] * d[2], *target)
                })
                .filter(|(d, _)| *d <= 9.0)
                .min_by(|a, b| a.0.total_cmp(&b.0));
            if let Some((_, target)) = near {
                self.chans.insert(*id, ChanFx::new(target));
            }
        }
        let seconds = frames as f32 / rate.max(1) as f32;
        let glide = 1.0 - (-seconds / 0.06).exp();
        for c in self.chans.values_mut() {
            c.gain_from = c.current[0];
            for (current, target) in c.current.iter_mut().zip(c.target) {
                *current += (target - *current) * glide;
            }
            c.gain_to = c.current[0];
            let cutoff = c.current[1].clamp(80.0, 20_000.0);
            c.a = 1.0 - (-std::f32::consts::TAU * cutoff / rate.max(1) as f32).exp();
            c.send = c.current[2].max(0.0);
            c.frames = frames.max(1) as f32;
        }
        let room_glide = 1.0 - (-seconds / 0.4).exp();
        for (current, target) in self.room.iter_mut().zip(self.room_target) {
            *current += (target - *current) * room_glide;
        }
        // The echo's taps glide to the game's: their times slowly (a moving listener's
        // walls come and go), their gains a little faster, each panned where its wall is.
        if self.echo.as_ref().is_none_or(|e| e.rate != rate) {
            self.echo = Some(Echo::new(rate));
        }
        if let Some(echo) = self.echo.as_mut() {
            let delay_glide = 1.0 - (-seconds / 0.5).exp();
            let gain_glide = 1.0 - (-seconds / 0.25).exp();
            let yaw = mixer.listener_yaw.to_radians();
            let right = [-yaw.cos(), -yaw.sin()];
            let (taps, feedback) = self.echo_target;
            for (tap, [delay_s, x, z, gain]) in echo.taps.iter_mut().zip(taps) {
                let delay = delay_s.clamp(0.0, ECHO_MAX_SECONDS) * rate as f32;
                let pan = (x * right[0] + z * right[1]).clamp(-1.0, 1.0);
                let angle = (pan + 1.0) * std::f32::consts::FRAC_PI_4;
                let gain = gain.clamp(0.0, 1.0);
                let (left, right_gain) = (angle.cos() * gain, angle.sin() * gain);
                if gain > 0.0 && (tap[1] == 0.0 && tap[2] == 0.0) {
                    // A tap coming in starts at its time, not gliding from the last one's.
                    tap[0] = delay;
                } else if gain > 0.0 {
                    tap[0] += (delay - tap[0]) * delay_glide;
                }
                tap[1] += (left - tap[1]) * gain_glide;
                tap[2] += (right_gain - tap[2]) * gain_glide;
                if tap[1].abs() < 1e-4 && tap[2].abs() < 1e-4 && gain == 0.0 {
                    tap[1] = 0.0;
                    tap[2] = 0.0;
                }
            }
            self.echo_feedback += (feedback - self.echo_feedback) * gain_glide;
        }
    }

    /// The end of the buffer: the reverb added to `data`.
    fn finish(&mut self, data: &mut [f32], channels: usize, rate: u32) {
        let [feedback, damp, wet] = self.room;
        if self.reverb.as_ref().is_none_or(|r| r.rate != rate) {
            self.reverb = Some(Reverb::new(rate));
        }
        let Some(reverb) = self.reverb.as_mut() else {
            return;
        };
        let feedback = feedback.clamp(0.0, 0.95);
        let damp = damp.clamp(0.0, 0.95);
        let frames = self.reverb_in.len() / 2;
        let (room_in, echo_in) = self.reverb_in.split_at(frames);
        for (frame, x) in data.chunks_mut(channels.max(1)).zip(room_in) {
            let [l, r] = reverb.process(x * 0.1, feedback, damp);
            if channels >= 2 {
                frame[0] += l * wet;
                frame[1] += r * wet;
            } else {
                frame[0] += (l + r) * 0.5 * wet;
            }
        }
        // The distant echo, after the room.
        let Some(echo) = self.echo.as_mut() else {
            return;
        };
        let echo_feedback = self.echo_feedback.clamp(0.0, 0.6);
        for (frame, x) in data.chunks_mut(channels.max(1)).zip(echo_in) {
            let [l, r] = echo.process(*x, echo_feedback);
            if channels >= 2 {
                frame[0] += l;
                frame[1] += r;
            } else {
                frame[0] += (l + r) * 0.5;
            }
        }
    }
}

pub(super) fn mix(
    mixer: &mut Mixer,
    data: &mut [f32],
    channels: usize,
    rate: u32,
    extra: Option<&dyn StreamSource>,
) {
    data.fill(0.0);
    // Sound Physics: this buffer's occlusion, filter and reverb send for each world sound.
    let mut fx = AUDIO.lock().unwrap_or_else(|e| e.into_inner());
    fx.begin(mixer, data.len() / channels.max(1), rate);
    let (chans, reverb_in) = fx.split();
    // The camera's forward and up vectors (`Camera.forwardVector`/`upVector`)
    // and OpenAL's right = forward x up.
    let basis = |yaw: f32, pitch: f32| {
        let (yaw, pitch) = (f64::from(yaw.to_radians()), f64::from(pitch.to_radians()));
        let (yaw_sin, yaw_cos) = yaw.sin_cos();
        let (pitch_sin, pitch_cos) = pitch.sin_cos();
        let forward = [-yaw_sin * pitch_cos, -pitch_sin, yaw_cos * pitch_cos];
        let up = [-yaw_sin * pitch_sin, pitch_cos, yaw_cos * pitch_sin];
        let right = [
            forward[1] * up[2] - forward[2] * up[1],
            forward[2] * up[0] - forward[0] * up[2],
            forward[0] * up[1] - forward[1] * up[0],
        ];
        (forward, up, right)
    };
    // Every camera hearing (splitscreen: the other players' too), in the mixer's own buffer.
    mixer.cameras.clear();
    mixer.cameras.extend(
        std::iter::once((
            0,
            (mixer.listener, mixer.listener_yaw, mixer.listener_pitch),
        ))
        .chain(
            mixer
                .listeners
                .iter()
                .map(|(&owner, &camera)| (owner, camera)),
        )
        .map(|(owner, (at, yaw, pitch))| {
            (
                at,
                basis(yaw, pitch),
                mixer.worlds.get(&owner).copied().unwrap_or_default(),
            )
        }),
    );
    let shared = mixer.cameras.len() > 1;
    let dot = |a: [f64; 3], b: [f64; 3]| (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) as f32;
    // Gains and pans per source for this buffer.
    let mut voices = std::mem::take(&mut mixer.voices);
    voices.clear();
    for (id, c) in &mut mixer.channels {
        let Some((_, source_rate, source_channels)) = &c.samples else {
            continue;
        };
        // OpenAL plays a multi-channel buffer direct: no panning and no distance attenuation
        // (`CalcVoiceParams`' non-spatialized path, vanilla's HRTF-off stereo context). Vanilla's
        // music and records are stereo. A mono buffer is the positional one.
        let direct = *source_channels > 1;
        if c.state != State::Playing {
            continue;
        }

        let at = [f64::from(c.at[0]), f64::from(c.at[1]), f64::from(c.at[2])];
        let away = |listener: [f64; 3]| {
            [
                at[0] - listener[0],
                at[1] - listener[1],
                at[2] - listener[2],
            ]
        };
        let length_sq = |d: [f64; 3]| d[0] * d[0] + d[1] * d[1] + d[2] * d[2];
        let camera = if !shared {
            let cam = &mixer.cameras[0];
            if c.relative || cam.2 == c.world {
                Some((cam.0, cam.1))
            } else {
                None
            }
        } else {
            mixer
                .cameras
                .iter()
                .filter(|camera| c.relative || camera.2 == c.world)
                .min_by(|a, b| length_sq(away(a.0)).total_cmp(&length_sq(away(b.0))))
                .map(|camera| (camera.0, camera.1))
        };
        let (listener, (forward, up, right)) = camera.unwrap_or(([0.0; 3], basis(0.0, 0.0)));
        let d = if c.relative { at } else { away(listener) };
        let d_sqr = length_sq(d);

        let (gain, [left, right]) = if camera.is_none() {
            (0.0, [0.0, 0.0])
        } else if direct {
            let gain = c.gain.clamp(0.0, 1.0);
            (gain, [gain, gain])
        } else {
            let mut zero = false;
            if let Some(max) = c.linear {
                let max_d = max as f64;
                if max <= 0.0 || (!c.relative && d_sqr >= max_d * max_d) {
                    zero = true;
                }
            }
            if zero {
                (0.0, [0.0, 0.0])
            } else {
                let distance = d_sqr.sqrt() as f32;
                let gain = c.gain.clamp(0.0, 1.0) * distance_gain(c.linear, distance);
                let [mut left, mut right] = if c.relative {
                    stereo_gains_with_length(d[0] as f32, d[1] as f32, -d[2] as f32, distance)
                } else {
                    stereo_gains_with_length(dot(d, right), dot(d, up), dot(d, forward), distance)
                };
                if shared {
                    let middle = (left + right) * 0.5;
                    left = middle + (left - middle) * 0.5;
                    right = middle + (right - middle) * 0.5;
                }
                (gain, [left * gain, right * gain])
            }
        };
        let step = f64::from(*source_rate) / f64::from(rate) * f64::from(c.pitch.max(0.0));
        voices.push((*id, [left, right, gain], step));
    }
    // A mod's muffle: the sounds it doesn't exempt mix into a bus of their own first.
    let muffling = mixer.muffle.active();
    let mut bus = std::mem::take(&mut mixer.muffle.bus);
    if muffling {
        bus.clear();
        bus.resize(data.len(), 0.0);
    }
    for (id, [left, right, gain], step) in voices.iter().copied() {
        let Some(c) = mixer.channels.get_mut(&id) else {
            continue;
        };
        let Some((samples, _, source_channels)) = c.samples.clone() else {
            continue;
        };
        let source_channels = source_channels as usize;
        let frames = samples.len() / source_channels;
        let inaudible = if channels >= 2 {
            left == 0.0 && right == 0.0
        } else {
            gain == 0.0
        };
        if inaudible {
            let buffer_frames = data.len() / channels;
            // As the loop below: a sound of one frame or none stops, looping or not.
            if !c.looping || frames <= 1 {
                // `frames` may be 0: no `frames - 1` in usize. A step of 0 never
                // reaches the end, as in the loop below.
                let needed = frames as f64 - 1.0 - c.position;
                if needed <= 0.0 {
                    c.state = State::Stopped;
                } else if step > 0.0 {
                    let steps_to_stop = needed / step;
                    if (buffer_frames as f64) >= steps_to_stop {
                        c.state = State::Stopped;
                    } else {
                        c.position += step * (buffer_frames as f64);
                    }
                }
            } else {
                for _ in 0..buffer_frames {
                    let i = c.position as usize;
                    if i + 1 >= frames {
                        c.position = 0.0;
                    }
                    c.position += step;
                }
            }
            continue;
        }

        let out: &mut [f32] = if muffling && !c.unmuffled {
            &mut bus
        } else {
            &mut *data
        };
        // Sound Physics: a mono world sound's own path to the listener.
        let mut voice_fx = if source_channels == 1 && !c.relative {
            chans.get_mut(&id)
        } else {
            None
        };
        for (n, frame) in out.chunks_mut(channels).enumerate() {
            let mut i = c.position as usize;
            if i + 1 >= frames {
                if c.looping && frames > 1 {
                    c.position = 0.0;
                    i = 0;
                } else {
                    c.state = State::Stopped;
                    break;
                }
            }
            let t = (c.position - i as f64) as f32;
            if source_channels > 1 {
                let l = samples[i * 2] + (samples[(i + 1) * 2] - samples[i * 2]) * t;
                let r = samples[i * 2 + 1] + (samples[(i + 1) * 2 + 1] - samples[i * 2 + 1]) * t;
                if channels >= 2 {
                    frame[0] += l * left;
                    frame[1] += r * right;
                } else {
                    frame[0] += (l + r) * 0.5 * gain;
                }
            } else {
                let s = samples[i] + (samples[i + 1] - samples[i]) * t;
                let s = match voice_fx.as_deref_mut() {
                    Some(v) => v.process(s, n, gain, reverb_in),
                    None => s,
                };
                if channels >= 2 {
                    frame[0] += s * left;
                    frame[1] += s * right;
                } else {
                    // A mono output has no panning: the source's own gain.
                    frame[0] += s * gain;
                }
            }
            c.position += step;
        }
    }
    mixer.voices = voices;
    if muffling {
        mixer.muffle.apply(&bus, data, channels, rate);
    } else {
        // Off: the next muffle starts from silence, not from the last one's filter.
        mixer.muffle.current = [0.0; 2];
        mixer.muffle.stages = [[0.0; 2]; 2];
    }
    mixer.muffle.bus = bus;
    // Sound Physics: the reverb of the space around the listener, fed by every send.
    fx.finish(data, channels, rate);
    drop(fx);
    // A mod's audio (`push_voice`): every source at once, each playing its own chunks in order;
    // a chunk that ends mid-buffer hands the rest of the buffer to the next one.
    if !mixer.mod_audio.is_empty() {
        let (forward, up, right) = basis(mixer.listener_yaw, mixer.listener_pitch);
        let listener = mixer.listener;
        let frames = data.len() / channels.max(1);
        for source in &mut mixer.mod_audio {
            let ModAudioSource { chunks, played, .. } = source;
            let mut f = 0;
            while f < frames {
                let Some(chunk) = chunks.front() else {
                    break;
                };
                let len = chunk.samples.len();
                let [left, right_gain, gain] = match chunk.at {
                    Some(at) => {
                        let d = [
                            at[0] - listener[0],
                            at[1] - listener[1],
                            at[2] - listener[2],
                        ];
                        let gain = distance_gain(Some(MOD_AUDIO_RANGE), dot(d, d).sqrt());
                        let [l, r] = stereo_gains(dot(d, right), dot(d, up), dot(d, forward));
                        [l * gain, r * gain, gain]
                    }
                    None => [1.0; 3],
                };
                let step = f64::from(chunk.rate) / f64::from(rate);
                while f < frames && (*played as usize) < len {
                    let i = *played as usize;
                    let t = (*played - i as f64) as f32;
                    let next = chunk
                        .samples
                        .get(i + 1)
                        .copied()
                        .unwrap_or(chunk.samples[i]);
                    let s = chunk.samples[i] * (1.0 - t) + next * t;
                    let frame = &mut data[f * channels..(f + 1) * channels];
                    if channels >= 2 {
                        frame[0] += s * left;
                        frame[1] += s * right_gain;
                    } else {
                        frame[0] += s * gain;
                    }
                    *played += step;
                    f += 1;
                }
                if *played as usize >= len {
                    // The next chunk starts where this one's last step left off.
                    *played -= len as f64;
                    chunks.pop_front();
                }
            }
        }
        mixer.mod_audio.retain(|s| !s.chunks.is_empty());
    }
    // Voice chat's voices, with the game's sounds and under the same limiter.
    if let Some(extra) = extra {
        extra.render(data, channels, rate);
    }
    // Limit the whole buffer together, preserving waveform and stereo balance
    // instead of flattening each overloaded sample; release over 200 ms
    // (OpenAL Soft's output limiter, `ALC_OUTPUT_LIMITER_SOFT`, releases
    // over 0.2 s).
    let peak = data.iter().fold(1.0f32, |peak, s| peak.max(s.abs()));
    mixer.limiter_peak = mixer.limiter_peak.max(peak);
    let release = (-1.0 / (0.2 * rate as f32)).exp();
    for frame in data.chunks_mut(channels) {
        let gain = mixer.limiter_peak.recip();
        for s in frame {
            *s *= gain;
        }
        mixer.limiter_peak = (mixer.limiter_peak * release).max(peak);
    }
}
