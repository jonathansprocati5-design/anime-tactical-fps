class_name PlayerController
extends CharacterBody3D
## Controlador principal do jogador: conecta Input, MovementController, WeaponManager,
## Câmera Principal (exclui Layer 2) e SubViewport do Viewmodel (apenas Layer 2).

@export var mouse_sensitivity: float = 0.0022
@export var base_fov: float = 74.0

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

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_mouse_captured = true

	EventBus.player_health_changed.emit(health.hp, health.armor)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _mouse_captured:
		var mm := event as InputEventMouseMotion
		var sens := mouse_sensitivity * (0.42 if weapon_manager.is_scoped else 1.0)
		yaw_rad -= mm.relative.x * sens
		pitch_rad = clampf(pitch_rad - mm.relative.y * sens, deg_to_rad(-89.0), deg_to_rad(89.0))
		if viewmodel_rig != null:
			viewmodel_rig.add_sway(mm.relative)

	if event.is_action_pressed("toggle_mouse"):
		_mouse_captured = not _mouse_captured
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and not _mouse_captured and DisplayServer.get_name() != "headless":
		_mouse_captured = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event.is_action_pressed("jump"):
		_jump_queued = true
	if event.is_action_pressed("fire"):
		_fire_queued = true
	if event.is_action_pressed("alt_fire"):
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


func _process(delta: float) -> void:
	# Mantém a câmera do SubViewport do viewmodel travada na câmera principal
	var target_fov := weapon_manager.current_weapon.scoped_fov if (weapon_manager.is_scoped and weapon_manager.current_weapon != null) else base_fov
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
	var crouch_held := Input.is_action_pressed("crouch")
	var walk_held := Input.is_action_pressed("walk")
	var fire_held := Input.is_action_pressed("fire") and _mouse_captured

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

	weapon_manager.step(delta, fire_held, _fire_queued and _mouse_captured, _alt_fire_queued and _mouse_captured)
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
