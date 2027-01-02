shader_type canvas_item;

// Requisitos 8 (Redução de Ruído Bilateral/À-Trous), 23 (Flare Anamórfico) e 24 (Grão de Filme)
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform bool enable_denoiser = true;
uniform float denoiser_strength : hint_range(0.0, 1.0) = 0.32;
uniform float denoiser_edge_sigma : hint_range(0.01, 0.4) = 0.09;

uniform bool enable_anamorphic_flare = true;
uniform float flare_threshold : hint_range(0.5, 1.5) = 0.88;
uniform float flare_intensity : hint_range(0.0, 1.5) = 0.42;
uniform vec4 flare_tint : source_color = vec4(0.32, 0.84, 1.0, 1.0);
uniform int flare_samples : hint_range(2, 10) = 6;

uniform bool enable_film_grain = true;
uniform float film_grain_intensity : hint_range(0.0, 0.15) = 0.028;

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 center = texture(screen_texture, uv).rgb;
	vec3 col = center;

	// 8. Redução de Ruído (Filtro Bilateral Edge-Preserving — preserva contornos anime)
	if (enable_denoiser && denoiser_strength > 0.001) {
		float center_l = luma(center);
		vec3 accum = center;
		float w_sum = 1.0;
		float inv_sigma = 1.0 / max(denoiser_edge_sigma, 0.005);

		vec2 offsets[4] = vec2[](
			vec2(px.x, 0.0),
			vec2(-px.x, 0.0),
			vec2(0.0, px.y),
			vec2(0.0, -px.y)
		);
		for (int i = 0; i < 4; i++) {
			vec3 s = texture(screen_texture, clamp(uv + offsets[i], vec2(0.0), vec2(1.0))).rgb;
			float dl = abs(luma(s) - center_l) * inv_sigma;
			float w = exp(-dl * dl) * 0.65;
			accum += s * w;
			w_sum += w;
		}
		vec3 denoised = accum / w_sum;
		col = mix(center, denoised, denoiser_strength);
	}

	// 23. Flare Anamórfico (estrias horizontais em fontes de alta luminância)
	if (enable_anamorphic_flare && flare_intensity > 0.001) {
		vec3 streak = vec3(0.0);
		float total_w = 0.0;
		for (int i = 1; i <= 10; i++) {
			if (i > flare_samples) {
				break;
			}
			float fi = float(i);
			float step_x = px.x * fi * 9.0;
			float w = 1.0 / (1.0 + fi * 0.42);
			vec3 sl = texture(screen_texture, clamp(uv - vec2(step_x, 0.0), vec2(0.0), vec2(1.0))).rgb;
			vec3 sr = texture(screen_texture, clamp(uv + vec2(step_x, 0.0), vec2(0.0), vec2(1.0))).rgb;
			vec3 bl = max(sl - vec3(flare_threshold), vec3(0.0));
			vec3 br = max(sr - vec3(flare_threshold), vec3(0.0));
			streak += (bl + br) * w;
			total_w += w * 2.0;
		}
		streak /= max(total_w, 1.0);
		col += streak * flare_tint.rgb * flare_intensity * 2.4;
	}

	// 24. Grão de Filme cinematográfico ponderado por luminância
	if (enable_film_grain && film_grain_intensity > 0.0001) {
		float t_seed = floor(TIME * 24.0);
		float n = hash12(FRAGCOORD.xy + vec2(t_seed * 17.3, t_seed * 31.7)) - 0.5;
		float lum_weight = mix(1.0, 0.35, clamp(luma(col), 0.0, 1.0));
		col += vec3(n * film_grain_intensity * lum_weight);
	}

	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
