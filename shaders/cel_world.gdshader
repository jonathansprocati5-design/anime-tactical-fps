shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;

uniform vec4 base_color : source_color = vec4(0.76, 0.80, 0.88, 1.0);
uniform vec4 grid_color : source_color = vec4(0.56, 0.62, 0.74, 1.0);
uniform float grid_scale : hint_range(0.1, 4.0) = 1.0;
uniform float grid_line_width : hint_range(0.005, 0.12) = 0.03;
uniform vec4 shadow_tint : source_color = vec4(0.42, 0.44, 0.62, 1.0);
uniform float shadow_threshold : hint_range(-1.0, 1.0) = 0.08;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float grid_factor_2d(vec2 p, float line_w) {
	vec2 cell = abs(fract(p - 0.5) - 0.5) / max(fwidth(p), vec2(0.0005));
	float line = min(cell.x, cell.y);
	return 1.0 - clamp(line - line_w * 12.0, 0.0, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 blend = abs(v_world_normal);
	float major_x = grid_factor_2d(v_world_pos.yz * grid_scale, grid_line_width);
	float major_y = grid_factor_2d(v_world_pos.xz * grid_scale, grid_line_width);
	float major_z = grid_factor_2d(v_world_pos.xy * grid_scale, grid_line_width);

	float g = 0.0;
	if (blend.y >= blend.x && blend.y >= blend.z) {
		g = major_y;
	} else if (blend.x >= blend.z) {
		g = major_x;
	} else {
		g = major_z;
	}

	// Subtle secondary 0.5m grid for greybox distance reading
	float sub_x = grid_factor_2d(v_world_pos.yz * grid_scale * 2.0, grid_line_width * 0.4);
	float sub_y = grid_factor_2d(v_world_pos.xz * grid_scale * 2.0, grid_line_width * 0.4);
	float sub_z = grid_factor_2d(v_world_pos.xy * grid_scale * 2.0, grid_line_width * 0.4);
	float sub_g = (blend.y >= blend.x && blend.y >= blend.z) ? sub_y : ((blend.x >= blend.z) ? sub_x : sub_z);

	vec3 col = mix(base_color.rgb, grid_color.rgb, clamp(g * 0.85 + sub_g * 0.22, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float shade = dot(NORMAL, LIGHT) * ATTENUATION;
	float aa = max(fwidth(shade), 0.03);
	float band = smoothstep(shadow_threshold - aa, shadow_threshold + aa, shade);

	vec3 effective_shadow = shadow_tint.rgb * map_shadow_tint.rgb;
	vec3 diffuse_factor = mix(effective_shadow, vec3(1.0), band);
	DIFFUSE_LIGHT += diffuse_factor * (LIGHT_COLOR / PI);
}
