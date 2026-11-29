shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 ring_color : source_color = vec4(0.2, 0.82, 1.0, 0.9);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float dist = length(uv);
	float outer_r = mix(0.22, 0.98, progress);
	float thickness = mix(0.20, 0.05, progress);
	float ring = smoothstep(outer_r - thickness, outer_r - thickness * 0.4, dist) *
		(1.0 - smoothstep(outer_r, outer_r + 0.04, dist));
	float spokes = 0.72 + 0.28 * sin(atan(uv.y, uv.x) * 8.0 + TIME * 10.0);
	ALBEDO = ring_color.rgb * 1.8 * spokes;
	ALPHA = clamp(ring * (1.0 - progress * 0.85) * ring_color.a, 0.0, 1.0);
}
