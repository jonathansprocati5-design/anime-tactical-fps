shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;
global uniform vec4 gi_bounce_color : source_color;

// Requisito 5 (Deslocamento / Displacement Mapping real no Vertex Shader + normais recalculadas)
uniform vec4 base_color : source_color = vec4(0.68, 0.73, 0.82, 1.0);
uniform vec4 crevice_color : source_color = vec4(0.32, 0.36, 0.48, 1.0);
uniform float displacement_scale : hint_range(0.0, 0.35) = 0.11;
uniform float relief_frequency : hint_range(0.5, 10.0) = 2.6;
uniform vec4 shadow_tint : source_color = vec4(0.40, 0.42, 0.60, 1.0);

varying float v_height;

float panel_height(vec2 p) {
	vec2 q = p * relief_frequency;
	vec2 cell = abs(fract(q) - 0.5);
	float groove = smoothstep(0.42, 0.49, max(cell.x, cell.y));
	float rib = sin(q.x * 6.28318) * 0.15 + cos(q.y * 6.28318) * 0.15;
	float h = (1.0 - groove * 0.75) + rib * 0.35;
	return clamp(h, 0.0, 1.0);
}

void vertex() {
	vec2 sample_uv = UV * 2.0;
	float h = panel_height(sample_uv);
	float eps = 0.02;
	float hx = panel_height(sample_uv + vec2(eps, 0.0));
	float hy = panel_height(sample_uv + vec2(0.0, eps));

	VERTEX += NORMAL * ((h - 0.5) * displacement_scale);

	// Recalcula normal aproximada no espaço local para casar o cel-shading com o relevo deslocado
	vec3 t = normalize(TANGENT);
	vec3 b = normalize(BINORMAL);
	vec3 displaced_n = normalize(NORMAL + t * ((h - hx) * displacement_scale * 16.0) + b * ((h - hy) * displacement_scale * 16.0));
	NORMAL = displaced_n;
	v_height = h;
}

void fragment() {
	vec3 col = mix(crevice_color.rgb, base_color.rgb, smoothstep(0.18, 0.82, v_height));
	ALBEDO = col;
	ROUGHNESS = 0.85;
}

void light() {
	float shade = dot(NORMAL, LIGHT) * ATTENUATION;
	float aa = max(fwidth(shade), 0.035);
	float band = smoothstep(0.06 - aa, 0.06 + aa, shade);
	vec3 effective_shadow = shadow_tint.rgb * map_shadow_tint.rgb + gi_bounce_color.rgb * 0.25;
	DIFFUSE_LIGHT += mix(effective_shadow, vec3(1.0), band) * (LIGHT_COLOR / PI);
}
