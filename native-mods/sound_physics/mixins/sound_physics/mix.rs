// Each output buffer: mixed through Sound Physics while it is on, else as Horizon mixes it.
fn sound_physics_mix(
    mixer: &mut crate::audio::Mixer,
    data: &mut [f32],
    channels: usize,
    rate: u32,
    extra: Option<&dyn crate::audio::StreamSource>,
) -> std::ops::ControlFlow<()> {
    if crate::audio::sound_physics::enabled() {
        crate::audio::sound_physics::mix(mixer, data, channels, rate, extra);
        return std::ops::ControlFlow::Break(());
    }
    std::ops::ControlFlow::Continue(())
}
