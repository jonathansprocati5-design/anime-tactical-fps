class_name FluidSimulation
extends Node3D
## Requisito 16 (Simulação de Fluidos em tempo real — Equação de Ondas 2D Shallow-Water).
## Atualiza um campo de alturas 2D (grid NxN) no _physics_process e envia para ImageTexture no shader fluid_water.gdshader.
## Reage a impactos de projéteis (add_splash) e passos do jogador caminhando dentro do tanque.

const FLUID_SHADER: Shader = preload("res://shaders/fluid_water.gdshader")

var grid_size: int = 44
var pool_size: Vector2 = Vector2(4.6, 4.6)
var wave_speed: float = 0.22
var wave_damping: float = 0.965

var _curr: PackedFloat32Array = PackedFloat32Array()
var _prev: PackedFloat32Array = PackedFloat32Array()
var _next: PackedFloat32Array = PackedFloat32Array()
var _img: Image = null
var _tex: ImageTexture = null
var _water_mesh: MeshInstance3D = null
var _surface_area: Area3D = null
var _player_ref: PlayerController = null
var _ambient_drop_timer: float = 0.0
var _step_ripple_timer: float = 0.0


func setup(pos: Vector3, size_xz: Vector2, p_player: PlayerController = null) -> void:
	name = "FluidBasin"
	position = pos
	pool_size = size_xz
	_player_ref = p_player
	grid_size = 28 if OS.has_feature("mobile") else 44

	var total := grid_size * grid_size
	_curr.resize(total)
	_prev.resize(total)
	_next.resize(total)
	_curr.fill(0.0)
	_prev.fill(0.0)
	_next.fill(0.0)

	_img = Image.create(grid_size, grid_size, false, Image.FORMAT_L8)
	_img.fill(Color(0.5, 0.5, 0.5, 1.0))
	_tex = ImageTexture.create_from_image(_img)

	# Superfície de água subdividida consumindo a textura de altura em tempo real
	_water_mesh = MeshInstance3D.new()
	_water_mesh.name = "FluidSurfaceMesh"
	var pm := PlaneMesh.new()
	pm.size = pool_size
	var sub := 20 if OS.has_feature("mobile") else 32
	pm.subdivide_width = sub
	pm.subdivide_depth = sub
	_water_mesh.mesh = pm
	_water_mesh.position.y = 0.08
	_water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_mesh.layers = 1

	var mat := ShaderMaterial.new()
	mat.shader = FLUID_SHADER
	mat.set_shader_parameter("wave_height_tex", _tex)
	mat.set_shader_parameter("wave_height_scale", 0.14)
	_water_mesh.material_override = mat
	add_child(_water_mesh)

	# Area3D para detectar projéteis (via meta "fluid_surface") sem bloquear o movimento do jogador
	_surface_area = Area3D.new()
	_surface_area.name = "FluidHitArea"
	_surface_area.collision_layer = 1
	_surface_area.collision_mask = 0
	_surface_area.monitoring = false
	_surface_area.monitorable = true
	_surface_area.set_meta("fluid_surface", self)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(pool_size.x, 0.10, pool_size.y)
	col.shape = box
	col.position.y = 0.06
	_surface_area.add_child(col)
	add_child(_surface_area)

	# Onda inicial suave para vida visual imediata
	add_splash(global_position, 0.55, 2)


func add_splash(world_pos: Vector3, strength: float = 0.85, radius_cells: int = 2) -> void:
	if _curr.is_empty():
		return
	var local := to_local(world_pos)
	var u := (local.x / maxf(pool_size.x, 0.1)) + 0.5
	var v := (local.z / maxf(pool_size.y, 0.1)) + 0.5
	if u < 0.02 or u > 0.98 or v < 0.02 or v > 0.98:
		return

	var cx := clampi(int(round(u * float(grid_size - 1))), 1, grid_size - 2)
	var cy := clampi(int(round(v * float(grid_size - 1))), 1, grid_size - 2)
	var r := maxi(1, radius_cells)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var nx := cx + dx
			var ny := cy + dy
			if nx <= 0 or nx >= grid_size - 1 or ny <= 0 or ny >= grid_size - 1:
				continue
			var d := sqrt(float(dx * dx + dy * dy))
			if d <= float(r) + 0.25:
				var falloff := 1.0 - (d / (float(r) + 0.5))
				var idx := ny * grid_size + nx
				_curr[idx] = clampf(_curr[idx] + strength * falloff, -1.0, 1.0)


func get_max_wave_amplitude() -> float:
	var m := 0.0
	for v in _curr:
		var a := absf(v)
		if a > m:
			m = a
	return m


func step_simulation(steps: int = 1) -> void:
	if _curr.is_empty():
		return
	var n := grid_size
	for _s in range(steps):
		for y in range(1, n - 1):
			var row := y * n
			for x in range(1, n - 1):
				var idx := row + x
				var laplacian := _curr[idx - 1] + _curr[idx + 1] + _curr[idx - n] + _curr[idx + n] - 4.0 * _curr[idx]
				var val := (2.0 * _curr[idx] - _prev[idx] + wave_speed * laplacian) * wave_damping
				_next[idx] = clampf(val, -1.0, 1.0)

		var tmp := _prev
		_prev = _curr
		_curr = _next
		_next = tmp

	_upload_texture()


func _physics_process(delta: float) -> void:
	if _curr.is_empty():
		return

	# Gota d'água ambiente periódica para manter reflexos dinâmicos
	_ambient_drop_timer += delta
	if _ambient_drop_timer >= 1.6:
		_ambient_drop_timer = 0.0
		var rx := randf_range(-pool_size.x * 0.35, pool_size.x * 0.35)
		var rz := randf_range(-pool_size.y * 0.35, pool_size.y * 0.35)
		add_splash(to_global(Vector3(rx, 0.0, rz)), 0.32, 1)

	# Passos do jogador dentro da piscina geram ondas proporcionais à velocidade
	if _player_ref != null and is_instance_valid(_player_ref):
		var local_p := to_local(_player_ref.global_position)
		if absf(local_p.x) < pool_size.x * 0.48 and absf(local_p.z) < pool_size.y * 0.48 and local_p.y < 0.6:
			_step_ripple_timer += delta
			var spd := _player_ref.movement.get_horizontal_speed()
			if spd > 0.6 and _step_ripple_timer >= 0.14:
				_step_ripple_timer = 0.0
				add_splash(_player_ref.global_position, clampf(spd * 0.14, 0.25, 0.78), 2)

	step_simulation(1)


func _upload_texture() -> void:
	if _img == null or _tex == null:
		return
	var bytes := PackedByteArray()
	bytes.resize(_curr.size())
	for i in range(_curr.size()):
		bytes[i] = clampi(int((_curr[i] * 0.5 + 0.5) * 255.0), 0, 255)
	_img.set_data(grid_size, grid_size, false, Image.FORMAT_L8, bytes)
	_tex.update(_img)
