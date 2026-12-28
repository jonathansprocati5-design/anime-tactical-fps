class_name TacticalBot
extends CharacterBody3D
## Bot de teste para validar hitboxes, wallbang, tracking (strafe) e combate tático.

enum BotBehavior { STATIC_DUMMY, STRAFE_RUNNER, TACTICAL_COMBAT }

const GRAVITY := 20.32
const BOT_MOVE_SPEED := 3.6
const RESPAWN_TIME := 3.0
const WORLD_MASK := 1
const PLAYER_HITBOX_MASK := 8

@export var bot_name: String = "BOT_Akira"
@export var behavior: BotBehavior = BotBehavior.TACTICAL_COMBAT
@export var strafe_distance: float = 3.2
@export var strafe_speed: float = 3.4
@export var patrol_offsets: Array[Vector3] = []
@export var respawn_delay: float = RESPAWN_TIME

var spawn_position: Vector3 = Vector3.ZERO
var spawn_yaw: float = 0.0
var _player_ref: PlayerController = null
var _strafe_dir: float = 1.0
var _patrol_index: int = 0
var _fire_timer: float = 0.0
var _burst_remaining: int = 0
var _burst_gap: float = 0.0
var _respawn_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

@onready var move_collider: CollisionShape3D = $MoveCollider
@onready var health: HealthComponent = $HealthComponent
@onready var visuals: BotVisuals = $BotVisuals
@onready var name_label: Label3D = $NameLabel


func _ready() -> void:
	add_to_group("bots")
	spawn_position = global_position
	spawn_yaw = rotation.y
	_rng.seed = hash(bot_name)

	var primary := Color(0.24, 0.44, 0.84)
	var accent := Color(0.22, 0.88, 0.96)
	var visor := Color(0.25, 0.96, 1.0)
	if behavior == BotBehavior.TACTICAL_COMBAT:
		primary = Color(0.76, 0.22, 0.30)
		accent = Color(1.0, 0.62, 0.24)
		visor = Color(1.0, 0.26, 0.34)
	elif behavior == BotBehavior.STRAFE_RUNNER:
		primary = Color(0.32, 0.28, 0.72)
		accent = Color(0.92, 0.42, 0.88)
		visor = Color(1.0, 0.45, 0.92)

	visuals.build(self, primary, accent, visor)
	if name_label != null:
		name_label.text = bot_name
		name_label.position = Vector3(0.0, 2.02, 0.0)

	EventBus.reset_bots_requested.connect(respawn_now)


func set_player_reference(player: PlayerController) -> void:
	_player_ref = player


func is_alive() -> bool:
	return not health.is_dead


func get_hitbox_rids() -> Array[RID]:
	var rids: Array[RID] = []
	for hb in visuals.hitboxes:
		rids.append(hb.get_rid())
	return rids


func receive_hit(
	raw_damage: float,
	armor_pen: float,
	is_headshot: bool,
	is_wallbang: bool,
	weapon_name: String,
	attacker_name: String
) -> bool:
	if health.is_dead:
		return false

	var dealt := health.apply_damage(raw_damage, armor_pen, is_headshot)
	visuals.trigger_hit_flash()
	_spawn_damage_popup(dealt, is_headshot, is_wallbang)

	if health.is_dead:
		_on_killed(attacker_name, weapon_name, is_headshot, is_wallbang)
		return true
	return false


func respawn_now() -> void:
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	health.reset_health()
	visuals.visible = true
	visuals.set_hitboxes_enabled(true)
	move_collider.disabled = false
	if name_label != null:
		name_label.visible = true
	_respawn_timer = 0.0
	_burst_remaining = 0
	_fire_timer = 0.6


func _physics_process(delta: float) -> void:
	if health.is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn_now()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	match behavior:
		BotBehavior.STATIC_DUMMY:
			velocity.x = 0.0
			velocity.z = 0.0
		BotBehavior.STRAFE_RUNNER:
			_tick_strafe(delta)
		BotBehavior.TACTICAL_COMBAT:
			_tick_combat(delta)

	move_and_slide()
	var h_spd := Vector2(velocity.x, velocity.z).length()
	visuals.update_animation(h_spd, delta)


func _tick_strafe(delta: float) -> void:
	var local_right := global_transform.basis.x
	local_right.y = 0.0
	local_right = local_right.normalized()

	var offset_proj := (global_position - spawn_position).dot(local_right)
	if offset_proj >= strafe_distance:
		_strafe_dir = -1.0
	elif offset_proj <= -strafe_distance:
		_strafe_dir = 1.0

	var target_vel := local_right * _strafe_dir * strafe_speed
	velocity.x = move_toward(velocity.x, target_vel.x, 22.0 * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, 22.0 * delta)


