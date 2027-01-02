class_name SetDressingBuilder
extends RefCounted
## Requisito 6 (Ambientação / Set Dressing), Requisito 5 (Painéis com Deslocamento),
## Requisito 17 (Heat Haze em exaustor), Requisito 18 (Grades de piso com Paralaxe).

const CEL_CHAR_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const DISPLACEMENT_SHADER: Shader = preload("res://shaders/cel_displacement.gdshader")
const PARALLAX_SHADER: Shader = preload("res://shaders/cel_parallax_surface.gdshader")
const HEAT_HAZE_SHADER: Shader = preload("res://shaders/heat_haze.gdshader")


static func populate_arena(parent: Node3D, concrete_data: SurfaceMaterialData, metal_data: SurfaceMaterialData) -> Node3D:
	var dressing_root := Node3D.new()
	dressing_root.name = "SetDressing"
	parent.add_child(dressing_root)

	# 1. Painéis de Relevo com Deslocamento Real (Displacement Mapping em malha subdividida)
	var disp_mat := ShaderMaterial.new()
	disp_mat.shader = DISPLACEMENT_SHADER
	disp_mat.set_shader_parameter("base_color", Color(0.72, 0.77, 0.86))
	disp_mat.set_shader_parameter("crevice_color", Color(0.30, 0.35, 0.48))
	disp_mat.set_shader_parameter("displacement_scale", 0.12)
	disp_mat.set_shader_parameter("relief_frequency", 2.8)
	_spawn_displaced_wall_panel(dressing_root, "DisplacementReliefNorth", Vector3(0.0, 2.2, -18.85), Vector3(11.0, 3.6, 1.0), 0.0, disp_mat)
	_spawn_displaced_wall_panel(dressing_root, "DisplacementReliefWest", Vector3(-21.85, 2.2, -8.0), Vector3(8.5, 3.6, 1.0), PI * 0.5, disp_mat)

	# 2. Grades de Piso com Steep Parallax Occlusion Mapping (POM)
	var pom_mat := ShaderMaterial.new()
	pom_mat.shader = PARALLAX_SHADER
	pom_mat.set_shader_parameter("tile_scale", 5.0)
	pom_mat.set_shader_parameter("parallax_depth", 0.09)
	pom_mat.set_shader_parameter("parallax_layers", 4 if OS.has_feature("mobile") else 8)
	_spawn_parallax_grate(dressing_root, "ParallaxGrateCenter", Vector3(0.0, 0.025, 6.2), Vector2(3.6, 3.2), pom_mat)
	_spawn_parallax_grate(dressing_root, "ParallaxGrateSiteA", Vector3(0.0, 0.025, -7.2), Vector2(5.2, 2.2), pom_mat)

	# 3. Dutos industriais, cabos, unidades de AC e placas neon anime (Set Dressing)
	var pipe_mat := _make_prop_cel_mat(Color(0.28, 0.34, 0.44), Color(0.75, 0.90, 1.0), 0.72, 0.75, 0.0)
	var neon_cyan := _make_prop_cel_mat(Color(0.18, 0.92, 1.0), Color(1.0, 1.0, 1.0), 0.4, 0.2, 2.6)
	var neon_pink := _make_prop_cel_mat(Color(1.0, 0.24, 0.48), Color(1.0, 0.85, 0.95), 0.4, 0.2, 2.4)
	var crate_mat := _make_prop_cel_mat(Color(0.24, 0.32, 0.42), Color(0.86, 0.94, 1.0), 0.55, 0.55, 0.0)
	var hazard_mat := _make_prop_cel_mat(Color(0.95, 0.74, 0.18), Color(1.0, 0.95, 0.6), 0.45, 0.4, 0.25)

	# Tubulações elevadas ao longo da parede Norte e Leste
	_add_pipe(dressing_root, "NorthPipeTop", Vector3(0.0, 3.85, -18.7), 28.0, 0.14, Vector3(0.0, 0.0, PI * 0.5), pipe_mat)
	_add_pipe(dressing_root, "NorthPipeLow", Vector3(0.0, 3.45, -18.7), 28.0, 0.10, Vector3(0.0, 0.0, PI * 0.5), pipe_mat)
	_add_pipe(dressing_root, "EastPipe", Vector3(21.65, 3.7, 0.0), 26.0, 0.14, Vector3(PI * 0.5, 0.0, 0.0), pipe_mat)

	# Unidades externas de ventilação / AC na parede oeste e norte
	for pos in [Vector3(-21.4, 2.8, 8.0), Vector3(-21.4, 2.8, 11.0), Vector3(11.0, 3.1, -18.5)]:
		var ac := MeshInstance3D.new()
		ac.name = "VentUnit"
		ac.mesh = BeveledMeshBuilder.create_beveled_box(Vector3(1.1, 0.85, 0.65), 0.06)
		ac.material_override = crate_mat
		ac.position = pos
		dressing_root.add_child(ac)

	# Faixas neon anime decorativas nas paredes (geram Flare Anamórfico real!)
	_add_beveled_decor(dressing_root, "NeonStripNorthL", Vector3(-11.0, 3.5, -18.92), Vector3(4.2, 0.16, 0.08), neon_cyan)
	_add_beveled_decor(dressing_root, "NeonStripNorthR", Vector3(11.0, 3.5, -18.92), Vector3(4.2, 0.16, 0.08), neon_pink)
	_add_beveled_decor(dressing_root, "NeonStripTunnel", Vector3(12.5, 2.15, -1.02), Vector3(4.4, 0.14, 0.10), neon_cyan)

	# Balizadores de segurança chanfrados no spawn e lateral
	for p in [Vector3(-7.6, 0.0, 14.5), Vector3(7.6, 0.0, 14.5), Vector3(8.4, 0.0, 9.6), Vector3(-3.4, 0.0, -9.5)]:
		var pylon := MeshInstance3D.new()
		pylon.name = "WarningPylon"
		pylon.mesh = BeveledMeshBuilder.create_beveled_box(Vector3(0.28, 0.92, 0.28), 0.05)
		pylon.material_override = hazard_mat
		pylon.position = p + Vector3(0.0, 0.46, 0.0)
		dressing_root.add_child(pylon)

	# 4. Exaustor térmico com Distorção de Calor (Heat Haze) no cenário
	_spawn_heat_exhaust(dressing_root, Vector3(-9.2, 0.0, -1.8), pipe_mat, neon_pink, metal_data)

	# Caixa de suprimentos tática chanfrada decorativa próxima ao canto sul-oeste
	var crate_sb := ModularKit.spawn_beveled_pillar(
		dressing_root,
		"SupplyCrateSW",
		Vector3(-18.5, 0.0, 14.0),
		Vector3(1.5, 1.15, 1.5),
		0.10,
		crate_mat,
		concrete_data
	)
	crate_sb.rotation.y = 0.25

	return dressing_root


