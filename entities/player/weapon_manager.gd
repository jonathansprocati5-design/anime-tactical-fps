class_name WeaponManager
extends Node
## Gerencia inventário (1..4), munição, recuo por mola (SpringRecoil), mira holográfica ADS,
## scope AWP, tracers multi-segmento (ricochete), estojos RigidBody3D, impulsos físicos e destruição Voronoi.

enum WeaponState { DEPLOY, IDLE, RELOADING }

const MAX_DECALS := 64
const MAX_SHELL_CASINGS := 24
const WORLD_MASK := 1
const BOT_HITBOX_MASK := 16
const PHYSICS_PROP_MASK := 32

var player_node: CharacterBody3D = null
var main_camera: Camera3D = null
var recoil_pivot: Node3D = null
var movement: MovementController = null
var viewmodel_rig: ViewmodelRig = null
var effects_root: Node3D = null

var current_weapon: WeaponData = null
var state: WeaponState = WeaponState.IDLE
var is_scoped: bool = false
var is_holo_ads: bool = false
var camera_spring: SpringRecoil = SpringRecoil.new()

var _ammo_mag: Dictionary = {}
var _ammo_reserve: Dictionary = {}
var _fire_cooldown: float = 0.0
var _state_timer: float = 0.0
var _shots_fired: int = 0
var _recoil_offset: Vector2 = Vector2.ZERO
var _fire_inaccuracy: float = 0.0
var _current_spread_deg: float = 0.2
var _decals: Array[MeshInstance3D] = []
var _shell_casings: Array[RigidBody3D] = []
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
	camera_spring.configure(165.0, 17.5, 190.0, 19.0)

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
	set_holo_ads(false)
	current_weapon = w
	_shots_fired = 0
	_recoil_offset = Vector2.ZERO
	_fire_inaccuracy = 0.0
	_fire_cooldown = 0.0
	camera_spring.reset()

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
	if is_holo_ads:
		return current_weapon.move_speed_mps * 0.78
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


func set_holo_ads(enabled: bool) -> void:
	var next_val := enabled and current_weapon != null and current_weapon.viewmodel_style == "ak47"
	if is_holo_ads == next_val:
		return
	is_holo_ads = next_val
	if viewmodel_rig != null:
		viewmodel_rig.set_ads(is_holo_ads)
	SoundSynth.play_2d("scope", -16.0, 0.03)


func toggle_scope() -> void:
	if current_weapon != null and current_weapon.can_scope and state == WeaponState.IDLE:
		set_scoped(not is_scoped)


