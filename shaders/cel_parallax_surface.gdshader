shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;
global uniform vec4 gi_bounce_color : source_color;

// Requisito 18 (Paralaxe / Steep Parallax Occlusion Mapping)
uniform vec4 top_color : source_color = vec4(0.32, 0.38, 0.48, 1.0);
uniform vec4 cavity_color : source_color = vec4(0.09, 0.12, 0.18, 1.0);
uniform vec4 accent_glow_color : source_color = vec4(0.16, 0.86, 1.0, 1.0);
uniform float tile_scale : hint_range(1.0, 16.0) = 5.0;
uniform float parallax_depth : hint_range(0.01, 0.25) = 0.085;
uniform int parallax_layers : hint_range(4, 16) = 8;

float grate_height(vec2 uv) {
	vec2 f = fract(uv * tile_scale);
	// Grades táticas metálicas com cavidade profunda ao centro e trilhos cruzados
	float border_x = smoothstep(0.11, 0.15, f.x) * (1.0 - smoothstep(0.85, 0.89, f.x));
	float border_y = smoothstep(0.11, 0.15, f.y) * (1.0 - smoothstep(0.85, 0.89, f.y));
	float recess = border_x * border_y;
	float inner_bar = step(0.46, f.x) * step(f.x, 0.54);
	float depth_val = recess * (1.0 - inner_bar * 0.55);
	return depth_val; // 0 = topo da grade, 1 = fundo da cavidade
}

void fragment() {
	// Direção da câmera no espaço tangente para Steep POM
	vec3 view_ts = normalize(vec3(
		dot(VIEW, TANGENT),
		dot(VIEW, BINORMAL),
		max(dot(VIEW, NORMAL), 0.15)
	));

	float num_layers = float(parallax_layers);
	float layer_depth = 1.0 / num_layers;
	float current_layer = 0.0;
	vec2 delta_uv = (view_ts.xy / view_ts.z) * parallax_depth / num_layers;

	vec2 curr_uv = UV;
	float curr_depth = grate_height(curr_uv);

	for (int i = 0; i < 16; i++) {
		if (i >= parallax_layers || current_layer >= curr_depth) {
			break;
		}
		curr_uv -= delta_uv;
		curr_depth = grate_height(curr_uv);
		current_layer += layer_depth;
	}

	// Refinamento linear entre última e penúltima camada (POM)
	vec2 prev_uv = curr_uv + delta_uv;
	float after_d = curr_depth - current_layer;
	float before_d = grate_height(prev_uv) - (current_layer - layer_depth);
	float weight = clamp(after_d / max(after_d - before_d, 0.0001), 0.0, 1.0);
	vec2 final_uv = mix(curr_uv, prev_uv, weight);
	float final_depth = grate_height(final_uv);

	// Normal perturbada para as paredes internas da cavidade
	float eps = 0.008;
	float dx = grate_height(final_uv + vec2(eps, 0.0)) - grate_height(final_uv - vec2(eps, 0.0));
	float dy = grate_height(final_uv + vec2(0.0, eps)) - grate_height(final_uv - vec2(0.0, eps));
	NORMAL = normalize(NORMAL + TANGENT * (dx * 1.8) + BINORMAL * (dy * 1.8));

	vec3 col = mix(top_color.rgb, cavity_color.rgb, smoothstep(0.1, 0.85, final_depth));
	// Sutil linha luminosa no fundo da grade para destacar o deslocamento de paralaxe
	vec2 f_final = fract(final_uv * tile_scale);
	float under_strip = smoothstep(0.82, 0.96, final_depth) * smoothstep(0.35, 0.5, 1.0 - abs(f_final.y - 0.5) * 2.0);
	ALBEDO = col;
	EMISSION = accent_glow_color.rgb * under_strip * 0.45;
	ROUGHNESS = mix(0.42, 0.92, final_depth);
}

void light() {
	float shade = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(0.02, 0.10, shade);
	vec3 shadow_col = vec3(0.38, 0.40, 0.58) * map_shadow_tint.rgb + gi_bounce_color.rgb * 0.25;
	DIFFUSE_LIGHT += mix(shadow_col, vec3(1.0), band) * (LIGHT_COLOR / PI);
}
