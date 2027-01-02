shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Requisito 17 (Distorção de Calor / Heat Haze)
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float distortion_strength : hint_range(0.0, 0.05) = 0.012;
uniform float rise_speed : hint_range(0.2, 6.0) = 2.1;
uniform float noise_scale : hint_range(1.0, 20.0) = 7.5;
uniform float intensity : hint_range(0.0, 1.5) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float radial = clamp(1.0 - dot(centered, centered), 0.0, 1.0);
	float vertical_fade = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.65, UV.y);
	float mask = radial * vertical_fade * intensity;

	vec2 uv_a = UV * noise_scale + vec2(0.0, TIME * rise_speed);
	vec2 uv_b = UV * (noise_scale * 1.7) + vec2(TIME * 0.45, TIME * rise_speed * 1.35);
	float nx = vnoise(uv_a) - 0.5;
	float ny = vnoise(uv_b) - 0.5;

	vec2 offset = vec2(nx, ny) * distortion_strength * mask;
	vec3 refracted = texture(screen_tex, clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998))).rgb;
	ALBEDO = refracted + vec3(0.04, 0.02, 0.0) * mask;
	ALPHA = clamp(mask * 0.92, 0.0, 1.0);
}
