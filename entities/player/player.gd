class_name PlayerController
extends CharacterBody3D
## Controlador principal do jogador: conecta Input, MovementController, WeaponManager,
## Câmera Principal (exclui Layer 2) e SubViewport do Viewmodel (apenas Layer 2).

@export var mouse_sensitivity: float = 0.0022
@export var base_fov: float = 74.0

var is_mobile_mode: bool = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
var mobile_move_vec: Vector2 = Vector2.ZERO
var mobile_fire_held: bool = false
var mobile_crouch_toggled: bool = false

var yaw_rad: float = 0.0
var pitch_rad: float = 0.0
var spawn_position: Vector3 = Vector3(0.0, 0.1, 13.0)
var _respawn_timer: float = 0.0
var _jump_queued: bool = false
var _fire_queued: bool = false
var _alt_fire_queued: bool = false
var _mouse_captured: bool = true

@onready var move_collider: CollisionShape3D = $MoveCollider
@onready var ceiling_check: ShapeCast3D = $CeilingCheck
@onready var movement: MovementController = $MovementController
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var health: HealthComponent = $HealthComponent
@onready var player_hitbox: HitboxZone = $PlayerHitboxArea
@onready var head_pivot: Node3D = $HeadPivot
@onready var pitch_pivot: Node3D = $HeadPivot/CameraPitchPivot
@onready var recoil_pivot: Node3D = $HeadPivot/CameraPitchPivot/RecoilPivot
@onready var main_camera: Camera3D = $HeadPivot/CameraPitchPivot/RecoilPivot/MainCamera3D
@onready var viewmodel_viewport: SubViewport = $ViewmodelLayer/ViewmodelContainer/ViewmodelViewport
@onready var viewmodel_camera: Camera3D = $ViewmodelLayer/ViewmodelContainer/ViewmodelViewport/ViewmodelCamera3D
@onready var viewmodel_rig: ViewmodelRig = $ViewmodelLayer/ViewmodelContainer/ViewmodelViewport/ViewmodelCamera3D/ViewmodelRig


func _ready() -> void:
	spawn_position = global_position
	movement.setup(self, move_collider, ceiling_check)
	weapon_manager.setup(self, main_camera, recoil_pivot, movement, viewmodel_rig)
	player_hitbox.owner_entity = self

	movement.footstep_triggered.connect(_on_footstep)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)

	main_camera.fov = base_fov
	main_camera.cull_mask = 1048573 # Todas as layers exceto Layer 2 (viewmodel)
	viewmodel_camera.cull_mask = 2  # Apenas Layer 2
	viewmodel_camera.fov = 58.0

	if OS.has_feature("mobile") and viewmodel_viewport != null:
		viewmodel_viewport.msaa_3d = Viewport.MSAA_2X

	if DisplayServer.get_name() != "headless" and not is_mobile_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_mouse_captured = true
	else:
		_mouse_captured = false

	EventBus.player_health_changed.emit(health.hp, health.armor)
	EventBus.mobile_controls_toggled.emit(is_mobile_mode)


func set_mobile_mode(enabled: bool) -> void:
	if is_mobile_mode == enabled:
		return
	is_mobile_mode = enabled
	mobile_move_vec = Vector2.ZERO
	mobile_fire_held = false
	mobile_crouch_toggled = false
	if DisplayServer.get_name() != "headless":
		if is_mobile_mode:
			_mouse_captured = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			_mouse_captured = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	EventBus.mobile_controls_toggled.emit(is_mobile_mode)


func add_look_delta(delta_px: Vector2, sens_mult: float = 1.65) -> void:
	var sens := mouse_sensitivity * sens_mult * (0.42 if weapon_manager.is_scoped else 1.0)
	yaw_rad -= delta_px.x * sens
	pitch_rad = clampf(pitch_rad - delta_px.y * sens, deg_to_rad(-89.0), deg_to_rad(89.0))
	if viewmodel_rig != null:
		viewmodel_rig.add_sway(delta_px)


func queue_jump() -> void:
	_jump_queued = true


func queue_fire() -> void:
	_fire_queued = true


func queue_alt_fire() -> void:
	_alt_fire_queued = true


