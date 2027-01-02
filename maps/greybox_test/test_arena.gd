class_name TestArena
extends Node3D
## Arena completa integrando a Fase 1 + os 24 requisitos técnicos:
## 1. Booleana (CSG) | 2. Chanfro | 3. Kit Modular | 4. Triplanar | 5. Deslocamento | 6. Set Dressing
## 7. Path Tracing GI | 8. Denoiser | 9. Poeira | 10. Anisotropia | 11. Edge Wear | 12. Mira Holográfica
## 13. Spring Recoil | 14. Luz Dinâmica | 15. Rigid Body | 16. Fluidos | 17. Heat Haze | 18. Paralaxe
## 19. Ricochete | 20. Voronoi | 21. Destruição Procedural | 22. Auto Exposure | 23. Flare Anamórfico | 24. Film Grain

const CEL_WORLD_SHADER: Shader = preload("res://shaders/cel_world.gdshader")
const CEL_CHAR_SHADER: Shader = preload("res://shaders/cel_character.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/outline_inverted_hull.gdshader")
const BOT_SCENE: PackedScene = preload("res://entities/bot/tactical_bot.tscn")

var radar_blocks: Array[Rect2] = []
var effects_root: Node3D = null
var fluid_sim: FluidSimulation = null
var path_tracer_gi: PathTracerGI = null
var dynamic_lights: DynamicLightManager = null
var airborne_dust: AirborneDust = null
var post_process: CinematicPostProcess = null
var destructible_covers: Array[DestructibleCover] = []
var physics_props: Array[PhysicsProp] = []
var last_gi_stats: Dictionary = {}

var _concrete_data: SurfaceMaterialData
var _wood_data: SurfaceMaterialData
var _metal_data: SurfaceMaterialData

var _mat_floor: ShaderMaterial
var _mat_wall: ShaderMaterial
var _mat_wood: ShaderMaterial
var _mat_concrete: ShaderMaterial
var _mat_metal: ShaderMaterial
var _mat_accent_red: ShaderMaterial
var _mat_accent_cyan: ShaderMaterial
var _mat_platform: ShaderMaterial

@onready var geometry_root: Node3D = $Geometry
@onready var bots_root: Node3D = $Bots
@onready var player: PlayerController = $Player
@onready var match_hud: MatchHUD = $MatchHUD
@onready var mobile_controls: MobileControls = $MobileControls
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D
@onready var world_env: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	if OS.has_feature("mobile") and sun_light != null:
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

	_concrete_data = SurfaceMaterialData.create_concrete()
	_wood_data = SurfaceMaterialData.create_wood()
	_metal_data = SurfaceMaterialData.create_metal()

	_mat_floor = _make_world_mat(Color(0.82, 0.86, 0.92), Color(0.64, 0.70, 0.82), 0.5, 0.25)
	_mat_wall = _make_world_mat(Color(0.90, 0.92, 0.96), Color(0.70, 0.76, 0.86), 0.5, 0.45)
	_mat_wood = _make_world_mat(Color(0.86, 0.62, 0.32), Color(0.66, 0.42, 0.18), 1.0, 0.50)
	_mat_concrete = _make_world_mat(Color(0.56, 0.60, 0.68), Color(0.40, 0.44, 0.52), 1.0, 0.68)
	_mat_metal = _make_aniso_metal_mat(Color(0.46, 0.54, 0.66), Color(0.76, 0.94, 1.0))
	_mat_accent_red = _make_world_mat(Color(0.92, 0.34, 0.40), Color(0.68, 0.20, 0.26), 1.0, 0.45)
	_mat_accent_cyan = _make_world_mat(Color(0.26, 0.78, 0.92), Color(0.16, 0.54, 0.68), 1.0, 0.45)
	_mat_platform = _make_world_mat(Color(0.72, 0.78, 0.88), Color(0.50, 0.58, 0.72), 1.0, 0.55)

	effects_root = Node3D.new()
	effects_root.name = "EffectsRoot"
	add_child(effects_root)
	if player != null and player.weapon_manager != null:
		player.weapon_manager.effects_root = effects_root

	_build_arena_geometry()
	_build_modular_boolean_wing()
	_build_interactive_physics_zones()
	SetDressingBuilder.populate_arena(geometry_root, _concrete_data, _metal_data)
	_build_atmosphere_and_postfx()
	_spawn_bots()

	if match_hud != null and player != null:
		match_hud.bind_arena(player, radar_blocks)
	if mobile_controls != null and player != null:
		mobile_controls.bind_player(player)

	# Dispara o Path Tracer GI + Denoiser após a física registrar toda a geometria CSG e StaticBody3D
	call_deferred("_bake_path_traced_gi")


