class_name DestructibleCover
extends StaticBody3D
## Requisito 21 (Destruição Procedural) + Requisito 20 (Fratura de Voronoi) + Requisito 15 (Corpo Rígido).
## Cobertura tática que acumula dano e se fragmenta proceduralmente em células 3D de Voronoi ao redor
## do ponto exato do impacto, gerando estilhaços RigidBody3D com impulso físico e reset via F2.

const CEL_WORLD_SHADER: Shader = preload("res://shaders/cel_world.gdshader")
const PHYSICS_PROP_LAYER := 32

@export var max_hp: float = 90.0
@export var fracture_cells: int = 9

var hp: float = 90.0
var is_destroyed: bool = false
var cover_size: Vector3 = Vector3(2.2, 1.6, 0.28)
var base_color: Color = Color(0.84, 0.68, 0.44)
var spawned_shards: Array[RigidBody3D] = []

var _mesh_node: MeshInstance3D = null
var _col_node: CollisionShape3D = null
var _intact_mat: ShaderMaterial = null
var _shard_mat: ShaderMaterial = null
var _fracture_seed: int = 101


func setup(
	cover_name: String,
	center_pos: Vector3,
	size: Vector3,
	p_max_hp: float,
	albedo: Color,
	surface_data: SurfaceMaterialData,
	p_seed: int = 101
) -> void:
	name = cover_name
	position = center_pos
	cover_size = size
	max_hp = p_max_hp
	hp = p_max_hp
	base_color = albedo
	_fracture_seed = p_seed
	collision_layer = 1
	collision_mask = 0
	set_meta("surface_data", surface_data)

	_intact_mat = _make_world_mat(albedo, albedo.darkened(0.28), Color(0.95, 0.90, 0.80))
	_shard_mat = _make_world_mat(albedo.darkened(0.10), albedo.darkened(0.35), Color(0.96, 0.82, 0.55))

	_col_node = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = cover_size
	_col_node.shape = shape
	add_child(_col_node)

	_mesh_node = MeshInstance3D.new()
	_mesh_node.mesh = BeveledMeshBuilder.create_beveled_box(cover_size, 0.045)
	_mesh_node.material_override = _intact_mat
	_mesh_node.layers = 1
	add_child(_mesh_node)

	EventBus.reset_bots_requested.connect(reset_cover)


func apply_bullet_damage(damage: float, hit_world_pos: Vector3, shot_dir: Vector3) -> bool:
	if is_destroyed:
		return false
	hp = maxf(0.0, hp - damage)
	var dmg_ratio := 1.0 - (hp / maxf(max_hp, 1.0))
	if _intact_mat != null:
		_intact_mat.set_shader_parameter("base_color", base_color.lerp(base_color.darkened(0.32), dmg_ratio))
		_intact_mat.set_shader_parameter("edge_wear_strength", lerpf(0.55, 1.0, dmg_ratio))

	if hp <= 0.0:
		fracture_at(hit_world_pos, shot_dir)
		return true
	return false


func fracture_at(hit_world_pos: Vector3, shot_dir: Vector3) -> Array[RigidBody3D]:
	if is_destroyed:
		return spawned_shards
	is_destroyed = true

	if _mesh_node != null:
		_mesh_node.visible = false
	if _col_node != null:
		_col_node.disabled = true
	collision_layer = 0

	var local_impact := to_local(hit_world_pos)
	var cells := 6 if OS.has_feature("mobile") else fracture_cells
	var shard_defs := VoronoiFracture.fracture_box(cover_size, local_impact, cells, _fracture_seed + int(absf(local_impact.x * 100.0)))

	var parent_root := get_parent()
	if parent_root == null:
		return spawned_shards

	var dir_n := shot_dir.normalized() if shot_dir.length_squared() > 0.001 else Vector3.FORWARD

	for i in range(shard_defs.size()):
		var sd: Dictionary = shard_defs[i]
		var rb := RigidBody3D.new()
		rb.name = "%s_VoronoiShard_%d" % [name, i]
		rb.collision_layer = PHYSICS_PROP_LAYER
		rb.collision_mask = 1 | PHYSICS_PROP_LAYER
		rb.mass = 2.4
		rb.linear_damp = 0.25
		rb.angular_damp = 0.30

		var col := CollisionShape3D.new()
		col.shape = sd["shape"] as ConvexPolygonShape3D
		rb.add_child(col)

		var mi := MeshInstance3D.new()
		mi.mesh = sd["mesh"] as ArrayMesh
		mi.material_override = _shard_mat
		mi.layers = 1
		rb.add_child(mi)

		parent_root.add_child(rb)
		var shard_center_local: Vector3 = sd["center"] as Vector3
		rb.global_transform = Transform3D(global_transform.basis, to_global(shard_center_local))

		var away := (rb.global_position - hit_world_pos)
		var dist := maxf(away.length(), 0.25)
		var radial_dir := away.normalized() if away.length_squared() > 0.001 else Vector3.UP
		var blast := (dir_n * 6.5 + radial_dir * (4.2 / dist) + Vector3(0.0, 2.4, 0.0))
		rb.apply_central_impulse(blast * rb.mass)
		rb.angular_velocity = Vector3(
			sin(float(i) * 2.1) * 5.5,
			cos(float(i) * 1.7) * 5.5,
			sin(float(i) * 3.3) * 4.5
		)
		spawned_shards.append(rb)

	EventBus.dynamic_flash_requested.emit(hit_world_pos, Color(1.0, 0.78, 0.42), 3.2, 8.0, 0.12)
	SoundSynth.play_3d("shatter", hit_world_pos, parent_root, 36.0, -3.0)
	return spawned_shards


func reset_cover() -> void:
	for s in spawned_shards:
		if is_instance_valid(s):
			s.queue_free()
	spawned_shards.clear()
	hp = max_hp
	is_destroyed = false
	collision_layer = 1
	if _col_node != null:
		_col_node.disabled = false
	if _mesh_node != null:
		_mesh_node.visible = true
	if _intact_mat != null:
		_intact_mat.set_shader_parameter("base_color", base_color)
		_intact_mat.set_shader_parameter("edge_wear_strength", 0.55)


func _make_world_mat(albedo: Color, grid_col: Color, wear_col: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_WORLD_SHADER
	mat.set_shader_parameter("base_color", albedo)
	mat.set_shader_parameter("grid_color", grid_col)
	mat.set_shader_parameter("grid_scale", 1.2)
	mat.set_shader_parameter("edge_wear_color", wear_col)
	mat.set_shader_parameter("edge_wear_strength", 0.55)
	return mat