func toggle_holo_ads() -> void:
	if current_weapon != null and current_weapon.viewmodel_style == "ak47" and state == WeaponState.IDLE:
		set_holo_ads(not is_holo_ads)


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
	set_holo_ads(false)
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
	camera_spring.step(dt)

	if _state_timer > 0.0:
		_state_timer -= dt
		if _state_timer <= 0.0:
			if state == WeaponState.RELOADING:
				_finish_reload()
			state = WeaponState.IDLE

	var recovery := current_weapon.recoil_recovery_rate * dt
	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, minf(recovery, 1.0))
	_fire_inaccuracy = maxf(0.0, _fire_inaccuracy - current_weapon.recoil_recovery_rate * 0.45 * dt)
	if _recoil_offset.length() < 0.08 and not fire_held:
		_shots_fired = 0

	# Combina padrão determinístico + oscilador SpringRecoil físico (Req 13) na câmera
	if recoil_pivot != null:
		var kick := _recoil_offset * current_weapon.view_kick_ratio
		var pitch_deg := kick.x + camera_spring.current_rot.x
		var yaw_deg := kick.y + camera_spring.current_rot.y
		var roll_deg := camera_spring.current_rot.z
		recoil_pivot.rotation = Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), deg_to_rad(roll_deg))

	_current_spread_deg = _compute_spread_deg()
	EventBus.player_speed_updated.emit(movement.get_horizontal_speed(), _current_spread_deg, is_accurate())

	if alt_just_pressed:
		if current_weapon.can_scope:
			toggle_scope()
		elif current_weapon.is_melee:
			try_fire(true)
		elif current_weapon.viewmodel_style == "ak47":
			toggle_holo_ads()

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
	var recoil_scale := 1.8 if current_weapon.weapon_id == 2 else (1.35 if current_weapon.weapon_id == 3 else 1.0)

	if viewmodel_rig != null:
		viewmodel_rig.trigger_fire(current_weapon.is_melee, recoil_scale)

	if not current_weapon.is_melee:
		# Impulso físico na mola da câmera (Req 13)
		var roll_dir := -1.0 if _rng.randf() < 0.5 else 1.0
		camera_spring.add_impulse(
			Vector3(24.0 * recoil_scale, _rng.randf_range(-8.0, 8.0) * recoil_scale, roll_dir * 7.5 * recoil_scale),
			Vector3(0.0, 0.0, 0.0)
		)
		# Luz dinâmica de muzzle flash (Req 14)
		var muzzle_world := main_camera.global_position + (-main_camera.global_transform.basis.z * 0.85) + (main_camera.global_transform.basis.x * 0.18)
		EventBus.dynamic_flash_requested.emit(muzzle_world, Color(1.0, 0.72, 0.28), 3.6 * recoil_scale, 9.5, 0.065)
		# Ejeção de estojo de latão RigidBody3D (Req 15)
		_spawn_shell_casing()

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
			WORLD_MASK,
			PHYSICS_PROP_MASK
		)
	else:
		result = BallisticsSolver.resolve_hitscan(
			space_state,
			origin,
			shot_dir,
			current_weapon,
			exclude,
			BOT_HITBOX_MASK,
			WORLD_MASK,
			140.0,
			PHYSICS_PROP_MASK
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
	var ricochets: Array = result.get("ricochets", [])
	var segments: Array = result.get("segments", [])
	var prop_hits: Array = result.get("prop_hits", [])
	var destructible_hits: Array = result.get("destructible_hits", [])
	var fluid_hits: Array = result.get("fluid_hits", [])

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

	# Impulso físico real em RigidBody3D atingidos (Req 15)
	for ph in prop_hits:
		var rb := ph["body"] as RigidBody3D
		if rb != null and is_instance_valid(rb):
			var hit_pos: Vector3 = ph["position"]
			var dir_v: Vector3 = ph["direction"]
			var imp: float = float(ph["impulse"])
			rb.apply_impulse(dir_v * imp + Vector3(0.0, imp * 0.22, 0.0), hit_pos - rb.global_position)
			if effects_root != null:
				SoundSynth.play_3d("wall_impact", hit_pos, effects_root, 26.0, -7.0)

	# Dano e destruição procedural Voronoi em coberturas destrutíveis (Reqs 20/21)
	for dh in destructible_hits:
		var d_target: Object = dh["target"]
		if d_target != null and d_target.has_method("apply_bullet_damage"):
			d_target.apply_bullet_damage(
				float(dh["damage"]),
				dh["position"] as Vector3,
				dh["direction"] as Vector3
			)

	# Ondas reais na simulação de fluido ao disparar na água (Req 16)
	for fh in fluid_hits:
		var fluid_node: Object = fh["fluid"]
		var f_pos: Vector3 = fh["position"]
		if fluid_node != null and fluid_node.has_method("add_splash"):
			fluid_node.add_splash(f_pos, 0.95, 2)
		if effects_root != null:
			SoundSynth.play_3d("splash", f_pos, effects_root, 26.0, -6.0)

	# Tracers multi-segmento (destaca segmento de ricochete em ciano elétrico!)
	if not current_weapon.is_melee:
		var muzzle_start := origin + (-main_camera.global_transform.basis.z * 0.45) + Vector3(0.08, -0.06, 0.0)
		for i in range(segments.size()):
			var seg: Dictionary = segments[i]
			var s_from: Vector3 = muzzle_start if i == 0 else (seg["from"] as Vector3)
			var s_to: Vector3 = seg["to"] as Vector3
			var is_ric: bool = bool(seg.get("is_ricochet", false))
			_spawn_tracer(s_from, s_to, is_ric)

	# Feedback audiovisual + luz dinâmica de faísca em cada ricochete (Reqs 14 e 19)
	for ric in ricochets:
		var r_pos: Vector3 = ric["position"]
		var r_nrm: Vector3 = ric["normal"]
		EventBus.dynamic_flash_requested.emit(r_pos + r_nrm * 0.08, Color(0.42, 0.92, 1.0), 4.2, 7.5, 0.09)
		_spawn_ricochet_sparks(r_pos, r_nrm)
		if effects_root != null:
			SoundSynth.play_3d("ricochet", r_pos, effects_root, 36.0, -4.0)

	for w_imp in wall_impacts:
		var pos: Vector3 = w_imp["exit"] if w_imp["is_exit"] else w_imp["entry"]
		var nrm: Vector3 = w_imp["normal"]
		var col: Color = w_imp["surface_color"]
		_spawn_impact_decal(pos, nrm, col, w_imp["is_exit"])
		if not w_imp["is_exit"] and not bool(w_imp.get("is_ricochet", false)) and effects_root != null:
			SoundSynth.play_3d("wall_impact", pos, effects_root, 24.0, -10.0)


func _compute_spread_deg() -> float:
	if current_weapon.is_melee:
		return 0.0
	var base := current_weapon.crouch_inaccuracy_deg if movement.is_crouching else current_weapon.base_inaccuracy_deg
	if current_weapon.can_scope and not is_scoped:
		base += 4.5
	elif is_holo_ads:
		base *= 0.65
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


func _spawn_shell_casing() -> void:
	var root := _get_effects_root()
	if root == null or main_camera == null:
		return

	var rb := RigidBody3D.new()
	rb.name = "ShellCasing"
	rb.collision_layer = PHYSICS_PROP_MASK
	rb.collision_mask = WORLD_MASK
	rb.mass = 0.04
	rb.physics_material_override = PhysicsMaterial.new()
	rb.physics_material_override.bounce = 0.45
	rb.physics_material_override.friction = 0.6

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.016, 0.016, 0.045)
	col.shape = box
	rb.add_child(col)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.014, 0.014, 0.042)
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.78, 0.30)
	mat.metallic = 0.85
	mat.roughness = 0.25
	mi.material_override = mat
	rb.add_child(mi)

	root.add_child(rb)
	var b := main_camera.global_transform.basis
	rb.global_position = main_camera.global_position + b.x * 0.24 - b.y * 0.14 - b.z * 0.38
	rb.linear_velocity = player_node.velocity + b.x * _rng.randf_range(2.2, 3.4) + b.y * _rng.randf_range(1.4, 2.2) - b.z * _rng.randf_range(0.3, 0.9)
	rb.angular_velocity = Vector3(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-22.0, 22.0), _rng.randf_range(-18.0, 18.0))

	_shell_casings.append(rb)
	if _shell_casings.size() > MAX_SHELL_CASINGS:
		var old: RigidBody3D = _shell_casings.pop_front() as RigidBody3D
		if is_instance_valid(old):
			old.queue_free()


