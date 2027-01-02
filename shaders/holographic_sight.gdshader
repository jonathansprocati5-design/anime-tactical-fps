shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

// Requisito 12 (Mira Holográfica / Collimated Parallax Holographic Sight)
uniform vec4 reticle_color : source_color = vec4(0.18, 0.96, 1.0, 1.0);
uniform float reticle_brightness : hint_range(0.5, 5.0) = 2.6;
uniform float parallax_scale : hint_range(0.0, 1.5) = 0.55;
uniform float ring_radius : hint_range(0.05, 0.45) = 0.24;
uniform float ring_thickness : hint_range(0.005, 0.05) = 0.022;

varying vec3 v_local_pos;
varying vec3 v_local_cam;

void vertex() {
	v_local_pos = VERTEX;
	v_local_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	// Calcula vetor de visão no espaço local da lente para projetar a retícula no infinito óptico
	vec3 view_dir_local = normalize(v_local_pos - v_local_cam);
	float z_denom = max(abs(view_dir_local.z), 0.15);
	vec2 parallax_offset = (view_dir_local.xy / z_denom) * parallax_scale;

	vec2 p = (UV - 0.5) * 2.0 - parallax_offset;
	float r = length(p);

	// Ponto central + anel holográfico + 4 marcas táticas cardeais
	float dot_mask = 1.0 - smoothstep(0.032, 0.052, r);
	float ring_mask = 1.0 - smoothstep(ring_thickness, ring_thickness + 0.015, abs(r - ring_radius));
	float tick_x = (1.0 - smoothstep(0.014, 0.024, abs(p.y))) * step(ring_radius - 0.06, abs(p.x)) * step(abs(p.x), ring_radius + 0.10);
	float tick_y = (1.0 - smoothstep(0.014, 0.024, abs(p.x))) * step(ring_radius - 0.06, abs(p.y)) * step(abs(p.y), ring_radius + 0.10);

	// Recorta suavemente dentro das bordas da janela de vidro
	vec2 edge = abs(UV - 0.5) * 2.0;
	float window_mask = (1.0 - smoothstep(0.86, 0.98, edge.x)) * (1.0 - smoothstep(0.86, 0.98, edge.y));

	float reticle = clamp(dot_mask + ring_mask * 0.85 + max(tick_x, tick_y) * 0.9, 0.0, 1.0) * window_mask;
	float glass_tint = 0.07 * window_mask;

	ALBEDO = reticle_color.rgb * (reticle * reticle_brightness + glass_tint);
	ALPHA = clamp(reticle + glass_tint, 0.0, 1.0);
}
