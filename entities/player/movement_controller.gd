class_name MovementController
extends Node
## Física customizada estilo Source/CS no _physics_process:
## aceleração, fricção, counter-strafe, air-strafe (bhop), agachamento com teto e stair-stepping.

signal footstep_triggered(world_pos: Vector3)

@export var params: CsMovementParams

var body: CharacterBody3D = null
var move_collider: CollisionShape3D = null
var box_shape: BoxShape3D = null
var ceiling_check: ShapeCast3D = null

var is_crouching: bool = false
var current_height: float = 1.8
var current_eye_height: float = 1.62
var _crouch_stamina: float = 1.0
var _jump_buffer: int = 0
var _was_on_floor: bool = true
var _step_distance_accum: float = 0.0
var _tag_multiplier: float = 1.0
var _tag_timer: float = 0.0


func setup(
	target_body: CharacterBody3D,
	target_collider: CollisionShape3D,
	target_ceiling_check: ShapeCast3D
) -> void:
	body = target_body
	move_collider = target_collider
	ceiling_check = target_ceiling_check
	if params == null:
		params = CsMovementParams.new()
	current_height = params.stand_height
	current_eye_height = params.eye_height_stand
	if move_collider != null and move_collider.shape is BoxShape3D:
		box_shape = move_collider.shape as BoxShape3D
		box_shape.size = Vector3(params.collider_width, params.stand_height, params.collider_width)
		move_collider.position = Vector3(0.0, params.stand_height * 0.5, 0.0)


func apply_tag(speed_factor: float = 0.55, duration: float = 0.35) -> void:
	_tag_multiplier = minf(_tag_multiplier, clampf(speed_factor, 0.25, 1.0))
	_tag_timer = maxf(_tag_timer, duration)


func reset_state() -> void:
	if body != null:
		body.velocity = Vector3.ZERO
	is_crouching = false
	_crouch_stamina = 1.0
	_jump_buffer = 0
	_tag_multiplier = 1.0
	_tag_timer = 0.0
	_step_distance_accum = 0.0
	current_height = params.stand_height
	current_eye_height = params.eye_height_stand
	_apply_collider_height(current_height)


func get_horizontal_speed() -> float:
	if body == null:
		return 0.0
	return Vector2(body.velocity.x, body.velocity.z).length()


func step(
	dt: float,
	wish_input_2d: Vector2,
	yaw_rad: float,
	jump_pressed: bool,
	crouch_held: bool,
	walk_held: bool,
	weapon_max_speed: float
) -> void:
	if body == null or params == null:
		return

	if _tag_timer > 0.0:
		_tag_timer = maxf(0.0, _tag_timer - dt)
		if _tag_timer <= 0.0:
			_tag_multiplier = 1.0

	if jump_pressed:
		_jump_buffer = params.jump_buffer_ticks
	elif _jump_buffer > 0:
		_jump_buffer -= 1

	_update_crouch(dt, crouch_held)

	# Direção desejada alinhada ao yaw da câmera (CharacterBody3D nunca rotaciona)
	var basis_yaw := Basis(Vector3.UP, yaw_rad)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()

	var wish_dir := (right * wish_input_2d.x + forward * (-wish_input_2d.y))
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var max_speed := weapon_max_speed * _tag_multiplier
	if is_crouching:
		max_speed *= params.crouch_speed_ratio
	elif walk_held:
		max_speed *= params.walk_speed_ratio

	var on_floor := body.is_on_floor()

	if on_floor and not _was_on_floor:
		# Cap leve de velocidade ao aterrissar para bhop balanceado
		var hvel := Vector2(body.velocity.x, body.velocity.z)
		if hvel.length() > params.max_bhop_speed:
			hvel = hvel.normalized() * params.max_bhop_speed
			body.velocity.x = hvel.x
			body.velocity.z = hvel.y

	if on_floor and _jump_buffer > 0:
		body.velocity.y = params.jump_velocity
		_jump_buffer = 0
		on_floor = false

	if on_floor:
		_apply_friction(dt)
		_accelerate(wish_dir, max_speed, params.ground_accel, dt)
	else:
		body.velocity.y -= params.gravity * dt
		var air_wish_speed := minf(max_speed, params.air_wish_cap)
		if wish_dir.length_squared() > 0.0001:
			_air_accelerate(wish_dir, air_wish_speed, params.air_accel, dt)

	# Stair-stepping apenas no chão e com deslocamento horizontal significativo
	var h_vel_before := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if on_floor and h_vel_before.length_squared() > 0.01:
		_try_step_up(h_vel_before * dt)

	body.move_and_slide()

	# Emissão tática de passos apenas correndo
	var now_on_floor := body.is_on_floor()
	var h_speed := get_horizontal_speed()
	if now_on_floor and not walk_held and not is_crouching and h_speed > 2.6:
		_step_distance_accum += h_speed * dt
		if _step_distance_accum >= 2.05:
			_step_distance_accum = 0.0
			footstep_triggered.emit(body.global_position)
	else:
		_step_distance_accum = minf(_step_distance_accum, 1.2)

	_was_on_floor = now_on_floor