func bake_gi_now() -> Dictionary:
	return _bake_path_traced_gi()


func _bake_path_traced_gi() -> Dictionary:
	if path_tracer_gi == null:
		return {}
	var sun_dir := Vector3(-0.40, 0.65, -0.64).normalized()
	if sun_light != null:
		sun_dir = sun_light.global_transform.basis.z.normalized()
	var probes: Array[Vector3] = [
		Vector3(0.0, 1.8, -11.5),   # Bombsite A
		Vector3(-5.5, 1.8, 1.5),    # Estação Wallbang Madeira
		Vector3(12.5, 1.1, -3.5),   # Túnel Crouch
		Vector3(0.0, 2.0, 6.0),     # Centro da Arena
		Vector3(-11.0, 1.8, -8.5),  # Ala Modular CSG
		Vector3(5.5, 1.8, 5.0),     # Estação Ricochete / Fluido
	]
	last_gi_stats = path_tracer_gi.bake_arena_gi(probes, sun_dir)
	return last_gi_stats


func _build_arena_geometry() -> void:
	# Chão principal (44m x 38m)
	_add_block("Floor", Vector3(0.0, -0.5, 0.0), Vector3(44.0, 1.0, 38.0), _mat_floor, _concrete_data, false)

	# Paredes de perímetro
	_add_block("WallNorth", Vector3(0.0, 2.25, -19.5), Vector3(46.0, 4.5, 1.0), _mat_wall, _concrete_data, true)
	_add_block("WallSouth", Vector3(0.0, 2.25, 19.5), Vector3(46.0, 4.5, 1.0), _mat_wall, _concrete_data, true)
	_add_block("WallWest", Vector3(-22.5, 2.25, 0.0), Vector3(1.0, 4.5, 40.0), _mat_wall, _concrete_data, true)
	_add_block("WallEast", Vector3(22.5, 2.25, 0.0), Vector3(1.0, 4.5, 40.0), _mat_wall, _concrete_data, true)

	# 1. Galeria de Spray (esquerda)
	_add_block("SprayWall", Vector3(-15.5, 2.2, -3.0), Vector3(7.5, 4.4, 0.6), _mat_wall, _concrete_data, true)
	_add_sign("SPRAY & HITBOXES", Vector3(-15.5, 3.85, -2.62), 0.0, Color(0.18, 0.24, 0.38))
	_add_floor_strip("Strip10m", Vector3(-15.5, 0.015, 7.0), Vector3(5.0, 0.02, 0.18), _mat_accent_cyan)
	_add_floor_strip("Strip15m", Vector3(-15.5, 0.015, 12.0), Vector3(5.0, 0.02, 0.18), _mat_accent_cyan)

	# 2. Estação de Wallbang (Madeira penetrável vs Concreto grosso)
	_add_block("WallbangWoodPanel", Vector3(-5.5, 1.5, 2.0), Vector3(3.6, 3.0, 0.22), _mat_wood, _wood_data, true)
	_add_sign("MADEIRA (WALLBANG OK)", Vector3(-5.5, 3.35, 2.15), 0.0, Color(0.86, 0.48, 0.14))

	_add_block("WallbangConcreteBlock", Vector3(-1.2, 1.5, 2.0), Vector3(2.6, 3.0, 0.90), _mat_concrete, _concrete_data, true)
	_add_sign("CONCRETO 0.9m (BLOQUEIA)", Vector3(-1.2, 3.35, 2.50), 0.0, Color(0.28, 0.34, 0.44))

	# 3. Pista de Movimentação CS (direita)
	_add_sign("MOVIMENTACAO CS", Vector3(12.5, 3.35, 9.6), 0.0, Color(0.12, 0.62, 0.78))
	for i in range(5):
		var step_h := 0.30 * float(i + 1)
		var step_z := 9.0 - float(i) * 0.70
		_add_block(
			"StairStep_%d" % i,
			Vector3(12.5, step_h * 0.5, step_z),
			Vector3(3.8, step_h, 0.70),
			_mat_platform,
			_concrete_data,
			false
		)
	_add_block("StairLanding", Vector3(12.5, 0.75, 4.4), Vector3(3.8, 1.5, 2.6), _mat_platform, _concrete_data, true)

	# Túnel baixo (vão de 1.50m -> testa crouch + CeilingCheck)
	_add_block("TunnelWallL", Vector3(10.2, 1.1, -3.5), Vector3(0.45, 2.2, 5.0), _mat_platform, _concrete_data, true)
	_add_block("TunnelWallR", Vector3(14.8, 1.1, -3.5), Vector3(0.45, 2.2, 5.0), _mat_platform, _concrete_data, true)
	_add_block("TunnelCeiling", Vector3(12.5, 1.85, -3.5), Vector3(5.05, 0.70, 5.0), _mat_accent_cyan, _concrete_data, false)
	_add_sign("TUNEL CROUCH (1.50m)", Vector3(12.5, 2.65, -0.95), 0.0, Color(0.10, 0.58, 0.74))

	# Caixas escalonadas chanfradas e plataforma de bhop/air-strafe
	_add_beveled_block("JumpBox_1", Vector3(17.8, 0.40, 8.0), Vector3(2.2, 0.80, 2.2), 0.09, _mat_wood, _wood_data, true)
	_add_beveled_block("JumpBox_2", Vector3(17.8, 0.70, 4.8), Vector3(2.2, 1.40, 2.2), 0.09, _mat_wood, _wood_data, true)
	_add_beveled_block("JumpBox_3", Vector3(17.8, 1.00, 1.6), Vector3(2.2, 2.00, 2.2), 0.09, _mat_wood, _wood_data, true)
	_add_beveled_block("BhopRunway", Vector3(17.8, 0.45, -7.5), Vector3(2.8, 0.90, 9.0), 0.08, _mat_platform, _concrete_data, true)

	# 4. Mini Bombsite Tático A (norte / fundo) com caixas chanfradas
	_add_floor_strip("SiteAZone", Vector3(0.0, 0.015, -11.5), Vector3(7.0, 0.02, 6.0), _mat_accent_red)
	_add_beveled_block("SiteACrate", Vector3(0.0, 0.85, -11.5), Vector3(1.8, 1.7, 1.8), 0.11, _mat_wood, _wood_data, true)
	_add_beveled_block("SiteCoverL", Vector3(-6.5, 1.2, -9.5), Vector3(4.0, 2.4, 0.7), 0.08, _mat_concrete, _concrete_data, true)
	_add_beveled_block("SiteCoverR", Vector3(6.5, 1.2, -9.5), Vector3(4.0, 2.4, 0.7), 0.08, _mat_concrete, _concrete_data, true)
	_add_sign("BOMBSITE A", Vector3(0.0, 2.35, -11.5), 0.0, Color(0.95, 0.25, 0.34))

	# Barreira estilizada chanfrada no spawn
	_add_beveled_block("SpawnBannerWallL", Vector3(-9.5, 1.0, 14.5), Vector3(3.0, 2.0, 0.6), 0.08, _mat_platform, _concrete_data, true)
	_add_beveled_block("SpawnBannerWallR", Vector3(9.5, 1.0, 14.5), Vector3(3.0, 2.0, 0.6), 0.08, _mat_platform, _concrete_data, true)


