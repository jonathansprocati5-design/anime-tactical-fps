class_name WeaponManager
extends Node
## Gerencia inventário (1..4), munição, recuo/spray determinístico, scope, tracers e decals.

enum WeaponState { DEPLOY, IDLE, RELOADING }

const MAX_DECALS := 64
const WORLD_MASK := 1
const BOT_HITBOX_MASK := 16

var player_node: CharacterBody3D = null
var main_camera: Camera3D = null
var recoil_pivot: Node3D = null
var movement: MovementController = null
var viewmodel_rig: ViewmodelRig = null
var effects_root: Node3D = null

var current_weapon: WeaponData = null
var state: WeaponState = WeaponState.IDLE
var is_scoped: bool = false

var _ammo_mag: Dictionary = {}
var _ammo_reserve: Dictionary = {}
var _fire_cooldown: float = 0.0
var _state_timer: float = 0.0
var _shots_fired: int = 0
var _recoil_offset: Vector2 = Vector2.ZERO
var _fire_inaccuracy: float = 0.0
var _current_spread_deg: float = 0.2
var _decals: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()


func setup(
	p_player: CharacterBody3D,
	p_camera: Camera3D,
	p_recoil_pivot: Node3D,
	p_movement: MovementController,
	p_viewmodel_rig: ViewmodelRig
) -> void:
	player_node = p_player
	main_camera = p_camera
	recoil_pivot = p_recoil_pivot
	movement = p_movement
	viewmodel_rig = p_viewmodel_rig
	_rng.seed = 2026

	for slot in WeaponRegistry.get_all_slots():
		var w := WeaponRegistry.get_by_slot(slot)
		if w != null:
			_ammo_mag[slot] = w.mag_size
			_ammo_reserve[slot] = w.reserve_ammo

	equip_slot(1, true)


func equip_slot(slot: int, instant: bool = false) -> void:
	var w := WeaponRegistry.get_by_slot(slot)
	if w == null:
		return
	if current_weapon != null and current_weapon.slot == slot and not instant:
		return

	set_scoped(false)
	current_weapon = w
	_shots_fired = 0
	_recoil_offset = Vector2.ZERO
	_fire_inaccuracy = 0.0
	_fire_cooldown = 0.0
	if instant:
		state = WeaponState.IDLE
		_state_timer = 0.0
	else:
		state = WeaponState.DEPLOY
		_state_timer = w.deploy_time

	if viewmodel_rig != null:
		viewmodel_rig.equip_weapon(w)
		viewmodel_rig.visible = true

	EventBus.weapon_switched.emit(w, get_ammo_in_mag(), get_reserve_ammo())
	EventBus.ammo_changed.emit(get_ammo_in_mag(), get_reserve_ammo(), false)


func get_ammo_in_mag() -> int:
	if current_weapon == null:
		return 0
	return int(_ammo_mag.get(current_weapon.slot, 0))


func get_reserve_ammo() -> int:
	if current_weapon == null:
		return 0
	return int(_ammo_reserve.get(current_weapon.slot, 0))


func get_move_speed() -> float:
	if current_weapon == null:
		return 5.46
	if is_scoped:
		return current_weapon.move_speed_mps * 0.50
	return current_weapon.move_speed_mps


func get_current_spread_deg() -> float:
	return _current_spread_deg


func is_accurate() -> bool:
	if current_weapon == null or movement == null or player_node == null:
		return true
	if current_weapon.is_melee:
		return true
	if not player_node.is_on_floor():
		return false
	var speed := movement.get_horizontal_speed()
	var threshold := get_move_speed() * movement.params.accurate_speed_ratio
	return speed <= threshold + 0.08


func set_scoped(enabled: bool) -> void:
	var next_val := enabled and current_weapon != null and current_weapon.can_scope
	if is_scoped == next_val:
		return
	is_scoped = next_val
	if viewmodel_rig != null:
		viewmodel_rig.visible = not is_scoped
	SoundSynth.play_2d("scope", -12.0, 0.02)
	EventBus.scope_changed.emit(is_scoped)


func toggle_scope() -> void:
	if current_weapon != null and current_weapon.can_scope and state == WeaponState.IDLE:
		set_scoped(not is_scoped)


func start_reload() -> void:
	if current_weapon == null or current_weapon.is_melee:
		return
	if state == WeaponState.RELOADING:
		return
	var in_mag := get_ammo_in_mag()
	var reserve := get_reserve_ammo()
	if in_mag >= current_weapon.mag_size or reserve <= 0:
		return
	set_scoped(false)
	state = WeaponState.RELOADING
	_state_timer = current_weapon.reload_time
	if viewmodel_rig != null:
		viewmodel_rig.trigger_reload()
	SoundSynth.play_2d("reload", -8.0, 0.03)
	EventBus.ammo_changed.emit(in_mag, reserve, true)


