extends Node
## Registro central de armas indexado por weapon_id e slot (1..4).

var _weapons_by_id: Dictionary = {}
var _weapons_by_slot: Dictionary = {}


func _ready() -> void:
	_register_default_weapons()


func get_by_id(weapon_id: int) -> WeaponData:
	return _weapons_by_id.get(weapon_id) as WeaponData


func get_by_slot(slot: int) -> WeaponData:
	return _weapons_by_slot.get(slot) as WeaponData


func get_all_slots() -> Array[int]:
	var keys: Array[int] = [1, 2, 3, 4]
	return keys


func _register(w: WeaponData) -> void:
	_weapons_by_id[w.weapon_id] = w
	_weapons_by_slot[w.slot] = w


func _register_default_weapons() -> void:
	# Slot 1 — AK-47 (spray clássico em T/7 determinístico)
	var ak := WeaponData.new()
	ak.weapon_id = 1
	ak.weapon_name = "AK-47"
	ak.slot = 1
	ak.is_melee = false
	ak.can_scope = false
	ak.base_damage = 36.0
	ak.armor_penetration = 0.775
	ak.wall_penetration_power = 1.5
	ak.fire_rate_rpm = 600.0
	ak.automatic = true
	ak.mag_size = 30
	ak.reserve_ammo = 90
	ak.reload_time = 2.1
	ak.deploy_time = 0.55
	ak.move_speed_mps = 5.46
	ak.range_falloff_per_12m = 0.98
	ak.headshot_multiplier = 4.0
	ak.base_inaccuracy_deg = 0.18
	ak.crouch_inaccuracy_deg = 0.10
	ak.move_inaccuracy_deg = 4.6
	ak.air_inaccuracy_deg = 8.0
	ak.fire_inaccuracy_step = 0.28
	ak.max_fire_inaccuracy_deg = 2.4
	ak.recoil_recovery_rate = 6.5
	ak.view_kick_ratio = 0.45
	ak.viewmodel_style = "ak47"
	ak.primary_color = Color(0.16, 0.18, 0.24)
	ak.accent_color = Color(0.84, 0.46, 0.22)
	ak.sound_key = "ak47"
	ak.spray_pattern = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.55, 0.04),
		Vector2(1.25, -0.05),
		Vector2(2.05, 0.06),
		Vector2(2.90, -0.08),
		Vector2(3.75, 0.10),
		Vector2(4.45, -0.22),
		Vector2(4.95, -0.75),
		Vector2(5.25, -1.40),
		Vector2(5.40, -1.95),
		Vector2(5.48, -2.25),
		Vector2(5.52, -1.85),
		Vector2(5.55, -1.05),
		Vector2(5.58, -0.10),
		Vector2(5.60, 0.90),
		Vector2(5.62, 1.75),
		Vector2(5.64, 2.35),
		Vector2(5.60, 2.60),
		Vector2(5.55, 2.10),
		Vector2(5.50, 1.30),
		Vector2(5.48, 0.40),
		Vector2(5.45, -0.55),
		Vector2(5.44, -1.35),
		Vector2(5.42, -1.90),
		Vector2(5.40, -1.55),
		Vector2(5.38, -0.80),
		Vector2(5.38, 0.10),
		Vector2(5.40, 0.85),
		Vector2(5.42, 1.45),
		Vector2(5.44, 1.90),
	])
	_register(ak)

	# Slot 2 — AWP (alta penetração e scope)
	var awp := WeaponData.new()
	awp.weapon_id = 2
	awp.weapon_name = "AWP"
	awp.slot = 2
	awp.is_melee = false
	awp.can_scope = true
	awp.scoped_fov = 22.0
	awp.base_damage = 115.0
	awp.armor_penetration = 0.975
	awp.wall_penetration_power = 2.8
	awp.fire_rate_rpm = 41.0
	awp.automatic = false
	awp.mag_size = 5
	awp.reserve_ammo = 20
	awp.reload_time = 2.6
	awp.deploy_time = 0.8
	awp.move_speed_mps = 5.08
	awp.range_falloff_per_12m = 0.99
	awp.headshot_multiplier = 4.0
	awp.base_inaccuracy_deg = 0.04
	awp.crouch_inaccuracy_deg = 0.02
	awp.move_inaccuracy_deg = 6.8
	awp.air_inaccuracy_deg = 10.5
	awp.fire_inaccuracy_step = 3.5
	awp.max_fire_inaccuracy_deg = 5.0
	awp.recoil_recovery_rate = 3.5
	awp.view_kick_ratio = 0.75
	awp.viewmodel_style = "awp"
	awp.primary_color = Color(0.20, 0.34, 0.28)
	awp.accent_color = Color(0.20, 0.86, 0.96)
	awp.sound_key = "awp"
	awp.spray_pattern = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(4.2, 0.2),
		Vector2(4.5, -0.3),
	])
	_register(awp)

	# Slot 3 — Desert Eagle
	var deagle := WeaponData.new()
	deagle.weapon_id = 3
	deagle.weapon_name = "Desert Eagle"
	deagle.slot = 3
	deagle.is_melee = false
	deagle.can_scope = false
	deagle.base_damage = 53.0
	deagle.armor_penetration = 0.932
	deagle.wall_penetration_power = 1.8
	deagle.fire_rate_rpm = 267.0
	deagle.automatic = false
	deagle.mag_size = 7
	deagle.reserve_ammo = 35
	deagle.reload_time = 1.9
	deagle.deploy_time = 0.45
	deagle.move_speed_mps = 5.84
	deagle.range_falloff_per_12m = 0.91
	deagle.headshot_multiplier = 4.0
	deagle.base_inaccuracy_deg = 0.14
	deagle.crouch_inaccuracy_deg = 0.08
	deagle.move_inaccuracy_deg = 4.0
	deagle.air_inaccuracy_deg = 7.5
	deagle.fire_inaccuracy_step = 1.85
	deagle.max_fire_inaccuracy_deg = 4.5
	deagle.recoil_recovery_rate = 4.2
	deagle.view_kick_ratio = 0.55
	deagle.viewmodel_style = "deagle"
	deagle.primary_color = Color(0.76, 0.80, 0.86)
	deagle.accent_color = Color(0.18, 0.20, 0.26)
	deagle.sound_key = "deagle"
	deagle.spray_pattern = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(2.6, 0.18),
		Vector2(4.4, -0.30),
		Vector2(5.2, 0.45),
		Vector2(5.6, -0.55),
		Vector2(5.8, 0.40),
		Vector2(6.0, -0.25),
	])
	_register(deagle)

	# Slot 4 — Katana Anime
	var katana := WeaponData.new()
	katana.weapon_id = 4
	katana.weapon_name = "Katana"
	katana.slot = 4
	katana.is_melee = true
	katana.can_scope = false
	katana.base_damage = 45.0
	katana.alt_melee_damage = 90.0
	katana.armor_penetration = 0.85
	katana.wall_penetration_power = 0.0
	katana.fire_rate_rpm = 120.0
	katana.automatic = false
	katana.mag_size = 0
	katana.reserve_ammo = 0
	katana.reload_time = 0.0
	katana.deploy_time = 0.35
	katana.move_speed_mps = 6.35
	katana.headshot_multiplier = 1.0
	katana.base_inaccuracy_deg = 0.0
	katana.crouch_inaccuracy_deg = 0.0
	katana.move_inaccuracy_deg = 0.0
	katana.air_inaccuracy_deg = 0.0
	katana.fire_inaccuracy_step = 0.0
	katana.max_fire_inaccuracy_deg = 0.0
	katana.viewmodel_style = "katana"
	katana.primary_color = Color(0.86, 0.94, 1.0)
	katana.accent_color = Color(0.95, 0.24, 0.46)
	katana.sound_key = "katana"
	_register(katana)
