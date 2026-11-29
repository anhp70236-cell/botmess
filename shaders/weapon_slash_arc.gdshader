shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 slash_color : source_color = vec4(1.0, 0.84, 0.35, 0.92);
uniform float fade_t : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r = length(centered);
	float ang = atan(centered.y, centered.x);
	float arc_mask = smoothstep(-1.6, -0.8, ang) * (1.0 - smoothstep(0.8, 1.6, ang));
	float band = smoothstep(0.55, 0.78, r) * (1.0 - smoothstep(0.88, 1.0, r));
	float intensity = arc_mask * band * (1.0 - fade_t);
	ALBEDO = slash_color.rgb * 2.1;
	ALPHA = clamp(intensity * slash_color.a, 0.0, 1.0);
}
