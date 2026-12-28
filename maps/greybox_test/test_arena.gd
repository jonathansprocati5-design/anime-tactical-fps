class_name TestArena
extends Node3D
## Monta a arena greybox estilizada em Anime com estações de Spray, Wallbang,
## Movimentação CS (escada/túnel/caixas) e Mini Bombsite A com 6 bots de teste.

const CEL_WORLD_SHADER: Shader = preload("res://shaders/cel_world.gdshader")
const BOT_SCENE: PackedScene = preload("res://entities/bot/tactical_bot.tscn")

var radar_blocks: Array[Rect2] = []
var effects_root: Node3D = null

var _concrete_data: SurfaceMaterialData
var _wood_data: SurfaceMaterialData
var _metal_data: SurfaceMaterialData

var _mat_floor: ShaderMaterial
var _mat_wall: ShaderMaterial
var _mat_wood: ShaderMaterial
var _mat_concrete: ShaderMaterial
var _mat_accent_red: ShaderMaterial
var _mat_accent_cyan: ShaderMaterial
var _mat_platform: ShaderMaterial

@onready var geometry_root: Node3D = $Geometry
@onready var bots_root: Node3D = $Bots
@onready var player: PlayerController = $Player
@onready var match_hud: MatchHUD = $MatchHUD
@onready var mobile_controls: MobileControls = $MobileControls
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D


func _ready() -> void:
	if OS.has_feature("mobile") and sun_light != null:
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

	_concrete_data = SurfaceMaterialData.create_concrete()
	_wood_data = SurfaceMaterialData.create_wood()
	_metal_data = SurfaceMaterialData.create_metal()

	_mat_floor = _make_world_mat(Color(0.82, 0.86, 0.92), Color(0.64, 0.70, 0.82), 0.5)
	_mat_wall = _make_world_mat(Color(0.90, 0.92, 0.96), Color(0.70, 0.76, 0.86), 0.5)
	_mat_wood = _make_world_mat(Color(0.86, 0.62, 0.32), Color(0.66, 0.42, 0.18), 1.0)
	_mat_concrete = _make_world_mat(Color(0.56, 0.60, 0.68), Color(0.40, 0.44, 0.52), 1.0)
	_mat_accent_red = _make_world_mat(Color(0.92, 0.34, 0.40), Color(0.68, 0.20, 0.26), 1.0)
	_mat_accent_cyan = _make_world_mat(Color(0.26, 0.78, 0.92), Color(0.16, 0.54, 0.68), 1.0)
	_mat_platform = _make_world_mat(Color(0.72, 0.78, 0.88), Color(0.50, 0.58, 0.72), 1.0)

	effects_root = Node3D.new()
	effects_root.name = "EffectsRoot"
	add_child(effects_root)
	if player != null and player.weapon_manager != null:
		player.weapon_manager.effects_root = effects_root

	_build_arena_geometry()
	_spawn_bots()

	if match_hud != null and player != null:
		match_hud.bind_arena(player, radar_blocks)
	if mobile_controls != null and player != null:
		mobile_controls.bind_player(player)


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
	# Escada de 5 degraus retos (0.30m cada -> testa stair-stepping)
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

	# Caixas escalonadas e plataforma de bhop/air-strafe
	_add_block("JumpBox_1", Vector3(17.8, 0.40, 8.0), Vector3(2.2, 0.80, 2.2), _mat_wood, _wood_data, true)
	_add_block("JumpBox_2", Vector3(17.8, 0.70, 4.8), Vector3(2.2, 1.40, 2.2), _mat_wood, _wood_data, true)
	_add_block("JumpBox_3", Vector3(17.8, 1.00, 1.6), Vector3(2.2, 2.00, 2.2), _mat_wood, _wood_data, true)
	_add_block("BhopRunway", Vector3(17.8, 0.45, -7.5), Vector3(2.8, 0.90, 9.0), _mat_platform, _concrete_data, true)

	# 4. Mini Bombsite Tático A (norte / fundo)
	_add_floor_strip("SiteAZone", Vector3(0.0, 0.015, -11.5), Vector3(7.0, 0.02, 6.0), _mat_accent_red)
	_add_block("SiteACrate", Vector3(0.0, 0.85, -11.5), Vector3(1.8, 1.7, 1.8), _mat_wood, _wood_data, true)
	_add_block("SiteCoverL", Vector3(-6.5, 1.2, -9.5), Vector3(4.0, 2.4, 0.7), _mat_concrete, _concrete_data, true)
	_add_block("SiteCoverR", Vector3(6.5, 1.2, -9.5), Vector3(4.0, 2.4, 0.7), _mat_concrete, _concrete_data, true)
	_add_sign("BOMBSITE A", Vector3(0.0, 2.35, -11.5), 0.0, Color(0.95, 0.25, 0.34))

	# Barreira estilizada no spawn (guia visual de cobertura)
	_add_block("SpawnBannerWallL", Vector3(-9.5, 1.0, 14.5), Vector3(3.0, 2.0, 0.6), _mat_platform, _concrete_data, true)
	_add_block("SpawnBannerWallR", Vector3(9.5, 1.0, 14.5), Vector3(3.0, 2.0, 0.6), _mat_platform, _concrete_data, true)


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


func _make_world_mat(base_col: Color, grid_col: Color, scale_val: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CEL_WORLD_SHADER
	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("grid_color", grid_col)
	mat.set_shader_parameter("grid_scale", scale_val)
	mat.set_shader_parameter("grid_line_width", 0.028)
	return mat