func _build_modular_boolean_wing() -> void:
	# Requisitos 1 (Operação Booleana CSG), 2 (Chanfro) e 3 (Kit Modular em grade 2m)
	var mod_root := Node3D.new()
	mod_root.name = "ModularKitWing"
	geometry_root.add_child(mod_root)

	# Arco portal esculpido via CSG Subtraction + Union na grade modular (-10, 0, -10)
	ModularKit.spawn_boolean_arch_doorway(
		mod_root,
		"ModularArchDoorway",
		ModularKit.grid_pos(Vector3i(-5, 0, -5)),
		0.0,
		_mat_concrete,
		_mat_accent_cyan,
		_concrete_data
	)
	radar_blocks.append(Rect2(-12.0, -10.3, 4.0, 0.6))

	# Parede tática com janela e escotilha circular esculpidas por CSG Subtraction
	ModularKit.spawn_boolean_window_wall(
		mod_root,
		"ModularPeekWindowWall",
		ModularKit.grid_pos(Vector3i(-6, 0, -3)),
		PI * 0.5,
		_mat_concrete,
		_mat_accent_red,
		_concrete_data
	)
	radar_blocks.append(Rect2(-12.3, -8.0, 0.6, 4.0))
	_add_sign("KIT MODULAR / CSG BOOLEANO", Vector3(-10.0, 3.85, -10.0), 0.0, Color(0.22, 0.88, 1.0))

	# Pilares chanfrados e viga aérea encaixados na grade modular
	ModularKit.spawn_beveled_pillar(mod_root, "ModularPillarL", ModularKit.grid_pos(Vector3i(-4, 0, -7)), Vector3(0.75, 3.6, 0.75), 0.09, _mat_metal, _metal_data)
	ModularKit.spawn_beveled_pillar(mod_root, "ModularPillarR", ModularKit.grid_pos(Vector3i(4, 0, -7)), Vector3(0.75, 3.6, 0.75), 0.09, _mat_metal, _metal_data)
	ModularKit.spawn_overhead_beam(mod_root, "ModularOverheadBeam", Vector3(0.0, 3.75, -14.0), 16.8, 0.0, _mat_metal)


