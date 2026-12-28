class_name CsMovementParams
extends Resource
## Constantes físicas calibradas estilo Source/CS (1m ≈ 39.37 Hammer Units).

@export var gravity: float = 20.32
@export var jump_velocity: float = 7.67

@export var ground_accel: float = 5.5
@export var friction: float = 5.2
@export var stop_speed: float = 2.03

@export var air_accel: float = 12.0
@export var air_wish_cap: float = 0.76
@export var max_bhop_speed: float = 7.8

@export var walk_speed_ratio: float = 0.52
@export var crouch_speed_ratio: float = 0.34
@export var accurate_speed_ratio: float = 0.34

@export var stand_height: float = 1.8
@export var crouch_height: float = 1.35
@export var collider_width: float = 0.8
@export var eye_height_stand: float = 1.62
@export var eye_height_crouch: float = 1.17
@export var crouch_lerp_speed: float = 12.0

@export var max_step_height: float = 0.45
@export var jump_buffer_ticks: int = 2