func reset_ammo() -> void:
	for slot in WeaponRegistry.get_all_slots():
		var w := WeaponRegistry.get_by_slot(slot)
		if w != null:
			_ammo_mag[slot] = w.mag_size
			_ammo_reserve[slot] = w.reserve_ammo
	if current_weapon != null:
		EventBus.ammo_changed.emit(get_ammo_in_mag(), get_reserve_ammo(), false)


func step(dt: float, fire_held: bool, fire_just_pressed: bool, alt_just_pressed: bool) -> void:
	if current_weapon == null or player_node == null or movement == null:
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)

	if _state_timer > 0.0:
		_state_timer -= dt
		if _state_timer <= 0.0:
			if state == WeaponState.RELOADING:
				_finish_reload()
			state = WeaponState.IDLE

	# Decaimento de recuo e imprecisão quando não está disparando
	var recovery := current_weapon.recoil_recovery_rate * dt
	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, minf(recovery, 1.0))
	_fire_inaccuracy = maxf(0.0, _fire_inaccuracy - current_weapon.recoil_recovery_rate * 0.45 * dt)
	if _recoil_offset.length() < 0.08 and not fire_held:
		_shots_fired = 0

	if recoil_pivot != null:
		var kick := _recoil_offset * current_weapon.view_kick_ratio
		recoil_pivot.rotation = Vector3(deg_to_rad(kick.x), deg_to_rad(kick.y), 0.0)

	_current_spread_deg = _compute_spread_deg()
	EventBus.player_speed_updated.emit(movement.get_horizontal_speed(), _current_spread_deg, is_accurate())

	if alt_just_pressed:
		if current_weapon.can_scope:
			toggle_scope()
		elif current_weapon.is_melee:
			try_fire(true)

	var wants_fire := fire_held if current_weapon.automatic else fire_just_pressed
	if wants_fire:
		try_fire(false)


func try_fire(is_heavy_melee: bool = false, deterministic: bool = false) -> Dictionary:
	if current_weapon == null or state != WeaponState.IDLE or _fire_cooldown > 0.0:
		return {}

	if not current_weapon.is_melee:
		var in_mag := get_ammo_in_mag()
		if in_mag <= 0:
			start_reload()
			return {}
		_ammo_mag[current_weapon.slot] = in_mag - 1
		EventBus.ammo_changed.emit(get_ammo_in_mag(), get_reserve_ammo(), false)

	_fire_cooldown = 60.0 / maxf(current_weapon.fire_rate_rpm, 1.0)
	if viewmodel_rig != null:
		viewmodel_rig.trigger_fire(current_weapon.is_melee)

	SoundSynth.play_2d(current_weapon.sound_key, -5.0 if current_weapon.weapon_id != 2 else -3.0, 0.03)

	var origin := main_camera.global_position
	var base_basis := main_camera.global_transform.basis

	var pattern_offset := Vector2.ZERO
	if not current_weapon.is_melee and current_weapon.spray_pattern.size() > 0:
		var idx := mini(_shots_fired, current_weapon.spray_pattern.size() - 1)
		pattern_offset = current_weapon.spray_pattern[idx]
		_recoil_offset = pattern_offset

	var spread_deg := 0.0 if deterministic else _current_spread_deg
	var rand_pitch := _rng.randf_range(-spread_deg, spread_deg) * 0.5
	var rand_yaw := _rng.randf_range(-spread_deg, spread_deg) * 0.5

	var shot_dir := -base_basis.z
	shot_dir = shot_dir.rotated(base_basis.x, deg_to_rad(pattern_offset.x + rand_pitch))
	shot_dir = shot_dir.rotated(Vector3.UP, deg_to_rad(pattern_offset.y + rand_yaw))
	shot_dir = shot_dir.normalized()

	var exclude: Array[RID] = [player_node.get_rid()]
	var space_state := player_node.get_world_3d().direct_space_state
	var result: Dictionary

	if current_weapon.is_melee:
		result = BallisticsSolver.resolve_melee(
			space_state,
			origin,
			shot_dir,
			is_heavy_melee,
			current_weapon,
			exclude,
			BOT_HITBOX_MASK,
			WORLD_MASK
		)
	else:
		result = BallisticsSolver.resolve_hitscan(
			space_state,
			origin,
			shot_dir,
			current_weapon,
			exclude,
			BOT_HITBOX_MASK,
			WORLD_MASK
		)

	_apply_shot_results(result, origin)

	if not current_weapon.is_melee:
		_shots_fired += 1
		_fire_inaccuracy = minf(current_weapon.max_fire_inaccuracy_deg, _fire_inaccuracy + current_weapon.fire_inaccuracy_step)
		if current_weapon.can_scope and is_scoped:
			set_scoped(false)

	return result


