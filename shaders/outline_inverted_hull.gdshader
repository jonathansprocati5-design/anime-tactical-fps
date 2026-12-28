shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.06, 0.05, 0.10, 1.0);
uniform float outline_width_px : hint_range(0.5, 5.0) = 1.8;
uniform float max_distance_fade : hint_range(10.0, 80.0) = 45.0;
uniform bool use_vertex_color_normals = false;

void vertex() {
	vec3 raw_normal = use_vertex_color_normals ? (COLOR.rgb * 2.0 - 1.0) : NORMAL;
	float n_len = length(raw_normal);
	vec3 smooth_normal = n_len > 0.0001 ? (raw_normal / n_len) : vec3(0.0, 1.0, 0.0);
	float weight = use_vertex_color_normals ? COLOR.a : 1.0;

	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 clip_normal = mat3(PROJECTION_MATRIX) * (mat3(MODELVIEW_MATRIX) * smooth_normal);

	float xy_len = length(clip_normal.xy);
	vec2 dir_xy = xy_len > 0.0001 ? (clip_normal.xy / xy_len) : vec2(0.0);
	float dist_factor = 1.0 - smoothstep(18.0, max_distance_fade, clip_pos.w);
	vec2 offset = dir_xy * (outline_width_px * dist_factor * weight) / max(VIEWPORT_SIZE, vec2(1.0)) * clip_pos.w * 2.0;

	clip_pos.xy += offset;
	POSITION = clip_pos;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
