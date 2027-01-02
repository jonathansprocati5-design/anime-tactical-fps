class_name PhysicsProp
extends RigidBody3D
## Requisito 15 (Corpo Rígido / RigidBody3D interativo): caixas e barris táticos chanfrados
## que reagem a impulsos direcionais de disparos, colisões e gravidade.

const CEL_CHAR_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const PHYSICS_PROP_LAYER := 32

var initial_transform: Transform3D


func setup_box(
	prop_name: String,
	pos: Vector3,
	size: Vector3,
	prop_mass: float,
	albedo: Color,
	rim: Color
) -> void:
	name = prop_name
	mass = prop_mass
	collision_layer = PHYSICS_PROP_LAYER
	collision_mask = 1 | PHYSICS_PROP_LAYER
	linear_damp = 0.25
	angular_damp = 0.35

	var phys_mat := PhysicsMaterial.new()
	phys_mat.bounce = 0.22
	phys_mat.friction = 0.72
	physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	add_child(col)

	var mi := MeshInstance3D.new()
	mi.mesh = BeveledMeshBuilder.create_beveled_box(size, minf(size.x, minf(size.y, size.z)) * 0.10)
	mi.material_override = _make_mat(albedo, rim, 0.45, 0.45)
	mi.layers = 1
	add_child(mi)

	position = pos
	initial_transform = transform
	EventBus.reset_bots_requested.connect(reset_prop)


func setup_barrel(
	prop_name: String,
	pos: Vector3,
	radius: float,
	height: float,
	prop_mass: float,
	albedo: Color,
	rim: Color
) -> void:
	name = prop_name
	mass = prop_mass
	collision_layer = PHYSICS_PROP_LAYER
	collision_mask = 1 | PHYSICS_PROP_LAYER
	linear_damp = 0.20
	angular_damp = 0.30

	var phys_mat := PhysicsMaterial.new()
	phys_mat.bounce = 0.28
	phys_mat.friction = 0.65
	physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	col.shape = cyl
	add_child(col)

	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = _make_mat(albedo, rim, 0.78, 0.72)
	mi.layers = 1
	add_child(mi)

	position = pos
	initial_transform = transform
	EventBus.reset_bots_requested.connect(reset_prop)


func reset_prop() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	transform = initial_transform
	sleeping = false


func _make_mat(albedo: Color, rim: Color, aniso: float, aniso_strength: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", 0.55)
	mat.set_shader_parameter("anisotropy", aniso)
	mat.set_shader_parameter("anisotropy_strength", aniso_strength)
	mat.set_shader_parameter("edge_wear_strength", 0.55)

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_width_px", 1.6)
	outline.set_shader_parameter("use_vertex_color_normals", false)
	mat.next_pass = outline
	return mat
