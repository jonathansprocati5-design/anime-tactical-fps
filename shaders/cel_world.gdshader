shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;
global uniform vec4 gi_bounce_color : source_color;

// Requisito 4 (Projeção Triplanar) + Requisito 11 (Desgaste de Borda)
uniform vec4 base_color : source_color = vec4(0.76, 0.80, 0.88, 1.0);
uniform vec4 grid_color : source_color = vec4(0.56, 0.62, 0.74, 1.0);
uniform float grid_scale : hint_range(0.1, 4.0) = 1.0;
uniform float grid_line_width : hint_range(0.005, 0.12) = 0.03;
uniform float triplanar_sharpness : hint_range(1.0, 16.0) = 6.0;
uniform float surface_grain_strength : hint_range(0.0, 0.5) = 0.12;
uniform vec4 edge_wear_color : source_color = vec4(0.92, 0.94, 0.98, 1.0);
uniform float edge_wear_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec4 shadow_tint : source_color = vec4(0.42, 0.44, 0.62, 1.0);
uniform float shadow_threshold : hint_range(-1.0, 1.0) = 0.08;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_bevel_mask;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = value_noise(p) * 0.65;
	v += value_noise(p * 2.13 + vec2(7.1, 3.4)) * 0.35;
	return v;
}

float grid_factor_2d(vec2 p, float line_w) {
	vec2 cell = abs(fract(p - 0.5) - 0.5) / max(fwidth(p), vec2(0.0005));
	float line = min(cell.x, cell.y);
	return 1.0 - clamp(line - line_w * 12.0, 0.0, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// BeveledMeshBuilder grava máscara de chanfro em COLOR.r (0 em faces planas, 1 em chanfros)
	v_bevel_mask = COLOR.r;
}

void fragment() {
	// Projeção Triplanar real com pesos suavizados por potência
	vec3 blend = pow(abs(v_world_normal), vec3(triplanar_sharpness));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);

	vec2 uv_x = v_world_pos.yz * grid_scale;
	vec2 uv_y = v_world_pos.xz * grid_scale;
	vec2 uv_z = v_world_pos.xy * grid_scale;

	float g_major = grid_factor_2d(uv_x, grid_line_width) * blend.x
		+ grid_factor_2d(uv_y, grid_line_width) * blend.y
		+ grid_factor_2d(uv_z, grid_line_width) * blend.z;

	float g_sub = grid_factor_2d(uv_x * 2.0, grid_line_width * 0.4) * blend.x
		+ grid_factor_2d(uv_y * 2.0, grid_line_width * 0.4) * blend.y
		+ grid_factor_2d(uv_z * 2.0, grid_line_width * 0.4) * blend.z;

	// Detalhe de superfície triplanar sem costuras UV
	float grain = fbm2(uv_x * 3.5) * blend.x + fbm2(uv_y * 3.5) * blend.y + fbm2(uv_z * 3.5) * blend.z;
	float scratch = fbm2(uv_x * 11.0) * blend.x + fbm2(uv_y * 11.0) * blend.y + fbm2(uv_z * 11.0) * blend.z;

	vec3 col = mix(base_color.rgb, grid_color.rgb, clamp(g_major * 0.80 + g_sub * 0.20, 0.0, 1.0));
	col *= mix(1.0 - surface_grain_strength, 1.0 + surface_grain_strength * 0.6, grain);

	// Desgaste de borda (Edge Wear): combina curvatura em screen-space + máscara de chanfro + ruído de riscos
	float normal_curv = clamp(length(fwidth(v_world_normal)) * 4.5, 0.0, 1.0);
	float edge_mask = clamp(max(normal_curv, v_bevel_mask * 0.85) * smoothstep(0.32, 0.78, scratch), 0.0, 1.0);
	col = mix(col, edge_wear_color.rgb, edge_mask * edge_wear_strength);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.35, edge_mask * edge_wear_strength);
	METALLIC = edge_mask * edge_wear_strength * 0.35;
}

void light() {
	float shade = dot(NORMAL, LIGHT) * ATTENUATION;
	float aa = max(fwidth(shade), 0.03);
	float band = smoothstep(shadow_threshold - aa, shadow_threshold + aa, shade);

	vec3 effective_shadow = shadow_tint.rgb * map_shadow_tint.rgb + gi_bounce_color.rgb * 0.28;
	vec3 diffuse_factor = mix(effective_shadow, vec3(1.0), band);
	DIFFUSE_LIGHT += diffuse_factor * (LIGHT_COLOR / PI);
}
