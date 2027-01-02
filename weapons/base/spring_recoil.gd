class_name SpringRecoil
extends RefCounted
## Requisito 13 (Recuo por Mola / Second-Order Damped Mass-Spring Harmonic Oscillator).
## Simula deslocamento linear (kickback/climb) e angular (pitch/yaw/roll) com rigidez e amortecimento físicos.

var rot_stiffness: float = 180.0
var rot_damping: float = 18.0
var pos_stiffness: float = 220.0
var pos_damping: float = 20.0

var current_rot: Vector3 = Vector3.ZERO
var velocity_rot: Vector3 = Vector3.ZERO
var current_pos: Vector3 = Vector3.ZERO
var velocity_pos: Vector3 = Vector3.ZERO


func configure(p_rot_k: float, p_rot_d: float, p_pos_k: float, p_pos_d: float) -> void:
	rot_stiffness = p_rot_k
	rot_damping = p_rot_d
	pos_stiffness = p_pos_k
	pos_damping = p_pos_d


func add_impulse(rot_impulse_deg: Vector3, pos_impulse_m: Vector3) -> void:
	velocity_rot += rot_impulse_deg
	velocity_pos += pos_impulse_m


func step(dt: float) -> void:
	var clamped_dt := minf(dt, 0.05)
	# Integração semi-implícita de Euler (estável para 64 Hz e render 144+ Hz)
	var acc_rot := -rot_stiffness * current_rot - rot_damping * velocity_rot
	velocity_rot += acc_rot * clamped_dt
	current_rot += velocity_rot * clamped_dt

	var acc_pos := -pos_stiffness * current_pos - pos_damping * velocity_pos
	velocity_pos += acc_pos * clamped_dt
	current_pos += velocity_pos * clamped_dt

	# Elimina micro-oscilações residuais perto do repouso
	if current_rot.length_squared() < 0.000001 and velocity_rot.length_squared() < 0.00001:
		current_rot = Vector3.ZERO
		velocity_rot = Vector3.ZERO
	if current_pos.length_squared() < 0.0000001 and velocity_pos.length_squared() < 0.000001:
		current_pos = Vector3.ZERO
		velocity_pos = Vector3.ZERO


func reset() -> void:
	current_rot = Vector3.ZERO
	velocity_rot = Vector3.ZERO
	current_pos = Vector3.ZERO
	velocity_pos = Vector3.ZERO
