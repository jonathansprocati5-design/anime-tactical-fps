class_name DynamicLightManager
extends Node3D
## Requisito 14 (Luz Dinâmica): gerencia pool de flashes dinâmicos (muzzle flash, faíscas de ricochete,
## estilhaço Voronoi), farol tático pulsante no Bombsite A e refletor oscilante no Túnel Crouch.

const MAX_POOLED_FLASHES := 6

var bombsite_beacon: OmniLight3D = null
var tunnel_spot: SpotLight3D = null

var _flash_pool: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	name = "DynamicLightManager"
	_init_flash_pool()
	_setup_arena_dynamic_lights()
	EventBus.dynamic_flash_requested.connect(spawn_flash)


func _init_flash_pool() -> void:
	for i in range(MAX_POOLED_FLASHES):
		var light := OmniLight3D.new()
		light.name = "DynamicFlash_%d" % i
		light.visible = false
		light.shadow_enabled = false
		light.omni_attenuation = 1.8
		add_child(light)
		_flash_pool.append({
			"light": light,
			"ttl": 0.0,
			"max_ttl": 0.1,
			"base_energy": 0.0,
		})


func _setup_arena_dynamic_lights() -> void:
	# Farol de alerta pulsante no Bombsite A
	bombsite_beacon = OmniLight3D.new()
	bombsite_beacon.name = "BombsiteDynamicBeacon"
	bombsite_beacon.light_color = Color(1.0, 0.22, 0.34)
	bombsite_beacon.light_energy = 2.6
	bombsite_beacon.omni_range = 10.5
	bombsite_beacon.omni_attenuation = 1.5
	bombsite_beacon.shadow_enabled = false
	bombsite_beacon.position = Vector3(0.0, 2.55, -11.5)
	add_child(bombsite_beacon)

	# Refletor tático ciano com leve oscilação dentro do túnel baixo
	tunnel_spot = SpotLight3D.new()
	tunnel_spot.name = "TunnelDynamicSpot"
	tunnel_spot.light_color = Color(0.24, 0.90, 1.0)
	tunnel_spot.light_energy = 3.2
	tunnel_spot.spot_range = 9.0
	tunnel_spot.spot_angle = 48.0
	tunnel_spot.shadow_enabled = false
	tunnel_spot.position = Vector3(12.5, 1.44, -3.5)
	tunnel_spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	add_child(tunnel_spot)


func spawn_flash(world_pos: Vector3, color: Color, energy: float, radius: float, duration: float) -> void:
	var best_idx := 0
	var min_ttl := INF
	for i in range(_flash_pool.size()):
		var entry: Dictionary = _flash_pool[i]
		if float(entry["ttl"]) <= 0.0:
			best_idx = i
			break
		if float(entry["ttl"]) < min_ttl:
			min_ttl = float(entry["ttl"])
			best_idx = i

	var slot: Dictionary = _flash_pool[best_idx]
	var light := slot["light"] as OmniLight3D
	light.global_position = world_pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.visible = true
	slot["ttl"] = maxf(duration, 0.02)
	slot["max_ttl"] = maxf(duration, 0.02)
	slot["base_energy"] = energy


func get_active_flash_count() -> int:
	var c := 0
	for entry in _flash_pool:
		if float(entry["ttl"]) > 0.0:
			c += 1
	return c


func _process(delta: float) -> void:
	_time += delta

	if bombsite_beacon != null:
		bombsite_beacon.light_energy = 1.4 + (sin(_time * 4.2) * 0.5 + 0.5) * 2.4

	if tunnel_spot != null:
		var flicker := 0.85 + 0.15 * sin(_time * 23.0) * cos(_time * 11.0)
		tunnel_spot.light_energy = 3.0 * flicker

	for entry in _flash_pool:
		var ttl := float(entry["ttl"])
		if ttl > 0.0:
			ttl = maxf(0.0, ttl - delta)
			entry["ttl"] = ttl
			var light := entry["light"] as OmniLight3D
			if ttl <= 0.0:
				light.visible = false
			else:
				var ratio := ttl / float(entry["max_ttl"])
				light.light_energy = float(entry["base_energy"]) * ratio * ratio
