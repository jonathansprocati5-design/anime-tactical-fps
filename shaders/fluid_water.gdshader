shader_type spatial;
render_mode cull_back, blend_mix;

global uniform vec4 map_shadow_tint : source_color;

// Requisito 16 (Simulação de Fluidos — consome textura dinâmica de altura/normal da equação de ondas 2D)
uniform sampler2D wave_height_tex : filter_linear, repeat_disable;
uniform vec4 shallow_color : source_color = vec4(0.16, 0.72, 0.92, 0.78);
uniform vec4 deep_color : source_color = vec4(0.06, 0.24, 0.44, 0.90);
uniform vec4 foam_color : source_color = vec4(0.88, 0.97, 1.0, 1.0);
uniform float wave_height_scale : hint_range(0.01, 0.35) = 0.14;
uniform float normal_strength : hint_range(0.2, 6.0) = 2.8;

varying float v_wave_h;

void vertex() {
	float h = texture(wave_height_tex, UV).r * 2.0 - 1.0;
	VERTEX.y += h * wave_height_scale;
	v_wave_h = h;
}

void fragment() {
	vec2 texel = 1.0 / vec2(textureSize(wave_height_tex, 0));
	float h_l = texture(wave_height_tex, UV - vec2(texel.x, 0.0)).r * 2.0 - 1.0;
	float h_r = texture(wave_height_tex, UV + vec2(texel.x, 0.0)).r * 2.0 - 1.0;
	float h_d = texture(wave_height_tex, UV - vec2(0.0, texel.y)).r * 2.0 - 1.0;
	float h_u = texture(wave_height_tex, UV + vec2(0.0, texel.y)).r * 2.0 - 1.0;

	vec3 wave_n = normalize(vec3((h_l - h_r) * normal_strength, 1.0, (h_d - h_u) * normal_strength));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * MODEL_MATRIX * vec4(wave_n, 0.0)).xyz, 0.85));

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float crest = smoothstep(0.16, 0.48, abs(v_wave_h) + length(vec2(h_r - h_l, h_u - h_d)) * 1.4);

	// Cáusticas estilizadas anime no fundo da água
	float caust = sin(UV.x * 28.0 + TIME * 2.2 + v_wave_h * 6.0) * cos(UV.y * 28.0 - TIME * 1.8);
	float caust_band = smoothstep(0.55, 0.80, caust) * 0.25;

	vec3 base = mix(deep_color.rgb, shallow_color.rgb, clamp(fresnel + 0.35 + caust_band, 0.0, 1.0));
	ALBEDO = mix(base, foam_color.rgb, crest * 0.85);
	ALPHA = clamp(mix(shallow_color.a, 0.96, fresnel + crest * 0.5), 0.4, 0.98);
	ROUGHNESS = 0.08;
	EMISSION = foam_color.rgb * (crest * 0.35 + caust_band * 0.30);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(0.0, 0.12, ndotl);
	DIFFUSE_LIGHT += mix(vec3(0.45, 0.52, 0.70) * map_shadow_tint.rgb, vec3(1.0), band) * (LIGHT_COLOR / PI);

	vec3 h_vec = normalize(VIEW + LIGHT);
	float spec = step(0.88, pow(max(dot(NORMAL, h_vec), 0.0), 48.0)) * band;
	SPECULAR_LIGHT += vec3(spec * 0.95) * LIGHT_COLOR;
}
