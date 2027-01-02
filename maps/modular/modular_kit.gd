class_name ModularKit
extends RefCounted
## Requisito 1 (Operação Booleana via CSG) + Requisito 2 (Chanfro) + Requisito 3 (Kit Modular em grid 2m).
## Fornece peças arquitetônicas encaixáveis em grade para montar bunkers, arcos, janelas táticas e pilares chanfrados.

const GRID_UNIT := 2.0


static func grid_pos(cell: Vector3i) -> Vector3:
	return Vector3(float(cell.x) * GRID_UNIT, float(cell.y) * GRID_UNIT, float(cell.z) * GRID_UNIT)


## Peça modular 1: Parede com janela tática esculpida via Operação Booleana (CSG Subtraction + Union de moldura)
static func spawn_boolean_window_wall(
	parent: Node3D,
	piece_name: String,
	world_pos: Vector3,
	yaw_rad: float,
	mat_wall: Material,
	mat_trim: Material,
	surface_data: SurfaceMaterialData
) -> CSGCombiner3D:
	var combiner := CSGCombiner3D.new()
	combiner.name = piece_name
	combiner.use_collision = true
	combiner.collision_layer = 1
	combiner.collision_mask = 0
	combiner.position = world_pos
	combiner.rotation.y = yaw_rad
	combiner.set_meta("surface_data", surface_data)

	# Corpo principal da parede (4.0 x 3.2 x 0.45m)
	var wall := CSGBox3D.new()
	wall.name = "WallBody"
	wall.size = Vector3(4.0, 3.2, 0.45)
	wall.position = Vector3(0.0, 1.6, 0.0)
	wall.material = mat_wall
	combiner.add_child(wall)

	# União booleana de rodapé reforçado
	var base_trim := CSGBox3D.new()
	base_trim.name = "BaseTrimUnion"
	base_trim.operation = CSGShape3D.OPERATION_UNION
	base_trim.size = Vector3(4.1, 0.35, 0.58)
	base_trim.position = Vector3(0.0, 0.175, 0.0)
	base_trim.material = mat_trim
	combiner.add_child(base_trim)

	# Subtração booleana: janela tática horizontal (peek window na altura dos olhos)
	var window_cut := CSGBox3D.new()
	window_cut.name = "WindowSubtract"
	window_cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	window_cut.size = Vector3(1.85, 0.95, 0.85)
	window_cut.position = Vector3(0.0, 1.65, 0.0)
	combiner.add_child(window_cut)

	# Subtração booleana adicional: recorte cilíndrico estilo bunker futurista anime
	var port_cut := CSGCylinder3D.new()
	port_cut.name = "PortSubtract"
	port_cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	port_cut.radius = 0.28
	port_cut.height = 0.85
	port_cut.sides = 14
	port_cut.rotation.x = PI * 0.5
	port_cut.position = Vector3(1.38, 1.65, 0.0)
	combiner.add_child(port_cut)

	parent.add_child(combiner)
	return combiner


## Peça modular 2: Portal com arco circular esculpido via Operação Booleana (CSG Subtraction)
static func spawn_boolean_arch_doorway(
	parent: Node3D,
	piece_name: String,
	world_pos: Vector3,
	yaw_rad: float,
	mat_wall: Material,
	mat_accent: Material,
	surface_data: SurfaceMaterialData
) -> CSGCombiner3D:
	var combiner := CSGCombiner3D.new()
	combiner.name = piece_name
	combiner.use_collision = true
	combiner.collision_layer = 1
	combiner.collision_mask = 0
	combiner.position = world_pos
	combiner.rotation.y = yaw_rad
	combiner.set_meta("surface_data", surface_data)

	var body := CSGBox3D.new()
	body.name = "ArchBody"
	body.size = Vector3(4.0, 3.4, 0.55)
	body.position = Vector3(0.0, 1.7, 0.0)
	body.material = mat_wall
	combiner.add_child(body)

	# Moldura superior (Union)
	var header := CSGBox3D.new()
	header.name = "ArchHeaderUnion"
	header.operation = CSGShape3D.OPERATION_UNION
	header.size = Vector3(4.2, 0.28, 0.68)
	header.position = Vector3(0.0, 3.32, 0.0)
	header.material = mat_accent
	combiner.add_child(header)

	# Vão inferior da passagem (Subtraction)
	var door_rect := CSGBox3D.new()
	door_rect.name = "DoorRectSubtract"
	door_rect.operation = CSGShape3D.OPERATION_SUBTRACTION
	door_rect.size = Vector3(2.0, 1.85, 0.90)
	door_rect.position = Vector3(0.0, 0.925, 0.0)
	combiner.add_child(door_rect)

	# Arco semicircular no topo da passagem (Subtraction)
	var door_arch := CSGCylinder3D.new()
	door_arch.name = "DoorArchSubtract"
	door_arch.operation = CSGShape3D.OPERATION_SUBTRACTION
	door_arch.radius = 1.0
	door_arch.height = 0.90
	door_arch.sides = 18
	door_arch.rotation.x = PI * 0.5
	door_arch.position = Vector3(0.0, 1.85, 0.0)
	combiner.add_child(door_arch)

	parent.add_child(combiner)
	return combiner


## Peça modular 3: Pilar estrutural com chanfro real (BeveledMeshBuilder)
static func spawn_beveled_pillar(
	parent: Node3D,
	piece_name: String,
	world_pos: Vector3,
	size: Vector3,
	bevel_width: float,
	mat: Material,
	surface_data: SurfaceMaterialData
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = piece_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = world_pos + Vector3(0.0, size.y * 0.5, 0.0)
	sb.set_meta("surface_data", surface_data)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	mi.mesh = BeveledMeshBuilder.create_beveled_box(size, bevel_width)
	mi.material_override = mat
	mi.layers = 1
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


## Peça modular 4: Viga aérea chanfrada
static func spawn_overhead_beam(
	parent: Node3D,
	piece_name: String,
	center_pos: Vector3,
	length_x: float,
	yaw_rad: float,
	mat: Material
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = piece_name
	mi.mesh = BeveledMeshBuilder.create_beveled_box(Vector3(length_x, 0.36, 0.42), 0.06)
	mi.material_override = mat
	mi.position = center_pos
	mi.rotation.y = yaw_rad
	mi.layers = 1
	parent.add_child(mi)
	return mi
