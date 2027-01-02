class_name PathTracerGI
extends Node3D
## Requisito 7 (Traçado de Caminhos / Monte Carlo Multi-Bounce Path Tracing)
## + Requisito 8 (Redução de Ruído / Bilateral Edge-Preserving Spatial Denoiser).
## Dispara raios estocásticos multi-rebote (hemisfério ponderado por cosseno) na física 3D da arena,
## acumula sangramento de cor (color bleeding) + radiância do céu, aplica filtro bilateral denoiser
## e injeta a irradiância indireta filtrada nos shaders globais e sondas de rebote da cena.

const WORLD_MASK := 1

@export var samples_per_probe: int = 24
@export var max_bounces: int = 3
@export var sky_radiance: Color = Color(0.55, 0.72, 0.98)
@export var sun_radiance: Color = Color(1.0, 0.96, 0.88)

var sun_direction: Vector3 = Vector3(-0.40, 0.65, -0.64).normalized()
var raw_probe_colors: Array[Color] = []
var denoised_probe_colors: Array[Color] = []
var probe_positions: Array[Vector3] = []
var last_average_bounce: Color = Color(0.24, 0.28, 0.42)
var last_raw_variance: float = 0.0
var last_denoised_variance: float = 0.0

var _bounce_lights: Array[OmniLight3D] = []
var _rng := RandomNumberGenerator.new()


func bake_arena_gi(positions: Array[Vector3], light_dir: Vector3) -> Dictionary:
	probe_positions = positions.duplicate()
	sun_direction = light_dir.normalized()
	raw_probe_colors.clear()
	denoised_probe_colors.clear()

	for l in _bounce_lights:
		if is_instance_valid(l):
			l.queue_free()
	_bounce_lights.clear()

	var world := get_world_3d()
	if world == null:
		return {}
	var space := world.direct_space_state
	var samples := 12 if OS.has_feature("mobile") else samples_per_probe
	_rng.seed = 202701

	# 1. Traçado de Caminhos Monte Carlo (multi-rebote com amostragem de hemisfério por cosseno)
	for i in range(probe_positions.size()):
		var p_pos := probe_positions[i]
		var accum := Vector3.ZERO
		for _s in range(samples):
			var ray_dir := _random_unit_sphere()
			accum += _trace_path(space, p_pos, ray_dir, max_bounces)
		var avg := accum / float(maxi(samples, 1))
		raw_probe_colors.append(Color(clampf(avg.x, 0.0, 1.5), clampf(avg.y, 0.0, 1.5), clampf(avg.z, 0.0, 1.5), 1.0))

	# 2. Redução de Ruído Bilateral (preserva contrastes de cor entre zonas, reduzindo ruído estocástico)
	denoised_probe_colors = denoise_probes(probe_positions, raw_probe_colors, 11.0, 0.35)
	last_raw_variance = _compute_color_variance(raw_probe_colors)
	last_denoised_variance = _compute_color_variance(denoised_probe_colors)

	# 3. Aplica irradiância indireta filtrada nos shaders (gi_bounce_color) e em sondas OmniLight3D sutis
	var total_col := Color(0.0, 0.0, 0.0, 1.0)
	for i in range(denoised_probe_colors.size()):
		var col := denoised_probe_colors[i]
		total_col.r += col.r
		total_col.g += col.g
		total_col.b += col.b

		# Cria luzes indiretas suaves nas principais zonas (máx. 4 para manter FPS competitivo)
		if i < 4:
			var fill := OmniLight3D.new()
			fill.name = "PathTracedBounce_%d" % i
			fill.light_color = Color(clampf(col.r, 0.1, 1.0), clampf(col.g, 0.1, 1.0), clampf(col.b, 0.1, 1.0))
			fill.light_energy = 0.28 if OS.has_feature("mobile") else 0.40
			fill.omni_range = 13.0
			fill.omni_attenuation = 1.6
			fill.shadow_enabled = false
			add_child(fill)
			fill.global_position = probe_positions[i]
			_bounce_lights.append(fill)

	if not denoised_probe_colors.is_empty():
		var inv_n := 1.0 / float(denoised_probe_colors.size())
		last_average_bounce = Color(
			clampf(total_col.r * inv_n, 0.05, 0.85),
			clampf(total_col.g * inv_n, 0.05, 0.85),
			clampf(total_col.b * inv_n, 0.05, 0.85),
			1.0
		)
		RenderingServer.global_shader_parameter_set("gi_bounce_color", last_average_bounce)

	return {
		"probe_count": denoised_probe_colors.size(),
		"samples_per_probe": samples,
		"bounces": max_bounces,
		"average_bounce": last_average_bounce,
		"raw_variance": last_raw_variance,
		"denoised_variance": last_denoised_variance,
	}