func _build_interactive_physics_zones() -> void:
	# Requisito 19 (Ricochete): Placa defletora de aço escovado (anisotrópica) para ricochetes visíveis
	_add_beveled_block(
		"RicochetSteelPlate",
		Vector3(5.8, 1.4, 5.0),
		Vector3(0.26, 2.8, 3.8),
		0.05,
		_mat_metal,
		_metal_data,
		true
	)
	_add_sign("ACO (RICOCHETE)", Vector3(5.8, 3.2, 5.0), 0.0, Color(0.32, 0.92, 1.0))

	# Requisitos 20 (Fratura de Voronoi) e 21 (Destruição Procedural)
	var d_root := Node3D.new()
	d_root.name = "Destructibles"
	geometry_root.add_child(d_root)

	var d1 := DestructibleCover.new()
	d1.setup("DestructibleBarrier_1", Vector3(2.8, 0.85, 1.8), Vector3(2.2, 1.7, 0.28), 70.0, Color(0.86, 0.66, 0.42), _wood_data, 2027)
	d_root.add_child(d1)
	destructible_covers.append(d1)
	_add_sign("DESTRUICAO VORONOI", Vector3(2.8, 2.2, 1.8), 0.0, Color(1.0, 0.74, 0.24))

	var d2 := DestructibleCover.new()
	d2.setup("DestructibleBarrier_2", Vector3(-10.5, 0.85, 2.0), Vector3(2.2, 1.7, 0.28), 70.0, Color(0.68, 0.72, 0.80), _concrete_data, 4096)
	d_root.add_child(d2)
	destructible_covers.append(d2)

	# Requisito 15 (Corpos Rígidos interativos — caixas e barris reagindo a tiros)
	var props_root := Node3D.new()
	props_root.name = "PhysicsProps"
	geometry_root.add_child(props_root)

	var p_crate1 := PhysicsProp.new()
	p_crate1.setup_box("PhysicsCrate_1", Vector3(8.5, 0.45, 5.8), Vector3(0.85, 0.85, 0.85), 4.5, Color(0.84, 0.56, 0.26), Color(1.0, 0.90, 0.70))
	props_root.add_child(p_crate1)
	physics_props.append(p_crate1)

	var p_crate2 := PhysicsProp.new()
	p_crate2.setup_box("PhysicsCrate_2", Vector3(8.5, 1.32, 5.8), Vector3(0.70, 0.70, 0.70), 5.0, Color(0.24, 0.68, 0.86), Color(0.85, 0.98, 1.0))
	props_root.add_child(p_crate2)
	physics_props.append(p_crate2)

	var p_barrel1 := PhysicsProp.new()
	p_barrel1.setup_barrel("PhysicsBarrel_1", Vector3(8.5, 0.58, 4.4), 0.34, 1.12, 6.5, Color(0.86, 0.26, 0.34), Color(1.0, 0.82, 0.85))
	props_root.add_child(p_barrel1)
	physics_props.append(p_barrel1)

	var p_barrel2 := PhysicsProp.new()
	p_barrel2.setup_barrel("PhysicsBarrel_2", Vector3(-9.6, 0.58, 8.2), 0.34, 1.12, 6.5, Color(0.22, 0.76, 0.90), Color(0.86, 0.98, 1.0))
	props_root.add_child(p_barrel2)
	physics_props.append(p_barrel2)
	_add_sign("CORPOS RIGIDOS", Vector3(8.5, 2.25, 5.2), 0.0, Color(1.0, 0.44, 0.50))

	# Requisito 16 (Simulação de Fluidos interativa — tanque de água tático 2D wave solver)
	fluid_sim = FluidSimulation.new()
	geometry_root.add_child(fluid_sim)
	fluid_sim.setup(Vector3(4.8, 0.0, 9.6), Vector2(4.4, 3.6), player)
	# Bordas chanfradas baixas delimitando a bacia de fluido
	_add_beveled_block("FluidCurbN", Vector3(4.8, 0.09, 7.72), Vector3(4.65, 0.18, 0.20), 0.04, _mat_concrete, _concrete_data, false)
	_add_beveled_block("FluidCurbS", Vector3(4.8, 0.09, 11.48), Vector3(4.65, 0.18, 0.20), 0.04, _mat_concrete, _concrete_data, false)
	_add_beveled_block("FluidCurbW", Vector3(2.52, 0.09, 9.6), Vector3(0.20, 0.18, 3.6), 0.04, _mat_concrete, _concrete_data, false)
	_add_beveled_block("FluidCurbE", Vector3(7.08, 0.09, 9.6), Vector3(0.20, 0.18, 3.6), 0.04, _mat_concrete, _concrete_data, false)
	_add_sign("SIMULACAO FLUIDO", Vector3(4.8, 1.15, 7.72), 0.0, Color(0.20, 0.86, 1.0))


