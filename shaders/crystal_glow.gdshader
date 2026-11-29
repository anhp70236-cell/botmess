shader_type spatial;

uniform vec4 crystal_albedo : source_color = vec4(0.18, 0.65, 1.0, 1.0);
uniform vec4 crystal_emission : source_color = vec4(0.22, 0.82, 1.0, 1.0);
uniform float pulse_speed = 2.1;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float pulse = 0.78 + 0.22 * sin(TIME * pulse_speed + VERTEX.y * 2.0);
	ALBEDO = crystal_albedo.rgb;
	ROUGHNESS = 0.16;
	METALLIC = 0.25;
	EMISSION = crystal_emission.rgb * (1.35 + fresnel * 2.2) * pulse;
}