func toggle_mobile_crouch() -> void:
	mobile_crouch_toggled = not mobile_crouch_toggled


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _mouse_captured and not is_mobile_mode:
		add_look_delta((event as InputEventMouseMotion).relative, 1.0)

	if event.is_action_pressed("toggle_mobile_controls"):
		set_mobile_mode(not is_mobile_mode)

	if event.is_action_pressed("toggle_mouse") and not is_mobile_mode:
		_mouse_captured = not _mouse_captured
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and not _mouse_captured and not is_mobile_mode and DisplayServer.get_name() != "headless":
		_mouse_captured = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event.is_action_pressed("jump"):
		_jump_queued = true
	if event.is_action_pressed("fire") and not is_mobile_mode:
		_fire_queued = true
	if event.is_action_pressed("alt_fire") and not is_mobile_mode:
		_alt_fire_queued = true
	if event.is_action_pressed("reload"):
		weapon_manager.start_reload()
	if event.is_action_pressed("slot_1"):
		weapon_manager.equip_slot(1)
	if event.is_action_pressed("slot_2"):
		weapon_manager.equip_slot(2)
	if event.is_action_pressed("slot_3"):
		weapon_manager.equip_slot(3)
	if event.is_action_pressed("slot_4"):
		weapon_manager.equip_slot(4)
	if event.is_action_pressed("toggle_bots_shoot"):
		EventBus.toggle_bots_combat()
	if event.is_action_pressed("respawn_bots"):
		EventBus.reset_bots_requested.emit()
	if event.is_action_pressed("toggle_cinematic_fx"):
		EventBus.toggle_cinematic_fx()


func _process(delta: float) -> void:
	# Mantém a câmera do SubViewport do viewmodel travada na câmera principal
	var target_fov := base_fov
	if weapon_manager.is_scoped and weapon_manager.current_weapon != null:
		target_fov = weapon_manager.current_weapon.scoped_fov
	elif weapon_manager.is_holo_ads:
		target_fov = 56.0
	main_camera.fov = lerpf(main_camera.fov, target_fov, minf(delta * 18.0, 1.0))
	viewmodel_camera.global_transform = main_camera.global_transform
	if viewmodel_rig != null:
		viewmodel_rig.update_bob(movement.get_horizontal_speed(), delta)


func _physics_process(delta: float) -> void:
	if health.is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn()
		return

	var input_vec := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	var mobile_len := mobile_move_vec.length()
	var walk_held := Input.is_action_pressed("walk")
	if mobile_move_vec.length_squared() > 0.001:
		input_vec = mobile_move_vec
		if mobile_len > 0.12 and mobile_len < 0.55:
			walk_held = true

	var crouch_held := Input.is_action_pressed("crouch") or mobile_crouch_toggled
	var can_shoot := _mouse_captured or is_mobile_mode
	var fire_held := (Input.is_action_pressed("fire") and _mouse_captured) or (mobile_fire_held and is_mobile_mode)

	movement.step(
		delta,
		input_vec,
		yaw_rad,
		_jump_queued,
		crouch_held,
		walk_held,
		weapon_manager.get_move_speed()
	)
	_jump_queued = false

	head_pivot.position.y = movement.current_eye_height
	head_pivot.rotation.y = yaw_rad
	pitch_pivot.rotation.x = pitch_rad

	weapon_manager.step(delta, fire_held, _fire_queued and can_shoot, _alt_fire_queued and can_shoot)
	_fire_queued = false
	_alt_fire_queued = false


func get_hitbox_rids() -> Array[RID]:
	return [player_hitbox.get_rid()]


func receive_hit(raw_damage: float, armor_pen: float, is_headshot: bool, _is_wallbang: bool, weapon_name: String, attacker_name: String) -> bool:
	if health.is_dead:
		return false
	health.apply_damage(raw_damage, armor_pen, is_headshot)
	movement.apply_tag(0.60, 0.25)
	SoundSynth.play_2d("body_hit", -7.0, 0.05)
	if health.is_dead:
		EventBus.kill_feed_entry.emit(attacker_name, "Player", weapon_name, is_headshot, false)
		_respawn_timer = 1.2
		return true
	return false


func respawn() -> void:
	global_position = spawn_position
	movement.reset_state()
	health.reset_health()
	weapon_manager.reset_ammo()
	EventBus.player_health_changed.emit(health.hp, health.armor)


func _on_footstep(_pos: Vector3) -> void:
	SoundSynth.play_2d("footstep", -16.0, 0.08)


func _on_damaged(_amount: int, hp_remaining: int, armor_remaining: int) -> void:
	EventBus.player_health_changed.emit(hp_remaining, armor_remaining)


func _on_died() -> void:
	weapon_manager.set_scoped(false)