func _apply_shot_results(result: Dictionary, origin: Vector3) -> void:
	var bot_hits: Array = result.get("bot_hits", [])
	var wall_impacts: Array = result.get("wall_impacts", [])
	var end_point: Vector3 = result.get("end_point", origin)

	for h in bot_hits:
		var target: Node = h["target"]
		var dmg: int = h["damage"]
		var is_hs: bool = h["is_headshot"]
		var is_wb: bool = h["is_wallbang"]
		var is_kill := false
		if target != null and target.has_method("receive_hit"):
			is_kill = bool(target.receive_hit(
				h["raw_damage"],
				current_weapon.armor_penetration,
				is_hs,
				is_wb,
				current_weapon.weapon_name,
				"Player"
			))
		SoundSynth.play_2d("headshot_dink" if is_hs else "body_hit", -5.0, 0.04)
		EventBus.hit_confirmed.emit(is_hs, is_kill, is_wb, dmg)

	if not current_weapon.is_melee:
		_spawn_tracer(origin + (-main_camera.global_transform.basis.z * 0.45) + Vector3(0.08, -0.06, 0.0), end_point)

	for w_imp in wall_impacts:
		var pos: Vector3 = w_imp["exit"] if w_imp["is_exit"] else w_imp["entry"]
		var nrm: Vector3 = w_imp["normal"]
		var col: Color = w_imp["surface_color"]
		_spawn_impact_decal(pos, nrm, col, w_imp["is_exit"])
		if not w_imp["is_exit"] and effects_root != null:
			SoundSynth.play_3d("wall_impact", pos, effects_root, 24.0, -10.0)


func _compute_spread_deg() -> float:
	if current_weapon.is_melee:
		return 0.0
	var base := current_weapon.crouch_inaccuracy_deg if movement.is_crouching else current_weapon.base_inaccuracy_deg
	if current_weapon.can_scope and not is_scoped:
		base += 4.5
	var spread := base + _fire_inaccuracy
	if not player_node.is_on_floor():
		spread += current_weapon.air_inaccuracy_deg
	else:
		var speed := movement.get_horizontal_speed()
		var max_spd := maxf(get_move_speed(), 0.1)
		var accurate_spd := max_spd * movement.params.accurate_speed_ratio
		if speed > accurate_spd:
			var t := clampf((speed - accurate_spd) / (max_spd - accurate_spd), 0.0, 1.2)
			spread += current_weapon.move_inaccuracy_deg * t * t
	return spread


func _finish_reload() -> void:
	if current_weapon == null:
		return
	var in_mag := get_ammo_in_mag()
	var reserve := get_reserve_ammo()
	var needed := current_weapon.mag_size - in_mag
	var loaded := mini(needed, reserve)
	_ammo_mag[current_weapon.slot] = in_mag + loaded
	_ammo_reserve[current_weapon.slot] = reserve - loaded
	EventBus.ammo_changed.emit(get_ammo_in_mag(), get_reserve_ammo(), false)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var root := _get_effects_root()
	if root == null:
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.25:
		return

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.022, 0.022, dist)
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.22)
	mat.emission_energy_multiplier = 2.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat

	root.add_child(mi)
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.look_at(to_pos, Vector3.UP if absf((to_pos - from_pos).normalized().y) < 0.98 else Vector3.RIGHT)

	var tween := mi.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.07)
	tween.tween_callback(mi.queue_free)


func _spawn_impact_decal(pos: Vector3, normal: Vector3, color: Color, is_exit: bool) -> void:
	var root := _get_effects_root()
	if root == null:
		return
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var s := 0.07 if is_exit else 0.055
	mesh.size = Vector3(s, s, 0.015)
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.08, 0.07, 0.11) if not is_exit else color.darkened(0.45)
	mi.material_override = mat

	root.add_child(mi)
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	mi.global_position = pos + n * 0.01
	var up_ref := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	mi.look_at(mi.global_position + n, up_ref)

	_decals.append(mi)
	if _decals.size() > MAX_DECALS:
		var old: MeshInstance3D = _decals.pop_front() as MeshInstance3D
		if is_instance_valid(old):
			old.queue_free()


func _get_effects_root() -> Node3D:
	if is_instance_valid(effects_root):
		return effects_root
	var scene := player_node.get_tree().current_scene
	if scene is Node3D:
		return scene as Node3D
	return null
