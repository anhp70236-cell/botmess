shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.10, 0.52, 0.68, 0.84);
uniform vec4 deep_color : source_color = vec4(0.03, 0.18, 0.34, 0.94);
uniform float wave_speed = 1.35;

void fragment() {
	vec2 uv1 = UV * 8.0 + vec2(TIME * 0.08 * wave_speed, TIME * 0.05 * wave_speed);
	vec2 uv2 = UV * 13.0 - vec2(TIME * 0.06 * wave_speed, TIME * 0.09 * wave_speed);
	float ripple = sin(uv1.x * 6.28 + sin(uv2.y * 6.28)) * 0.5 + 0.5;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, ripple * 0.55 + fresnel * 0.45);
	ALBEDO = col;
	ROUGHNESS = 0.08;
	METALLIC = 0.18;
	EMISSION = shallow_color.rgb * fresnel * 0.35;
	ALPHA = mix(shallow_color.a, deep_color.a, 1.0 - fresnel);
}
