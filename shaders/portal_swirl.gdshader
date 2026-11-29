shader_type spatial;
render_mode unshaded, cull_disabled, blend_add;

uniform vec4 portal_color_inner : source_color = vec4(0.25, 0.88, 1.0, 0.95);
uniform vec4 portal_color_outer : source_color = vec4(0.58, 0.22, 1.0, 0.92);
uniform float swirl_speed = 2.8;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r = length(centered);
	float ang = atan(centered.y, centered.x);
	float spiral = sin(ang * 5.0 - r * 10.0 + TIME * swirl_speed) * 0.5 + 0.5;
	float core = smoothstep(0.98, 0.15, r);
	float rim = smoothstep(0.68, 0.92, r) * (1.0 - smoothstep(0.92, 1.02, r));
	vec3 col = mix(portal_color_outer.rgb, portal_color_inner.rgb, spiral * core + rim);
	ALBEDO = col * (1.4 + rim * 1.8);
	ALPHA = clamp((core * 0.78 + rim * 1.1) * (1.0 - smoothstep(0.95, 1.0, r)), 0.0, 1.0);
}