func _build_atmosphere_and_postfx() -> void:
	# Requisito 9 (Poeira em Suspensão)
	airborne_dust = AirborneDust.new()
	add_child(airborne_dust)
	airborne_dust.position = Vector3(0.0, 2.2, 0.0)
	airborne_dust.setup(Vector3(20.0, 2.4, 17.0))

	# Requisito 14 (Luzes Dinâmicas — muzzle, ricochete, farol Bombsite A e spot do túnel)
	dynamic_lights = DynamicLightManager.new()
	add_child(dynamic_lights)

	# Requisitos 7 e 8 (Path Tracing GI multi-rebote + Denoiser Bilateral espacial)
	path_tracer_gi = PathTracerGI.new()
	path_tracer_gi.name = "PathTracerGI"
	add_child(path_tracer_gi)

	# Requisitos 8, 23 e 24 (Pós-processamento: Denoiser + Flare Anamórfico + Grão de Filme)
	post_process = CinematicPostProcess.new()
	post_process.name = "CinematicPostProcess"
	add_child(post_process)


func _spawn_bots() -> void:
	_create_bot("BOT_Target", TacticalBot.BotBehavior.STATIC_DUMMY, Vector3(-15.5, 0.05, 2.5), PI)
	_create_bot("BOT_Wallbang", TacticalBot.BotBehavior.STATIC_DUMMY, Vector3(-5.5, 0.05, -1.2), PI)
	_create_bot("BOT_Kaito", TacticalBot.BotBehavior.STRAFE_RUNNER, Vector3(-2.5, 0.05, -5.5), PI, 3.0, 3.5)
	_create_bot("BOT_Yuki", TacticalBot.BotBehavior.STRAFE_RUNNER, Vector3(4.5, 0.05, -1.5), PI, 2.5, 3.2)
	_create_bot(
		"BOT_Ren",
		TacticalBot.BotBehavior.TACTICAL_COMBAT,
		Vector3(-4.5, 0.05, -13.5),
		PI,
		0.0,
		0.0,
		[Vector3.ZERO, Vector3(3.5, 0.0, -2.0), Vector3(-2.5, 0.0, -2.0)]
	)
	_create_bot(
		"BOT_Sora",
		TacticalBot.BotBehavior.TACTICAL_COMBAT,
		Vector3(5.0, 0.05, -13.5),
		PI,
		0.0,
		0.0,
		[Vector3.ZERO, Vector3(-3.5, 0.0, -1.8), Vector3(2.5, 0.0, 2.2)]
	)


