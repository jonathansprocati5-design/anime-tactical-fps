class_name ViewmodelRig
extends Node3D
## Viewmodel estilizado em Layer 2 (SubViewport sem clipping) integrando:
## - Requisito 2 (Chanfro em peças da arma)
## - Requisito 10 (Anisotropia no metal escovado e lâmina da Katana)
## - Requisito 11 (Desgaste de borda)
## - Requisito 12 (Mira Holográfica 3D com paralaxe colimada na AK-47 + ADS suave)
## - Requisito 13 (Recuo por Mola / SpringRecoil físico)
## - Requisito 17 (Distorção de Calor / Heat Haze no cano após disparos contínuos)

const CEL_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const HOLO_SHADER: Shader = preload("res://shaders/holographic_sight.gdshader")
const HEAT_HAZE_SHADER: Shader = preload("res://shaders/heat_haze.gdshader")
const VIEWMODEL_LAYER := 2

var spring_recoil: SpringRecoil = SpringRecoil.new()
var is_ads: bool = false
var barrel_heat: float = 0.0
var holo_lens_mesh: MeshInstance3D = null

var _weapon_pivot: Node3D
var _model_holder: Node3D
var _muzzle_flash: MeshInstance3D
var _barrel_heat_quad: MeshInstance3D
var _barrel_heat_mat: ShaderMaterial
var _muzzle_timer: float = 0.0
var _slash_anim: float = 0.0
var _reload_anim: float = 0.0
var _deploy_anim: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _ads_blend: float = 0.0
var _base_pos := Vector3(0.28, -0.24, -0.44)
var _ads_pos := Vector3(0.0, -0.105, -0.32)
var _current_style: String = "ak47"


func _ready() -> void:
	spring_recoil.configure(210.0, 19.0, 260.0, 22.0)

	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "WeaponPivot"
	_weapon_pivot.position = _base_pos
	add_child(_weapon_pivot)

	_model_holder = Node3D.new()
	_model_holder.name = "ModelHolder"
	_weapon_pivot.add_child(_model_holder)

	_build_arms()
	_build_muzzle_flash()
	_build_barrel_heat_haze()
	equip_weapon(WeaponRegistry.get_by_slot(1))


func _process(delta: float) -> void:
	if _weapon_pivot == null:
		return

	spring_recoil.step(delta)
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(delta * 10.0, 1.0))
	_slash_anim = maxf(0.0, _slash_anim - delta * 4.5)
	_reload_anim = maxf(0.0, _reload_anim - delta * 1.4)
	_deploy_anim = maxf(0.0, _deploy_anim - delta * 3.0)

	var target_ads := 1.0 if (is_ads and _current_style == "ak47") else 0.0
	_ads_blend = lerpf(_ads_blend, target_ads, minf(delta * 14.0, 1.0))

	# Resfriamento progressivo do cano e controle do Heat Haze (Requisito 17)
	barrel_heat = maxf(0.0, barrel_heat - delta * 0.24)
	if _barrel_heat_quad != null and _barrel_heat_mat != null:
		var haze_alpha := smoothstep(0.18, 0.95, barrel_heat)
		_barrel_heat_quad.visible = haze_alpha > 0.02 and _current_style != "katana"
		_barrel_heat_mat.set_shader_parameter("intensity", haze_alpha * 1.15)

	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		_muzzle_flash.visible = _muzzle_timer > 0.0

	var sway_scale := lerpf(1.0, 0.22, _ads_blend)
	var bob_scale := lerpf(1.0, 0.20, _ads_blend)
	var bob := Vector3(sin(_bob_phase) * 0.008, absf(cos(_bob_phase)) * -0.010, 0.0) * bob_scale
	var spring_pos := spring_recoil.current_pos
	var reload_drop := Vector3(0.0, -sin(_reload_anim * PI) * 0.16, 0.0)
	var deploy_drop := Vector3(0.0, -_deploy_anim * 0.22, 0.0)
	var sway := Vector3(-_sway_offset.x * 0.025, _sway_offset.y * 0.025, 0.0) * sway_scale

	var anchor := _base_pos.lerp(_ads_pos, _ads_blend)
	_weapon_pivot.position = anchor + bob + spring_pos + reload_drop + deploy_drop + sway

	var rot_x := deg_to_rad(spring_recoil.current_rot.x) - sin(_reload_anim * PI) * 0.55 - _deploy_anim * 0.4
	var rot_y := deg_to_rad(spring_recoil.current_rot.y) + _sway_offset.x * 0.04 * sway_scale
	var rot_z := deg_to_rad(spring_recoil.current_rot.z)
	if _current_style == "katana" and _slash_anim > 0.0:
		var s := sin(_slash_anim * PI)
		rot_z = -s * 1.35
		rot_x -= s * 0.45
		_weapon_pivot.position.x -= s * 0.22

	_weapon_pivot.rotation = Vector3(rot_x, rot_y, rot_z)


