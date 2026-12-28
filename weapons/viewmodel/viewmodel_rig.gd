class_name ViewmodelRig
extends Node3D
## Viewmodel estilizado em Layer 2 (renderizado via SubViewport sem clipping nas paredes).

const CEL_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const VIEWMODEL_LAYER := 2

var _weapon_pivot: Node3D
var _model_holder: Node3D
var _muzzle_flash: MeshInstance3D
var _muzzle_timer: float = 0.0
var _recoil_kick: float = 0.0
var _slash_anim: float = 0.0
var _reload_anim: float = 0.0
var _deploy_anim: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _base_pos := Vector3(0.28, -0.24, -0.44)
var _current_style: String = "ak47"


func _ready() -> void:
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "WeaponPivot"
	_weapon_pivot.position = _base_pos
	add_child(_weapon_pivot)

	_model_holder = Node3D.new()
	_model_holder.name = "ModelHolder"
	_weapon_pivot.add_child(_model_holder)

	_build_arms()
	_build_muzzle_flash()
	equip_weapon(WeaponRegistry.get_by_slot(1))


func _process(delta: float) -> void:
	if _weapon_pivot == null:
		return

	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(delta * 10.0, 1.0))
	_recoil_kick = maxf(0.0, _recoil_kick - delta * 6.5)
	_slash_anim = maxf(0.0, _slash_anim - delta * 4.5)
	_reload_anim = maxf(0.0, _reload_anim - delta * 1.4)
	_deploy_anim = maxf(0.0, _deploy_anim - delta * 3.0)

	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		_muzzle_flash.visible = _muzzle_timer > 0.0

	var bob := Vector3(sin(_bob_phase) * 0.008, absf(cos(_bob_phase)) * -0.010, 0.0)
	var kick := Vector3(0.0, _recoil_kick * 0.018, _recoil_kick * 0.095)
	var reload_drop := Vector3(0.0, -sin(_reload_anim * PI) * 0.16, 0.0)
	var deploy_drop := Vector3(0.0, -_deploy_anim * 0.22, 0.0)
	var sway := Vector3(-_sway_offset.x * 0.025, _sway_offset.y * 0.025, 0.0)

	_weapon_pivot.position = _base_pos + bob + kick + reload_drop + deploy_drop + sway

	var rot_x := _recoil_kick * 0.14 - sin(_reload_anim * PI) * 0.55 - _deploy_anim * 0.4
	var rot_y := _sway_offset.x * 0.04
	var rot_z := 0.0
	if _current_style == "katana" and _slash_anim > 0.0:
		var s := sin(_slash_anim * PI)
		rot_z = -s * 1.35
		rot_x -= s * 0.45
		_weapon_pivot.position.x -= s * 0.22

	_weapon_pivot.rotation = Vector3(rot_x, rot_y, rot_z)


func add_sway(mouse_delta: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x + mouse_delta.x * 0.003, -0.8, 0.8)
	_sway_offset.y = clampf(_sway_offset.y + mouse_delta.y * 0.003, -0.8, 0.8)


func update_bob(horizontal_speed: float, delta: float) -> void:
	if horizontal_speed > 1.2:
		_bob_phase += delta * clampf(horizontal_speed * 2.1, 4.0, 12.0)
	else:
		_bob_phase = lerpf(_bob_phase, 0.0, minf(delta * 5.0, 1.0))


func trigger_fire(is_melee: bool = false) -> void:
	if is_melee:
		_slash_anim = 1.0
		return
	_recoil_kick = minf(1.0, _recoil_kick + 0.72)
	_muzzle_timer = 0.045
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = randf() * TAU
		var s := randf_range(0.85, 1.3)
		_muzzle_flash.scale = Vector3(s, s, s)


func trigger_reload() -> void:
	_reload_anim = 1.0


func equip_weapon(weapon: WeaponData) -> void:
	if weapon == null or _model_holder == null:
		return
	_current_style = weapon.viewmodel_style
	_deploy_anim = 1.0
	_reload_anim = 0.0
	_recoil_kick = 0.0

	for c in _model_holder.get_children():
		c.queue_free()

	match weapon.viewmodel_style:
		"ak47":
			_build_ak47(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.035, -0.68)
		"awp":
			_build_awp(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.03, -0.92)
		"deagle":
			_build_deagle(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.045, -0.34)
		"katana":
			_build_katana(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.visible = false
		_:
			_build_ak47(weapon.primary_color, weapon.accent_color)


func _build_arms() -> void:
	var sleeve_mat := _make_cel_mat(Color(0.14, 0.17, 0.28), Color(0.55, 0.65, 0.95))
	var glove_mat := _make_cel_mat(Color(0.22, 0.24, 0.30), Color(0.85, 0.88, 0.95))
	_add_box(_weapon_pivot, Vector3(0.09, 0.09, 0.36), Vector3(0.06, -0.10, 0.12), Vector3(0.12, -0.18, 0.0), sleeve_mat)
	_add_box(_weapon_pivot, Vector3(0.085, 0.085, 0.10), Vector3(0.02, -0.05, -0.05), Vector3.ZERO, glove_mat)
	_add_box(_weapon_pivot, Vector3(0.08, 0.08, 0.30), Vector3(-0.14, -0.09, -0.10), Vector3(0.15, 0.55, 0.0), sleeve_mat)


func _build_muzzle_flash() -> void:
	_muzzle_flash = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.14, 0.08)
	_muzzle_flash.mesh = mesh
	_muzzle_flash.layers = VIEWMODEL_LAYER
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.68, 0.18)
	mat.emission_energy_multiplier = 3.2
	_muzzle_flash.material_override = mat
	_muzzle_flash.position = Vector3(0.0, 0.035, -0.68)
	_muzzle_flash.visible = false
	_weapon_pivot.add_child(_muzzle_flash)


