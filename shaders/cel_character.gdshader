shader_type spatial;
render_mode cull_back;

global uniform vec4 map_shadow_tint : source_color;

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
uniform float emission_strength : hint_range(0.0, 5.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_albedo_tex) {
		base *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = mix(base, vec3(1.0), clamp(hit_flash, 0.0, 1.0));
	ROUGHNESS = 1.0;
	EMISSION = emission_color.rgb * emission_strength + vec3(hit_flash * 0.9);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float shade = ndotl * ATTENUATION;

	float aa = max(fwidth(shade), shadow_softness);
	float light_band = smoothstep(shadow_threshold - aa, shadow_threshold + aa, shade);

	float term_band = smoothstep(shadow_threshold - 0.09, shadow_threshold, shade) * (1.0 - light_band);

	vec3 effective_shadow = shadow_tint.rgb * map_shadow_tint.rgb;
	vec3 diffuse_factor = mix(effective_shadow, vec3(1.0), light_band);
	diffuse_factor += terminator_tint.rgb * term_band * 0.28;
	DIFFUSE_LIGHT += diffuse_factor * (LIGHT_COLOR / PI);

	vec3 half_vec = normalize(VIEW + LIGHT);
	float spec = pow(max(dot(NORMAL, half_vec), 0.0), spec_gloss);
	float spec_band = step(0.62, spec) * light_band * spec_strength;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_band = smoothstep(rim_threshold - 0.05, rim_threshold + 0.05, fresnel) * max(light_band, 0.22);

	SPECULAR_LIGHT += (vec3(spec_band) + rim_color.rgb * rim_band * 0.55) * LIGHT_COLOR;
}