func set_ads(enabled: bool) -> void:
	is_ads = enabled and _current_style == "ak47"


func add_sway(mouse_delta: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x + mouse_delta.x * 0.003, -0.8, 0.8)
	_sway_offset.y = clampf(_sway_offset.y + mouse_delta.y * 0.003, -0.8, 0.8)


func update_bob(horizontal_speed: float, delta: float) -> void:
	if horizontal_speed > 1.2:
		_bob_phase += delta * clampf(horizontal_speed * 2.1, 4.0, 12.0)
	else:
		_bob_phase = lerpf(_bob_phase, 0.0, minf(delta * 5.0, 1.0))


func trigger_fire(is_melee: bool = false, recoil_scale: float = 1.0) -> void:
	if is_melee:
		_slash_anim = 1.0
		return

	# Requisito 13: Impulso físico no oscilador massa-mola-amortecedor
	var roll_sign := -1.0 if randf() < 0.5 else 1.0
	var rot_imp := Vector3(115.0 * recoil_scale, randf_range(-24.0, 24.0) * recoil_scale, roll_sign * 34.0 * recoil_scale)
	var pos_imp := Vector3(0.0, 0.16 * recoil_scale, 1.15 * recoil_scale)
	if is_ads:
		rot_imp *= 0.55
		pos_imp *= 0.65
	spring_recoil.add_impulse(rot_imp, pos_imp)

	# Aquece o cano para ativar distorção de calor (Heat Haze)
	barrel_heat = minf(1.0, barrel_heat + 0.22 * recoil_scale)

	_muzzle_timer = 0.045
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = randf() * TAU
		var s := randf_range(0.85, 1.3)
		_muzzle_flash.scale = Vector3(s, s, s)


func trigger_reload() -> void:
	_reload_anim = 1.0
	is_ads = false


func equip_weapon(weapon: WeaponData) -> void:
	if weapon == null or _model_holder == null:
		return
	_current_style = weapon.viewmodel_style
	_deploy_anim = 1.0
	_reload_anim = 0.0
	is_ads = false
	barrel_heat = 0.0
	holo_lens_mesh = null
	spring_recoil.reset()

	for c in _model_holder.get_children():
		c.queue_free()

	match weapon.viewmodel_style:
		"ak47":
			_build_ak47(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.035, -0.68)
			_barrel_heat_quad.position = Vector3(0.0, 0.10, -0.54)
		"awp":
			_build_awp(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.03, -0.92)
			_barrel_heat_quad.position = Vector3(0.0, 0.10, -0.74)
		"deagle":
			_build_deagle(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.position = Vector3(0.0, 0.045, -0.34)
			_barrel_heat_quad.position = Vector3(0.0, 0.10, -0.26)
		"katana":
			_build_katana(weapon.primary_color, weapon.accent_color)
			_muzzle_flash.visible = false
			_barrel_heat_quad.visible = false
		_:
			_build_ak47(weapon.primary_color, weapon.accent_color)


func _build_arms() -> void:
	var sleeve_mat := _make_cel_mat(Color(0.14, 0.17, 0.28), Color(0.55, 0.65, 0.95), 0.15, 0.15, 0.2)
	var glove_mat := _make_cel_mat(Color(0.22, 0.24, 0.30), Color(0.85, 0.88, 0.95), 0.25, 0.20, 0.3)
	_add_beveled(_weapon_pivot, Vector3(0.09, 0.09, 0.36), Vector3(0.06, -0.10, 0.12), Vector3(0.12, -0.18, 0.0), sleeve_mat, 0.012)
	_add_beveled(_weapon_pivot, Vector3(0.085, 0.085, 0.10), Vector3(0.02, -0.05, -0.05), Vector3.ZERO, glove_mat, 0.012)
	_add_beveled(_weapon_pivot, Vector3(0.08, 0.08, 0.30), Vector3(-0.14, -0.09, -0.10), Vector3(0.15, 0.55, 0.0), sleeve_mat, 0.012)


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


func _build_barrel_heat_haze() -> void:
	_barrel_heat_quad = MeshInstance3D.new()
	_barrel_heat_quad.name = "BarrelHeatHaze"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.14)
	_barrel_heat_quad.mesh = qm
	_barrel_heat_quad.layers = VIEWMODEL_LAYER
	_barrel_heat_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrel_heat_mat = ShaderMaterial.new()
	_barrel_heat_mat.shader = HEAT_HAZE_SHADER
	_barrel_heat_mat.set_shader_parameter("distortion_strength", 0.010)
	_barrel_heat_mat.set_shader_parameter("rise_speed", 3.2)
	_barrel_heat_mat.set_shader_parameter("intensity", 0.0)
	_barrel_heat_quad.material_override = _barrel_heat_mat
	_barrel_heat_quad.position = Vector3(0.0, 0.10, -0.54)
	_barrel_heat_quad.visible = false
	_weapon_pivot.add_child(_barrel_heat_quad)