func _spawn_ricochet_sparks(pos: Vector3, normal: Vector3) -> void:
	var root := _get_effects_root()
	if root == null:
		return
	var n := normal.normalized()
	for _i in range(5):
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.025, 0.025, 0.18)
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.75, 0.95, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.88, 1.0)
		mat.emission_energy_multiplier = 3.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		root.add_child(mi)
		mi.global_position = pos + n * 0.05
		var spark_dir := (n + Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.4, 0.9), _rng.randf_range(-0.9, 0.9))).normalized()
		var target_pos := mi.global_position + spark_dir * _rng.randf_range(0.6, 1.4)
		mi.look_at(target_pos, Vector3.UP if absf(spark_dir.y) < 0.95 else Vector3.RIGHT)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", target_pos, 0.14)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.14)
		tw.chain().tween_callback(mi.queue_free)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, is_ricochet: bool = false) -> void:
	var root := _get_effects_root()
	if root == null:
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.20:
		return

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.028 if is_ricochet else 0.022, 0.028 if is_ricochet else 0.022, dist)
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.40, 0.95, 1.0) if is_ricochet else Color(1.0, 0.90, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.88, 1.0) if is_ricochet else Color(1.0, 0.72, 0.22)
	mat.emission_energy_multiplier = 3.2 if is_ricochet else 2.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat

	root.add_child(mi)
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.look_at(to_pos, Vector3.UP if absf((to_pos - from_pos).normalized().y) < 0.98 else Vector3.RIGHT)

	var tween := mi.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.11 if is_ricochet else 0.07)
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