func _create_bot(
	b_name: String,
	b_behavior: TacticalBot.BotBehavior,
	pos: Vector3,
	yaw: float,
	s_dist: float = 3.0,
	s_spd: float = 3.2,
	patrol: Array[Vector3] = []
) -> TacticalBot:
	var bot := BOT_SCENE.instantiate() as TacticalBot
	bot.name = b_name
	bot.bot_name = b_name
	bot.behavior = b_behavior
	bot.strafe_distance = s_dist
	bot.strafe_speed = s_spd
	bot.patrol_offsets = patrol
	bots_root.add_child(bot)
	bot.global_position = pos
	bot.rotation.y = yaw
	bot.set_player_reference(player)
	return bot


func _add_block(
	block_name: String,
	center: Vector3,
	size: Vector3,
	mat: Material,
	surface_data: SurfaceMaterialData,
	show_on_radar: bool
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = block_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center
	sb.set_meta("surface_data", surface_data)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 1
	sb.add_child(mi)

	geometry_root.add_child(sb)

	if show_on_radar:
		radar_blocks.append(Rect2(center.x - size.x * 0.5, center.z - size.z * 0.5, size.x, size.z))
	return sb


func _add_beveled_block(
	block_name: String,
	center: Vector3,
	size: Vector3,
	bevel: float,
	mat: Material,
	surface_data: SurfaceMaterialData,
	show_on_radar: bool
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = block_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center
	sb.set_meta("surface_data", surface_data)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	mi.mesh = BeveledMeshBuilder.create_beveled_box(size, bevel)
	mi.material_override = mat
	mi.layers = 1
	sb.add_child(mi)

	geometry_root.add_child(sb)

	if show_on_radar:
		radar_blocks.append(Rect2(center.x - size.x * 0.5, center.z - size.z * 0.5, size.x, size.z))
	return sb


func _add_floor_strip(strip_name: String, center: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = strip_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1
	geometry_root.add_child(mi)


func _add_sign(text: String, pos: Vector3, yaw: float, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation.y = yaw
	lbl.font_size = 38
	lbl.outline_size = 10
	lbl.modulate = color
	lbl.outline_modulate = Color(0.06, 0.07, 0.12)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	geometry_root.add_child(lbl)


func _make_world_mat(base_col: Color, grid_col: Color, scale_val: float, wear_strength: float = 0.5) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_WORLD_SHADER
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("grid_color", grid_col)
	mat.set_shader_parameter("grid_scale", scale_val)
	mat.set_shader_parameter("grid_line_width", 0.028)
	mat.set_shader_parameter("edge_wear_strength", wear_strength)
	return mat


func _make_aniso_metal_mat(albedo: Color, rim: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_CHAR_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("spec_strength", 0.65)
	mat.set_shader_parameter("anisotropy", 0.86)
	mat.set_shader_parameter("anisotropy_strength", 0.95)
	mat.set_shader_parameter("edge_wear_strength", 0.65)

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("outline_width_px", 1.5)
	outline.set_shader_parameter("use_vertex_color_normals", false)
	mat.next_pass = outline
	return mat
