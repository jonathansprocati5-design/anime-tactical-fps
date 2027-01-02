shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;
global uniform vec4 gi_bounce_color : source_color;

// Cel-Shading Anime + Requisito 10 (Anisotropia) + Requisito 11 (Desgaste de Borda)
uniform vec4 albedo_color : source_color = vec4(0.85, 0.88, 0.95, 1.0);
uniform bool use_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 shadow_tint : source_color = vec4(0.32, 0.29, 0.48, 1.0);
uniform vec4 terminator_tint : source_color = vec4(0.92, 0.38, 0.28, 1.0);
uniform float shadow_threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float shadow_softness : hint_range(0.001, 0.2) = 0.025;
uniform vec4 rim_color : source_color = vec4(0.88, 0.95, 1.0, 1.0);
uniform float rim_power : hint_range(1.0, 12.0) = 4.0;
uniform float rim_threshold : hint_range(0.0, 1.0) = 0.55;
uniform float spec_strength : hint_range(0.0, 2.0) = 0.35;
uniform float spec_gloss : hint_range(4.0, 128.0) = 32.0;
uniform float anisotropy : hint_range(-1.0, 1.0) = 0.55;
uniform float anisotropy_strength : hint_range(0.0, 2.0) = 0.45;
uniform vec4 edge_wear_color : source_color = vec4(0.90, 0.94, 0.99, 1.0);
uniform float edge_wear_strength : hint_range(0.0, 1.0) = 0.35;
uniform float emission_strength : hint_range(0.0, 5.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_normal;
varying vec3 v_local_pos;
varying float v_bevel_mask;
varying vec3 v_view_tangent;
varying vec3 v_view_binormal;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_local_pos = VERTEX;
	v_bevel_mask = COLOR.r;
	v_view_tangent = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
	v_view_binormal = normalize(mat3(MODELVIEW_MATRIX) * BINORMAL);
}

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_albedo_tex) {
		base *= texture(albedo_tex, UV).rgb;
	}

	// Desgaste de borda (edge wear) por derivada de normal + chanfro + micro-riscos
	float curv = clamp(length(fwidth(v_world_normal)) * 3.8, 0.0, 1.0);
	float scratch = hash31(floor(v_local_pos * 28.0));
	float wear = clamp(max(curv, v_bevel_mask * 0.8) * mix(0.55, 1.0, scratch), 0.0, 1.0) * edge_wear_strength;
	base = mix(base, edge_wear_color.rgb, wear);

	ALBEDO = mix(base, vec3(1.0), clamp(hit_flash, 0.0, 1.0));
	ROUGHNESS = mix(1.0, 0.35, wear);
	EMISSION = emission_color.rgb * emission_strength + vec3(hit_flash * 0.9);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shade = ndotl * ATTENUATION;

	float aa = max(fwidth(shade), shadow_softness);
	float light_band = smoothstep(shadow_threshold - aa, shadow_threshold + aa, shade);

	float term_band = smoothstep(shadow_threshold - 0.09, shadow_threshold, shade) * (1.0 - light_band);

	vec3 effective_shadow = shadow_tint.rgb * map_shadow_tint.rgb + gi_bounce_color.rgb * 0.25;
	vec3 diffuse_factor = mix(effective_shadow, vec3(1.0), light_band);
	diffuse_factor += terminator_tint.rgb * term_band * 0.28;
	DIFFUSE_LIGHT += diffuse_factor * (LIGHT_COLOR / PI);

	vec3 half_vec = normalize(VIEW + LIGHT);
	float spec = pow(max(dot(NORMAL, half_vec), 0.0), spec_gloss);
	float spec_band = step(0.62, spec) * light_band * spec_strength;

	// Reflexo especular anisotrópico (Kajiya-Kay ao longo da tangente/binormal para metal escovado e lâminas)
	vec3 aniso_axis = normalize(mix(v_view_tangent, v_view_binormal, step(0.0, -anisotropy)));
	float tdoth = dot(aniso_axis, half_vec);
	float sin_th = sqrt(max(0.0, 1.0 - tdoth * tdoth));
	float aniso_power = mix(12.0, 96.0, abs(anisotropy));
	float aniso_lobe = pow(sin_th, aniso_power) * smoothstep(-0.1, 0.25, ndotl);
	float aniso_band = smoothstep(0.45, 0.65, aniso_lobe) * light_band * anisotropy_strength;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_band = smoothstep(rim_threshold - 0.05, rim_threshold + 0.05, fresnel) * max(light_band, 0.22);

	SPECULAR_LIGHT += (vec3(spec_band + aniso_band) + rim_color.rgb * rim_band * 0.55) * LIGHT_COLOR;
}