func _build_ak47(primary: Color, accent: Color) -> void:
	var metal := _make_cel_mat(primary, Color(0.85, 0.90, 1.0), 0.78, 0.72, 0.55)
	var wood := _make_cel_mat(accent, Color(1.0, 0.82, 0.62), 0.15, 0.15, 0.25)
	var sight_frame := _make_cel_mat(Color(0.10, 0.12, 0.17), Color(0.35, 0.92, 1.0), 0.7, 0.6, 0.6)

	_add_beveled(_model_holder, Vector3(0.055, 0.085, 0.42), Vector3(0.0, 0.02, -0.16), Vector3.ZERO, metal, 0.008)
	_add_beveled(_model_holder, Vector3(0.05, 0.06, 0.22), Vector3(0.0, 0.02, -0.44), Vector3.ZERO, wood, 0.007)
	_add_beveled(_model_holder, Vector3(0.025, 0.025, 0.26), Vector3(0.0, 0.035, -0.56), Vector3.ZERO, metal, 0.004)
	_add_beveled(_model_holder, Vector3(0.036, 0.16, 0.075), Vector3(0.0, -0.09, -0.22), Vector3(0.32, 0.0, 0.0), wood, 0.006)
	_add_beveled(_model_holder, Vector3(0.045, 0.075, 0.20), Vector3(0.0, 0.0, 0.12), Vector3(-0.08, 0.0, 0.0), wood, 0.007)
	_add_beveled(_model_holder, Vector3(0.018, 0.04, 0.018), Vector3(0.0, 0.065, -0.62), Vector3.ZERO, metal, 0.003)

	# Requisito 12: Carcaça e Lente Óptica da Mira Holográfica 3D no trilho superior
	var holo_root := Node3D.new()
	holo_root.name = "HolographicSight"
	holo_root.position = Vector3(0.0, 0.095, -0.16)
	_model_holder.add_child(holo_root)

	# Base e moldura chanfrada da mira holográfica
	_add_beveled(holo_root, Vector3(0.058, 0.016, 0.092), Vector3(0.0, -0.022, 0.0), Vector3.ZERO, sight_frame, 0.003)
	_add_beveled(holo_root, Vector3(0.009, 0.052, 0.062), Vector3(-0.028, 0.008, 0.0), Vector3.ZERO, sight_frame, 0.002)
	_add_beveled(holo_root, Vector3(0.009, 0.052, 0.062), Vector3(0.028, 0.008, 0.0), Vector3.ZERO, sight_frame, 0.002)
	_add_beveled(holo_root, Vector3(0.065, 0.009, 0.062), Vector3(0.0, 0.036, 0.0), Vector3.ZERO, sight_frame, 0.002)

	# Lente com shader holográfico colimado por paralaxe
	holo_lens_mesh = MeshInstance3D.new()
	holo_lens_mesh.name = "HoloLens"
	var lens_quad := QuadMesh.new()
	lens_quad.size = Vector2(0.048, 0.044)
	holo_lens_mesh.mesh = lens_quad
	holo_lens_mesh.position = Vector3(0.0, 0.010, -0.005)
	holo_lens_mesh.layers = VIEWMODEL_LAYER
	holo_lens_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holo_mat := ShaderMaterial.new()
	holo_mat.shader = HOLO_SHADER
	holo_mat.set_shader_parameter("reticle_color", Color(0.18, 0.96, 1.0, 1.0))
	holo_mat.set_shader_parameter("reticle_brightness", 2.8)
	holo_mat.set_shader_parameter("parallax_scale", 0.55)
	holo_lens_mesh.material_override = holo_mat
	holo_root.add_child(holo_lens_mesh)