static func _spawn_displaced_wall_panel(
	parent: Node3D,
	panel_name: String,
	pos: Vector3,
	size_xy: Vector3,
	yaw_rad: float,
	mat: Material
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = panel_name
	var pm := PlaneMesh.new()
	pm.size = Vector2(size_xy.x, size_xy.y)
	var subdiv := 12 if OS.has_feature("mobile") else 24
	pm.subdivide_width = subdiv
	pm.subdivide_depth = subdiv
	pm.orientation = PlaneMesh.FACE_Z
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw_rad
	mi.layers = 1
	parent.add_child(mi)
	return mi


static func _spawn_parallax_grate(
	parent: Node3D,
	grate_name: String,
	pos: Vector3,
	size_xz: Vector2,
	mat: Material
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = grate_name
	var pm := PlaneMesh.new()
	pm.size = size_xz
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1
	parent.add_child(mi)
	return mi


static func _spawn_heat_exhaust(
	parent: Node3D,
	pos: Vector3,
	body_mat: Material,
	glow_mat: Material,
	metal_data: SurfaceMaterialData
) -> void:
	var holder := Node3D.new()
	holder.name = "HeatExhaustProp"
	holder.position = pos
	parent.add_child(holder)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface_data", metal_data)
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 0.44
	cyl_shape.height = 1.15
	col.shape = cyl_shape
	col.position.y = 0.575
	sb.add_child(col)

	var drum := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.44
	cm.height = 1.15
	drum.mesh = cm
	drum.material_override = body_mat
	drum.position.y = 0.575
	sb.add_child(drum)

	var core := MeshInstance3D.new()
	var core_m := CylinderMesh.new()
	core_m.top_radius = 0.34
	core_m.bottom_radius = 0.34
	core_m.height = 0.08
	core.mesh = core_m
	core.material_override = glow_mat
	core.position.y = 1.15
	sb.add_child(core)
	holder.add_child(sb)

	# Placas cruzadas com shader de Heat Haze refratando o fundo
	var haze_mat := ShaderMaterial.new()
	haze_mat.shader = HEAT_HAZE_SHADER
	haze_mat.set_shader_parameter("distortion_strength", 0.015)
	haze_mat.set_shader_parameter("rise_speed", 2.4)
	haze_mat.set_shader_parameter("intensity", 1.0)

	for angle in [0.0, PI * 0.5]:
		var quad := MeshInstance3D.new()
		quad.name = "ArenaHeatHaze"
		var qm := QuadMesh.new()
		qm.size = Vector2(1.1, 1.8)
		quad.mesh = qm
		quad.material_override = haze_mat
		quad.position = Vector3(0.0, 2.0, 0.0)
		quad.rotation.y = angle
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(quad)


static func _add_pipe(parent: Node3D, p_name: String, pos: Vector3, length: float, radius: float, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = p_name
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.layers = 1
	parent.add_child(mi)


static func _add_beveled_decor(parent: Node3D, d_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = d_name
	mi.mesh = BeveledMeshBuilder.create_beveled_box(size, minf(size.x, minf(size.y, size.z)) * 0.25)
	mi.material_override = mat
	mi.position = pos
	mi.layers = 1
	parent.add_child(mi)


static func _make_prop_cel_mat(albedo: Color, rim: Color, aniso: float, aniso_strength: float, emission_strength: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", 0.50)
	mat.set_shader_parameter("anisotropy", aniso)
	mat.set_shader_parameter("anisotropy_strength", aniso_strength)
	mat.set_shader_parameter("edge_wear_strength", 0.45)
	mat.set_shader_parameter("emission_color", albedo)
	mat.set_shader_parameter("emission_strength", emission_strength)

	if emission_strength <= 0.1:
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter("outline_width_px", 1.4)
		outline.set_shader_parameter("use_vertex_color_normals", false)
		mat.next_pass = outline
	return mat