func _apply_friction(dt: float) -> void:
	var vel_h := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var speed := vel_h.length()
	if speed < 0.001:
		body.velocity.x = 0.0
		body.velocity.z = 0.0
		return

	var control := maxf(speed, params.stop_speed)
	var drop := control * params.friction * dt
	var new_speed := maxf(speed - drop, 0.0) / speed
	body.velocity.x *= new_speed
	body.velocity.z *= new_speed


func _accelerate(wish_dir: Vector3, wish_speed: float, accel: float, dt: float) -> void:
	if wish_dir.length_squared() < 0.0001:
		return
	var current_speed := body.velocity.dot(wish_dir)
	var add_speed := wish_speed - current_speed
	if add_speed <= 0.0:
		return
	var accel_speed := minf(accel * dt * wish_speed, add_speed)
	body.velocity.x += wish_dir.x * accel_speed
	body.velocity.z += wish_dir.z * accel_speed


func _air_accelerate(wish_dir: Vector3, wish_speed_capped: float, accel: float, dt: float) -> void:
	var current_speed := body.velocity.dot(wish_dir)
	var add_speed := wish_speed_capped - current_speed
	if add_speed <= 0.0:
		return
	var accel_speed := minf(accel * wish_speed_capped * dt * 10.0, add_speed)
	body.velocity.x += wish_dir.x * accel_speed
	body.velocity.z += wish_dir.z * accel_speed


func _update_crouch(dt: float, crouch_held: bool) -> void:
	var wants_crouch := crouch_held
	if not wants_crouch and is_crouching and _is_ceiling_blocked():
		wants_crouch = true

	if wants_crouch != is_crouching:
		is_crouching = wants_crouch
		if is_crouching:
			_crouch_stamina = maxf(0.25, _crouch_stamina - 0.15)
	else:
		_crouch_stamina = minf(1.0, _crouch_stamina + dt * 1.4)

	var target_h := params.crouch_height if is_crouching else params.stand_height
	var target_eye := params.eye_height_crouch if is_crouching else params.eye_height_stand
	var lerp_rate := params.crouch_lerp_speed * _crouch_stamina

	# Em testes ou agachamento imediato, convergência rápida
	current_height = move_toward(current_height, target_h, lerp_rate * dt)
	current_eye_height = move_toward(current_eye_height, target_eye, lerp_rate * dt)
	_apply_collider_height(target_h if is_crouching else current_height)


func force_crouch_state(crouched: bool) -> void:
	if crouched:
		is_crouching = true
		current_height = params.crouch_height
		current_eye_height = params.eye_height_crouch
		_apply_collider_height(params.crouch_height)
	elif not _is_ceiling_blocked():
		is_crouching = false
		current_height = params.stand_height
		current_eye_height = params.eye_height_stand
		_apply_collider_height(params.stand_height)


func _apply_collider_height(h: float) -> void:
	if box_shape != null and move_collider != null:
		box_shape.size.y = h
		move_collider.position.y = h * 0.5


func _is_ceiling_blocked() -> bool:
	if ceiling_check == null:
		return false
	ceiling_check.force_shapecast_update()
	return ceiling_check.is_colliding()


func _try_step_up(motion: Vector3) -> void:
	var xf := body.global_transform
	if not body.test_move(xf, motion):
		return

	var up_vec := Vector3.UP * params.max_step_height
	if body.test_move(xf, up_vec):
		return

	var xf_up := xf.translated(up_vec)
	if body.test_move(xf_up, motion):
		return

	var xf_fwd := xf_up.translated(motion)
	var col := KinematicCollision3D.new()
	if body.test_move(xf_fwd, -up_vec, col):
		var drop := col.get_travel()
		if col.get_normal().y > 0.7:
			body.global_position = xf_fwd.origin + drop