func _build_awp(primary: Color, accent: Color) -> void:
	var body_mat := _make_cel_mat(primary, Color(0.75, 1.0, 0.95), 0.35, 0.30, 0.40)
	var dark_mat := _make_cel_mat(Color(0.11, 0.13, 0.17), Color(0.65, 0.85, 1.0), 0.82, 0.80, 0.55)
	var lens_mat := _make_cel_mat(accent, Color(0.4, 1.0, 1.0), 0.2, 0.2, 0.1, 2.2)
	_add_beveled(_model_holder, Vector3(0.06, 0.09, 0.56), Vector3(0.0, 0.01, -0.14), Vector3.ZERO, body_mat, 0.008)
	_add_beveled(_model_holder, Vector3(0.028, 0.028, 0.52), Vector3(0.0, 0.035, -0.66), Vector3.ZERO, dark_mat, 0.004)
	_add_beveled(_model_holder, Vector3(0.048, 0.048, 0.26), Vector3(0.0, 0.09, -0.22), Vector3.ZERO, dark_mat, 0.006)
	_add_beveled(_model_holder, Vector3(0.056, 0.056, 0.03), Vector3(0.0, 0.09, -0.35), Vector3.ZERO, lens_mat, 0.004)
	_add_beveled(_model_holder, Vector3(0.05, 0.09, 0.09), Vector3(0.0, -0.06, -0.26), Vector3.ZERO, dark_mat, 0.006)


func _build_deagle(primary: Color, accent: Color) -> void:
	var slide := _make_cel_mat(primary, Color(1.0, 1.0, 1.0), 0.90, 0.95, 0.60)
	var grip := _make_cel_mat(accent, Color(0.7, 0.78, 0.95), 0.3, 0.25, 0.35)
	_add_beveled(_model_holder, Vector3(0.046, 0.055, 0.28), Vector3(0.0, 0.045, -0.18), Vector3.ZERO, slide, 0.007)
	_add_beveled(_model_holder, Vector3(0.038, 0.12, 0.055), Vector3(0.0, -0.04, -0.07), Vector3(0.24, 0.0, 0.0), grip, 0.005)
	_add_beveled(_model_holder, Vector3(0.02, 0.025, 0.025), Vector3(0.0, 0.08, -0.30), Vector3.ZERO, grip, 0.003)


func _build_katana(blade_col: Color, handle_col: Color) -> void:
	# Alta anisotropia na lâmina polida da Katana (Requisito 10)
	var blade := _make_cel_mat(blade_col, Color(1.0, 1.0, 1.0), 0.95, 1.25, 0.65, 0.35)
	var guard := _make_cel_mat(Color(0.92, 0.74, 0.24), Color(1.0, 0.95, 0.6), 0.75, 0.70, 0.5)
	var handle := _make_cel_mat(handle_col, Color(1.0, 0.5, 0.65), 0.2, 0.15, 0.2)
	_add_beveled(_model_holder, Vector3(0.032, 0.038, 0.24), Vector3(0.02, -0.02, -0.02), Vector3(0.28, -0.12, -0.18), handle, 0.005)
	_add_beveled(_model_holder, Vector3(0.095, 0.018, 0.065), Vector3(0.01, 0.015, -0.13), Vector3(0.28, -0.12, -0.18), guard, 0.004)
	_add_beveled(_model_holder, Vector3(0.014, 0.042, 0.68), Vector3(-0.04, 0.11, -0.44), Vector3(0.28, -0.12, -0.18), blade, 0.003)


func _add_beveled(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material, bevel: float = 0.006) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BeveledMeshBuilder.create_beveled_box(size, bevel)
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.layers = VIEWMODEL_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _make_cel_mat(
	color: Color,
	rim: Color,
	aniso: float = 0.55,
	aniso_strength: float = 0.45,
	edge_wear: float = 0.40,
	emission_strength: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_SHADER
	mat.set_shader_parameter("albedo_color", color)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", 0.55)
	mat.set_shader_parameter("anisotropy", aniso)
	mat.set_shader_parameter("anisotropy_strength", aniso_strength)
	mat.set_shader_parameter("edge_wear_strength", edge_wear)
	mat.set_shader_parameter("emission_color", color)
	mat.set_shader_parameter("emission_strength", emission_strength)

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_width_px", 1.5)
	outline.set_shader_parameter("use_vertex_color_normals", false)
	mat.next_pass = outline
	return mat