static func denoise_probes(
	positions: Array[Vector3],
	colors: Array[Color],
	spatial_sigma: float = 10.0,
	color_sigma: float = 0.35
) -> Array[Color]:
	var out: Array[Color] = []
	var count := colors.size()
	if count == 0:
		return out
	var inv_2s2 := 1.0 / maxf(2.0 * spatial_sigma * spatial_sigma, 0.001)
	var inv_2c2 := 1.0 / maxf(2.0 * color_sigma * color_sigma, 0.001)

	for i in range(count):
		var ci := colors[i]
		var pi := positions[i]
		var sum_r := 0.0
		var sum_g := 0.0
		var sum_b := 0.0
		var w_total := 0.0

		for j in range(count):
			var cj := colors[j]
			var dist_sq := pi.distance_squared_to(positions[j])
			var dc := Vector3(cj.r - ci.r, cj.g - ci.g, cj.b - ci.b).length_squared()
			var w := exp(-dist_sq * inv_2s2) * exp(-dc * inv_2c2)
			sum_r += cj.r * w
			sum_g += cj.g * w
			sum_b += cj.b * w
			w_total += w

		if w_total > 0.0001:
			out.append(Color(sum_r / w_total, sum_g / w_total, sum_b / w_total, 1.0))
		else:
			out.append(ci)
	return out


func _trace_path(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, bounces: int) -> Vector3:
	var throughput := Vector3.ONE
	var radiance := Vector3.ZERO
	var cur_origin := origin
	var cur_dir := dir.normalized()

	for _b in range(bounces):
		var q := PhysicsRayQueryParameters3D.create(cur_origin, cur_origin + cur_dir * 42.0, WORLD_MASK)
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			var sky_factor := clampf(cur_dir.y * 0.5 + 0.5, 0.25, 1.0)
			radiance += throughput * Vector3(sky_radiance.r, sky_radiance.g, sky_radiance.b) * sky_factor
			break

		var hit_pos: Vector3 = hit.position
		var hit_n: Vector3 = (hit.normal as Vector3).normalized()
		var albedo := _sample_collider_albedo(hit.collider)

		# Next-Event Estimation: raio de sombra direto até o sol
		var ndotl := maxf(hit_n.dot(sun_direction), 0.0)
		if ndotl > 0.01:
			var sq := PhysicsRayQueryParameters3D.create(hit_pos + hit_n * 0.04, hit_pos + sun_direction * 45.0, WORLD_MASK)
			sq.collide_with_bodies = true
			sq.collide_with_areas = false
			if space.intersect_ray(sq).is_empty():
				radiance += throughput * albedo * Vector3(sun_radiance.r, sun_radiance.g, sun_radiance.b) * ndotl * 0.65

		throughput *= albedo * 0.82
		if maxf(throughput.x, maxf(throughput.y, throughput.z)) < 0.05:
			break

		cur_origin = hit_pos + hit_n * 0.04
		cur_dir = _cosine_hemisphere(hit_n)

	return radiance


func _sample_collider_albedo(collider: Object) -> Vector3:
	if collider != null and collider.has_meta("surface_data"):
		var s = collider.get_meta("surface_data")
		if s is SurfaceMaterialData:
			var c: Color = (s as SurfaceMaterialData).albedo_bounce_color
			return Vector3(c.r, c.g, c.b)
	return Vector3(0.68, 0.72, 0.82)


func _random_unit_sphere() -> Vector3:
	var z := _rng.randf_range(-1.0, 1.0)
	var a := _rng.randf_range(0.0, TAU)
	var r := sqrt(maxf(0.0, 1.0 - z * z))
	return Vector3(r * cos(a), z, r * sin(a)).normalized()


func _cosine_hemisphere(normal: Vector3) -> Vector3:
	var u1 := _rng.randf()
	var u2 := _rng.randf()
	var r := sqrt(u1)
	var theta := TAU * u2
	var x := r * cos(theta)
	var y := r * sin(theta)
	var z := sqrt(maxf(0.0, 1.0 - u1))

	var up_ref := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	var t := up_ref.cross(normal).normalized()
	var b := normal.cross(t).normalized()
	return (t * x + b * y + normal * z).normalized()


static func _compute_color_variance(cols: Array[Color]) -> float:
	if cols.size() < 2:
		return 0.0
	var mean := Vector3.ZERO
	for c in cols:
		mean += Vector3(c.r, c.g, c.b)
	mean /= float(cols.size())
	var acc := 0.0
	for c in cols:
		acc += Vector3(c.r, c.g, c.b).distance_squared_to(mean)
	return acc / float(cols.size())