func _tick_combat(delta: float) -> void:
	_fire_timer = maxf(0.0, _fire_timer - delta)
	_burst_gap = maxf(0.0, _burst_gap - delta)

	var sees_player := _can_see_player() and EventBus.bots_combat_enabled
	if sees_player and _player_ref != null:
		# Freia (counter-strafe) e mira no jogador antes de disparar rajada
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)

		var to_player := _player_ref.global_position - global_position
		var target_yaw := atan2(-to_player.x, -to_player.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 8.0, 1.0))

		if _burst_remaining > 0 and _burst_gap <= 0.0:
			_fire_at_player()
			_burst_remaining -= 1
			_burst_gap = 0.14
		elif _burst_remaining == 0 and _fire_timer <= 0.0:
			_burst_remaining = 3
			_burst_gap = 0.0
			_fire_timer = 1.65
		return

	_burst_remaining = 0
	if patrol_offsets.is_empty():
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
		return

	var target_pos := spawn_position + patrol_offsets[_patrol_index]
	var diff := target_pos - global_position
	diff.y = 0.0
	if diff.length() < 0.45:
		_patrol_index = (_patrol_index + 1) % patrol_offsets.size()
		return

	var dir := diff.normalized()
	velocity.x = move_toward(velocity.x, dir.x * BOT_MOVE_SPEED, 16.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * BOT_MOVE_SPEED, 16.0 * delta)
	var desired_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, minf(delta * 6.0, 1.0))


func _can_see_player() -> bool:
	if _player_ref == null or _player_ref.health.is_dead:
		return false
	var eye_pos := global_position + Vector3(0.0, 1.52, 0.0)
	var target_pos := _player_ref.global_position + Vector3(0.0, 1.32, 0.0)
	if eye_pos.distance_to(target_pos) > 48.0:
		return false

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye_pos, target_pos, WORLD_MASK | PLAYER_HITBOX_MASK, [get_rid()])
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col: Object = hit.collider
	return col is HitboxZone and (col as HitboxZone).owner_entity == _player_ref


func _fire_at_player() -> void:
	if _player_ref == null:
		return
	var eye_pos := global_position + Vector3(0.0, 1.48, 0.0)
	var target_pos := _player_ref.global_position + Vector3(0.0, 1.28, 0.0)
	var dir := (target_pos - eye_pos).normalized()
	# Spread moderado para dar janela de counter-strafe ao jogador
	dir = dir.rotated(Vector3.UP, deg_to_rad(_rng.randf_range(-2.6, 2.6)))
	dir = dir.rotated(global_transform.basis.x, deg_to_rad(_rng.randf_range(-1.8, 1.8))).normalized()

	var space := get_world_3d().direct_space_state
	var end_pos := eye_pos + dir * 60.0
	var q := PhysicsRayQueryParameters3D.create(eye_pos, end_pos, WORLD_MASK | PLAYER_HITBOX_MASK, [get_rid()])
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pos = hit.position
		if hit.collider is HitboxZone and (hit.collider as HitboxZone).owner_entity == _player_ref:
			_player_ref.receive_hit(18.0, 0.72, false, false, "AK-47", bot_name)

	_spawn_bot_tracer(eye_pos, end_pos)
	var scene := get_tree().current_scene
	if scene != null:
		SoundSynth.play_3d("ak47", eye_pos, scene, 55.0, -7.0, _player_ref.global_position + Vector3(0, 1.5, 0), space)


func _on_killed(attacker_name: String, weapon_name: String, is_headshot: bool, is_wallbang: bool) -> void:
	visuals.visible = false
	visuals.set_hitboxes_enabled(false)
	move_collider.disabled = true
	if name_label != null:
		name_label.visible = false
	_respawn_timer = respawn_delay
	EventBus.kill_feed_entry.emit(attacker_name, bot_name, weapon_name, is_headshot, is_wallbang)


func _spawn_damage_popup(dmg: int, is_headshot: bool, is_wallbang: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var lbl := Label3D.new()
	var suffix := ""
	if is_headshot:
		suffix += " HS!"
	if is_wallbang:
		suffix += " WB"
	lbl.text = "-%d%s" % [dmg, suffix]
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 44 if is_headshot else 34
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.84, 0.22) if is_headshot else (Color(0.35, 0.92, 1.0) if is_wallbang else Color(1.0, 1.0, 1.0))
	scene.add_child(lbl)
	lbl.global_position = global_position + Vector3(_rng.randf_range(-0.25, 0.25), 1.95, 0.0)

	var tween := lbl.create_tween()
	tween.set_parallel(true)
	tween.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.85, 0.65)
	tween.tween_property(lbl, "modulate:a", 0.0, 0.65)
	tween.chain().tween_callback(lbl.queue_free)


func _spawn_bot_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.024, 0.024, dist)
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.28, 0.38)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.22, 0.32)
	mat.emission_energy_multiplier = 2.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	scene.add_child(mi)
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.look_at(to_pos, Vector3.UP if absf((to_pos - from_pos).normalized().y) < 0.98 else Vector3.RIGHT)
	var tween := mi.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tween.tween_callback(mi.queue_free)