func _build_ak47(primary: Color, accent: Color) -> void:
	var metal := _make_cel_mat(primary, Color(0.85, 0.90, 1.0))
	var wood := _make_cel_mat(accent, Color(1.0, 0.82, 0.62))
	_add_box(_model_holder, Vector3(0.055, 0.085, 0.42), Vector3(0.0, 0.02, -0.16), Vector3.ZERO, metal)
	_add_box(_model_holder, Vector3(0.05, 0.06, 0.22), Vector3(0.0, 0.02, -0.44), Vector3.ZERO, wood)
	_add_box(_model_holder, Vector3(0.025, 0.025, 0.26), Vector3(0.0, 0.035, -0.56), Vector3.ZERO, metal)
	_add_box(_model_holder, Vector3(0.036, 0.16, 0.075), Vector3(0.0, -0.09, -0.22), Vector3(0.32, 0.0, 0.0), wood)
	_add_box(_model_holder, Vector3(0.045, 0.075, 0.20), Vector3(0.0, 0.0, 0.12), Vector3(-0.08, 0.0, 0.0), wood)
	_add_box(_model_holder, Vector3(0.018, 0.04, 0.018), Vector3(0.0, 0.065, -0.62), Vector3.ZERO, metal)


func _build_awp(primary: Color, accent: Color) -> void:
	var body_mat := _make_cel_mat(primary, Color(0.75, 1.0, 0.95))
	var dark_mat := _make_cel_mat(Color(0.11, 0.13, 0.17), Color(0.65, 0.85, 1.0))
	var lens_mat := _make_cel_mat(accent, Color(0.4, 1.0, 1.0), 2.2)
	_add_box(_model_holder, Vector3(0.06, 0.09, 0.56), Vector3(0.0, 0.01, -0.14), Vector3.ZERO, body_mat)
	_add_box(_model_holder, Vector3(0.028, 0.028, 0.52), Vector3(0.0, 0.035, -0.66), Vector3.ZERO, dark_mat)
	_add_box(_model_holder, Vector3(0.048, 0.048, 0.26), Vector3(0.0, 0.09, -0.22), Vector3.ZERO, dark_mat)
	_add_box(_model_holder, Vector3(0.056, 0.056, 0.03), Vector3(0.0, 0.09, -0.35), Vector3.ZERO, lens_mat)
	_add_box(_model_holder, Vector3(0.05, 0.09, 0.09), Vector3(0.0, -0.06, -0.26), Vector3.ZERO, dark_mat)


func _build_deagle(primary: Color, accent: Color) -> void:
	var slide := _make_cel_mat(primary, Color(1.0, 1.0, 1.0))
	var grip := _make_cel_mat(accent, Color(0.7, 0.78, 0.95))
	_add_box(_model_holder, Vector3(0.046, 0.055, 0.28), Vector3(0.0, 0.045, -0.18), Vector3.ZERO, slide)
	_add_box(_model_holder, Vector3(0.038, 0.12, 0.055), Vector3(0.0, -0.04, -0.07), Vector3(0.24, 0.0, 0.0), grip)
	_add_box(_model_holder, Vector3(0.02, 0.025, 0.025), Vector3(0.0, 0.08, -0.30), Vector3.ZERO, grip)


func _build_katana(blade_col: Color, handle_col: Color) -> void:
	var blade := _make_cel_mat(blade_col, Color(1.0, 1.0, 1.0), 0.35)
	var guard := _make_cel_mat(Color(0.92, 0.74, 0.24), Color(1.0, 0.95, 0.6))
	var handle := _make_cel_mat(handle_col, Color(1.0, 0.5, 0.65))
	_add_box(_model_holder, Vector3(0.032, 0.038, 0.24), Vector3(0.02, -0.02, -0.02), Vector3(0.28, -0.12, -0.18), handle)
	_add_box(_model_holder, Vector3(0.095, 0.018, 0.065), Vector3(0.01, 0.015, -0.13), Vector3(0.28, -0.12, -0.18), guard)
	_add_box(_model_holder, Vector3(0.014, 0.042, 0.68), Vector3(-0.04, 0.11, -0.44), Vector3(0.28, -0.12, -0.18), blade)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.layers = VIEWMODEL_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _make_cel_mat(color: Color, rim: Color, emission_strength: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_SHADER
	mat.set_shader_parameter("albedo_color", color)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", 0.55)
	mat.set_shader_parameter("emission_color", color)
	mat.set_shader_parameter("emission_strength", emission_strength)

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_width_px", 1.5)
	outline.set_shader_parameter("use_vertex_color_normals", false)
	mat.next_pass = outline
	return mat
